import { captureScroll, restoreScroll } from './viewport-geometry.js';

/** SuperDoc 1.47.2 ends text dragging on pointerup, but not pointercancel.
 * Android sends cancel when native panning takes over; finish that drag without
 * treating the pan as a text selection or leaving its autoscroll RAF running. */
export function installTouchScroll({ root, getEditor }) {
  let gesture = null;
  const activeEditor = () => {
    const primary = getEditor()?.activeEditor;
    return primary?.presentationEditor?.getActiveEditor?.() ?? primary;
  };
  const down = event => {
    if (event.pointerType !== 'touch' || !event.isPrimary || event.button !== 0 ||
        !(event.target instanceof Element) ||
        event.target.closest('input, textarea, [data-editor-ui-surface]')) return;
    const host = event.target.closest('.presentation-editor__viewport');
    const active = activeEditor();
    if (!host || !root.contains(host) || !active?.state?.selection) return;
    gesture = { id: event.pointerId, host, active, doc: active.state.doc,
      bookmark: active.state.selection.getBookmark(), x: event.clientX, y: event.clientY };
  };
  const move = event => {
    if (event.pointerId !== gesture?.id) return;
    gesture.x = event.clientX; gesture.y = event.clientY;
  };
  const up = event => { if (event.pointerId === gesture?.id) gesture = null; };
  const cancel = event => {
    if (event.pointerId !== gesture?.id) return;
    const cancelled = gesture;
    gesture = null;
    const scroll = captureScroll(cancelled.host);
    // Use the engine's existing release path. No click/beforeinput/input event
    // is synthesized, and an actual pointerup/tap is left entirely unchanged.
    cancelled.host.dispatchEvent(new PointerEvent('pointerup', {
      bubbles: true, pointerId: cancelled.id, pointerType: 'touch', isPrimary: true,
      button: 0, buttons: 0, clientX: cancelled.x, clientY: cancelled.y,
    }));
    const active = activeEditor();
    if (active === cancelled.active && active.state.doc === cancelled.doc) {
      const selection = cancelled.bookmark.resolve(active.state.doc);
      if (!selection.eq(active.state.selection)) {
        active.view.dispatch(active.state.tr.setSelection(selection).setMeta('addToHistory', false));
      }
    }
    restoreScroll(scroll);
  };
  root.addEventListener('pointerdown', down, true);
  root.addEventListener('pointermove', move, true);
  root.addEventListener('pointerup', up, true);
  root.addEventListener('pointercancel', cancel, true);
  return { dispose() {
    gesture = null;
    root.removeEventListener('pointerdown', down, true);
    root.removeEventListener('pointermove', move, true);
    root.removeEventListener('pointerup', up, true);
    root.removeEventListener('pointercancel', cancel, true);
  } };
}
