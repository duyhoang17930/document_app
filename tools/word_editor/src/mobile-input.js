import { installMobileViewport } from './mobile-viewport.js';
import { installTouchScroll } from './touch-scroll.js';

/** Bridge mobile IME actions to the same Word keymap used by physical keys. */
export function installMobileInput({ root, getEditor, isReady }) {
  const viewport = installMobileViewport({ root, getEditor, isReady });
  const touchScroll = installTouchScroll({ root, getEditor });

  const handleEnter = (event, inputType) => {
    if (!isReady() || event.defaultPrevented || event.isComposing || !event.cancelable) return;
    if (event.target.closest('input, textarea, [data-editor-ui-surface]')) return;
    const primary = getEditor()?.activeEditor;
    const active = primary?.presentationEditor?.getActiveEditor?.() ?? primary;
    const view = active?.view;
    if (!view || active?.options?.documentMode === 'viewing') return;
    if (!root.contains(event.target) && !view.dom.contains(event.target)) return;
    viewport.inputStarted();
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
    }
  };
  const beforeInput = event => {
    if (event.inputType === 'insertParagraph' || event.inputType === 'insertLineBreak') {
      handleEnter(event, event.inputType);
    }
  };
  const keyDown = event => {
    if (event.key === 'Enter' && event.keyCode !== 229 && !event.ctrlKey && !event.metaKey && !event.altKey) {
      handleEnter(event, event.shiftKey ? 'insertLineBreak' : 'insertParagraph');
    }
  };
  window.addEventListener('beforeinput', beforeInput, true);
  window.addEventListener('keydown', keyDown, true);
  return {
    ready: viewport.ready,
    diagnostics: viewport.diagnostics,
    viewportChanged: viewport.viewportChanged,
    inputStarted: viewport.inputStarted,
    dispose() {
      touchScroll.dispose();
      viewport.dispose();
      window.removeEventListener('beforeinput', beforeInput, true);
      window.removeEventListener('keydown', keyDown, true);
    },
  };
}
