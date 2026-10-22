import { inputAfterPageBreak } from './page-break-input.js';
import { installMobileViewport } from './mobile-viewport.js';
import { insertPageBreak } from './page-break.js';
import { installTouchScroll } from './touch-scroll.js';

/** Bridge mobile IME actions to the same Word keymap used by physical keys. */
export function installMobileInput({ root, getEditor, isReady, onPageBreakUnavailable = () => {} }) {
  const viewport = installMobileViewport({ root, getEditor, isReady });
  const touchScroll = installTouchScroll({ root, getEditor });

  let composing = false;
  let pageBreakKeyActive = false;
  const activeEditor = () => {
    const primary = getEditor()?.activeEditor;
    return primary?.presentationEditor?.getActiveEditor?.() ?? primary;
  };
  const documentTarget = event => event.target instanceof Element &&
    !event.target.closest('input, textarea, [data-editor-ui-surface]') &&
    Boolean(activeEditor()?.view?.dom.contains(event.target));
  const pageBreak = (notify = true) => {
    if (composing || activeEditor()?.view?.composing) return false;
    const success = insertPageBreak(activeEditor(), viewport.inputStarted);
    if (!success && notify) onPageBreakUnavailable();
    return success;
  };
  const consume = event => { event.preventDefault(); event.stopImmediatePropagation(); };

  const handleEnter = (event, inputType) => {
    if (!isReady() || event.defaultPrevented || event.isComposing || composing || !event.cancelable) return;
    if (event.target.closest('input, textarea, [data-editor-ui-surface]')) return;
    const primary = getEditor()?.activeEditor;
    const active = primary?.presentationEditor?.getActiveEditor?.() ?? primary;
    const view = active?.view;
    if (!view || view.composing || active?.options?.documentMode === 'viewing') return;
    if (!documentTarget(event)) return;
    viewport.inputStarted();
    // Touch keyboards can leave a nonempty native selection. Replace it before
    // splitting; the engine's run-based Enter command only accepts a caret.
    if (!view.state.selection.empty && !view.composing) {
      active.commands.deleteSelection();
    }
    const key = new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13,
      shiftKey: inputType === 'insertLineBreak', bubbles: true, cancelable: true });
    // Use the registered keymap for ordinary paragraph/soft-input semantics. Do not insert a literal newline into a text run.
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
    if (isReady() && !composing && documentTarget(event) &&
        inputAfterPageBreak(activeEditor(), event, viewport.inputStarted)) return;
    if (documentTarget(event) && !event.isComposing && !composing &&
        !activeEditor()?.view?.composing && event.cancelable &&
        pageBreakKeyActive && ['insertParagraph', 'insertLineBreak'].includes(event.inputType)) {
      consume(event); // Same physical key was already handled at keydown.
      return;
    }
    if (event.inputType === 'insertParagraph' || event.inputType === 'insertLineBreak') {
      handleEnter(event, event.inputType);
    }
  };
  const keyDown = event => {
    if (isReady() && documentTarget(event) && event.key === 'Enter' &&
        (event.shiftKey || event.ctrlKey || event.metaKey) && !event.altKey &&
        !event.defaultPrevented && event.cancelable && !event.isComposing &&
        event.keyCode !== 229 && !composing && !activeEditor()?.view?.composing) {
      consume(event); // Also consume refused commands; never fall back to a newline.
      if (!event.repeat) pageBreak();
      pageBreakKeyActive = true;
      return;
    }
    if (event.key === 'Enter' && event.keyCode !== 229 && !event.ctrlKey && !event.metaKey && !event.altKey) {
      handleEnter(event, event.shiftKey ? 'insertLineBreak' : 'insertParagraph');
    }
  };
  const keyUp = event => { if (event.key === 'Enter') pageBreakKeyActive = false; };
  const compositionStart = event => { if (documentTarget(event)) composing = true; };
  const compositionEnd = () => { composing = false; };
  const resetKeys = () => { composing = pageBreakKeyActive = false; };
  window.addEventListener('keyup', keyUp, true);
  window.addEventListener('compositionstart', compositionStart, true);
  window.addEventListener('compositionend', compositionEnd, true);
  window.addEventListener('blur', resetKeys);
  window.addEventListener('beforeinput', beforeInput, true);
  window.addEventListener('keydown', keyDown, true);
  return {
    pageBreak,
    ready: viewport.ready,
    diagnostics: viewport.diagnostics,
    viewportChanged: viewport.viewportChanged,
    inputStarted: viewport.inputStarted,
    dispose() {
      touchScroll.dispose();
      viewport.dispose();
      window.removeEventListener('beforeinput', beforeInput, true);
      window.removeEventListener('keydown', keyDown, true);
      window.removeEventListener('keyup', keyUp, true);
      window.removeEventListener('compositionstart', compositionStart, true);
      window.removeEventListener('compositionend', compositionEnd, true);
      window.removeEventListener('blur', resetKeys);
    },
  };
}
