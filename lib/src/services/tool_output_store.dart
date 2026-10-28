import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:document_app/core/document_app_core.dart';

import 'local_document_library.dart';
import 'tool_file_picker.dart';

final Expando<Expando<_ToolOutputSaveState>> _saveStatesByStore =
    Expando<Expando<_ToolOutputSaveState>>('tool output store save states');

final class ToolOutputPart {
  const ToolOutputPart({
    required this.name,
    required this.type,
    required this.bytes,
    this.previewPassword,
  }) : assert(bytes != null),
       stagedFile = null;

  const ToolOutputPart.staged({
    required this.name,
    required this.type,
    required this.stagedFile,
    this.previewPassword,
  }) : assert(type == DocumentFileType.image),
       bytes = null;

  final String name;
  final DocumentFileType type;
  final Uint8List? bytes;
  final File? stagedFile;

  /// Used only while previewing; never persisted with the output file.
  final String? previewPassword;

  Future<Uint8List> readBytes() async {
    final memory = bytes;
    if (memory != null) return memory;
    final file = stagedFile;
    if (file == null || !await file.exists()) {
      throw const FormatException('The staged output is unavailable.');
    }
    return file.readAsBytes();
  }

  Future<int> lengthInBytes() async {
    final memory = bytes;
    if (memory != null) return memory.lengthInBytes;
    final file = stagedFile;
    if (file == null || !await file.exists()) return 0;
    return file.length();
  }
}

final class ToolOutputDraft {
  ToolOutputDraft({
    required ToolOutputPart primary,
    List<ToolOutputPart> more = const [],
    this.conversion = false,
    Future<void> Function()? cleanup,
  }) : parts = List.unmodifiable([primary, ...more]),
       _cleanup = cleanup;

  final List<ToolOutputPart> parts;
  final bool conversion;
  Future<void> Function()? _cleanup;

  ToolOutputPart get primary => parts.first;

  Future<void> dispose() async {
    final cleanup = _cleanup;
    if (cleanup == null) return;
    _cleanup = null;
    await cleanup();
  }
}

final class ResolvedToolOutput {
  const ResolvedToolOutput({required this.item, required this.bytes});

  final FileItem item;
  final Uint8List bytes;
}

final class ToolOutputSaveCancelled implements Exception {
  const ToolOutputSaveCancelled();

  @override
  String toString() => 'Tool output save was cancelled.';
}

/// Indicates that the original batch save failed and at least one owned
/// artifact could not be rolled back safely.
final class ToolOutputBatchSaveException implements Exception {
  const ToolOutputBatchSaveException({
    required this.cause,
    required this.cleanupErrors,
  });

  final Object cause;
  final List<Object> cleanupErrors;

  @override
  String toString() =>
      'Tool output batch save failed: $cause; '
      '${cleanupErrors.length} rollback operation(s) also failed.';
}

final class _ToolOutputSaveState {
  Future<List<FileItem>>? pending;
  List<FileItem>? completed;
}

/// Persists generated outputs as unique app-owned files and registers every
/// file in the durable repository. Source files are never used as targets.
/// Idempotency is scoped to this immutable store instance and parts-list
/// identity; separate stores always own independent save operations.
final class LocalToolOutputStore {
  const LocalToolOutputStore({
    this.fileService,
    this.repository,
    this.persistMetadata,
    this.changes,
  });

  final FileService? fileService;
  final FileRepository? repository;
  final Future<void> Function()? persistMetadata;
  final Listenable? changes;

  Listenable? get changeListenable =>
      changes ??
      (fileService == null || repository == null || persistMetadata == null
          ? LocalDocumentLibrary.instance
          : null);

  /// Resolves a previously saved output by stable repository identity and
  /// reads the current bytes through the app's path-validating file service.
  Future<ResolvedToolOutput> resolveSaved(FileItem identity) async {
    final library =
        fileService == null || repository == null || persistMetadata == null
        ? LocalDocumentLibrary.instance
        : null;
    final service = fileService ?? await library!.initialize();
    if (service == null) throw StateError('Local storage is unavailable.');
    final targetRepository = repository ?? library!.repository;
    final current = await targetRepository.findById(identity.id);
    if (current == null) throw NotFoundFailure(identity.name);
    final bytes = await service.read(current);
    return ResolvedToolOutput(item: current, bytes: Uint8List.fromList(bytes));
  }

  Future<List<FileItem>> save(
    List<ToolOutputPart> parts, {
    bool Function()? isCancelled,
  }) {
    if (parts.isEmpty) {
      return Future.error(const FormatException('No output was produced.'));
    }
    // Expando keeps state weakly attached to both the store and draft parts,
    // so cached results cannot be reused by a different storage target and do
    // not keep otherwise-unused stores or drafts alive.
    final statesByParts = _saveStatesByStore[this] ??=
        Expando<_ToolOutputSaveState>('tool output draft save state');
    final state = statesByParts[parts] ??= _ToolOutputSaveState();
    final completed = state.completed;
    if (completed != null) return Future.value(completed);
    final pending = state.pending;
    if (pending != null) return pending;

    final operation = _saveBatch(
      List<ToolOutputPart>.of(parts),
      isCancelled: isCancelled,
    );
    late final Future<List<FileItem>> coordinated;
    coordinated = operation
        .then((saved) {
          final result = List<FileItem>.unmodifiable(saved);
          state.completed = result;
          return result;
        })
        .whenComplete(() {
          if (identical(state.pending, coordinated)) state.pending = null;
        });
    state.pending = coordinated;
    return coordinated;
  }

