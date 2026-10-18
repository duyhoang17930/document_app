const svgNS = 'http://www.w3.org/2000/svg';
const selector = 'svg[data-document-ink]';

// Finished ink lives in the page's own DOM/transform tree. Scrolling moves it
// synchronously with the paper, even before a frame or native bridge response.
export function paintDrawingInk(ink, anchors) {

  for (const page of document.querySelectorAll('[data-page-number]')) {
    let svg = page.querySelector(`:scope > ${selector}`);
    if (!svg) {
      if (getComputedStyle(page).position === 'static') page.style.position = 'relative';
      svg = document.createElementNS(svgNS, 'svg');
      svg.dataset.documentInk = 'true';
      svg.setAttribute('aria-hidden', 'true');
      svg.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none;overflow:hidden;z-index:20';
      page.appendChild(svg);
    }
    const rect = svg.getBoundingClientRect();
    const scale = rect.width / page.clientWidth;
    if (!(scale > 0) || !page.clientHeight) continue;
    svg.setAttribute('viewBox', `0 0 ${page.clientWidth} ${page.clientHeight}`);
    svg.setAttribute('preserveAspectRatio', 'none');
    const paths = [];
    for (const stroke of ink?.strokes || []) {
      const position = stroke.position || 0;
      const anchor = anchors.find(a => a.id === stroke.paragraph &&
        position >= (a.position || 0) && (a.endPosition == null || position < a.endPosition));
      if (!anchor || !stroke.points?.length) continue;
      if (anchor.page != null && anchor.page !== [...document.querySelectorAll('[data-page-number]')].indexOf(page)) continue;
      const points = stroke.points.map(([x, y]) => [
        (anchor.left - rect.left + x * anchor.scale) / scale,
        (anchor.top - rect.top + y * anchor.scale) / scale,
      ]);
      const width = stroke.width * anchor.scale / scale;
      if (!points.every(p => p.every(Number.isFinite)) || !(width > 0)) continue;
      // Copy only into pages intersecting the stroke. The SVG viewport clips
      // page edges, preventing ink from floating in the gaps between pages.
      const maxY = points.reduce((value, p) => Math.max(value, p[1]), -Infinity);
      const minY = points.reduce((value, p) => Math.min(value, p[1]), Infinity);
      if (maxY + width < 0 || minY - width > page.clientHeight) continue;
      paths.push({ points, width, color: stroke.color });
    }
    const key = JSON.stringify(paths);
    if (svg.dataset.inkKey === key) continue;
    svg.dataset.inkKey = key;
    svg.replaceChildren(...paths.map(({ points, width, color }) => {
      const node = document.createElementNS(svgNS, points.length === 1 ? 'circle' : 'path');
      const rgb = `#${(color & 0xffffff).toString(16).padStart(6, '0')}`;
      node.setAttribute('opacity', ((color >>> 24) / 255).toString());
      if (points.length === 1) {
        node.setAttribute('cx', points[0][0]); node.setAttribute('cy', points[0][1]);
        node.setAttribute('r', width / 2); node.setAttribute('fill', rgb);
      } else {
        node.setAttribute('d', points.map(([x, y], i) => `${i ? 'L' : 'M'}${x},${y}`).join(' '));
        node.setAttribute('fill', 'none'); node.setAttribute('stroke', rgb);
        node.setAttribute('stroke-width', width); node.setAttribute('stroke-linecap', 'round');
        node.setAttribute('stroke-linejoin', 'round');
      }
      return node;
    }));
  }
}

export function isInkMutation(record) {
  if (record.target instanceof Element && record.target.closest(selector)) return true;
  const nodes = [...record.addedNodes, ...record.removedNodes];
  return nodes.length > 0 && nodes.every(n => n instanceof Element && n.matches(selector));
}
