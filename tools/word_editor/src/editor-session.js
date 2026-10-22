import { captureScroll, restoreScroll } from './viewport-geometry.js';

// A mode change keeps the same editor, document, history and viewport.
export function createEditorSession({ getEditor, getActive, send, selectionState }) {
  let editable = new URLSearchParams(location.search).get('mode') === 'editing';
  let epoch = 0;
  const guarded = new WeakSet();
  function bind() {
    const active = getActive();
    if (!active?.view || guarded.has(active.view)) return;
    const view = active.view, dispatch = view.dispatch.bind(view);
    // setDocumentMode disables native input. Also guard programmatic commands
    // (including header/footer editors) at their transaction boundary.
    view.dispatch = transaction => {
      if (transaction.docChanged && !editable) return;
      return dispatch(transaction);
    };
    guarded.add(view);
  }
  function initialize(tracking) {
    getEditor().setDocumentMode(editable ? (tracking ? 'suggesting' : 'editing') : 'viewing');
    document.body.dataset.wordEditing = String(editable);
    bind();
  }
  function setMode(id, value, nextEpoch, tracking) {
    const previous = editable, previousEpoch = epoch;
    try {
      if (!Number.isInteger(nextEpoch) || nextEpoch <= epoch) throw new Error('staleMode');
      if (getActive()?.view?.composing) throw new Error('compositionActive');
      const root = document.querySelector('.presentation-editor__pages') ?? document.getElementById('editor');
      const scroll = captureScroll(root);
      editable = value === true;
      epoch = nextEpoch;
      if (!editable && document.activeElement instanceof HTMLElement) document.activeElement.blur();
      initialize(tracking);
      restoreScroll(scroll);
      selectionState();
      send({ type: 'modeResult', id, success: true, editable, epoch });
    } catch (_) {
      editable = previous; epoch = previousEpoch;
      send({ type: 'modeResult', id, success: false, editable, epoch });
    }
  }
  const canEdit = expected => editable && (expected === undefined || expected === epoch);
  // Viewing still allows native selection/copy and scrolling. Never let an
  // external keyboard, clipboard or drop turn the shared input editable.
  for (const type of ['beforeinput', 'paste', 'cut', 'drop']) {
    document.addEventListener(type, event => {
      if (editable || event.target.closest?.('input, textarea, [data-editor-ui-surface]')) return;
      event.preventDefault();
      event.stopImmediatePropagation();
    }, true);
  }
  for (const type of ['pointerdown','pointerup','focusin']) document.addEventListener(type, bind, true);
  return { initialize, setMode, bind, canEdit, get editable() { return editable; } };
}

export async function findDocumentText(editor, active, query, index) {
  if (!query || query.length > 256) return { count: 0, index: -1 };
  const matches = [], needle = query.toLocaleLowerCase();
  active.state.doc.descendants((node, pos) => {
    if (!node.isTextblock) return;
    const chunks = [], starts = [], ends = [];
    node.descendants((child, childPos) => {
      const base = pos + 1 + childPos;
      if (child.isText) {
        let offset = 0;
        for (const character of child.text) {
          const folded = character.toLocaleLowerCase();
          chunks.push(folded);
          for (let unit = 0; unit < folded.length; unit++) {
            starts.push(base + offset); ends.push(base + offset + character.length);
          }
          offset += character.length;
        }
      } else if (child.isLeaf) {
        chunks.push('\ufffc'); starts.push(base); ends.push(base + child.nodeSize);
      }
    });
    const text = chunks.join('');
    for (let at = text.indexOf(needle); at >= 0; at = text.indexOf(needle, at + needle.length)) {
      matches.push({ from: starts[at], to: ends[at + needle.length - 1] });
    }
    return false;
  });
  if (!matches.length) return { count: 0, index: -1 };
  const selected = ((index % matches.length) + matches.length) % matches.length;
  active.commands.setTextSelection(matches[selected]);
  await editor.activeEditor.presentationEditor?.scrollToPositionAsync?.(matches[selected].from, {
    block: 'center', behavior: 'instant', suppressSelectionSyncScroll: true,
  });
  return { count: matches.length, index: selected };
}
