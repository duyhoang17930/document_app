class WordAutosaveConfig {
  const WordAutosaveConfig({
    this.debounce = const Duration(seconds: 2),
    this.maxWait = const Duration(seconds: 15),
    this.retry = const Duration(seconds: 3),
  });
  final Duration debounce, maxWait, retry;
}

abstract interface class WordSaveSnapshot {
  int get revision;
}

enum WordDraftStatus { idle, saving, saved, failed }
