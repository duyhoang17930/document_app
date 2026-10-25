import './reading-mode.js';
import './comment-markers.js';
import { createPageThumbnails } from './page-thumbnails.js';
import { installSelectionMenu } from './selection-menu.js';
import { createEditorSession, findDocumentText } from './editor-session.js';
import { installDrawingLayout } from './drawing-layout.js';
import { SuperDoc } from 'superdoc';
import { createHeadlessToolbar } from 'superdoc/headless-toolbar';
import { installMobileInput } from './mobile-input.js';
import { mediaSelection, runMediaAction } from './media-actions.js';
import { scrollParents } from './viewport-geometry.js';
import { createReview } from './review-actions.js';
import 'superdoc/style.css';
import './style.css';
import './fonts.css';

let editor;
let sourceFile;
let drawingInk = { strokes: [] };
let headlessToolbar = null;
let ready = false;
let revision = 0;
let exporting = false;
let activeExport = null;
const send = (data) => {
  window.WordBridge?.postMessage(JSON.stringify(data));
  if (data.type === 'drawingLayout') publishPageMetrics();
};
const startupStartedAt = performance.now();
const reportStartup = (phase) => send({
  type: 'startupMetric', phase,
  elapsedMs: Math.round(performance.now() - startupStartedAt),
});
reportStartup('module_started');
const status = document.getElementById('status');
const scheduleDrawingLayout = installDrawingLayout({ getEditor: () => editor, send });
const fail = (error) => {
  // SuperDoc may emit an exception and return its original-file fallback.
  // exportDocument observes that exception and rejects the save. It must not
  // also turn a recoverable export failure into an "open failed" surface that
  // unmounts the editing WebView and risks its unsaved model.
  if (exporting) return;
  const message = error?.message || String(error || 'Could not open document');
  if (isResizeNotification(message)) return;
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
    canUndo: cmds.undo ? !cmds.undo.disabled : Boolean(active.can?.().undo?.()), canRedo: cmds.redo ? !cmds.redo.disabled : Boolean(active.can?.().redo?.()),
    textAlign: align === 'justify' ? 'both' : align === 'start' ? 'left' : align === 'end' ? 'right' : align,
  };
};

const sendSelectionState = () => {
  if (!ready) return;
  const state = getSelectionState();
  if (state) send({ type: 'selectionState', state });
  selectionMenu.update();
};

let lastChangedDoc = null;
const changed = (force = false) => {
  if (!ready) return;
  const doc = getActive()?.state?.doc;
  if (force !== true && doc === lastChangedDoc) return;
  lastChangedDoc = doc;
  revision++;
  thumbnails.refresh();
  scheduleDrawingLayout();
  send({ type: 'changed', revision });
  sendSelectionState();
  review.publish();
};
const review = createReview({ getEditor: () => editor, getActive, send, changed: () => changed(true) });
const session = createEditorSession({ getEditor: () => editor, getActive, send, selectionState: sendSelectionState });
const selectionMenu = installSelectionMenu({ root: document.getElementById('editor'),
  getEditor: () => editor, getActive, canEdit: () => ready && !exporting && session.canEdit(), send,
  command: (name, value) => window.wordEditor[name]?.(value),
});
const thumbnails = createPageThumbnails({ getEditor: () => editor, getFile: () => sourceFile,
  getRevision: () => revision, getInk: () => drawingInk,
  getCurrentPage: () => readPageMetrics().currentPage,
  getPageCount: () => readPageMetrics().pageCount, send });

function isResizeNotification(message) {
  return /^ResizeObserver loop (completed with undelivered notifications\.?|limit exceeded\.?)$/.test(String(message));
}
window.addEventListener('error', (event) => {
  if (isResizeNotification(event.message)) {
    event.preventDefault();
    return;
  }
  fail(event.error || event.message);
});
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

