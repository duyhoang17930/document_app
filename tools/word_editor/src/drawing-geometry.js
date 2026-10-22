// Geometry comes from mounted page DOM and the presentation position index.
import { mountedDocumentPages, pageIndex } from './document-pages.js';
export function drawingGeometry(active, presentation, ink, root) {
  const pages = mountedDocumentPages(root).map((el, index) => {
    const r = el.getBoundingClientRect();
    return { el, index: pageIndex(el, index), rect: r, scale: el.offsetWidth ? r.width / el.offsetWidth : 1,
      ranges: [...el.querySelectorAll('[data-pm-start][data-pm-end]')]
        .filter(n => !n.closest('.superdoc-page-header, .superdoc-page-footer, [data-header-footer-overlay-section], [data-behind-doc-section]'))
        .map(n => ({
        element: n, start: Number(n.dataset.pmStart), end: Number(n.dataset.pmEnd), rect: n.getBoundingClientRect(),
      })) };
  });
  const anchors = [];
  let index = 0;
  active.state.doc.descendants((node, pos) => {
    if (!node.isTextblock) return;
    const id = node.attrs.paraId || `index:${index}`;
    index++;
    const start = pos + 1, end = pos + node.nodeSize - 1;
    const resolved = new Map();
    const coords = offset => {
      if (!resolved.has(offset)) resolved.set(offset, presentation
        ? presentation.coordsAtPos(start + offset) : active.view.coordsAtPos(start + offset));
      return resolved.get(offset);
    };
    const add = (page, offset, endPosition, hitBounds) => {
      try {
        // Header/footer positions are local to their story. An unmounted body
        // position must not resolve against a repeated header on another page.
        const absolute = start + offset;
        const ownsPosition = page.ranges.some(r => r.start <= absolute + 1 && r.end >= absolute);
        const emptyFragment = node.content.size === 0 &&
          presentation?.getLayoutSnapshot?.()?.layout?.pages?.[page.index]?.fragments?.some(
            f => f.pmStart <= absolute + 1 && f.pmEnd >= absolute);
        if (!ownsPosition && !emptyFragment) return;
        // Resolve from the actual mounted text run. Engine position caches can
        // retain coordinates from a recycled page after it leaves the window.
        const run = page.ranges.find(r => r.element.classList.contains('superdoc-text-run') &&
          r.start <= absolute + 1 && r.end >= absolute);
        let r;
        if (run) {
          const walker = document.createTreeWalker(run.element, NodeFilter.SHOW_TEXT);
          let remaining = Math.max(0, absolute - run.start), text;
          while ((text = walker.nextNode())) {
            if (remaining <= text.length) {
              const range = document.createRange();
              range.setStart(text, remaining); range.collapse(true);
              const rect = range.getBoundingClientRect();
              if (rect.height > 0) r = rect;
              break;
            }
            remaining -= text.length;
          }
        }
        r ??= coords(offset);
        if (!r || !Number.isFinite(r.top) || r.bottom <= r.top) return;
        if (r.top < page.rect.top || r.top >= page.rect.bottom) return;
        anchors.push({ id, position: offset, endPosition, hitBounds, page: page.index,
          left: r.left, top: r.top, width: page.rect.right - r.left,
          height: r.bottom - r.top, scale: page.scale,
          pageBounds: { left: page.rect.left, top: page.rect.top, width: page.rect.width, height: page.rect.height } });
      } catch { /* A virtualized position has no painted origin. */ }
    };
    // Resolve each saved character anchor directly after reflow; use these
    // before fragment candidates so a changed page break cannot shift the ink.
    const offsets = new Set((ink?.strokes || []).filter(s => s.paragraph === id).map(s => s.position || 0));
    for (const offset of offsets) {
      if (offset > end - start) continue;
      for (const p of pages) add(p, offset, offset + 1);
    }
    let foundFragment = false;
    for (const p of pages) {
      const ranges = p.ranges.filter(r => r.end >= start && r.start <= end &&
        r.rect.bottom > p.rect.top && r.rect.top < p.rect.bottom);
      if (ranges.length) {
        foundFragment = true;
        const first = Math.max(start, Math.min(...ranges.map(r => r.start)));
        const last = Math.min(end, Math.max(...ranges.map(r => r.end)));
        const left = Math.max(p.rect.left, Math.min(...ranges.map(r => r.rect.left)));
        const top = Math.max(p.rect.top, Math.min(...ranges.map(r => r.rect.top)));
        const right = Math.min(p.rect.right, Math.max(...ranges.map(r => r.rect.right)));
        const bottom = Math.min(p.rect.bottom, Math.max(...ranges.map(r => r.rect.bottom)));
        add(p, first - start, last - start + 1, { left, top, width: right - left, height: bottom - top });
      }
    }
    // Empty paragraphs can have no text range in the DOM. Resolve them once.
    // Unmounted nonempty paragraphs are handled when virtualization mounts them.
    if (!foundFragment && node.content.size === 0) {
      for (const p of pages) add(p, 0, 1);
    }
  });
  return anchors;
}
