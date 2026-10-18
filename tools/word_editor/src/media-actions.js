const tableCommands = new Set([
  'addRowBefore', 'addRowAfter', 'deleteRow', 'addColumnBefore',
  'addColumnAfter', 'deleteColumn', 'splitCell', 'deleteTable',
]);

function dimensions(width, height) {
  if (![width, height].every(n => Number.isFinite(n) && n >= 1 && n <= 2000)) {
    throw new Error('invalidDimensions');
  }
  return { width, height };
}

export function mediaSelection(active) {
  const selection = active?.state?.selection;
  const image = selection?.node?.type.name === 'image' ? selection.node : null;
  let inTable = false;
  for (let depth = selection?.$from?.depth ?? 0; depth > 0; depth--) {
    if (selection.$from.node(depth).type.name === 'table') inTable = true;
  }
  return { inTable, hasSelectedImage: Boolean(image),
    imageWidth: image?.attrs.size?.width ?? 100,
    imageHeight: image?.attrs.size?.height ?? 100 };
}

export function runMediaAction(active, action, payload = {}) {
  if (!active) throw new Error('editorNotReady');
  if (action === 'insertImage' || action === 'replaceImage') {
    if (!/^data:image\/png;base64,[A-Za-z0-9+/=]+$/.test(payload.src ?? '')) {
      throw new Error('invalidImage');
    }
    if (action === 'insertImage') {
      let drawingId = 0;
      active.state.doc.descendants(node => {
        if (node.type.name === 'image') drawingId = Math.max(drawingId, Number(node.attrs.id) || 0);
      });
      const node = active.schema.nodes.image.create({
        src: payload.src, originalSrc: payload.src, alt: payload.alt || '',
        id: String(drawingId + 1), sdImageId: crypto.randomUUID(),
        rId: payload.drawingObjectId ? `rId${payload.drawingObjectId}` : `rIdDocumentApp${crypto.randomUUID().replaceAll('-', '')}`,
        size: dimensions(payload.width, payload.height),
        wrap: payload.drawingObjectId ? { type: 'None', attrs: { behindDoc: false } } : { type: 'Inline' },
        ...(payload.drawingObjectId ? {
          isAnchor: true, simplePos: { x: 0, y: 0 },
          anchorData: { hRelativeFrom: 'character', vRelativeFrom: 'paragraph' },
          marginOffset: { horizontal: payload.left, top: payload.top },
          originalAttributes: { simplePos: '0', relativeHeight: '251658240', behindDoc: '0',
            locked: '0', layoutInCell: '1', allowOverlap: '1' },
        } : {}),
      });
      // An explicit relationship ID skips SuperDoc's asynchronous registration
      // transaction, which can invalidate the insertion's undo anchor. Export
      // creates that relationship and embeds the data URI without network I/O.
      let transaction = active.state.tr;
      if (payload.drawingObjectId) {
        let position;
        let index = 0;
        active.state.doc.descendants((paragraph, pos) => {
          if (!paragraph.isTextblock) return;
          if ((paragraph.attrs.paraId || `index:${index}`) === payload.paragraph) position = pos + 1;
          index++;
        });
        if (position === undefined) throw new Error('missingDrawingParagraph');
        transaction = transaction.insert(position, node);
        // Use the editor's own Selection registry. SuperDoc bundles its PM
        // classes; importing a second NodeSelection breaks instanceof checks.
        let Selection = active.state.selection.constructor;
        while (Object.getPrototypeOf(Selection)?.fromJSON) Selection = Object.getPrototypeOf(Selection);
        transaction.setSelection(Selection.fromJSON(transaction.doc, { type: 'node', anchor: position }));
      } else transaction = transaction.replaceSelectionWith(node);
      active.view.dispatch(transaction.setMeta('inputType', 'programmatic'));
      return true;
    }
  }
  if (action === 'replaceImage' || action === 'resizeImage') {
    const selection = active.state.selection;
    if (selection.node?.type.name !== 'image') return false;
    const attrs = { ...selection.node.attrs };
    if (action === 'replaceImage') {
      attrs.src = payload.src;
      attrs.originalSrc = payload.src;
      // New media gets its own relationship; never overwrite a shared image.
      attrs.rId = `rIdDocumentApp${crypto.randomUUID().replaceAll('-', '')}`;
      patchOriginalDrawing(attrs, { rId: attrs.rId });
    } else {
      attrs.size = dimensions(payload.width, payload.height);
      patchOriginalDrawing(attrs, { size: attrs.size });
    }
    const bookmark = selection.getBookmark();
    const transaction = active.state.tr.setNodeMarkup(selection.from, undefined, attrs);
    transaction.setSelection(bookmark.resolve(transaction.doc));
    active.view.dispatch(transaction);
    return true;
  }
  if (action === 'insertTable') {
    const { rows, columns } = payload;
    if (!Number.isInteger(rows) || rows < 1 || rows > 20 ||
        !Number.isInteger(columns) || columns < 1 || columns > 10) {
      throw new Error('invalidDimensions');
    }
    return active.chain().insertTable({ rows, cols: columns, withHeaderRow: false })
      .command(({ tr }) => uniqueBlockIds(tr)).run();
  }
  if (action === 'mergeRight') {
    const { $from } = active.state.selection;
    for (let depth = $from.depth; depth > 0; depth--) {
      if (!['tableCell', 'tableHeader'].includes($from.node(depth).type.name)) continue;
      const row = $from.node(depth - 1);
      if ($from.index(depth - 1) >= row.childCount - 1) return false;
      const position = $from.before(depth);
      return active.chain().setCellSelection({ anchorCell: position,
        headCell: position + $from.node(depth).nodeSize })
        .mergeCells().command(({ tr }) => uniqueBlockIds(tr)).run();
    }
    return false;
  }
  if (action === 'splitCell') {
    const { $from } = active.state.selection;
    let merged = false;
    for (let depth = $from.depth; depth > 0; depth--) {
      const node = $from.node(depth);
      if (['tableCell', 'tableHeader'].includes(node.type.name)) {
        merged = node.attrs.colspan > 1 || node.attrs.rowspan > 1;
        break;
      }
    }
    if (!merged) return false;
  }
  return tableCommands.has(action)
    ? Boolean(active.chain()[action]().command(({ tr }) => uniqueBlockIds(tr)).run()) : false;
}

