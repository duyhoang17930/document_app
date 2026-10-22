import { paintDrawingInk, isInkMutation } from './drawing-ink.js';
import { drawingGeometry } from './drawing-geometry.js';
import { captureDrawingViewport, projectDrawingViewport } from './drawing-viewport.js';
// Report document paragraph origins in CSS viewport pixels. Flutter stores
// strokes in unscaled paragraph coordinates, never in screen coordinates.
export function installDrawingLayout({ getEditor, send }) {
  let queued = false;
  let geometryDirty = true;
  let viewportCache = null;
  let lastDoc = null;
  let lastEngineLayout = null;
  let lastAnchors = [];
  let lastLayout = '';
  let ink = { strokes: [] };
  let boundPresentation = null;
  let unsubscribe = null;
  const report = () => {
    queued = false;
    const primary = getEditor()?.activeEditor;
    const presentation = primary?.presentationEditor;
    if (presentation !== boundPresentation) {
      unsubscribe?.();
      boundPresentation = presentation;
      geometryDirty = true;
      unsubscribe = presentation?.onLayoutUpdated?.(() => schedule());
    }
    const active = presentation?.getActiveEditor?.() ?? primary;
    if (!active?.state?.doc) return;
    const engineLayout = presentation?.getLayoutSnapshot?.().layout;
    if (active.state.doc !== lastDoc || engineLayout !== lastEngineLayout) geometryDirty = true;
    let anchors = geometryDirty ? null : projectDrawingViewport(viewportCache);
    if (anchors == null) {
      anchors = drawingGeometry(active, presentation, ink);
      viewportCache = captureDrawingViewport(anchors);
      geometryDirty = false;
      lastDoc = active.state.doc;
      lastEngineLayout = engineLayout;
    }
    lastAnchors = anchors;
    const layout = JSON.stringify(anchors);
    paintDrawingInk(ink, anchors);
    if (layout !== lastLayout) {
      lastLayout = layout;
      const pageCount = engineLayout?.pages?.length ||
        document.getElementById('editor').querySelectorAll('[data-page-number]').length || 1;
      send({ type: 'drawingLayout', anchors, pageCount });
    }
  };
  const schedule = (invalidate = false) => {
    if (invalidate === true) geometryDirty = true;
    if (!queued) { queued = true; requestAnimationFrame(report); }
  };
  window.addEventListener('scroll', schedule, true);
  window.addEventListener('resize', () => schedule(true));
  window.visualViewport?.addEventListener('resize', () => schedule(true));
  const observer = new ResizeObserver(() => schedule(true));
  observer.observe(document.getElementById('editor'));
  const mutations = new MutationObserver(records => {
    // Caret/selection styles also change while scrolling. A DOM mutation
    // requests a frame, not an unconditional paragraph-layout rebuild. Page
    // identity, document and engine-layout identity decide cache validity.
    if (records.some(r => !isInkMutation(r))) schedule();
  });
  mutations.observe(document.getElementById('editor'), {
    subtree: true, childList: true, attributes: true, attributeFilter: ['style', 'class'],
  });
  schedule.setInk = value => {
    ink = value;
    // Drag frames repaint ink only; page measurement is reserved for layout
    // changes or character anchors that are not in the current geometry.
    paintDrawingInk(ink, lastAnchors);
    if ((ink?.strokes || []).some(s => !lastAnchors.some(a =>
      a.id === s.paragraph && a.position === (s.position || 0)))) schedule(true);
  };
  return schedule;
}