function findPageElement(pageNumber) {
  const document = window.document.getElementById('editor');
  const pageIndex = pageNumber - 1;
  const byIndex = document.querySelector(
    `.superdoc-page[data-page-index="${pageIndex}"], [data-page-index="${pageIndex}"]`,
  );
  if (byIndex instanceof HTMLElement) return byIndex;
  const byNumber = document.querySelector(
    `.superdoc-page[data-page-number="${pageNumber}"], [data-page-number="${pageNumber}"]`,
  );
  if (byNumber instanceof HTMLElement) return byNumber;
  const hasIndexedPages =
    document.querySelector('[data-page-index], [data-page-number]') != null;
  if (hasIndexedPages) return null;
  const fallback = document.querySelectorAll('.superdoc-page')[pageIndex];
  return fallback instanceof HTMLElement ? fallback : null;
}

function readPageMetrics() {
  const document = window.document.getElementById('editor');
  const presentation = editor?.activeEditor?.presentationEditor;
  const layout = presentation?.getLayoutSnapshot?.()?.layout;
  const domPages = [...document.querySelectorAll('[data-page-index], [data-page-number], .superdoc-page')];
  const pageCount = Math.max(
    1,
    Number.isInteger(layout?.pages?.length) && layout.pages.length > 0
      ? layout.pages.length
      : domPages.length,
  );
  const probeY = Math.min(window.innerHeight * 0.35, 240);
  let currentPage = 1;
  let bestDistance = Infinity;
  for (let i = 0; i < domPages.length; i++) {
    const el = domPages[i];
    const rect = el.getBoundingClientRect();
    if (rect.height <= 0) continue;
    const idxAttr = parseInt(el.getAttribute('data-page-index') || '', 10);
    const numAttr = parseInt(el.getAttribute('data-page-number') || '', 10);
    const num = Number.isInteger(idxAttr) && idxAttr >= 0
      ? idxAttr + 1
      : Number.isInteger(numAttr) && numAttr > 0
        ? numAttr
        : i + 1;
    if (rect.top <= probeY && rect.bottom >= probeY) {
      currentPage = num;
      bestDistance = 0;
      break;
    }
    const dist = Math.min(Math.abs(rect.top - probeY), Math.abs(rect.bottom - probeY));
    if (dist < bestDistance) {
      bestDistance = dist;
      currentPage = num;
    }
  }
  currentPage = Math.max(1, Math.min(pageCount, currentPage));
  return { currentPage, pageCount };
}

let pageMetricsQueued = false;
let lastPageMetrics = '';
function publishPageMetrics() {
  if (pageMetricsQueued || !ready) return;
  pageMetricsQueued = true;
  requestAnimationFrame(() => {
    pageMetricsQueued = false;
    const metrics = readPageMetrics();
    const signature = JSON.stringify(metrics);
    if (signature === lastPageMetrics) return;
    lastPageMetrics = signature;
    send({ type: 'pageInfo', id: 0, ...metrics });
    window.wordEditor?.pagePreviews();
  });
}
window.addEventListener('scroll', publishPageMetrics, true);
window.addEventListener('resize', publishPageMetrics);

function findFirstPagePmPos(layout, pageIndex, docSize) {
  const page = layout?.pages?.[pageIndex];
  if (!page) return null;
  const fragments = Array.isArray(page.fragments) ? page.fragments : [];
  for (const frag of fragments) {
    if (Number.isFinite(frag?.pmStart)) {
      const raw = Math.max(0, frag.pmStart);
      return Number.isFinite(docSize) ? Math.min(raw, docSize) : raw;
    }
  }
  return null;
}

function currentZoomFactor(presentation) {
  if (Number.isFinite(presentation?.zoom) && presentation.zoom > 0) {
    return presentation.zoom;
  }
  const samplePage = document.querySelector('#editor .superdoc-page');
  if (samplePage instanceof HTMLElement && samplePage.offsetWidth > 0) {
    const rect = samplePage.getBoundingClientRect();
    if (rect.width > 0) return rect.width / samplePage.offsetWidth;
  }
  return 1;
}

