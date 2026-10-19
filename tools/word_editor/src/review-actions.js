// All document mutations use SuperDoc's review/comment transactions so they
// participate in its history and DOCX exporter. No review text is logged.
export function createReview({ getEditor, getActive, send, changed }) {
  let tracking = new URLSearchParams(window.location.search).get('tracking') === '1';
  let showChanges = true;
  let markupMode = 'review';
  let author = new URLSearchParams(window.location.search).get('author') || 'User';
  let activeCommentId = null;
  let activeChangeId = null;
  const list = (api, query = {}) => {
    const items = [];
    for (let offset = 0; ; offset += 100) {
      const result = api.list({ ...query, limit: 100, offset });
      items.push(...result.items);
      if (items.length >= result.total || result.items.length === 0) return items;
    }
  };
  const encodeComment = text => {
    const encoded = text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    return `<p>${encoded.split('\n').join('</p><p>')}</p>`;
  };
  function state() {
    const active = getActive();
    const changes = active?.doc?.trackChanges ? list(active.doc.trackChanges, { in: 'all' }).map(c => ({
      id: c.id, kind: c.type, author: c.author || '', date: c.date || '',
      story: c.storyLocator || c.address?.story,
      text: c.excerpt || c.insertedText || c.deletedText || c.formattingDeltaSummary || '',
    })) : [];
    const comments = active?.doc?.comments ? list(active.doc.comments, { includeResolved: true })
      .filter(c => !c.parentCommentId && !c.trackedChange)
      .map(c => {
        const stored = getEditor().getComment(c.id);
        const html = typeof stored?.commentText === 'string' ? stored.commentText : '';
        // The discovery API flattens line breaks to spaces; the stored HTML
        // retains them, including after importing comments from Word.
        const body = new DOMParser().parseFromString(html.replace(/<br\s*\/?>/gi, '\n'), 'text/html').body;
        const paragraphs = [...body.querySelectorAll('p')];
        const text = html ? (paragraphs.length ? paragraphs.map(p => p.textContent || '').join('\n') : body.textContent || '') : c.text || '';
        return { id: c.id, kind: 'comment', author: c.creatorName || stored?.creatorName || '', text,
          anchorText: c.anchoredText || '',
          date: c.createdTime ? new Date(c.createdTime).toISOString() : '' };
      }) : [];
    if (!comments.some(c => c.id === activeCommentId)) activeCommentId = null;
    if (!changes.some(c => c.id === activeChangeId)) activeChangeId = null;
    return { tracking, showChanges, markupMode, author, activeCommentId, activeChangeId, changes, comments };
  }
  function publish() {
    try { send({ type: 'reviewState', state: state() }); }
    catch (_) { /* State is refreshed again after the current transaction. */ }
  }
  function setAuthor(value) {
    if (typeof value !== 'string' || !value.trim() || value.length > 120) throw new Error('reviewAuthor');
    author = value.trim();
    const sd = getEditor();
    sd.user = { ...sd.user, name: author };
    getActive().setOptions({ user: { ...getActive().options.user, name: author } });
  }
  async function run(action, payload = {}) {
    const sd = getEditor(), active = getActive();
    if (!active) throw new Error('reviewSelection');
    switch (action) {
      case 'refresh': break;
      case 'tracking':
        tracking = Boolean(payload.enabled);
        sd.setDocumentMode(tracking ? 'suggesting' : 'editing');
        if (tracking) active.commands.enableTrackChanges();
        else active.commands.disableTrackChanges();
        // The preference is persisted by the native export pipeline too.
        changed();
        break;
      case 'showChanges':
        showChanges = Boolean(payload.enabled);
        markupMode = showChanges ? 'review' : 'final';
        sd.setTrackedChangesPreferences({ mode: markupMode, enabled: true });
        break;
      case 'markupMode':
        if (!['review', 'final', 'original'].includes(payload.mode)) throw new Error('reviewSelection');
        markupMode = payload.mode;
        showChanges = markupMode !== 'final';
        sd.setTrackedChangesPreferences({ mode: markupMode, enabled: true });
        break;
      case 'author': setAuthor(payload.name); break;
      case 'accept':
      case 'reject': {
        const id = payload.id || activeChangeId;
        if (!id) throw new Error('reviewSelection');
        const entry = state().changes.find(c => c.id === id);
        if (!entry) throw new Error('reviewSelection');
        const result = active.doc.trackChanges.decide({ decision: action, target: { kind: 'id', id, story: entry.story } });
        if (result.success !== true) throw new Error('reviewSelection');
        activeChangeId = null;
        break;
      }
      case 'acceptAll':
      case 'rejectAll': {
        // Explicitly include every editing story; a body-only loop would claim
        // completion while leaving headers/footnotes pending.
        const result = active.doc.trackChanges.decide({
          decision: action === 'acceptAll' ? 'accept' : 'reject',
          target: { kind: 'all', story: 'all' },
        });
        if (result.success !== true || list(active.doc.trackChanges, { in: 'all' }).length !== 0) throw new Error('reviewUnsupported');
        activeChangeId = null;
        break;
      }
      case 'editComment': {
        const text = payload.text?.trim();
        if (!text || text.length > 20000) throw new Error('reviewSelection');
        if (!state().comments.some(c => c.id === payload.id)) throw new Error('reviewSelection');
        const result = active.doc.comments.patch({ commentId: payload.id, text: encodeComment(text) });
        if (result.success !== true) throw new Error('reviewSelection');
        break;
      }
      case 'deleteComment': {
        if (!state().comments.some(c => c.id === payload.id)) throw new Error('reviewSelection');
        const result = active.doc.comments.delete({ commentId: payload.id });
        if (result.success !== true) throw new Error('reviewSelection');
        activeCommentId = null;
        break;
      }
      case 'selectChange':
        if (!state().changes.some(c => c.id === payload.id)) throw new Error('reviewSelection');
        activeChangeId = payload.id;
        activeCommentId = null;
        if (!await sd.navigateTo(active.doc.trackChanges.get({ id: payload.id, story: state().changes.find(c => c.id === payload.id)?.story }).address)) throw new Error('reviewSelection');
        break;
      case 'comment': {
        const text = payload.text?.trim();
        if (!text || text.length > 20000) throw new Error('reviewSelection');
        // This version's comment exporter consumes HTML. Encode plain input
        // before giving it to the command so literal <...> survives export.
        const content = encodeComment(text);
        if (!active.commands.addComment({ content, author, authorEmail: 'local@document.invalid' })) throw new Error('reviewSelection');
        activeCommentId = state().comments.at(-1)?.id ?? null;
        break;
      }
      case 'selectComment': {
        if (!state().comments.some(c => c.id === payload.id)) throw new Error('reviewSelection');
        activeCommentId = payload.id;
        activeChangeId = null;
        active.commands.setActiveComment({ commentId: payload.id });
        if (!await sd.navigateTo(active.doc.comments.get({commentId:payload.id}).address)) throw new Error('reviewSelection');
        break;
      }
      default: throw new Error('reviewSelection');
    }
    publish();
    return true;
  }
  function initialize() {
    setAuthor(author);
    if (tracking) {
      getEditor().setDocumentMode('suggesting');
      getActive().commands.enableTrackChanges();
    }
    publish();
  }
  return { run, publish, state, initialize };
}
