// Verified against SuperDoc 1.47.2 HardBreak.addCommands(): insertPageBreak
// inserts the hardBreak atom with pageBreakType:'page' using insertContent.
// That transaction replaces text selection, maps anchors, and enters history
// and Track Changes through the engine's own transaction pipeline.
export function insertPageBreak(active, inputStarted = () => {}) {
  const view = active?.view;
  if (!view || view.composing || active.options?.documentMode === 'viewing' || !active.isEditable) return false;
  const options = active.options || {};
  if (options.isHeaderOrFooter || options.parentEditor || /^(hf|fn|en):/.test(options.documentId || '')) return false;
  const { selection, doc } = active.state;
  if (!selection.$from || !selection.$to || selection.node) return false;
  let unsupported = false;
  for (const position of [selection.$from, selection.$to]) {
    for (let depth = 0; depth <= position.depth; depth++) {
      if (['table', 'tableRow', 'tableCell', 'tableHeader'].includes(position.node(depth).type.name)) unsupported = true;
    }
  }
  // A cross-block text selection must not swallow a table on the way through.
  doc.nodesBetween(selection.from, selection.to, node => {
    if (node.type.name === 'table') unsupported = true;
  });
  if (unsupported || typeof active.commands.insertPageBreak !== 'function') return false;
  inputStarted();
  const success = active.chain().insertPageBreak().command(({tr}) => {
    if (!tr.docChanged) return false;
    // Normalize within the SAME transaction, so history also restores the
    // insertion point after the atom instead of an ambiguous DOM boundary.
    let caret = tr.selection;
    const preceding = caret.$from.nodeBefore;
    if (caret.empty && caret.$from.parent.type.name === 'run' && caret.$from.nodeAfter &&
        ['hardBreak', 'lineBreak'].includes(preceding?.type.name) &&
        (preceding.attrs.pageBreakType ?? preceding.attrs.lineBreakType) === 'page') {
      // The engine splits break+text runs in an appended normalization step.
      // Its mapping leaves the caret in the break-only run, while DOM input
      // points into the next run. Split here, in the original history event,
      // and bookmark the following run so typing after Redo stays after the break.
      const after = caret.from + 2; // closing old run + opening following run
      tr.split(caret.from);
      tr.setSelection(caret.constructor.create(tr.doc, after));
      caret = tr.selection;
    }
    let target = caret.from;
    if (caret.empty && caret.$from.nodeAfter?.type.name === 'run') {
      target = caret.from + 1;
    } else if (caret.empty && caret.$from.parent.type.name === 'run' &&
        !caret.$from.nodeAfter && ['hardBreak', 'lineBreak'].includes(caret.$from.nodeBefore?.type.name)) {
      const next = caret.$from.after();
      if (tr.doc.nodeAt(next)?.type.name === 'run') {
        target = next + 1;
      } else {
        // An empty document needs a model insertion point after the break.
        // An empty run contains no fake spacing or placeholder characters.
        const run = caret.$from.parent;
        tr.insert(next, run.type.create(run.attrs, null, run.marks));
        target = next + 1;
      }
    }
    if (target !== caret.from) tr.setSelection(caret.constructor.create(tr.doc, target));
    return true;
  }).run() === true;
  if (success) active.view.focus();
  return success;
}
