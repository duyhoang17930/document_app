/** Bridge mobile IME actions to the same Word keymap used by physical keys. */
export function installMobileInput({ root, getEditor, isReady }) {
  let tap = null;
  let sequence = 0;
  const cancelTap = () => { tap = null; sequence++; };
  const captureTap = (event) => {
    if (!root.contains(event.target)) return;
    const elements = [];
    for (let node = event.target; node instanceof HTMLElement; node = node.parentElement) {
      if (node.scrollHeight > node.clientHeight || node.scrollWidth > node.clientWidth) {
        elements.push({ node, top: node.scrollTop, left: node.scrollLeft });
      }
    }
    tap = { sequence: ++sequence, x: event.clientX, y: event.clientY,
      time: performance.now(), top: window.scrollY, left: window.scrollX, elements };
  };
  const restoreTapViewport = () => {
    const snapshot = tap;
    if (!snapshot || performance.now() - snapshot.time > 500) return;
    const restore = () => {
      if (snapshot.sequence !== sequence) return;
      for (const { node, top, left } of snapshot.elements) {
        node.scrollTop = top;
        node.scrollLeft = left;
      }
      window.scrollTo({ top: snapshot.top, left: snapshot.left, behavior: 'instant' });
    };
    // The paginated painter focuses an offscreen ProseMirror input. Browsers can
    // scroll that input into view after focus, even with preventScroll enabled.
    queueMicrotask(restore);
    requestAnimationFrame(() => {
      restore();
      requestAnimationFrame(restore);
    });
  };
  root.addEventListener('pointerdown', captureTap, true);
  root.addEventListener('pointermove', event => {
    if (tap && Math.hypot(event.clientX - tap.x, event.clientY - tap.y) > 8) cancelTap();
  }, true);
  root.addEventListener('pointercancel', cancelTap, true);
  root.addEventListener('wheel', cancelTap, { passive: true, capture: true });
  root.addEventListener('touchmove', cancelTap, { passive: true, capture: true });
  document.addEventListener('focusin', event => {
    if (event.target.closest('.ProseMirror')) restoreTapViewport();
  }, true);
  root.addEventListener('pointerup', restoreTapViewport, true);

  const handleEnter = (event, inputType) => {
    if (!isReady() || event.defaultPrevented || event.isComposing || !event.cancelable) return;
    if (event.target.closest('input, textarea, [data-editor-ui-surface]')) return;
    const primary = getEditor()?.activeEditor;
    const active = primary?.presentationEditor?.getActiveEditor?.() ?? primary;
    const view = active?.view;
    if (!view || active?.options?.documentMode === 'viewing') return;
    if (!root.contains(event.target) && !view.dom.contains(event.target)) return;
    // Touch keyboards can leave a nonempty native selection. Replace it before
    // splitting; the engine's run-based Enter command only accepts a caret.
    if (!view.state.selection.empty && !view.composing) {
      active.commands.deleteSelection();
    }
    const key = new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13,
      shiftKey: inputType === 'insertLineBreak', bubbles: true, cancelable: true });
    // Use the registered keymap so lists, table cells and Shift+Enter retain
    // their existing semantics. Do not insert a literal newline into a text run.
    let handled = view.someProp('handleKeyDown', handler => handler(view, key));
    if (!handled && !view.composing) {
      if (inputType === 'insertLineBreak') {
        handled = active.commands.insertLineBreak();
      } else {
        handled = active.commands.first(({ commands }) => [
          () => commands.splitRunToParagraph?.() ?? false,
          () => commands.newlineInCode(),
          () => commands.createParagraphNear(),
          () => commands.liftEmptyBlock(),
          () => commands.splitBlock(),
        ]);
      }
    }
    if (handled) {
      event.preventDefault();
      event.stopImmediatePropagation();
      cancelTap();
    }
  };
  window.addEventListener('beforeinput', event => {
    if (event.inputType === 'insertParagraph' || event.inputType === 'insertLineBreak') {
      handleEnter(event, event.inputType);
    }
  }, true);
  window.addEventListener('keydown', event => {
    if (event.key === 'Enter' && event.keyCode !== 229 && !event.ctrlKey && !event.metaKey && !event.altKey) {
      handleEnter(event, event.shiftKey ? 'insertLineBreak' : 'insertParagraph');
    }
  }, true);
}
