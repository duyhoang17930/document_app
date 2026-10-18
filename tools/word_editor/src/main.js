import { installDrawingLayout } from './drawing-layout.js';
import { SuperDoc } from 'superdoc';
import { createHeadlessToolbar } from 'superdoc/headless-toolbar';
import { installMobileInput } from './mobile-input.js';
import { mediaSelection, runMediaAction } from './media-actions.js';
import 'superdoc/style.css';
import './style.css';
import './fonts.css';

let editor;
let headlessToolbar = null;
let ready = false;
let revision = 0;
let exporting = false;
const send = (data) => window.WordBridge?.postMessage(JSON.stringify(data));
const status = document.getElementById('status');
const scheduleDrawingLayout = installDrawingLayout({ getEditor: () => editor, send });
const fail = (error) => {
  const message = error?.message || String(error || 'Could not open document');
  status.hidden = false;
  status.textContent = `Could not open Word document: ${message}`;
  send({ type: 'error', message });
};
const getActive = () => {
  const primary = editor?.activeEditor;
  return primary?.presentationEditor?.getActiveEditor?.() ?? primary;
};

// Prevent mobile keyboard from autocorrecting/predicting words (e.g. "hui" -> "gửi")
function sanitizeInputs() {
  const elements = document.querySelectorAll(
    '#editor, #editor .ProseMirror, #editor [contenteditable], textarea, input'
  );
  for (const el of elements) {
    el.setAttribute('spellcheck', 'false');
    el.setAttribute('autocorrect', 'off');
    el.setAttribute('autocapitalize', 'off');
    el.setAttribute('autocomplete', 'off');
  }
}

let preservedSelection = null;
function preserveSelection() {
  const active = getActive();
  const selection = active?.state?.selection;
  preservedSelection = selection ? { active, bookmark: selection.getBookmark() } : null;
}
function restoreSelection() {
  const saved = preservedSelection;
  preservedSelection = null;
  if (saved && saved.active === getActive()) {
    saved.active.view.dispatch(saved.active.state.tr.setSelection(saved.bookmark.resolve(saved.active.state.doc)));
  }
}

const getSelectionState = () => {
  const active = getActive();
  if (!active) return null;
  const cmds = headlessToolbar?.getSnapshot()?.commands || {};
  const font = active.getAttributes?.('textStyle') || {};
  const highlight = active.getAttributes?.('highlight') || {};
  const align = cmds['text-align']?.value || 'left';
  return {
    ...mediaSelection(active),
    isBold: cmds.bold?.active ?? active.isActive?.('bold') ?? false,
    isItalic: cmds.italic?.active ?? active.isActive?.('italic') ?? false,
    isUnderline: cmds.underline?.active ?? active.isActive?.('underline') ?? false,
    isStrike: cmds.strikethrough?.active ?? active.isActive?.('strike') ?? false,
    isBulletList: Boolean(cmds['bullet-list']?.active),
    isOrderedList: Boolean(cmds['numbered-list']?.active),
    fontFamily: cmds['font-family']?.value || font.fontFamily || 'Calibri',
    fontSize: parseFloat(cmds['font-size']?.value || font.fontSize) || 12,
    fontColor: cmds['text-color']?.value || font.color || '#000000',
    highlightColor: cmds['highlight-color']?.value || highlight.color || '',
    textAlign: align === 'justify' ? 'both' : align === 'start' ? 'left' : align === 'end' ? 'right' : align,
  };
};

const sendSelectionState = () => {
  if (!ready) return;
  const state = getSelectionState();
  if (state) send({ type: 'selectionState', state });
};

const changed = () => {
  if (!ready) return;
  revision++;
  scheduleDrawingLayout();
  send({ type: 'changed', revision });
  sendSelectionState();
};

window.addEventListener('error', (event) => fail(event.error || event.message));
window.addEventListener('unhandledrejection', (event) => fail(event.reason));
document.addEventListener('click', (event) => {
  if (event.target.closest('a[href]')) event.preventDefault();
}, true);
document.addEventListener('selectionchange', () => {
  sendSelectionState();
});
document.addEventListener('pointerup', () => {
  setTimeout(sendSelectionState, 30);
});
document.addEventListener('keyup', () => {
  setTimeout(sendSelectionState, 30);
});

