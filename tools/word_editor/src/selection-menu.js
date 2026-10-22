// The presentation surface paints text outside the hidden contenteditable.
// Keep selection in the editor model and use its hit testing for touch handles.
export function installSelectionMenu({ root, getEditor, getActive, canEdit, send, command }) {
  const vi = new URLSearchParams(location.search).get('lang') === 'vi';
  const labels = vi
    ? { cut: 'Cắt', copy: 'Sao chép', paste: 'Dán', delete: 'Xóa', format: 'Định dạng', clear: 'Xóa định dạng' }
    : { cut: 'Cut', copy: 'Copy', paste: 'Paste', delete: 'Delete', format: 'Format', clear: 'Clear Formatting' };
  const menu = document.createElement('div');
  menu.className = 'word-selection-menu';
  menu.dataset.editorUiSurface = 'selection';
  menu.setAttribute('role', 'toolbar');
  menu.setAttribute('aria-label', vi ? 'Chỉnh sửa văn bản đã chọn' : 'Edit selected text');
  menu.hidden = true;
  document.body.append(menu);
  const handles = ['start', 'end'].map(edge => {
    const node = document.createElement('button');
    node.type = 'button';
    node.className = `word-selection-handle word-selection-handle--${edge}`;
    node.dataset.editorUiSurface = 'selection';
    node.dataset.edge = edge;
    node.setAttribute('aria-label', vi ? (edge === 'start' ? 'Đầu vùng chọn' : 'Cuối vùng chọn') : `${edge} of selection`);
    node.hidden = true;
    document.body.append(node);
    return node;
  });
  let formatting = false, suppressed = null, lastSelection = '', frame = 0, press = null, drag = null;
  let pointerSelecting = false, touch = matchMedia('(pointer: coarse)').matches;
  let requestId = 0;
  const pending = new Map();
  const boundEditors = new WeakSet();
  const presentation = () => getEditor()?.activeEditor?.presentationEditor;
  const signature = () => {
    const selection = getActive()?.state?.selection;
    return selection ? `${selection.from}:${selection.to}` : '';
  };
  const consume = event => { event.preventDefault(); event.stopImmediatePropagation(); };
  const hide = () => { menu.hidden = true; for (const node of handles) node.hidden = true; };
  const dismiss = () => { suppressed = signature(); formatting = false; populate(); hide(); };
  function coords(position) {
    // Live DOM avoids recycled-page coordinate caches after scrolling.
    const runs = root.querySelectorAll('.superdoc-text-run[data-pm-start][data-pm-end]');
    for (const run of runs) {
      if (Number(run.dataset.pmStart) > position || Number(run.dataset.pmEnd) < position) continue;
      if (run.closest('.superdoc-page-header, .superdoc-page-footer')) continue;
      let offset = Math.max(0, position - Number(run.dataset.pmStart));
      const walker = document.createTreeWalker(run, NodeFilter.SHOW_TEXT);
      let text;
      while ((text = walker.nextNode())) {
        if (offset <= text.length) {
          const range = document.createRange();
          range.setStart(text, offset); range.collapse(true);
          const rect = range.getBoundingClientRect();
          if (rect.height > 0) return rect;
          break;
        }
        offset -= text.length;
      }
    }
    try { return presentation()?.coordsAtPos(position) ?? getActive()?.view.coordsAtPos(position); }
    catch { return null; }
  }
  function button(action, label, handler) {
    const node = document.createElement('button');
    node.type = 'button'; node.dataset.action = action; node.textContent = label;
    node.addEventListener('pointerdown', consume);
    node.addEventListener('click', event => { consume(event); if (canEdit()) handler(); });
    menu.append(node);
  }
  function populate() {
    menu.replaceChildren();
    if (formatting) {
      for (const [id, label] of [['toggleBold', 'B'], ['toggleItalic', 'I'], ['toggleUnderline', 'U'], ['clearFormatting', labels.clear]]) {
        button(id, label, () => { command(id); dismiss(); });
      }
    } else {
      for (const action of ['cut', 'copy', 'paste']) button(action, labels[action], () => clipboard(action));
      button('delete', labels.delete, () => { command('deleteSelection'); dismiss(); });
      button('format', labels.format, () => { formatting = true; populate(); update(); });
    }
  }
  populate();
  function update() {
    const activeEditor = getActive();
    if (activeEditor?.on && !boundEditors.has(activeEditor)) {
      boundEditors.add(activeEditor);
      activeEditor.on('selectionUpdate', update);
    }
    const key = signature();
    if (key !== lastSelection) {
      suppressed = null; lastSelection = key;
      if (formatting) { formatting = false; populate(); }
    }
    if (frame) return;
    frame = requestAnimationFrame(() => {
      frame = 0;
      const active = getActive(), selection = active?.state?.selection;
      if (!canEdit() || !selection || selection.empty ||
          !active.state.doc.textBetween(selection.from, selection.to, '\n') || pointerSelecting ||
          suppressed === signature()) { hide(); return; }
      const start = coords(selection.from), end = coords(selection.to);
      const viewport = window.visualViewport;
      const top = viewport?.offsetTop ?? 0, bottom = top + (viewport?.height ?? innerHeight);
      if (!start || !end || Math.max(start.top, end.top) < top || Math.min(start.bottom, end.bottom) > bottom) {
        hide(); return;
      }
      menu.hidden = Boolean(drag);
      if (!menu.hidden) {
        const width = menu.getBoundingClientRect().width;
        const left = Math.max(8, Math.min(innerWidth - width - 8, (start.left + end.left) / 2 - width / 2));
        let y = Math.min(start.top, end.top) - menu.offsetHeight - 12;
        const below = y < top + 8;
        if (below) y = Math.max(start.bottom, end.bottom) + 12;
        y = Math.max(top + 8, Math.min(bottom - menu.offsetHeight - 8, y));
        menu.style.left = `${left}px`; menu.style.top = `${y}px`;
        menu.style.setProperty('--arrow-left', `${Math.max(12, Math.min(width - 12, (start.left + end.left) / 2 - left))}px`);
        menu.dataset.below = String(below);
      }
      handles.forEach((node, i) => {
        const rect = i ? end : start;
        node.hidden = !touch || rect.top < top || rect.bottom > bottom;
        node.style.left = `${rect.left}px`;
        node.style.top = `${i ? rect.bottom : rect.top}px`;
        node.style.setProperty('--line-height', `${rect.height ?? rect.bottom - rect.top}px`);
      });
    });
  }
  function setSelection(from, to) {
    getActive()?.commands.setTextSelection({ from: Math.min(from, to), to: Math.max(from, to) });
    suppressed = null;
    update();
  }
  function snap(position) {
    const active = getActive();
    const resolved = active.state.doc.resolve(position);
    if (!resolved.parent.inlineContent) return position;
    const text = resolved.parent.textContent, local = resolved.parentOffset;
    const points = typeof Intl.Segmenter === 'function'
      ? [...new Intl.Segmenter(undefined, { granularity: 'grapheme' }).segment(text)].map(s => s.index)
      : Array.from(text).reduce((a, c) => [...a, a.at(-1) + c.length], [0]);
    points.push(text.length);
    const closest = points.reduce((best, n) => Math.abs(n - local) < Math.abs(best - local) ? n : best, 0);
    return resolved.start() + closest;
  }
  function wordAt(position) {
    const resolved = getActive().state.doc.resolve(position);
    if (!resolved.parent.inlineContent) return;
    const text = resolved.parent.textContent, at = Math.min(resolved.parentOffset, text.length - 1);
    if (at < 0) return;
    const segments = typeof Intl.Segmenter === 'function'
      ? [...new Intl.Segmenter(undefined, { granularity: 'word' }).segment(text)]
      : [...text.matchAll(/\S+|\s+/gu)].map(m => ({ index: m.index, segment: m[0] }));
    const word = segments.find(s => s.index <= at && s.index + s.segment.length > at);
    if (word) setSelection(resolved.start() + word.index, resolved.start() + word.index + word.segment.length);
  }
  function hit(x, y) {
    return presentation()?.posAtCoords({ clientX: x, clientY: y })?.pos ?? getActive()?.view.posAtCoords({ left: x, top: y })?.pos;
  }
  function down(event) {
    if (event.target.closest?.('[data-editor-ui-surface="selection"]')) return;
    if (!canEdit() || !root.contains(event.target)) { dismiss(); return; }
    suppressed = null; formatting = false; populate();
    pointerSelecting = true; hide();
    if (event.pointerType !== 'touch' || !event.isPrimary) return;
    touch = true;
    clearTimeout(press?.timer);
    press = { id: event.pointerId, x: event.clientX, y: event.clientY, selected: false };
    press.timer = setTimeout(() => {
      if (!press || !canEdit()) return;
      const position = hit(press.x, press.y);
      if (position == null) return;
      // End the engine's pointer drag before selecting a word on a long press.
      event.target.dispatchEvent(new PointerEvent('pointerup', { bubbles: true,
        pointerId: press.id, pointerType: 'touch', isPrimary: true,
        clientX: press.x, clientY: press.y, button: 0 }));
      pointerSelecting = false;
      wordAt(position);
      getActive()?.view.focus();
      press = null;
    }, 420);
  }
  function move(event) {
    if (drag?.id === event.pointerId) {
      consume(event);
      // Pointer is on the circular grip; hit test at the text endpoint instead.
      const position = hit(event.clientX, event.clientY + drag.dy);
      if (position != null) {
        const at = snap(position);
        if (drag.edge === 'start' && at < drag.fixed) setSelection(at, drag.fixed);
        if (drag.edge === 'end' && at > drag.fixed) setSelection(drag.fixed, at);
      }
    }
    if (press?.id === event.pointerId && Math.hypot(event.clientX - press.x, event.clientY - press.y) > 8) {
      clearTimeout(press.timer); press = null;
    }
  }
  function up(event) {
    if (press?.id === event.pointerId) { clearTimeout(press.timer); press = null; }
    if (drag?.id === event.pointerId) { consume(event); drag = null; }
    pointerSelecting = false;
    // Let the engine finish its pointerup selection first.
    setTimeout(update, 0);
  }
  for (const node of handles) node.addEventListener('pointerdown', event => {
    if (!canEdit()) return;
    consume(event);
    const selection = getActive().state.selection, rect = coords(node.dataset.edge === 'start' ? selection.from : selection.to);
    if (!rect) return;
    drag = { id: event.pointerId, edge: node.dataset.edge,
      fixed: node.dataset.edge === 'start' ? selection.to : selection.from,
      dy: (rect.top + rect.bottom) / 2 - event.clientY };
    node.setPointerCapture(event.pointerId);
    update();
  });
  function clipboard(action) {
    const active = getActive(), selection = active?.state.selection;
    if (!canEdit() || !selection || active.view.composing) return;
    const id = ++requestId;
    pending.set(id, { action, active, doc: active.state.doc, selection });
    const text = active.state.doc.textBetween(selection.from, selection.to, '\n');
    send({ type: 'selectionClipboard', id, action, text });
  }
  function completeClipboard(id, text, success) {
    const saved = pending.get(id); pending.delete(id);
    if (!success || !saved || !canEdit() || getActive() !== saved.active ||
        saved.active.state.doc !== saved.doc || !saved.active.state.selection.eq(saved.selection)) return;
    if (saved.action === 'cut') command('deleteSelection');
    if (saved.action === 'paste' && typeof text === 'string' && text.length) command('paste', text);
    dismiss();
  }
  function context(event) {
    const active = getActive(), selection = active?.state.selection;
    const textSelected = selection && !selection.empty && active.state.doc.textBetween(selection.from, selection.to, '\n');
    if (canEdit() && root.contains(event.target) &&
        (textSelected || event.target.closest?.('.superdoc-text-run'))) {
      consume(event);
      pointerSelecting = false; suppressed = null;
      if (getActive()?.state.selection.empty) {
        const position = hit(event.clientX, event.clientY);
        if (position != null) wordAt(position);
      }
      update();
    }
  }
  document.addEventListener('pointerdown', down, true);
  document.addEventListener('pointermove', move, true);
  document.addEventListener('pointerup', up, true);
  document.addEventListener('pointercancel', up, true);
  document.addEventListener('contextmenu', context, true);
  document.addEventListener('scroll', update, true);
  window.addEventListener('resize', update);
  window.visualViewport?.addEventListener('resize', update);
  window.visualViewport?.addEventListener('scroll', update);
  // Mode transitions can happen without a browser selectionchange.
  new MutationObserver(update).observe(document.body, { attributes: true, attributeFilter: ['data-word-editing'] });
  return { update, completeClipboard, dismiss };
}
