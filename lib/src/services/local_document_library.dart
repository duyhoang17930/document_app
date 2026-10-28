import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/src/docx_file_store.dart';

import 'document_template_library.dart';

export 'document_template_library.dart';

final class LocalDocumentLibrary extends ChangeNotifier {
  LocalDocumentLibrary._() : _directory = null, _rootOverride = null {
    database = DocumentAppDatabase.defaults();
    repository = _NotifyingBatchFileRepository(
      DriftFileRepository(database),
      notifyListeners,
    );
  }

  /// An isolated library with the same in-memory index as the original root API.
  LocalDocumentLibrary({required Directory root})
    : _directory = null,
      _rootOverride = root {
    database = DocumentAppDatabase.memory();
    repository = _NotifyingBatchFileRepository(
      DriftFileRepository(database),
      notifyListeners,
    );
  }

  LocalDocumentLibrary.forDirectory({
    required Directory directory,
    required this.database,
  }) : _directory = directory,
       _rootOverride = null {
    repository = _NotifyingBatchFileRepository(
      DriftFileRepository(database),
      notifyListeners,
    );
  }

  final Directory? _directory;
  final Directory? _rootOverride;
  static final instance = LocalDocumentLibrary._();

  late final DocumentAppDatabase database;
  late final FileRepository repository;
  SandboxFileService? _fileService;
  File? _metadataFile;
  File? _templateUsageFile;
  File? _recentToolsFile;
  Future<void> _toolWrites = Future.value();
  bool _loaded = false;
  Future<SandboxFileService?>? _initializing;
  Future<void>? _maintenance;

  Future<SandboxFileService?> initialize() async {
    final service = await initializeForDisplay();
    await startMaintenance();
    return service;
  }

  /// Prepares storage paths and the database-backed library for UI reads.
  /// Recovery and sample setup continue through [maintenance].
  Future<SandboxFileService?> initializeForDisplay() {
    if (_loaded) return Future.value(_fileService);
    return _initializing ??= _initialize().whenComplete(
      () => _initializing = null,
    );
  }

  Future<SandboxFileService?> _initialize() async {
    try {
      final directory =
          _rootOverride ??
          _directory ??
          await getApplicationDocumentsDirectory();
      final root =
          _rootOverride ??
          Directory('${directory.path}${Platform.pathSeparator}documents');
      _fileService = SandboxFileService(root: root);
      _metadataFile = File(
        '${root.path}${Platform.pathSeparator}.document-app-metadata.json',
      );
      _templateUsageFile = File(
        '${root.path}${Platform.pathSeparator}.template-recent.json',
      );
      _recentToolsFile = File(
        '${root.path}${Platform.pathSeparator}.recent-tools.json',
      );
    } on Object {
      // Widget tests and unsupported platforms may not expose path_provider.
      return null;
    }
    _loaded = true;
    return _fileService;
  }

  /// Completes one-time recovery and sample setup after the library is ready
  /// for reads. Callers that need the fully reconciled library can await this.
  Future<void> get maintenance => _maintenance ?? Future.value();

  Future<void> startMaintenance() => _maintenance ??= _maintainLibrary();

  Future<void> _maintainLibrary() async {
    await _migrateLegacyMetadata();
    try {
      await _pruneMissingFiles();
    } on Object {
      // Recovery is best-effort; saved metadata remains available to the UI.
    }
    try {
      await _seedWelcomeFiles();
    } on Object {
      // A partially unavailable storage provider must not hide existing files.
    }
  }

  SandboxFileService? get fileService => _fileService;

