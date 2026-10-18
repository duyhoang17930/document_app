/** All coordinates here are CSS viewport pixels, never hidden-input geometry. */
export function viewportMetrics() {
  const viewport = window.visualViewport;
  return {
    width: window.innerWidth,
    height: window.innerHeight,
    visibleHeight: viewport?.height ?? window.innerHeight,
    offsetTop: viewport?.offsetTop ?? 0,
    scale: viewport?.scale ?? 1,
  };
}

export function scrollParents(element, includeHidden = false) {
  const parents = [];
  for (let node = element; node instanceof HTMLElement; node = node.parentElement) {
    if (node === document.scrollingElement) continue;
    const overflow = getComputedStyle(node).overflowY;
    const scrollable = /(auto|scroll|overlay)/.test(overflow) || (includeHidden && overflow === 'hidden');
    if (scrollable && node.scrollHeight > node.clientHeight) {
      parents.push(node);
    }
  }
  return parents;
}

export function captureScroll(element) {
  return {
    top: window.scrollY, left: window.scrollX,
    parents: scrollParents(element, true).map(node => ({ node, top: node.scrollTop, left: node.scrollLeft })),
  };
}

export function restoreScroll(snapshot) {
  for (const { node, top, left } of snapshot.parents) {
    if (Math.abs(node.scrollTop - top) > 1 || Math.abs(node.scrollLeft - left) > 1) {
      node.scrollTo({ top, left, behavior: 'instant' });
    }
  }
  if (Math.abs(window.scrollY - snapshot.top) > 1 || Math.abs(window.scrollX - snapshot.left) > 1) {
    window.scrollTo({ top: snapshot.top, left: snapshot.left, behavior: 'instant' });
  }
}

function readPaintedCaret(root, getEditor) {
  const primary = getEditor()?.activeEditor;
  const presentation = primary?.presentationEditor;
  const active = presentation?.getActiveEditor?.() ?? primary;
  const selection = active?.state?.selection;
  // Don't move the viewport while the user is selecting text or a table cell.
  if (!selection?.empty || !Number.isFinite(selection.head)) return null;
  // PM coordsAtPos reads the offscreen input in paginated mode. Only use the
  // painter's mapping there; don't fall back to hidden coordinates if unmounted.
  const rect = presentation ? presentation.coordsAtPos(selection.head)
    : active?.view?.coordsAtPos(selection.head);
  if (!rect || !Number.isFinite(rect.top) || !Number.isFinite(rect.bottom) || rect.bottom <= rect.top) return null;
  const element = presentation?.getElementAtPos?.(selection.head)
    ?? root.querySelector('.presentation-editor__selection-caret') ?? root;
  const overlayNode = presentation?.overlayElement?.querySelector('.presentation-editor__selection-caret');
  const overlay = overlayNode?.getBoundingClientRect();
  // Compare only mounted overlays; virtualized positions can still map via layout.
  const coherent = !overlay || overlay.height <= 0 ||
    (Math.abs(overlay.top - rect.top) <= 4 && Math.abs(overlay.bottom - rect.bottom) <= 4 &&
      Math.abs(overlay.left - rect.left) <= 6);
  return { rect, element, head: selection.head, active, overlay, coherent };
}

// The layout engine may be between document/layout revisions during resize.
export function paintedCaret(root, getEditor) {
  try { return readPaintedCaret(root, getEditor); }
  catch { return null; }
}

export function revealCaret(caret) {
  const metrics = viewportMetrics();
  const top = metrics.offsetTop + 12;
  const bottom = Math.min(metrics.height, metrics.offsetTop + metrics.visibleHeight) - 12;
  if (bottom <= top) return;
  const rect = { ...caret.rect };
  const delta = (minimum, maximum) => rect.top < minimum
    ? rect.top - minimum : rect.bottom > maximum ? rect.bottom - maximum : 0;
  for (const node of scrollParents(caret.element)) {
    const bounds = node.getBoundingClientRect();
    const minimum = Math.max(top, bounds.top + node.clientTop + 12);
    const maximum = Math.min(bottom, bounds.top + node.clientTop + node.clientHeight - 12);
    if (maximum <= minimum) continue;
    const before = node.scrollTop;
    node.scrollBy({ top: delta(minimum, maximum), behavior: 'instant' });
    const moved = node.scrollTop - before;
    rect.top -= moved;
    rect.bottom -= moved;
  }
  const amount = delta(top, bottom);
  if (Math.abs(amount) > 1) window.scrollBy({ top: amount, behavior: 'instant' });
}