window.wordEditor = {
  setDrawingInk(ink) { scheduleDrawingLayout.setInk(ink); },
  mediaAction(id, action, payload) {
    try {
      if (!ready || exporting) throw new Error('editorNotReady');
      restoreSelection();
      const success = Boolean(runMediaAction(getActive(), action, payload));
      sendSelectionState();
      send({ type: 'mediaResult', id, success });
    } catch (_) {
      send({ type: 'mediaResult', id, success: false });
    }
  },
  get editor() { return editor; },
  preserveSelection,
  dismissKeyboard() {
    const focused = document.activeElement;
    // SuperDoc's shared input host can be mounted outside #editor.
    if (focused instanceof HTMLElement) {
      focused.blur();
    }
  },
  viewportDiagnostics: {
    enable(value = true) { mobileInput.diagnostics.enable(value); },
    read() { return mobileInput.diagnostics.read(); },
  },
  viewportChanged(options) { mobileInput.viewportChanged(options); },
  clearPreservedSelection() { preservedSelection = null; },
  selectionText(id) {
    const active = getActive();
    const selection = active?.state?.selection;
    send({ type: 'selectionText', id, text: selection
      ? active.state.doc.textBetween(selection.from, selection.to, '\n') : '' });
  },
  toggleBold() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('bold')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleBold?.();
    sendSelectionState();
  },
  toggleItalic() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('italic')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleItalic?.();
    sendSelectionState();
  },
  toggleUnderline() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('underline')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleUnderline?.();
    sendSelectionState();
  },
  toggleStrike() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('strikethrough')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleStrike?.();
    sendSelectionState();
  },
  setFontFamily(family) {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('font-family', family)); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.setFontFamily?.(family);
    sendSelectionState();
  },
  setFontSize(size) {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('font-size', `${size}pt`)); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.setFontSize?.(`${size}pt`);
    sendSelectionState();
  },
  setFontColor(color) {
    restoreSelection();
    getActive()?.commands?.setColor?.(color);
    sendSelectionState();
  },
  setHighlight(color) {
    restoreSelection();
    // SuperDoc 1.47.2 accepts a color string, not { color }. Its headless
    // highlight action also shades cells; native toolbar only formats text.
    getActive()?.commands?.setHighlight?.(color || 'transparent');
    sendSelectionState();
  },
  setTextAlign(align) {
    restoreSelection();
    const a = align === 'both' ? 'justify' : align;
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('text-align', a)); } catch (_) {}
    }
    if (!handled) {
      getActive()?.commands?.setTextAlign?.(a);
    }
    sendSelectionState();
  },
  toggleBulletList() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('bullet-list')); } catch (_) {}
    }
    if (!handled) {
      const active = getActive();
      if (typeof active?.commands?.toggleBulletListStyle === 'function') {
        active.commands.toggleBulletListStyle();
      } else {
        active?.commands?.toggleBulletList?.();
      }
    }
    sendSelectionState();
  },
  toggleOrderedList() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('numbered-list')); } catch (_) {}
    }
    if (!handled) {
      const active = getActive();
      if (typeof active?.commands?.toggleOrderedListStyle === 'function') {
        active.commands.toggleOrderedListStyle();
      } else {
        active?.commands?.toggleOrderedList?.();
      }
    }
    sendSelectionState();
  },
  decreaseIndent() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('indent-decrease')); } catch (_) {}
    }
    if (!handled) {
      const active = getActive();
      if (active?.commands) {
        if (active.isActive?.('bulletList') || active.isActive?.('orderedList')) {
          active.commands.decreaseListIndent?.();
        } else {
          active.commands.decreaseTextIndent?.();
        }
      }
    }
    sendSelectionState();
  },
  increaseIndent() {
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('indent-increase')); } catch (_) {}
    }
    if (!handled) {
      const active = getActive();
      if (active?.commands) {
        if (active.isActive?.('bulletList') || active.isActive?.('orderedList')) {
          active.commands.increaseListIndent?.();
        } else {
          active.commands.increaseTextIndent?.();
        }
      }
    }
    sendSelectionState();
  },
  undo() {
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('undo')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.undo?.();
    sendSelectionState();
  },
  redo() {
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('redo')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.redo?.();
    sendSelectionState();
  },
  deleteSelection() {
    restoreSelection();
    mobileInput.inputStarted();
    getActive()?.commands?.deleteSelection?.();
    sendSelectionState();
  },
  cut() {
    document.execCommand('cut');
    sendSelectionState();
  },
  copy() {
    document.execCommand('copy');
  },
  paste(text) {
    restoreSelection();
    mobileInput.inputStarted();
    if (text) {
      getActive()?.commands?.insertContent?.(text.split('\n').flatMap((line, i) => [
        ...(i ? [{ type: 'hardBreak' }] : []), ...(line ? [{ type: 'text', text: line }] : [])
      ]));
    } else {
      document.execCommand('paste');
    }
    sendSelectionState();
  },
  insertText(text) {
    restoreSelection();
    mobileInput.inputStarted();
    getActive()?.commands?.insertContent?.(text.split('\n').flatMap((line, i) => [
        ...(i ? [{ type: 'hardBreak' }] : []), ...(line ? [{ type: 'text', text: line }] : [])
      ]));
    sendSelectionState();
  },
  async exportDocument(id) {
    if (!ready || exporting) {
      send({ type: 'exportError', id, message: 'Word editor is not ready.' });
      return;
    }
    exporting = true;
    const started = performance.now();
    try {
      // Do not blur or end a Vietnamese IME composition to take a snapshot.
      // A background WebView may stop animation frames; use task timers.
      const deadline = performance.now() + 55000;
      send({ type: 'exportPhase', id, phase: 'composition' });
      while (getActive()?.view?.composing) {
        if (performance.now() > deadline) throw new Error('Composition has not finished.');
        await new Promise(resolve => setTimeout(resolve, 100));
      }
      const exportedRevision = revision;
      const exportStarted = performance.now();
      send({ type: 'exportPhase', id, phase: 'serialize' });
      let exportException = null;
      const onException = payload => {
        exportException = payload?.error || new Error(payload?.message || 'DOCX export failed.');
      };
      editor.on?.('exception', onException);
      let blob;
      try {
        blob = await editor.export({ exportType: ['docx'], triggerDownload: false });
      } finally {
        editor.off?.('exception', onException);
      }
      if (exportException) throw exportException;
      const jsExportMs = performance.now() - exportStarted;
      if (!(blob instanceof Blob)) throw new Error('Editor did not return a DOCX file.');
      const bytes = new Uint8Array(await blob.arrayBuffer());
      send({ type: 'exportPhase', id, phase: 'transport' });
      const chunkSize = 36 * 1024;
      for (let offset = 0; offset < bytes.length; offset += chunkSize) {
        const chunk = bytes.subarray(offset, offset + chunkSize);
        let binary = '';
        for (let i = 0; i < chunk.length; i++) binary += String.fromCharCode(chunk[i]);
        send({ type: 'exportChunk', id, content: btoa(binary) });
      }
      send({ type: 'exportDone', id, revision: exportedRevision });
      send({ type: 'exportMetrics', id, revision: exportedRevision,
        jsExportMs, totalMs: performance.now() - started, bytes: bytes.length });
    } catch (error) {
      send({ type: 'exportError', id, message: error?.message || String(error) });
    } finally {
      exporting = false;
    }
  },
};
const mobileInput = installMobileInput({ root: document.getElementById('editor'),
  getEditor: () => editor, isReady: () => ready });

