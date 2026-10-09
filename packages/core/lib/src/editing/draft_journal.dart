class DraftJournalEntry {
  const DraftJournalEntry({
    required this.id,
    required this.documentId,
    required this.description,
    required this.createdAt,
    this.payload = const <String, Object?>{},
  });

  final String id;
  final String documentId;
  final String description;
  final DateTime createdAt;
  final Map<String, Object?> payload;
}

abstract interface class DraftJournal {
  Future<void> append(DraftJournalEntry entry);

  Future<List<DraftJournalEntry>> entriesFor(String documentId);

  Future<void> clear(String documentId);
}

final class InMemoryDraftJournal implements DraftJournal {
  final List<DraftJournalEntry> _entries = <DraftJournalEntry>[];

  @override
  Future<void> append(DraftJournalEntry entry) async => _entries.add(entry);

  @override
  Future<List<DraftJournalEntry>> entriesFor(String documentId) async {
    return _entries
        .where((entry) => entry.documentId == documentId)
        .toList(growable: false);
  }

  @override
  Future<void> clear(String documentId) async {
    _entries.removeWhere((entry) => entry.documentId == documentId);
  }
}
