import { mountedDocumentPages as mountedPages, pageIndex } from './document-pages.js';

/** Keep page-local origins after a real layout. Scrolling changes only the
 * viewport transform; it must not resolve every paragraph through the engine. */
export function captureDrawingViewport(anchors) {
  return { anchors, pages: mountedPages().map(node => ({ node,
    number: pageIndex(node), rect: node.getBoundingClientRect() })) };
}

export function projectDrawingViewport(cache) {
  if (!cache) return null;
  const nodes = mountedPages();
  if (nodes.length !== cache.pages.length || nodes.some((node, i) =>
    node !== cache.pages[i].node || pageIndex(node) !== cache.pages[i].number)) return null;
  const pages = new Map(nodes.map(node => [pageIndex(node), node.getBoundingClientRect()]));
  if ([...pages.values()].some(r => !(r.width > 0) || !(r.height > 0))) return null;
  const previousPages = new Map(cache.pages.map(p => [p.number, p.rect]));
  return cache.anchors.map(anchor => {
    const old = previousPages.get(anchor.page), page = pages.get(anchor.page);
    if (!old || !page || !(old.width > 0)) return anchor;
    const ratio = page.width / old.width;
    const transform = r => r ? { left: page.left + (r.left - old.left) * ratio,
      top: page.top + (r.top - old.top) * ratio, width: r.width * ratio, height: r.height * ratio } : undefined;
    return { ...anchor, ...transform(anchor), scale: anchor.scale * ratio,
      hitBounds: transform(anchor.hitBounds),
      pageBounds: { left: page.left, top: page.top, width: page.width, height: page.height } };
  });
}
