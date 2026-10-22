const isPageBreak = node => ['hardBreak', 'lineBreak'].includes(node?.type.name) &&
  (node.attrs.pageBreakType ?? node.attrs.lineBreakType) === 'page';

/** SuperDoc 1.47.2 DOM-diff input can move text in front of a leading page
 * break, despite a correct model/DOM caret. Use the same insertText transaction
 * as its committed-input path, only immediately after a page-break atom.
 * Composition and normal typing remain with the engine. */
export function inputAfterPageBreak(active, event, inputStarted) {
  const view = active?.view;
  if (!view || view.composing || !active.isEditable || active.options?.documentMode === 'viewing' ||
      event.defaultPrevented || event.isComposing || !event.cancelable ||
      event.inputType !== 'insertText' || typeof event.data !== 'string' || !event.data) return false;
  const { state } = view;
  const selection = state.selection;
  if (!selection.empty || selection.node) return false;
  const from = selection.$from;
  let adjacent = isPageBreak(from.nodeBefore);
  if (!adjacent && from.parent.type.name === 'run' && from.parentOffset === 0 && from.depth > 0) {
    const previous = state.doc.resolve(from.before()).nodeBefore;
    adjacent = previous?.type.name === 'run' && isPageBreak(previous.lastChild);
  }
  if (!adjacent) return false;
  inputStarted();
  const tr = state.tr.insertText(event.data, selection.from, selection.to);
  tr.setSelection(selection.constructor.create(tr.doc, selection.from + event.data.length));
  tr.setMeta('inputType', 'insertText');
  view.dispatch(tr);
  event.preventDefault();
  event.stopImmediatePropagation();
  return true;
}