function scrollContainersTo(targetY, anchorNode) {
  const anchor = anchorNode ?? document.getElementById('editor');
  // Only move the actual pan scroller. Scrolling overflow:hidden ancestors
  // clips preceding pages permanently: native touch cannot scroll them back.
  const parent = scrollParents(anchor)[0];
  const viewportY = (anchor?.getBoundingClientRect().top ?? 0) + Math.max(0, targetY);
  if (parent) {
    const top = parent.scrollTop + viewportY - parent.getBoundingClientRect().top - parent.clientTop;
    parent.scrollTo({ top: Math.max(0, top), behavior: 'instant' });
  } else {
    window.scrollTo({ top: Math.max(0, window.scrollY + viewportY), behavior: 'instant' });
  }
}

function alignPageElementToTop(pageEl, topMargin = 8) {
  if (!(pageEl instanceof HTMLElement)) return false;
  const rect = pageEl.getBoundingClientRect();
  if (rect.height <= 0) return false;
  const delta = rect.top - topMargin;
  if (Math.abs(delta) <= 1.5) return true;
  let moved = false;
  for (const parent of scrollParents(pageEl, false)) {
    const before = parent.scrollTop;
    parent.scrollBy({ top: delta, behavior: 'instant' });
    if (Math.abs(parent.scrollTop - before) <= 0.5) {
      parent.scrollTop = Math.max(0, before + delta);
    }
    parent.dispatchEvent(new Event('scroll'));
    if (Math.abs(parent.scrollTop - before) > 0.5) {
      moved = true;
      break;
    }
  }
  if (!moved) {
    const beforeY =
      window.scrollY ||
      document.scrollingElement?.scrollTop ||
      document.documentElement.scrollTop ||
      document.body?.scrollTop ||
      0;
    const nextY = Math.max(0, beforeY + delta);
    window.scrollTo({ top: nextY, behavior: 'instant' });
    if (document.scrollingElement) document.scrollingElement.scrollTop = nextY;
    document.documentElement.scrollTop = nextY;
    if (document.body) document.body.scrollTop = nextY;
    window.dispatchEvent(new Event('scroll'));
  }
  return true;
}