try {
  const response = await fetch('./document.docx');
  if (!response.ok) throw new Error('The local document could not be loaded.');
  const file = new File([await response.blob()], 'document.docx', {
    type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  });
  editor = new SuperDoc({
    selector: '#editor', toolbar: '#toolbar', document: file,
    documentMode: 'editing', telemetry: { enabled: false }, rulers: false,
    zoom: { mode: 'fit-width' },
    onReady: () => {
      ready = true;
      mobileInput.ready();
      status.hidden = true;
      try {
        headlessToolbar = createHeadlessToolbar({
          superdoc: editor,
          commands: [
            'bold',
            'italic',
            'underline',
            'strikethrough',
            'bullet-list',
            'numbered-list',
            'text-align',
            'font-family',
            'font-size',
            'text-color',
            'highlight-color',
            'indent-increase', 'indent-decrease', 'undo', 'redo',
          ],
        });
        window.headlessToolbar = headlessToolbar;
        headlessToolbar.subscribe(() => {
          sendSelectionState();
        });
      } catch (e) {
        console.warn('Could not init headlessToolbar:', e);
      }
      sanitizeInputs();
      send({ type: 'ready' });
      scheduleDrawingLayout();
      sendSelectionState();
    },
    onEditorUpdate: changed,
    onCommentsUpdate: changed,
    onContentError: ({ error }) => fail(error),
    onException: ({ error }) => fail(error),
  });
} catch (error) { fail(error); }
