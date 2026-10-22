// The shared editor input may live outside #editor. Keep its focus from
// opening the mobile keyboard in viewing mode; document scrolling and copy
// remain available on the painted pages.
const isReading = () => document.body?.dataset.wordEditing === 'false';
const isDocumentInput = target => target instanceof HTMLElement &&
  !target.closest('[data-editor-ui-surface]') &&
  (target.isContentEditable || target.matches('input, textarea, .ProseMirror') ||
    target.closest('#editor'));

for (const type of ['pointerdown', 'mousedown', 'touchstart']) {
  document.addEventListener(type, event => {
    if (!isReading() || !isDocumentInput(event.target)) return;
    const target = event.target;
    // Do not cancel touches on page content: the user must still scroll.
    if (target.isContentEditable || target.matches('input, textarea')) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, { capture: true, passive: false });
}
document.addEventListener('focusin', event => {
  if (isReading() && isDocumentInput(event.target)) event.target.blur();
}, true);
