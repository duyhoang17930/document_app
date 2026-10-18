import { viewportMetrics, captureScroll, paintedCaret } from './viewport-geometry.js';

/** Bounded local geometry only: never retain document text or DOM/PM nodes. */
export function viewportDiagnostics(root, getEditor) {
  let enabled = false;
  let native = null;
  const entries = [];
  const rect = value => value ? Object.fromEntries(['left', 'top', 'right', 'bottom']
    .map(key => [key, Math.round(value[key] * 100) / 100])) : null;
  const record = (reason, detail = {}) => {
    if (!enabled) return;
    const caret = paintedCaret(root, getEditor);
    const primary = getEditor()?.activeEditor;
    const presentation = primary?.presentationEditor;
    const active = primary?.presentationEditor?.getActiveEditor?.() ?? primary;
    let hit = null;
    let normalized = null;
    if (reason === 'tap') {
      try {
        hit = presentation?.hitTest(detail.x, detail.y)?.pos ?? null;
        normalized = presentation?.normalizeClientPoint(detail.x, detail.y) ?? null;
      } catch { /* Hit testing can be unavailable during page layout. */ }
    }
    const scroll = captureScroll(caret?.element ?? root);
    entries.push({ time: Math.round(performance.now()), reason, ...detail, hit, normalized,
      selection: active?.state?.selection ? { from: active.state.selection.from, to: active.state.selection.to } : null,
      caret: rect(caret?.rect), overlay: rect(caret?.overlay),
      viewport: viewportMetrics(), native, zoom: primary?.presentationEditor?.zoom,
      scroll: { top: scroll.top, left: scroll.left, parents: scroll.parents.map(({ top, left }) => ({ top, left })) } });
    if (entries.length > 120) entries.shift();
    if (reason === 'geometry-timeout') console.debug('[WordViewport]', JSON.stringify(entries.at(-1)));
  };
  return {
    record,
    configure(options = {}) {
      if (typeof options.diagnosticsEnabled === 'boolean') enabled = options.diagnosticsEnabled;
      if (options.nativeViewport) native = options.nativeViewport;
    },
    enable(value = true) { enabled = value; if (!enabled) entries.length = 0; },
    read() { return JSON.parse(JSON.stringify(entries)); },
  };
}