  Future<List<FileItem>> _saveBatch(
    List<ToolOutputPart> parts, {
    bool Function()? isCancelled,
  }) async {
    final library =
        fileService == null || repository == null || persistMetadata == null
        ? LocalDocumentLibrary.instance
        : null;
    final service = fileService ?? await library!.initialize();
    if (service == null) throw StateError('Local storage is unavailable.');
    final targetRepository = repository ?? library!.repository;
    final created = <FileItem>[];
    try {
      for (final part in parts) {
        _throwIfCancelled(isCancelled);
        if (DocumentFileType.fromFileName(part.name) != part.type) {
          throw FormatException(
            'Output type does not match its name: ${part.name}',
          );
        }
        final bytes = await part.readBytes();
        ToolFileValidator.validateBytes(part.type, bytes);
        final item = await service.importBytes(
          bytes: bytes,
          name: part.name,
          validate: (stagedBytes) =>
              ToolFileValidator.validateBytes(part.type, stagedBytes),
        );
        // Track ownership before any repository call, including calls that
        // commit and then report an error.
        created.add(item);
      }

      _throwIfCancelled(isCancelled);
      for (final item in created) {
        if (await targetRepository.findById(item.id) != null) {
          throw StateError('Generated output ID already exists: ${item.id}');
        }
      }

      if (targetRepository is BatchFileRepository) {
        await targetRepository.saveBatch(created);
      } else {
        for (final item in created) {
          _throwIfCancelled(isCancelled);
          await targetRepository.save(item);
        }
      }
      _throwIfCancelled(isCancelled);
      await (persistMetadata ?? library!.persistMetadata)();
      return created;
    } on Object catch (error, stackTrace) {
      final cleanupErrors = await _rollback(
        created,
        service: service,
        repository: targetRepository,
      );
      if (cleanupErrors.isNotEmpty) {
        Error.throwWithStackTrace(
          ToolOutputBatchSaveException(
            cause: error,
            cleanupErrors: List<Object>.unmodifiable(cleanupErrors),
          ),
          stackTrace,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<List<Object>> _rollback(
    List<FileItem> created, {
    required FileService service,
    required FileRepository repository,
  }) async {
    final errors = <Object>[];
    final safeToDelete = <String, bool>{};
    final recordsToDiscard = <FileItem>[];
    for (final item in created) {
      try {
        final current = await repository.findById(item.id);
        if (current == null) {
          safeToDelete[item.id] = true;
        } else if (_isSameOwnedItem(current, item)) {
          recordsToDiscard.add(item);
          safeToDelete[item.id] = false;
        } else {
          errors.add(
            StateError('Refusing to remove a non-owned record: ${item.id}'),
          );
          safeToDelete[item.id] = !_sharesOwnedPath(current, item);
        }
      } on Object catch (error) {
        safeToDelete[item.id] = false;
        errors.add(error);
      }
    }

    if (recordsToDiscard.isNotEmpty) {
      if (repository is BatchFileRepository) {
        try {
          await repository.discardBatch(
            recordsToDiscard.map((item) => item.id).toList(growable: false),
          );
          for (final item in recordsToDiscard) {
            safeToDelete[item.id] = true;
          }
        } on Object catch (error) {
          errors.add(error);
          await _verifyDiscarded(
            recordsToDiscard,
            repository,
            safeToDelete,
            errors,
          );
        }
      } else {
        for (final item in recordsToDiscard) {
          try {
            await repository.delete(item.id);
            safeToDelete[item.id] = true;
          } on Object catch (error) {
            errors.add(error);
            await _verifyDiscarded([item], repository, safeToDelete, errors);
          }
        }
      }
    }

    for (final item in created.reversed) {
      if (safeToDelete[item.id] ?? false) {
        try {
          await service.delete(item);
        } on Object catch (firstError) {
          // File deletion is idempotent in the sandbox service. Retry once to
          // recover from transient filesystem errors without hiding a failure
          // that persists through cleanup.
          try {
            await service.delete(item);
          } on Object catch (retryError) {
            errors
              ..add(firstError)
              ..add(retryError);
          }
        }
      }
    }
    return errors;
  }

  Future<void> _verifyDiscarded(
    List<FileItem> items,
    FileRepository repository,
    Map<String, bool> safeToDelete,
    List<Object> errors,
  ) async {
    for (final item in items) {
      try {
        safeToDelete[item.id] = await repository.findById(item.id) == null;
      } on Object catch (error) {
        safeToDelete[item.id] = false;
        errors.add(error);
      }
    }
  }

  bool _isSameOwnedItem(FileItem current, FileItem created) {
    final currentLocation = current.location;
    final createdLocation = created.location;
    return current.id == created.id &&
        current.type == created.type &&
        currentLocation is SandboxLocation &&
        createdLocation is SandboxLocation &&
        currentLocation.path == createdLocation.path;
  }

  bool _sharesOwnedPath(FileItem current, FileItem created) {
    final currentLocation = current.location;
    final createdLocation = created.location;
    return currentLocation is SandboxLocation &&
        createdLocation is SandboxLocation &&
        currentLocation.path == createdLocation.path;
  }

  void _throwIfCancelled(bool Function()? isCancelled) {
    if (isCancelled?.call() ?? false) throw const ToolOutputSaveCancelled();
  }
}