  Future<List<String>> recentTools() async {
    await initializeForDisplay();
    final file = _recentToolsFile;
    try {
      if (file == null || !await file.exists()) return [];
      return (jsonDecode(await file.readAsString()) as List)
          .whereType<String>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> recordToolUse(String action) {
    return _toolWrites = _toolWrites.then((_) async {
      try {
        await _recordToolUse(action);
        notifyListeners();
      } catch (_) {
        // Usage history is optional and must not prevent a tool from opening.
      }
    });
  }

  Future<void> _recordToolUse(String action) async {
    final recent = await recentTools();
    final file = _recentToolsFile;
    if (file == null) return;
    await const AtomicFileWriter().write(
      file,
      utf8.encode(
        jsonEncode(
          [action, ...recent.where((v) => v != action)].take(8).toList(),
        ),
      ),
    );
  }

  /// Kept for existing call sites. Drift commits metadata on each operation.
  Future<void> persistMetadata() async {}

  Future<List<String>> recentTemplateIds() async {
    await initializeForDisplay();
    final file = _templateUsageFile;
    if (file == null || !await file.exists()) return const [];
    try {
      final value = jsonDecode(await file.readAsString());
      if (value is! List) return const [];
      return value.whereType<String>().toList(growable: false);
    } on Object {
      return const [];
    }
  }

  Future<void> recordTemplateUse(String templateId) async {
    await initialize();
    final file = _templateUsageFile;
    if (file == null) return;
    final recent = (await recentTemplateIds())
        .where((id) => id != templateId)
        .toList();
    recent.insert(0, templateId);
    final trimmed = recent.take(8).toList();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(trimmed), flush: true);
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
  }

  Future<void> markOpened(FileItem item) async {
    await repository.save(item.copyWith(lastOpenedAt: DateTime.now()));
    await persistMetadata();
  }

  Future<void> _migrateLegacyMetadata() async {
    final file = _metadataFile;
    if (file == null) return;
    try {
      await const AtomicFileWriter().recover(file, validate: _validateMetadata);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return;
      for (final raw in decoded.whereType<Map>()) {
        final path = raw['path'];
        final typeName = raw['type'];
        if (path is! String || typeName is! String) continue;
        if (!await _isLibraryPath(path, file.parent)) continue;
        final type = DocumentFileType.values.firstWhere(
          (value) => value.name == typeName,
          orElse: () => DocumentFileType.unknown,
        );
        final item = FileItem(
          id: raw['id'] as String? ?? path,
          name:
              raw['name'] as String? ?? path.split(Platform.pathSeparator).last,
          type: type,
          location: SandboxLocation(path),
          sizeBytes: raw['sizeBytes'] as int? ?? 0,
          modifiedAt:
              DateTime.tryParse(raw['modifiedAt'] as String? ?? '') ??
              DateTime.now(),
          lastOpenedAt: DateTime.tryParse(raw['lastOpenedAt'] as String? ?? ''),
          isFavorite: raw['isFavorite'] as bool? ?? false,
          folderId: raw['folderId'] as String?,
        );
        if (await repository.findById(item.id) != null) continue;
        if (type == DocumentFileType.docx) await _recoverDocx(item);
        try {
          await _fileService?.withExistingFile(item, (source) async {
            await repository.save(
              item.copyWith(location: SandboxLocation(source.path)),
            );
          });
        } on CoreFailure {
          // Unsafe or missing legacy paths are not registered as library files.
        }
      }
    } on Object {
      // A corrupt legacy metadata file must not block database access.
    }
  }

  static Future<void> _validateMetadata(File file) async {
    if (jsonDecode(await file.readAsString()) is! List) {
      throw const FormatException('Invalid document library metadata.');
    }
  }

  static Future<bool> _isLibraryPath(String path, Directory root) async {
    try {
      final source = File(path).absolute;
      if (await FileSystemEntity.type(source.path, followLinks: false) ==
          FileSystemEntityType.link) {
        return false;
      }
      final rootPath = await root.resolveSymbolicLinks();
      final parent = await source.parent.resolveSymbolicLinks();
      return parent == rootPath ||
          parent.startsWith('$rootPath${Platform.pathSeparator}');
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _recoverDocx(FileItem item) async {
    final files = _fileService;
    if (files == null) return;
    try {
      await files.withValidatedFilePath(
        item,
        (source) => const DocxFileStore().recover(Uri.file(source.path)),
      );
    } catch (_) {
      // Retain artifacts and let the editor report an unrecoverable source.
    }
  }

  Future<void> _pruneMissingFiles() async {
    final files = _fileService;
    if (files == null) return;
    for (final item in await repository.list()) {
      final location = item.location;
      if (location is SandboxLocation &&
          item.type == DocumentFileType.docx &&
          _metadataFile != null &&
          await _isLibraryPath(location.path, _metadataFile!.parent)) {
        await _recoverDocx(item);
      }
      try {
        await files.withExistingFile(item, (_) async {});
      } on NotFoundFailure {
        await repository.delete(item.id);
      } on PermissionFailure {
        // Keep metadata for an inaccessible path without probing it directly.
      }
    }
  }

  Future<void> _seedWelcomeFiles() async {
    final service = _fileService;
    if (service == null) return;
    final marker = File(
      '${_metadataFile!.parent.path}${Platform.pathSeparator}.welcome-initialized',
    );
    if (await marker.exists()) return;
    // Include deleted records so upgrading an intentionally empty library does
    // not restore samples. Serialize initialization to avoid duplicate imports.
    final existing = await (database.select(
      database.documentEntries,
    )..limit(1)).get();
    if (existing.isNotEmpty) {
      await const AtomicFileWriter().write(marker, [1]);
      return;
    }
    final welcome = <(String, List<int>)>[
      (
        'Welcome Word Document.docx',
        LocalDocumentFactory.docx(text: 'Welcome to DocumentApp'),
      ),
      ('Welcome Spreadsheet.xlsx', LocalDocumentFactory.xlsx()),
      (
        'Welcome Presentation.pptx',
        LocalDocumentFactory.pptx(text: 'Welcome to DocumentApp'),
      ),
      ('Welcome PDF Document.pdf', await _welcomePdf()),
    ];
    for (final entry in welcome) {
      final item = await service.importBytes(bytes: entry.$2, name: entry.$1);
      await repository.save(item);
    }
    await persistMetadata();
    await const AtomicFileWriter().write(marker, [1]);
  }

  Future<Uint8List> _welcomePdf() async {
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Center(
          child: pw.Text(
            'Welcome to DocumentApp',
            style: pw.TextStyle(fontSize: 24),
          ),
        ),
      ),
    );
    return document.save();
  }
}

/// Adds one app-level change signal to the repository used by the local
/// library. The core repository remains framework-agnostic; only the app
/// library needs to notify mounted screens after a durable mutation.
class _NotifyingFileRepository implements FileRepository {
  _NotifyingFileRepository(this._delegate, this._onChanged);

  final FileRepository _delegate;
  final VoidCallback _onChanged;

  @override
  Future<List<FileItem>> list({
    String? query,
    DocumentFileType? type,
    String? folderId,
    bool favoritesOnly = false,
  }) {
    return _delegate.list(
      query: query,
      type: type,
      folderId: folderId,
      favoritesOnly: favoritesOnly,
    );
  }

  @override
  Future<FileItem?> findById(String id) => _delegate.findById(id);

  @override
  Future<void> save(FileItem item) async {
    await _delegate.save(item);
    _onChanged();
  }

  @override
  Future<void> delete(String id) async {
    await _delegate.delete(id);
    _onChanged();
  }
}

final class _NotifyingBatchFileRepository extends _NotifyingFileRepository
    implements BatchFileRepository {
  _NotifyingBatchFileRepository(super._delegate, super._onChanged);

  @override
  Future<void> saveBatch(List<FileItem> items) async {
    if (items.isEmpty) return;
    await (_delegate as BatchFileRepository).saveBatch(items);
    _onChanged();
  }

  @override
  Future<void> discardBatch(List<String> ids) async {
    if (ids.isEmpty) return;
    await (_delegate as BatchFileRepository).discardBatch(ids);
    _onChanged();
  }
}
