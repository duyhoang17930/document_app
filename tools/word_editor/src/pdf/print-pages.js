import { drawingGeometry } from '../drawing-geometry.js';
import { paintDrawingInk } from '../drawing-ink.js';

export async function preparePrintPages(editor, ink) {
  const metrics = {};
  const primary = editor.activeEditor;
  const presentation = primary?.presentationEditor;
  if (!presentation) throw new Error('pdfLayoutUnavailable');
  let phaseStarted = performance.now();
  await new Promise((resolve, reject) => {
    const timer = setTimeout(() => finish(new Error('pdfLayoutTimeout')), 60000);
    const observer = new MutationObserver(check);
    let unsubscribe;
    function finish(error) {
      clearTimeout(timer); observer.disconnect(); unsubscribe?.();
      error ? reject(error) : resolve();
    }
    function check() {
      const expected = presentation.getLayoutSnapshot()?.layout?.pages?.length;
      const paint = presentation.getPaintSnapshot();
      const pages = document.querySelectorAll('[data-page-number]');
      if (expected > 0 && pages.length === expected && paint?.pageCount === expected &&
          paint.pages.length === expected) finish();
    }
    observer.observe(document.getElementById('editor'), { childList: true, subtree: true });
    unsubscribe = presentation.onLayoutUpdated(check);
    check();
  });
  metrics.layoutWaitMs = performance.now() - phaseStarted;
  phaseStarted = performance.now();
  await document.fonts.ready;
  metrics.fontWaitMs = performance.now() - phaseStarted;
  phaseStarted = performance.now();
  const pages = [...document.querySelectorAll('[data-page-number]')];
  await Promise.all(pages.flatMap(p => [...p.querySelectorAll('img')]).map(async image => {
    await image.decode();
    if (!image.naturalWidth) throw new Error('pdfImageUnavailable');
  }));
  metrics.imageDecodeMs = performance.now() - phaseStarted;
  phaseStarted = performance.now();
  if (document.querySelector('canvas')) throw new Error('pdfCanvasUnsupported');
  const active = presentation.getActiveEditor?.() ?? primary;
  const anchors = drawingGeometry(active, presentation, ink);
  for (const stroke of ink?.strokes || []) {
    if (!anchors.some(a => a.id === stroke.paragraph && (stroke.position || 0) >= (a.position || 0) &&
      (a.endPosition == null || (stroke.position || 0) < a.endPosition))) {
      throw new Error('pdfInkAnchorMissing');
    }
  }
  paintDrawingInk(ink, anchors);
  // Keep immutable clones: print layout must never repaginate the source tree.
  const clones = pages.map(page => page.cloneNode(true));
  const dimensions = pages.map(p => ({ width: p.offsetWidth, height: p.offsetHeight }));
  metrics.snapshotMs = performance.now() - phaseStarted;
  if (dimensions.some(d => !(d.width > 0 && d.height > 0))) throw new Error('pdfEmptyPage');
  let root;
  return {
    dimensions,
    metrics,
    page(index) {
      if (!Number.isInteger(index) || !clones[index]) throw new Error('pdfInvalidPage');
      root?.remove();
      root = document.createElement('div'); root.id = 'word-print-root';
      const { width, height } = dimensions[index];
      root.style.cssText = `width:${width}px;height:${height}px;position:relative;overflow:hidden`;
      const clone = clones[index].cloneNode(true);
      clone.style.cssText += ';position:relative!important;transform:none!important;margin:0!important;box-shadow:none!important;border:0!important';
      root.append(clone); document.body.append(root);
      return dimensions[index];
    },
    dispose() { root?.remove(); editor.destroy(); },
  };
}
