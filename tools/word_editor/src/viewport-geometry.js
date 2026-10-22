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
  let changed = false;
  for (const { node, top, left } of snapshot.parents) {
    if (Math.abs(node.scrollTop - top) > 1 || Math.abs(node.scrollLeft - left) > 1) {
      node.scrollTo({ top, left, behavior: 'instant' });
      changed = true;
    }
  }
  if (Math.abs(window.scrollY - snapshot.top) > 1 || Math.abs(window.scrollX - snapshot.left) > 1) {
    window.scrollTo({ top: snapshot.top, left: snapshot.left, behavior: 'instant' });
    changed = true;
  }
  return changed;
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

/** One keyboard-opening adjustment. A visible caret must not move for padding. */
export function revealCaretAboveKeyboard(caret, keyboardHeight, { duration = 0, origin = null } = {}) {
  const metrics = viewportMetrics();
  const parents = scrollParents(caret.element);
  let top = metrics.offsetTop;
  let bottom = Math.min(metrics.height, metrics.offsetTop + metrics.visibleHeight);
  for (const node of parents) {
    const bounds = node.getBoundingClientRect();
    top = Math.max(top, bounds.top + node.clientTop);
    bottom = Math.min(bottom, bounds.top + node.clientTop + node.clientHeight);
  }
  const idle = { moved: 0, cancel() {} };
  const alreadyMoved = origin ? window.scrollY - origin.top + origin.parents.reduce(
    (sum, entry) => sum + entry.node.scrollTop - entry.top, 0) : 0;
  const originalTop = caret.rect.top + alreadyMoved;
  const originalBottom = caret.rect.bottom + alreadyMoved;
  if (bottom <= top || originalBottom <= bottom + .5) return idle;
  const covered = originalBottom - bottom;
  const roomAbove = Math.max(covered, originalTop - top - 12);
  // Fold any browser/IME adjustment into one forward movement. Never snap
  // back to the pre-keyboard scroll position before revealing the caret.
  let remaining = Math.max(0, Math.min(Math.max(covered, keyboardHeight), roomAbove) - alreadyMoved);
  const targets = [];
  for (const node of [...parents, window]) {
    const isWindow = node === window;
    const start = isWindow ? window.scrollY : node.scrollTop;
    const maximum = isWindow
      ? document.scrollingElement.scrollHeight - window.innerHeight
      : node.scrollHeight - node.clientHeight;
    const moved = Math.min(remaining, Math.max(0, maximum - start));
    if (moved > .5) targets.push({ node, isWindow, start, moved });
    remaining -= moved;
    if (remaining <= .5) break;
  }
  if (!targets.length) return idle;
  let frame = null, cancelled = false;
  const startTime = performance.now();
  const apply = progress => {
    for (const { node, isWindow, start, moved } of targets) {
      node.scrollTo({ top: start + moved * progress,
        left: isWindow ? window.scrollX : node.scrollLeft, behavior: 'instant' });
    }
  };
  const tick = now => {
    if (cancelled) return;
    const progress = Math.min(1, (now - startTime) / duration);
    apply(1 - Math.pow(1 - progress, 3));
    if (progress < 1) frame = requestAnimationFrame(tick);
  };
  if (duration > 0 && !matchMedia('(prefers-reduced-motion: reduce)').matches) frame = requestAnimationFrame(tick);
  else apply(1);
  return {
    moved: targets.reduce((sum, target) => sum + target.moved, 0),
    cancel() { cancelled = true; cancelAnimationFrame(frame); },
  };
}
