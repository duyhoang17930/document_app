part of 'document_editor_page.dart';

extension _WordEditorReview on _DocumentEditorPageState {
  WordReviewState get _review {
    final web = _offlineWord;
    if (web != null) return web.reviewState;
    final doc = _wordDocument;
    if (doc == null) return const WordReviewState();
    final key = (
      doc,
      doc.package.revision,
      doc.reviewAuthor,
      doc.showReviewChanges,
      doc.activeChangeId,
      doc.activeCommentId,
    );
    if (_reviewCacheKey != key) {
      _reviewCacheKey = key;
      _reviewCache = doc.reviewState;
    }
    return _reviewCache!;
  }

  Future<void> _runReview(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    if (!_canMutateWord ||
        _wordMediaBusy ||
        _capturingWord ||
        _saving ||
        _loading) {
      return;
    }
    _setReviewBusy(true);
    try {
      final web = _offlineWord;
      if (web != null) {
        if (!await web.reviewAction(action, payload)) {
          if (action == 'acceptAll' || action == 'rejectAll') {
            throw UnsupportedError('reviewUnsupported');
          }
          throw StateError('reviewSelection');
        }
      } else {
        final document = _wordDocument;
        if (document == null) return;
        switch (action) {
          case 'tracking':
            _editWordStructure(
              () => document.setTrackChanges(payload['enabled'] as bool),
            );
          case 'showChanges':
            document.showReviewChanges = payload['enabled'] as bool;
          case 'author':
            document.reviewAuthor = payload['name'] as String;
          case 'comment':
            _editWordStructure(
              () => document.addReviewComment(payload['text'] as String),
            );
          case 'accept':
          case 'reject':
            _editWordStructure(
              () => document.decideChange(
                payload['id'] as String,
                accept: action == 'accept',
              ),
            );
          case 'acceptAll':
          case 'rejectAll':
            _editWordStructure(
              () => document.decideAllChanges(accept: action == 'acceptAll'),
            );
          case 'editComment':
            _editWordStructure(
              () => document.editReviewComment(
                payload['id'] as String,
                payload['text'] as String,
              ),
            );
          case 'deleteComment':
            _editWordStructure(
              () => document.deleteReviewComment(payload['id'] as String),
            );
          case 'selectChange':
            document.selectReviewChange(payload['id'] as String);
          case 'selectComment':
            document.activeChangeId = null;
            document.selectReviewComment(payload['id'] as String);
        }
        _refreshViewer();
        if (action == 'selectComment' || action == 'selectChange') {
          await _wordSurfaceKey.currentState?.revealReviewSelection();
        }
      }
    } on UnsupportedError {
      if (mounted) _showCapability(reviewStrings(context).reviewUnsupported);
    } catch (_) {
      if (mounted) _showCapability(reviewStrings(context).reviewFailed);
    } finally {
      _setReviewBusy(false);
    }
  }

  void _decideReview(bool accept) {
    final id = _review.activeChangeId;
    if (id == null) {
      _showCapability(reviewStrings(context).reviewSelectChange);
      return;
    }
    unawaited(_runReview(accept ? 'accept' : 'reject', {'id': id}));
  }

  void _navigateChange(int direction) {
    final entries = _review.changes;
    if (entries.isEmpty) return;
    final index = entries.indexWhere((e) => e.id == _review.activeChangeId);
    final next = index < 0
        ? (direction > 0 ? 0 : entries.length - 1)
        : (index + direction) % entries.length;
    unawaited(_runReview('selectChange', {'id': entries[next].id}));
  }

  Future<void> _editReviewComment(String id) async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final entry = _review.comments.where((c) => c.id == id).firstOrNull;
    if (entry == null) return;
    final strings = reviewStrings(context);
    final text = await TextInputDialog.show(
      context,
      title: strings.reviewEditComment,
      initialText: entry.text,
      hintText: strings.reviewCommentHint,
      confirmLabel: strings.reviewSave,
      maxLines: 4,
    );
    if (!mounted ||
        !_canMutateWord ||
        epoch != _wordModeEpoch ||
        text == null ||
        text.trim() == entry.text.trim()) {
      return;
    }
    await _runReview('editComment', {'id': id, 'text': text});
  }

  void _navigateComment(int direction) {
    final comments = _review.comments;
    if (comments.isEmpty) {
      _showCapability(reviewStrings(context).reviewNoComments);
      return;
    }
    final index = comments.indexWhere((c) => c.id == _review.activeCommentId);
    final next = index < 0
        ? (direction > 0 ? 0 : comments.length - 1)
        : (index + direction) % comments.length;
    unawaited(_runReview('selectComment', {'id': comments[next].id}));
  }

  Future<void> _handleAddComment() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    if (!_canMutateWord ||
        _wordMediaBusy ||
        _capturingWord ||
        _saving ||
        _loading) {
      return;
    }
    await _offlineWord?.preserveSelection();
    try {
      if (!mounted) return;
      final strings = reviewStrings(context);
      final comment = await TextInputDialog.show(
        context,
        title: strings.reviewAddComment,
        hintText: strings.reviewCommentHint,
        confirmLabel: strings.reviewSave,
        maxLines: 4,
      );
      if (!mounted ||
          !_canMutateWord ||
          epoch != _wordModeEpoch ||
          comment == null ||
          comment.trim().isEmpty) {
        return;
      }
      if (comment.length > 20000) {
        _showCapability(strings.reviewFailed);
        return;
      }
      await _runReview('comment', {'text': comment});
    } finally {
      _offlineWord?.clearPreservedSelection();
    }
  }

  Future<void> _handleAuthorInfo() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final strings = reviewStrings(context);
    final name = await TextInputDialog.show(
      context,
      title: strings.reviewAuthorTitle,
      initialText: _review.author,
      hintText: strings.reviewAuthorHint,
      confirmLabel: strings.reviewSave,
    );
    if (!mounted ||
        !_canMutateWord ||
        epoch != _wordModeEpoch ||
        name == null) {
      return;
    }
    if (name.trim().isEmpty || name.length > 120) {
      _showCapability(strings.reviewNameRequired);
      return;
    }
    try {
      await widget.reviewIdentity.save(name.trim());
      if (!mounted || !_canMutateWord || epoch != _wordModeEpoch) return;
      await _runReview('author', {'name': name.trim()});
    } catch (_) {
      if (mounted) _showCapability(strings.reviewIdentityFailed);
    }
  }
}
