import { viewportMetrics, captureScroll, restoreScroll, paintedCaret, revealCaret, revealCaretAboveKeyboard } from './viewport-geometry.js';

import { trackCaretLayout } from './caret-layout.js';
import { viewportDiagnostics } from './viewport-diagnostics.js';

/** Reveal on keyboard opening or actual text input, never on caret movement. */
export function installMobileViewport({ root, getEditor, isReady }) {
  const layout = trackCaretLayout(getEditor);
  const diagnostics = viewportDiagnostics(root, getEditor);
  let candidate = null;
  let focusSnapshot = null;
  let recovery = null;
  let typingSnapshot = null;
  let allowReveal = false;
  let metrics = viewportMetrics();
  let baselineHeight = Math.min(metrics.height, metrics.visibleHeight);
  let nativeKeyboardVisible = null;
  let nativeKeyboardHeight = 0;
  const keyboardOpen = () => nativeKeyboardVisible ??
    baselineHeight - Math.min(metrics.height, metrics.visibleHeight) > 80;
  let opening = false;
  let resizing = false;
  let lastResizeAt = 0;
  let timer = null;
  let frame = null;
  let generation = 0;
  let stopReveal = () => {};
  const boundViews = new WeakSet();
  const releaseViews = [];
  const resizeDelay = () => Math.max(0, 120 - (performance.now() - lastResizeAt));
  const listeners = [];
  const listen = (target, type, listener, options) => {
    target?.addEventListener(type, listener, options);
    if (target) listeners.push(() => target.removeEventListener(type, listener, options));
  };
  const activeView = () => {
    const primary = getEditor()?.activeEditor;
    return (primary?.presentationEditor?.getActiveEditor?.() ?? primary)?.view;
  };
  const editorTarget = target => target instanceof Element &&
    !target.closest('input, textarea, [data-editor-ui-surface]') &&
    Boolean(activeView()?.dom?.contains(target));
  const editorFocused = () => editorTarget(document.activeElement);
  const bindView = () => {
    layout.bind();
    const view = activeView();
    if (!getEditor()?.activeEditor?.presentationEditor || !view || boundViews.has(view)) return;
    boundViews.add(view);
    const focus = view.dom.focus;
    view.dom.focus = options => focus.call(view.dom, { ...options, preventScroll: true });
    const scroll = view.props.handleScrollToSelection;
    view.setProps({ handleScrollToSelection: () => true });
    releaseViews.push(() => {
      view.dom.focus = focus;
      if (!view.isDestroyed) view.setProps({ handleScrollToSelection: scroll });
    });
  };
  const clearJob = () => {
    stopReveal();
    stopReveal = () => {};
    generation++;
    clearTimeout(timer);
    cancelAnimationFrame(frame);
    timer = frame = null;
  };
  const cancelIntent = () => {
    clearJob();
    candidate = focusSnapshot = recovery = typingSnapshot = null;
    allowReveal = resizing = opening = false;
  };
  const sameMetrics = (a, b) => Object.keys(a).every(key =>
    Math.abs(a[key] - b[key]) < (key === 'scale' ? 0.01 : 0.5));
  const snapshotAtCaret = () => ({
    time: performance.now(), width: window.innerWidth, selectionOnly: true,
    scroll: captureScroll(paintedCaret(root, getEditor)?.element ?? root),
  });
  const schedule = (delay, reveal) => {
    clearJob();
    const job = generation;
    timer = setTimeout(() => {
      let previous = null;
      let restored = false;
      const deadline = performance.now() + 1500;
      const settle = () => {
        if (job !== generation || !isReady() || !editorFocused()) return;
        const paint = layout.state();
        const current = viewportMetrics();
        const caret = paintedCaret(root, getEditor);
        const geometry = caret ? [paint.revision, caret.head, caret.rect.left, caret.rect.top, caret.rect.bottom] : [];
        const stable = previous && sameMetrics(previous.metrics, current) &&
          JSON.stringify(previous.geometry) === JSON.stringify(geometry);
        previous = { metrics: current, geometry };
        // Flutter can report the IME before the WebView has its final size.
        // Wait for CSS viewport geometry instead of deducting native insets twice.
        const awaitingKeyboardLayout = opening && nativeKeyboardHeight > 0 &&
          baselineHeight - Math.min(current.height, current.visibleHeight) < 1;
        const usable = !awaitingKeyboardLayout && paint.ready && (caret ? caret.coherent : !reveal && recovery?.selectionOnly);
        if (!stable || !usable) {
          // The engine may scroll its hidden input before painting finishes.
          // Holding the captured viewport needs no caret geometry. User scroll
          // gestures cancel this job, so this cannot fight an active drag.
          if (!opening && !usable && !restored && recovery && Math.abs(recovery.width - current.width) < 1) {
            restored = restoreScroll(recovery.scroll);
          }
          if (performance.now() >= deadline) {
            diagnostics.record('geometry-timeout', { layoutReady: paint.ready });
            recovery = candidate = focusSnapshot = typingSnapshot = null;
            resizing = opening = false;
            return;
          }
          frame = requestAnimationFrame(settle);
          return;
        }
        const snapshot = recovery;
        if (!opening && !restored && snapshot && (caret || snapshot.selectionOnly) &&
            performance.now() - snapshot.time < 1500 && Math.abs(snapshot.width - current.width) < 1) {
          // Undo incidental engine/focus scrolling first. Then only text input
          // or keyboard opening may reveal a caret outside the visible area.
          restored = true;
          if (restoreScroll(snapshot.scroll)) {
            // Re-read painted geometry after restoring hidden-input scrolling.
            previous = null;
            frame = requestAnimationFrame(settle);
            return;
          }
        }
        recovery = candidate = typingSnapshot = null;
        diagnostics.record('settled', { reveal });
        const keyboardOpening = opening;
        resizing = opening = false;
        if (reveal && allowReveal) {
          const latest = paintedCaret(root, getEditor);
          if (job === generation && latest?.coherent && layout.state().ready &&
              latest.active === paint.active && latest.head === caret?.head) {
            if (keyboardOpening) {
              const height = nativeKeyboardHeight || Math.max(0,
                baselineHeight - Math.min(current.height, current.visibleHeight));
              const origin = snapshot && performance.now() - snapshot.time < 1500 &&
                Math.abs(snapshot.width - current.width) < 1 ? snapshot.scroll : null;
              const reveal = revealCaretAboveKeyboard(latest, height, { duration: 160, origin });
              stopReveal = reveal.cancel;
              diagnostics.record('keyboard-reveal', { keyboardHeight: height, moved: reveal.moved });
              focusSnapshot = null;
            } else revealCaret(latest);
          }
        }
      };
      frame = requestAnimationFrame(settle);
    }, delay);
  };
  const viewportChanged = (options = {}) => {
    diagnostics.configure(options);
    diagnostics.record('viewport');
    const wasOpen = keyboardOpen();
    const current = viewportMetrics();
    const keyboardChanged = typeof options.keyboardVisible === 'boolean' &&
      options.keyboardVisible !== nativeKeyboardVisible;
    if (typeof options.keyboardVisible === 'boolean') nativeKeyboardVisible = options.keyboardVisible;
    if (options.nativeViewport) {
      const { keyboardInset, width } = options.nativeViewport;
      if (Number.isFinite(keyboardInset) && Number.isFinite(width) && width > 0) {
        // innerWidth can include horizontal document overflow. Convert using
        // the actual visible CSS width so a 160px keyboard stays 160px.
        const visibleWidth = window.visualViewport?.width ?? document.documentElement.clientWidth;
        nativeKeyboardHeight = Math.max(0, keyboardInset * visibleWidth / width);
      }
    }
    if (sameMetrics(metrics, current) && !keyboardChanged) return;
    baselineHeight = Math.abs(metrics.width - current.width) > 1
      ? Math.min(current.height, current.visibleHeight)
      : Math.max(baselineHeight, Math.min(current.height, current.visibleHeight));
    const zoomChanged = Math.abs(metrics.scale - current.scale) > 0.01;
    metrics = current;
    if (zoomChanged) { cancelIntent(); return; }
    if (!keyboardOpen()) {
      clearJob();
      opening = resizing = false;
      candidate = recovery = typingSnapshot = null;
      nativeKeyboardHeight = 0;
      return;
    }
    if (!wasOpen) {
      opening = true;
      if (!recovery && focusSnapshot && performance.now() - focusSnapshot.time < 1500) recovery = focusSnapshot;
    }
    if (!allowReveal || !editorFocused() || (!opening && !typingSnapshot)) return;
    resizing = true;
    lastResizeAt = performance.now();
    schedule(120, true);
  };
  const recoverFocus = () => {
    if (!candidate || !getEditor()?.activeEditor?.presentationEditor || !editorFocused() ||
        performance.now() - candidate.time > 350) return;
    recovery = candidate;
    schedule(resizing ? resizeDelay() : 0, opening);
  };
  listen(document, 'pointerdown', event => {
    cancelIntent();
    if (!isReady() || !event.isPrimary || event.button !== 0 || !root.contains(event.target) ||
        event.target.closest('input, textarea, [data-editor-ui-surface]')) return;
    bindView();
    diagnostics.record('tap', { x: event.clientX, y: event.clientY });
    allowReveal = true;
    candidate = { x: event.clientX, y: event.clientY, time: performance.now(),
      width: window.innerWidth, scroll: captureScroll(event.target) };
    focusSnapshot = candidate;
  }, true);
  listen(document, 'pointermove', event => {
    if (candidate && Math.hypot(event.clientX - candidate.x, event.clientY - candidate.y) > 8) cancelIntent();
  }, true);
  listen(document, 'pointercancel', cancelIntent, true);
  listen(document, 'wheel', cancelIntent, { passive: true, capture: true });
  listen(document, 'touchmove', cancelIntent, { passive: true, capture: true });
  listen(document, 'focusin', event => {
    if (event.target.closest?.('.ProseMirror')) recoverFocus();
  }, true);
  listen(document, 'focusout', () => queueMicrotask(() => {
    if (!editorFocused()) cancelIntent();
  }), true);
  listen(root, 'pointerup', recoverFocus, true);
  const inputStarted = () => {
    // Retain the pre-input viewport across beforeinput/input and IME events.
    // Visible typing stays put; offscreen typing gets only a minimal reveal.
    bindView();
    diagnostics.record('input');
    typingSnapshot ??= recovery ?? snapshotAtCaret();
    recovery = typingSnapshot;
    candidate = null;
    allowReveal = true;
    schedule(resizing ? resizeDelay() : 0, true);
  };
  listen(document, 'keydown', event => {
    if (!editorTarget(event.target)) return;
    if (event.key === 'PageUp' || event.key === 'PageDown') { cancelIntent(); return; }
    if (keyboardOpen() && !opening && /^(Arrow(Up|Down|Left|Right)|Home|End)$/.test(event.key)) {
      const snapshot = recovery ?? snapshotAtCaret();
      clearJob();
      candidate = typingSnapshot = null;
      recovery = { ...snapshot, time: performance.now(), selectionOnly: true };
      schedule(0, false);
    }
  }, true);
  const textInput = event => {
    if (editorTarget(event.target) && /^(insert|delete)/.test(event.inputType ?? '')) inputStarted();
  };
  listen(document, 'beforeinput', textInput, true);
  listen(document, 'input', textInput, true);
  listen(window, 'resize', viewportChanged);
  listen(window.visualViewport, 'resize', viewportChanged);
  listen(window.visualViewport, 'scroll', viewportChanged);
  return {
    viewportChanged,
    inputStarted,
    ready: bindView,
    diagnostics,
    dispose() { cancelIntent(); layout.dispose(); listeners.forEach(remove => remove()); releaseViews.forEach(release => release()); },
  };
}
