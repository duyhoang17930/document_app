import 'dart:async';

class WordPdfCancelled implements Exception {
  const WordPdfCancelled();
}

/// Cancellation belongs to the conversion, never to the open document session.
class WordPdfCancellation {
  final _done = Completer<void>();
  final _listeners = <void Function()>[];
  bool get isCancelled => _done.isCompleted;
  Future<void> get whenCancelled => _done.future;
  void check() {
    if (isCancelled) throw const WordPdfCancelled();
  }

  void Function() listen(void Function() action) {
    if (isCancelled) {
      action();
      return () {};
    }
    _listeners.add(action);
    return () => _listeners.remove(action);
  }

  void cancel() {
    if (isCancelled) return;
    _done.complete();
    for (final action in List.of(_listeners)) {
      action();
    }
    _listeners.clear();
  }
}