window.wordEditor = {
  managesViewport: true,
  setPagePreviewsEnabled(value) { thumbnails.setEnabled(Boolean(value)); },
  pagePreviews() {
    thumbnails.refresh();
    const { pageCount } = readPageMetrics();
    const pages = [];
    for (let number = 1; number <= pageCount; number++) {
      const page = findPageElement(number);
      if (page) pages.push({ page: number, text: (page.innerText || page.textContent || '').slice(0, 4000) });
    }
    send({ type: 'pagePreviews', pageCount, pages });
  },
  async restorePageAfterResize(id, page) {
    // Let fit-width zoom and the presentation layout receive the resized host
    // before restoring the original page. Never recreate/reload the document.
    await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
    const current = readPageMetrics();
    if (current.pageCount > 0 && current.currentPage === page) {
      window.wordEditor.pagePreviews();
      send({ type: 'pageNavResult', id, success: true, ...current });
      return;
    }
    await window.wordEditor.goToPage(id, page);
    window.wordEditor.pagePreviews();
  },
  setEditing(id, value, epoch) { session.setMode(id, value, epoch, review.state().tracking); },
  mutate(epoch, command, args = []) {
    if (session.canEdit(epoch)) return window.wordEditor[command]?.(...args);
  },
  async findText(id, query, index = 0) {
    try { send({ type: 'searchResult', id, ...await findDocumentText(editor, getActive(), query, index) }); }
    catch (_) { send({ type: 'searchResult', id, count: 0, index: -1 }); }
  },
  setDrawingInk(ink) { drawingInk = ink; scheduleDrawingLayout.setInk(ink); thumbnails.refresh(); },
  pageInfo(id) {
    const { currentPage, pageCount } = readPageMetrics();
    send({ type: 'pageInfo', id, currentPage, pageCount });
  },
  async goToPage(id, pageNumber) {
    try {
      const { pageCount, currentPage } = readPageMetrics();
      const target = Number(pageNumber);
      if (!ready || !Number.isInteger(target) || target < 1 || target > pageCount) {
        send({ type: 'pageNavResult', id, success: false, currentPage, pageCount });
        return;
      }
      preservedSelection = null;
      const focused = document.activeElement;
      if (focused instanceof HTMLElement) focused.blur();
      const active = getActive();
      const presentation = editor?.activeEditor?.presentationEditor;
      const layout = presentation?.getLayoutSnapshot?.()?.layout;
      const pageIndex = target - 1;
      const painterHost = document.getElementById('editor').querySelector('.presentation-editor__pages, .superdoc-layout');

      const docSize = active?.state?.doc?.content?.size;
      const targetPos = findFirstPagePmPos(layout, pageIndex, docSize);
      if (targetPos != null) {
        try {
          active?.commands?.setTextSelection?.({ from: targetPos, to: targetPos });
        } catch (_) {}
      }

      if (layout?.pages?.[pageIndex]) {
        const defaultHeight = layout.pageSize?.h ?? layout.pageSize?.height ?? 792;
        const pageGap = layout.pageGap ?? 24;
        let unscaledY = 0;
        for (let i = 0; i < pageIndex; i++) {
          const p = layout.pages[i];
          const h = p?.height ?? p?.size?.h ?? defaultHeight;
          unscaledY += h + pageGap;
        }
        const zoom = currentZoomFactor(presentation);
        scrollContainersTo(unscaledY * zoom, painterHost);
      } else {
        await presentation?.scrollToPage?.(target, 'instant');
      }

      let pageEl = findPageElement(target);
      const deadline = performance.now() + 2000;
      while (!pageEl && performance.now() < deadline) {
        await new Promise(resolve => setTimeout(resolve, 32));
        window.dispatchEvent(new Event('scroll'));
        pageEl = findPageElement(target);
      }

      if (pageEl) {
        alignPageElementToTop(pageEl);
        await new Promise(resolve => requestAnimationFrame(resolve));
        pageEl = findPageElement(target) ?? pageEl;
        alignPageElementToTop(pageEl);
        await new Promise(resolve => setTimeout(resolve, 80));
        pageEl = findPageElement(target) ?? pageEl;
        alignPageElementToTop(pageEl);
      } else {
        const ok = await presentation?.scrollToPage?.(target, 'instant');
        if (!ok) {
          send({ type: 'pageNavResult', id, success: false, ...readPageMetrics() });
          return;
        }
      }
      scheduleDrawingLayout();
      sendSelectionState();
      send({
        type: 'pageNavResult',
        id,
        success: true,
        currentPage: target,
        pageCount: readPageMetrics().pageCount,
      });
    } catch (_) {
      send({ type: 'pageNavResult', id, success: false, ...readPageMetrics() });
    }
  },
  mediaAction(id, action, payload, epoch) {
    try {
      if (!ready || exporting || !session.canEdit(epoch)) throw new Error('editorNotReady');
      restoreSelection();
      const success = action === 'insertPageBreak' ? mobileInput.pageBreak(false)
        : Boolean(runMediaAction(getActive(), action, payload));
      sendSelectionState();
      send({ type: 'mediaResult', id, success });
    } catch (_) {
      send({ type: 'mediaResult', id, success: false });
    }
  },
  async reviewAction(id, action, payload, epoch) {
    try {
      if (!ready || exporting || (!session.canEdit(epoch) && !['refresh', 'showChanges', 'markupMode', 'selectChange', 'selectComment'].includes(action))) throw new Error('reviewNotReady');
      restoreSelection();
      await review.run(action, payload);
      send({ type: 'reviewResult', id, success: true });
    } catch (_) {
      review.publish();
      send({ type: 'reviewResult', id, success: false });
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
    if (!session.canEdit()) return;
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('bold')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleBold?.();
    sendSelectionState();
  },
  toggleItalic() {
    if (!session.canEdit()) return;
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('italic')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleItalic?.();
    sendSelectionState();
  },
  toggleUnderline() {
    if (!session.canEdit()) return;
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('underline')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleUnderline?.();
    sendSelectionState();
  },
  toggleStrike() {
    if (!session.canEdit()) return;
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('strikethrough')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.toggleStrike?.();
    sendSelectionState();
  },
  setFontFamily(family) {
    if (!session.canEdit()) return;
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('font-family', family)); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.setFontFamily?.(family);
    sendSelectionState();
  },
  setFontSize(size) {
    if (!session.canEdit()) return;
    restoreSelection();
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('font-size', `${size}pt`)); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.setFontSize?.(`${size}pt`);
    sendSelectionState();
  },
  setFontColor(color) {
    if (!session.canEdit()) return;
    restoreSelection();
    getActive()?.commands?.setColor?.(color);
    sendSelectionState();
  },
  setHighlight(color) {
    if (!session.canEdit()) return;
    restoreSelection();
    // SuperDoc 1.47.2 accepts a color string, not { color }. Its headless
    // highlight action also shades cells; native toolbar only formats text.
    getActive()?.commands?.setHighlight?.(color || 'transparent');
    sendSelectionState();
  },
  setTextAlign(align) {
    if (!session.canEdit()) return;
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
    if (!session.canEdit()) return;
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
    if (!session.canEdit()) return;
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
    if (!session.canEdit()) return;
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
    if (!session.canEdit()) return;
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
    if (!session.canEdit()) return;
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('undo')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.undo?.();
    sendSelectionState();
  },
  redo() {
    if (!session.canEdit()) return;
    let handled = false;
    if (headlessToolbar) {
      try { handled = Boolean(headlessToolbar.execute('redo')); } catch (_) {}
    }
    if (!handled) getActive()?.commands?.redo?.();
    sendSelectionState();
  },
  deleteSelection() {
    if (!session.canEdit()) return;
    restoreSelection();
    mobileInput.inputStarted();
    getActive()?.commands?.deleteSelection?.();
    sendSelectionState();
  },
  completeSelectionClipboard(id, text, success) {
    selectionMenu.completeClipboard(id, text, success);
  },
  clearFormatting() {
    if (!session.canEdit()) return;
    restoreSelection();
    mobileInput.inputStarted();
    const active = getActive();
    if (!active || active.state.selection.empty || active.view.composing) return;
    const { from, to } = active.state.selection;
    const names = new Set(['bold', 'italic', 'underline', 'strike', 'textStyle',
      'highlight', 'superscript', 'subscript', 'textTransform', 'color', 'fontFamily',
      'fontSize', 'backgroundColor', 'letterSpacing']);
    const transaction = active.state.tr;
    for (const name of names) {
      const mark = active.state.schema.marks[name];
      if (mark) transaction.removeMark(from, to, mark);
    }
    // Never unset all marks or clear paragraph nodes: links, review metadata,
    // tables and text outside this character range must survive formatting.
    if (active.state.storedMarks) transaction.setStoredMarks(
      active.state.storedMarks.filter(mark => !names.has(mark.type.name)));
    active.view.dispatch(transaction);
    sendSelectionState();
  },
  cut() {
    if (!session.canEdit()) return;
    document.execCommand('cut');
    sendSelectionState();
  },
  copy() {
    document.execCommand('copy');
  },
  paste(text) {
    if (!session.canEdit()) return;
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
    if (!session.canEdit()) return;
    restoreSelection();
    mobileInput.inputStarted();
    getActive()?.commands?.insertContent?.(text.split('\n').flatMap((line, i) => [
        ...(i ? [{ type: 'hardBreak' }] : []), ...(line ? [{ type: 'text', text: line }] : [])
      ]));
    sendSelectionState();
  },
  exportStatus(id, session) {
    if (!exporting) send({type:'exportSettled', id, session});
  },
  async exportDocument(id, transport) {
    if (!ready || exporting) {
      send({ type: 'exportError', id, message: 'Word editor is not ready.' });
      if (!exporting) send({type:'exportSettled', id, session:transport?.session});
      return;
    }
    exporting = true;
    activeExport = {id, session: transport?.session};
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
      send({ type: 'exportPhase', id, phase: 'serialize', revision: exportedRevision });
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
      send({ type: 'exportPhase', id, phase: 'transport' });
      if (transport) {
        const url = new URL(transport.url, location.href);
        if (url.origin !== location.origin) throw new Error('exportOrigin');
        // WebCrypto requires a full input buffer; it is temporary, not a
        // bridge payload. fetch sends Blob binary; only the receiver streams.
        const digest = await crypto.subtle.digest('SHA-256', await blob.arrayBuffer());
        const sha256 = [...new Uint8Array(digest)].map(b => b.toString(16).padStart(2, '0')).join('');
        const response = await fetch(url, {method:'POST', body:blob,
          headers:{'Content-Type':'application/octet-stream',
            'X-Word-Session':transport.session, 'X-Word-Bytes':String(blob.size), 'X-Word-Sha256':sha256}});
        if (!response.ok) throw new Error('exportUploadRejected');
        const receipt = await response.json();
        if (receipt.id !== id || receipt.bytes !== blob.size || receipt.sha256 !== sha256) throw new Error('exportUploadReceipt');
        send({type:'exportDone', id, session:transport.session, revision:exportedRevision, bytes:blob.size, sha256});
      } else {
        // Compatibility for standalone hosts predating the binary capability.
        // Native app always provides transport; no base64 on its bridge.
        const chunkSize = 36 * 1024;
        for (let offset = 0; offset < blob.size; offset += chunkSize) {
          const chunk = new Uint8Array(await blob.slice(offset, offset + chunkSize).arrayBuffer());
          let binary = '';
          for (let i = 0; i < chunk.length; i++) binary += String.fromCharCode(chunk[i]);
          send({type:'exportChunk', id, content:btoa(binary)});
          await new Promise(resolve => setTimeout(resolve, 0));
        }
        send({type:'exportDone', id, revision:exportedRevision});
      }
      send({type:'exportMetrics', id, revision:exportedRevision,
        jsExportMs, totalMs:performance.now()-started, bytes:blob.size});
    } catch (error) {
      send({ type: 'exportError', id, message: error?.message || String(error) });
    } finally {
      exporting = false;
      send({type:'exportSettled', ...activeExport});
      activeExport = null;
    }
  },
};
const mobileInput = installMobileInput({ root: document.getElementById('editor'),
  getEditor: () => editor, isReady: () => ready,
  onPageBreakUnavailable: () => send({ type: 'commandNotice', code: 'pageBreakUnavailable' }) });

