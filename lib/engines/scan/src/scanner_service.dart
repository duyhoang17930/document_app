import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:image/image.dart' as image;
import 'package:path_provider/path_provider.dart';

class ScanPage {
  const ScanPage({
    required this.path,
    required this.index,
    this.ownerDirectory,
  });

  final String path;
  final int index;
  final String? ownerDirectory;
}

abstract interface class ScannerService {
  Future<List<ScanPage>> scan({int maxPages = 100});
}

final class CunningScannerService implements ScannerService {
  const CunningScannerService({this.iosScannerOptions});

  final IosScannerOptions? iosScannerOptions;

  static const _directoryPrefix = 'document-app-scan-';
  static const _maxPageBytes = 64 * 1024 * 1024;
  static const _maxTotalBytes = 512 * 1024 * 1024;
  static const _maxPagePixels = 40 * 1000 * 1000;
  static const _maxTotalPixels = 120 * 1000 * 1000;
  static Future<void> _scanQueue = Future<void>.value();

  @override
  Future<List<ScanPage>> scan({int maxPages = 100}) {
    final operation = _scanQueue.then((_) => _scan(maxPages));
    _scanQueue = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return operation;
  }

  Future<List<ScanPage>> _scan(int maxPages) async {
    Directory? owned;
    try {
      final paths = await CunningDocumentScanner.getPictures(
        noOfPages: maxPages.clamp(1, 100),
        asPdf: false,
        iosScannerOptions: iosScannerOptions,
      );
      if (paths == null || paths.isEmpty) return const [];
      final temp = await getTemporaryDirectory();
      owned = await temp.createTemp(_directoryPrefix);
      var totalBytes = 0;
      var totalPixels = 0;
      final pages = <ScanPage>[];
      for (var index = 0; index < paths.length; index++) {
        final source = File(paths[index]);
        final length = await source.length();
        totalBytes += length;
        if (length <= 0 ||
            length > _maxPageBytes ||
            totalBytes > _maxTotalBytes) {
          throw const FormatException('Scanned image is too large.');
        }
        final sourceBytes = await source.readAsBytes();
        final decoder = image.findDecoderForData(sourceBytes);
        final metadata = decoder?.startDecode(sourceBytes);
        if (metadata == null ||
            metadata.width <= 0 ||
            metadata.height <= 0 ||
            metadata.width * metadata.height > _maxPagePixels) {
          throw const FormatException('Scanned image dimensions are unsafe.');
        }
        totalPixels += metadata.width * metadata.height;
        if (totalPixels > _maxTotalPixels) {
          throw const FormatException('Scanned pages use too many pixels.');
        }
        final extension = source.path.contains('.')
            ? source.path.substring(source.path.lastIndexOf('.'))
            : '.jpg';
        final target = File(
          '${owned.path}${Platform.pathSeparator}page-${index + 1}$extension',
        );
        await target.writeAsBytes(sourceBytes, flush: true);
        pages.add(
          ScanPage(path: target.path, index: index, ownerDirectory: owned.path),
        );
      }
      return pages;
    } catch (_) {
      if (owned != null && await owned.exists()) {
        await owned.delete(recursive: true);
      }
      rethrow;
    } finally {
      try {
        await CunningDocumentScanner.cleanCache();
      } on Object {
        // The app-owned copies above remain valid if plugin cleanup fails.
      }
    }
  }

  static Future<void> disposePages(
    List<ScanPage> pages, {
    Directory? temporaryDirectory,
  }) async {
    final roots = pages
        .map((page) => page.ownerDirectory)
        .whereType<String>()
        .toSet();
    for (final root in roots) {
      final directory = Directory(root);
      if (await _isOwnedDirectory(
            directory,
            temporaryDirectory: temporaryDirectory,
          ) &&
          await directory.exists()) {
        try {
          await directory.delete(recursive: true);
        } on Object {
          // Best-effort cleanup; startup scavenging is the fallback.
        }
      }
    }
  }

  static Future<void> cleanupStaleScans({
    Duration maxAge = const Duration(hours: 24),
    Directory? temporaryDirectory,
  }) async {
    try {
      final temp = temporaryDirectory ?? await getTemporaryDirectory();
      final cutoff = DateTime.now().subtract(maxAge);
      await for (final entity in temp.list(followLinks: false)) {
        if (entity is! Directory ||
            !await _isOwnedDirectory(
              entity,
              temporaryDirectory: temporaryDirectory,
            )) {
          continue;
        }
        final modified = await entity.stat();
        if (modified.modified.isBefore(cutoff)) {
          await entity.delete(recursive: true);
        }
      }
    } on Object {
      // Startup cleanup is deliberately best-effort.
    }
  }

  static Future<bool> _isOwnedDirectory(
    Directory directory, {
    Directory? temporaryDirectory,
  }) async {
    final temp = temporaryDirectory ?? await getTemporaryDirectory();
    final candidateUri = directory.absolute.uri.normalizePath();
    final parentUri = candidateUri.resolve('..').normalizePath();
    final tempUri = temp.absolute.uri.normalizePath();
    String comparable(Uri uri) =>
        Platform.isWindows ? uri.toString().toLowerCase() : uri.toString();
    final sameParent = comparable(parentUri) == comparable(tempUri);
    final name = candidateUri.pathSegments.lastWhere(
      (segment) => segment.isNotEmpty,
      orElse: () => '',
    );
    if (!sameParent || !name.startsWith(_directoryPrefix)) {
      return false;
    }
    return await FileSystemEntity.type(
          directory.absolute.path,
          followLinks: false,
        ) !=
        FileSystemEntityType.link;
  }
}
