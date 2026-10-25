import { SuperDoc } from 'superdoc';
import { getFontEmbedCSS, toPng } from 'html-to-image';
import { mountedDocumentPages, pageIndex } from './document-pages.js';
import { drawingGeometry } from './drawing-geometry.js';
import { paintDrawingInk } from './drawing-ink.js';

const frame = () => new Promise(resolve => requestAnimationFrame(resolve));

// A separate, noninteractive renderer supplies offscreen pages too. Never
// scroll, change selection or disable virtualization in the user's editor.
export function createPageThumbnails({ getEditor, getFile, getRevision, getInk, getCurrentPage, getPageCount, send }) {
  let enabled = false, running = false, generation = 0, timer;
  let renderer, host, renderedKey = '', liveFontEmbedCSS;
  const destroy = () => { renderer?.destroy(); renderer = null; host?.remove(); host = null; };
  const key = () => `${getRevision()}:${JSON.stringify(getInk())}`;
  async function captureCurrentPage(ticket, sourceKey) {
    const currentPage = getCurrentPage();
    const page = mountedDocumentPages().find(node => pageIndex(node) + 1 === currentPage);
    if (!page) return false;
    const pageCount = getPageCount();
    const width = page.offsetWidth, height = page.offsetHeight;
    if (width <= 0 || height <= 0) return false;
    const nodes = page.querySelectorAll('*').length;
    const images = [...page.querySelectorAll('img')];
    send({ type: 'pageThumbnailMetric', phase: 'current-page-complexity',
      elapsedMs: 0, nodes, images: images.length,
      imagePixels: images.reduce((sum, image) =>
        sum + image.naturalWidth * image.naturalHeight, 0) });
    const started = performance.now();
    send({ type: 'pageThumbnailsReset', generation: ticket, pageCount });
    try {
      if (liveFontEmbedCSS == null) {
        const fontStarted = performance.now();
        liveFontEmbedCSS = await getFontEmbedCSS(page);
        send({ type: 'pageThumbnailMetric', phase: 'font-css',
          elapsedMs: Math.round(performance.now() - fontStarted) });
      }
      const rasterStarted = performance.now();
      const image = await toPng(page, {
        width, height, pixelRatio: 128 / width,
        fontEmbedCSS: liveFontEmbedCSS,
        backgroundColor: '#fff',
        style: { transform: 'none', margin: '0', position: 'relative', left: '0', top: '0', boxShadow: 'none' },
        filter: node => !node.classList?.contains('presentation-editor__selection-caret'),
      });
      if (!enabled || ticket !== generation || sourceKey !== key()) return false;
      send({ type: 'pageThumbnail', generation: ticket, page: currentPage,
        content: image.split(',')[1] });
      send({ type: 'pageThumbnailMetric', phase: 'current-page-raster',
        elapsedMs: Math.round(performance.now() - rasterStarted) });
      send({ type: 'pageThumbnailMetric', phase: 'current-page', elapsedMs: Math.round(performance.now() - started) });
      return true;
    } catch (_) {
      // The live page is a fast first preview. The offscreen renderer below
      // still supplies it if html-to-image cannot capture this surface.
      return false;
    }
  }
  async function render() {
    if (!enabled || running || !getFile() || renderedKey === key()) return;
    running = true;
    const ticket = generation;
    const sourceKey = key();
    try {
      let currentPageSent = false;
      try { currentPageSent = await captureCurrentPage(ticket, sourceKey); } catch (_) {}
      if (!enabled || ticket !== generation) return;
      // A one-page document is fully represented by the live editor capture.
      // Avoid starting a second SuperDoc instance just to encode that same page.
      if (currentPageSent && getPageCount() === 1) {
        renderedKey = sourceKey;
        return;
      }
      if (!renderer) {
        host = document.createElement('div');
        host.id = 'word-thumbnail-renderer';
        host.style.cssText = 'position:fixed;left:-100000px;top:0;width:1000px;pointer-events:none;contain:layout style paint;';
        host.setAttribute('aria-hidden', 'true');
        host.inert = true;
        document.body.append(host);
        await new Promise((resolve, reject) => {
          renderer = new SuperDoc({
            selector: '#word-thumbnail-renderer', document: getFile(),
            documentMode: 'viewing', rulers: false, telemetry: { enabled: false },
            layoutEngineOptions: { virtualization: { enabled: false } },
            onReady: resolve, onException: reject,
          });
        });
      }
      if (!enabled || ticket !== generation) return;
      const source = getEditor().activeEditor;
      const active = renderer.activeEditor;
      // Retain headers, footers, relationships and media from the DOCX while
      // applying the current body model, including unsaved edits and drawings.
      if (getRevision() > 0) {
        const body = active.state.schema.nodeFromJSON(JSON.parse(JSON.stringify(source.state.doc.toJSON())));
        const tr = active.state.tr.replaceWith(0, active.state.doc.content.size, body.content);
        for (const [name, value] of Object.entries(body.attrs)) tr.setDocAttribute(name, value);
        active.view.dispatch(tr);
      }
      await document.fonts.ready;
      await frame(); await frame();
      const presentation = active.presentationEditor;
      const expected = presentation.getLayoutSnapshot().layout.pages.length;
      const deadline = performance.now() + 10000;
      let pages;
      do {
        await frame();
        pages = mountedDocumentPages(host);
      } while (enabled && ticket === generation && pages.length !== expected && performance.now() < deadline);
      if (!enabled || ticket !== generation) return;
      if (pages.length !== expected) throw new Error('thumbnailLayoutUnavailable');
      await Promise.all(pages.flatMap(p => [...p.querySelectorAll('img')]).map(image => image.decode()));
      const ink = getInk();
      paintDrawingInk(ink, drawingGeometry(active, presentation, ink, host), host);
      const fontEmbedCSS = await getFontEmbedCSS(host);
      if (!enabled || ticket !== generation || sourceKey !== key()) return;
      if (!currentPageSent) {
        send({ type: 'pageThumbnailsReset', generation: ticket, pageCount: expected });
      }
      for (const page of pages) {
        if (!enabled || ticket !== generation || sourceKey !== key()) return;
        // The live capture is already authoritative for the current page.
        // Do not pay for a second DOM-to-image encode in the background renderer.
        if (currentPageSent && pageIndex(page) + 1 === getCurrentPage()) continue;
        const width = page.offsetWidth, height = page.offsetHeight;
        const image = await toPng(page, {
          width, height, pixelRatio: 128 / width, fontEmbedCSS,
          backgroundColor: '#fff',
          style: { transform: 'none', margin: '0', position: 'relative', left: '0', top: '0', boxShadow: 'none' },
          filter: node => !node.classList?.contains('presentation-editor__selection-caret'),
        });
        if (!enabled || ticket !== generation || sourceKey !== key()) return;
        send({ type: 'pageThumbnail', generation: ticket, page: pageIndex(page) + 1,
          content: image.split(',')[1] });
        await frame();
      }
      renderedKey = sourceKey;
    } catch (_) {
      // Thumbnail failure must never close the live document or discard edits.
      if (enabled && ticket === generation) send({ type: 'pageThumbnailError' });
    } finally {
      if (!enabled) destroy();
      running = false;
      if (enabled && (sourceKey !== key() || ticket !== generation)) refresh();
    }
  }
  function refresh() {
    if (!enabled || renderedKey === key()) return;
    clearTimeout(timer);
    timer = setTimeout(render, 120);
  }
  return {
    refresh,
    setEnabled(value) {
      if (enabled === value) { refresh(); return; }
      enabled = value;
      generation++;
      clearTimeout(timer);
      if (enabled) refresh();
      // An in-flight capture owns its renderer until its next await completes.
      else if (!running) destroy();
    },
  };
}