try {
  reportStartup('fetch_started');
  const response = await fetch('./document.docx');
  if (!response.ok) throw new Error('The local document could not be loaded.');
  reportStartup('fetch_completed');
  const documentBlob = await response.blob();
  reportStartup('document_blob_ready');
  const file = new File([documentBlob], 'document.docx', {
    type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  });
  sourceFile = file;
  editor = new SuperDoc({
    selector: '#editor', toolbar: '#toolbar', document: file,
    documentMode: session.editable ? 'editing' : 'viewing', allowSelectionInViewMode: true, user: { name: 'User', email: 'local@document.invalid' },
    telemetry: { enabled: false }, rulers: false,
    zoom: { mode: 'fit-width' },
    onReady: () => {
      reportStartup('superdoc_ready');
      review.initialize();
      session.initialize(review.state().tracking);
      lastChangedDoc = getActive()?.state?.doc;
      ready = true;
      publishPageMetrics();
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
      reportStartup('editor_ready');
      send({ type: 'ready' });
      review.publish();
      scheduleDrawingLayout();
      sendSelectionState();
    },
    onEditorUpdate: changed,
    onCommentsUpdate: event => {
      // Synthetic threads mirror revisions already covered by editor updates.
      // Importing those threads or selecting them is not a document edit.
      if (event?.comment?.trackedChange || ['selected', 'pending', 'comments-list'].includes(event?.type)) {
        review.publish();
      } else {
        changed(true);
      }
    },
    onContentError: ({ error }) => fail(error),
    onException: ({ error }) => fail(error),
  });
  reportStartup('superdoc_constructed');
} catch (error) { fail(error); }