// SuperDoc 1.47.2 copies paragraph identifiers when inserting rows. Duplicate
// IDs make the paginated editor resolve a click to a different row. Repair the
// IDs in the same transaction so history records the complete structural edit.
function uniqueBlockIds(transaction) {
  const seen = new Set();
  transaction.doc.descendants((node, position) => {
    const id = node.attrs.sdBlockId;
    if (!id) return;
    if (seen.has(id)) {
      transaction.setNodeMarkup(position, undefined, { ...node.attrs,
        sdBlockId: crypto.randomUUID(), sdBlockRev: 1, paraId: null, textId: null });
    } else seen.add(id);
  });
  return true;
}

// Imported drawings retain their original XML in SuperDoc's exporter. Keep
// that XML and patch only the edited image's relationship and transform size.
function patchOriginalDrawing(attrs, { rId, size }) {
  if (!attrs.originalDrawingChildren) return;
  const original = structuredClone(attrs.originalDrawingChildren);
  function visit(node, parent) {
    const local = node.name?.split(':').at(-1);
    if (rId && local === 'blip') {
      const key = Object.keys(node.attributes || {}).find(k => k.split(':').at(-1) === 'embed') || 'r:embed';
      node.attributes = { ...node.attributes, [key]: rId };
    }
    if (size && local === 'ext' && parent?.name?.split(':').at(-1) === 'xfrm') {
      node.attributes = { ...node.attributes,
        cx: String(Math.round(size.width * 9525)), cy: String(Math.round(size.height * 9525)) };
    }
    node.elements?.forEach(child => visit(child, node));
  }
  original.forEach(entry => { if (entry.xml) visit(entry.xml); });
  attrs.originalDrawingChildren = original;
}
