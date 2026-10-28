import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf_cos/pdf_cos.dart' show CosPasswordException;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as document_pdf;
import 'package:pdfrx/pdfrx.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import 'local_document_library.dart';
import 'tool_file_picker.dart';
import 'office_pdf_exporter.dart';
import 'word_pdf/word_pdf_service.dart';
import 'pdf_word/pdf_word_service.dart';

final class PdfToolFailure implements Exception {
  const PdfToolFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class PdfToolCancelled implements Exception {
  const PdfToolCancelled();

  @override
  String toString() => 'PDF operation cancelled.';
}

final class PdfImageExportOptions {
  const PdfImageExportOptions({
    this.dpi = 200,
    this.maxDimension = 8192,
    this.maxPixelsPerPage = 24000000,
    this.maxTotalPixels = 250000000,
    this.maxEncodedBytesPerPage = 64 * 1024 * 1024,
    this.maxTotalEncodedBytes = 512 * 1024 * 1024,
  });

  final int dpi;
  final int maxDimension;
  final int maxPixelsPerPage;
  final int maxTotalPixels;
  final int maxEncodedBytesPerPage;
  final int maxTotalEncodedBytes;
}

final class PdfImagePixelSize {
  const PdfImagePixelSize(this.width, this.height);

  final int width;
  final int height;

  int get pixels => width * height;
}

PdfImagePixelSize pdfImagePixelSize({
  required double pageWidthPoints,
  required double pageHeightPoints,
  required PdfImageExportOptions options,
}) {
  if (!pageWidthPoints.isFinite ||
      !pageHeightPoints.isFinite ||
      pageWidthPoints <= 0 ||
      pageHeightPoints <= 0 ||
      options.dpi <= 0 ||
      options.maxDimension <= 0 ||
      options.maxPixelsPerPage <= 0) {
    throw const PdfToolFailure('The PDF page size is invalid.');
  }
  final scale = options.dpi / 72;
  final width = (pageWidthPoints * scale).round();
  final height = (pageHeightPoints * scale).round();
  if (width < 1 ||
      height < 1 ||
      width > options.maxDimension ||
      height > options.maxDimension ||
      width * height > options.maxPixelsPerPage) {
    throw PdfToolFailure(
      'This PDF page is too large to export safely at ${options.dpi} DPI.',
    );
  }
  return PdfImagePixelSize(width, height);
}

final class PdfImageExportPage {
  const PdfImageExportPage({
    required this.pageNumber,
    required this.file,
    required this.width,
    required this.height,
    required this.sizeBytes,
  });

  final int pageNumber;
  final File file;
  final int width;
  final int height;
  final int sizeBytes;
}

final class PdfImagePageMetrics {
  const PdfImagePageMetrics({
    required this.pageNumber,
    required this.width,
    required this.height,
    required this.renderMilliseconds,
    required this.encodeMilliseconds,
    required this.writeMilliseconds,
    required this.rssBefore,
    required this.rssAfterRender,
    required this.rssAfterEncode,
    required this.rssAfterWrite,
  });

  final int pageNumber;
  final int width;
  final int height;
  final int renderMilliseconds;
  final int encodeMilliseconds;
  final int writeMilliseconds;
  final int rssBefore;
  final int rssAfterRender;
  final int rssAfterEncode;
  final int rssAfterWrite;
}

final class PdfImageExportBatch {
  PdfImageExportBatch._(this.pages, this._directory);

  final List<PdfImageExportPage> pages;
  final Directory _directory;
  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      if (await _directory.exists()) {
        await _directory.delete(recursive: true);
      }
    } on FileSystemException {
      // The OS may already have reclaimed its private temporary directory.
    }
  }
}

final class PdfLockOptions {
  const PdfLockOptions({
    this.allowPrinting = true,
    this.allowFullQualityPrinting = false,
    this.allowCopying = false,
    this.allowEditing = false,
    this.allowAnnotations = false,
    this.allowFormFilling = false,
    this.allowAccessibilityCopying = true,
    this.allowAssembly = false,
  });

  final bool allowPrinting;
  final bool allowFullQualityPrinting;
  final bool allowCopying;
  final bool allowEditing;
  final bool allowAnnotations;
  final bool allowFormFilling;
  final bool allowAccessibilityCopying;
  final bool allowAssembly;
}

/// Offline transformations that can be performed without a backend.
///
/// The service intentionally creates new output files for conversions. Source
/// files are never overwritten by a best-effort conversion.
final class OfflineDocumentToolService {
  static const pdfImageStagingPrefix = 'documentapp-pdf-images-';

  const OfflineDocumentToolService({
    this.wordPdf = const WordPdfService(),
    this.pdfImageTemporaryDirectory,
    this.fileService,
  });

  final WordPdfService wordPdf;
  final Directory? pdfImageTemporaryDirectory;
  final SandboxFileService? fileService;

  /// Removes only old, app-owned PDF-to-image staging directories. Active
  /// operations are newer than the TTL and are left untouched.
  static Future<int> cleanupStalePdfImageStaging({
    Directory? temporaryDirectory,
    Duration maxAge = const Duration(hours: 24),
    DateTime? now,
  }) async {
    try {
      final root = temporaryDirectory ?? await getTemporaryDirectory();
      if (!await root.exists()) return 0;
      final cutoff = (now ?? DateTime.now()).subtract(maxAge);
      var removed = 0;
      await for (final entry in root.list(followLinks: false)) {
        if (entry is! Directory ||
            !entry.path
                .split(Platform.pathSeparator)
                .last
                .startsWith(pdfImageStagingPrefix)) {
          continue;
        }
        try {
          final type = await FileSystemEntity.type(
            entry.path,
            followLinks: false,
          );
          if (type != FileSystemEntityType.directory) continue;
          final marker = File('${entry.path}${Platform.pathSeparator}.active');
          final modified = await marker.exists()
              ? await marker.lastModified()
              : (await entry.stat()).modified;
          if (!modified.isBefore(cutoff)) continue;
          await entry.delete(recursive: true);
          removed++;
        } on Object {
          // A concurrent conversion or an OS cleanup must not block startup.
        }
      }
      return removed;
    } on Object {
      // Temporary storage is optional; cleanup is best effort.
      return 0;
    }
  }

  /// Reads a file only after checking that its app-owned path still exists.
  /// External/device files are materialized into the app sandbox by
  /// [ToolFilePicker] before this service is called.
  Future<Uint8List> readBytes(FileItem item) async {
    try {
      final bytes = await _withExistingFile(item, (file) => file.readAsBytes());
      if (bytes.isEmpty) throw const CorruptFileFailure();
      return Uint8List.fromList(bytes);
    } on FileSystemException {
      throw const PermissionFailure();
    }
  }

  Future<SandboxFileService> _files() async {
    final configured = fileService;
    if (configured != null) return configured;
    final library = LocalDocumentLibrary.instance;
    final initialized =
        library.fileService ?? await library.initializeForDisplay();
    if (initialized == null) throw const PermissionFailure();
    return initialized;
  }

  Future<T> _withExistingFile<T>(
    FileItem item,
    Future<T> Function(File file) action,
  ) async => (await _files()).withExistingFile(item, action);

  Future<void> validateInput(
    FileItem item, {
    required Set<DocumentFileType> allowedTypes,
    String password = '',
  }) async {
    if (!allowedTypes.contains(item.type)) {
      throw UnsupportedFileFailure(item.type.name);
    }
    final bytes = await readBytes(item);
    ToolFileValidator.validateBytes(item.type, bytes);
    try {
      switch (item.type) {
        case DocumentFileType.pdf:
          final document = _openPdf(bytes, password: password);
          if (document.pageCount < 1) throw const CorruptFileFailure();
        case DocumentFileType.docx:
          await _withExistingFile(
            item,
            (file) => const DocxEngine().open(Uri.file(file.path)),
          );
        case DocumentFileType.xlsx:
          await _withExistingFile(
            item,
            (file) => const XlsxEngine().open(Uri.file(file.path)),
          );
        case DocumentFileType.pptx:
          await _withExistingFile(
            item,
            (file) => const PptxEngine().open(Uri.file(file.path)),
          );
        case DocumentFileType.image:
        case DocumentFileType.zip:
        case DocumentFileType.unknown:
          break;
      }
    } on CosPasswordException {
      rethrow;
    } on CoreFailure {
      rethrow;
    } on Object {
      throw const CorruptFileFailure();
    }
  }

  /// Converts an existing local document to a printable/shareable PDF.
  /// PDFs are returned byte-for-byte; Office/image inputs are converted using
  /// the same engines as the conversion tools.
  Future<Uint8List> printablePdf(
    FileItem item, {
    void Function(int completed, int total)? onProgress,
    String password = '',
  }) async {
    await validateInput(
      item,
      password: password,
      allowedTypes: const {
        DocumentFileType.pdf,
        DocumentFileType.docx,
        DocumentFileType.xlsx,
        DocumentFileType.pptx,
        DocumentFileType.image,
      },
    );
    onProgress?.call(1, 2);
    final bytes = switch (item.type) {
      DocumentFileType.pdf =>
        password.isEmpty
            ? await readBytes(item)
            : await unlockPdf(item, password: password),
      DocumentFileType.docx ||
      DocumentFileType.xlsx ||
      DocumentFileType.pptx => await officeToPdf(item),
      DocumentFileType.image => await imagesToPdf([item]),
      DocumentFileType.zip ||
      DocumentFileType.unknown => throw UnsupportedFileFailure(item.name),
    };
    _validatePdfOutput(bytes);
    onProgress?.call(2, 2);
    return bytes;
  }

  Future<Uint8List> imagesToPdf(
    List<FileItem> items, {
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
    ImageToPdfOptions options = const ImageToPdfOptions(),
  }) async {
    if (items.isEmpty) {
      throw const FormatException('Select at least one image.');
    }
    final Uint8List output;
    try {
      output = await const DefaultImageToPdfService().convertStream(
        _readImagesForPdf(items, isCancelled: isCancelled),
        totalImages: items.length,
        options: options,
        isCancelled: isCancelled,
        onProgress: (completed, _) =>
            onProgress?.call(completed, items.length + 1),
      );
    } on ImageToPdfCancelled {
      throw const PdfToolCancelled();
    }
    _validatePdfOutput(output);
    onProgress?.call(items.length + 1, items.length + 1);
    return output;
  }

  Stream<Uint8List> _readImagesForPdf(
    List<FileItem> items, {
    bool Function()? isCancelled,
  }) async* {
    for (final item in items) {
      _throwIfCancelled(isCancelled);
      if (item.type != DocumentFileType.image) {
        throw UnsupportedFileFailure(item.type.name);
      }
      final bytes = await readBytes(item);
      ToolFileValidator.validateBytes(DocumentFileType.image, bytes);
      yield bytes;
    }
  }

  /// Creates a new ZIP without touching any source file. Unknown file types
  /// are valid here because compression operates on bytes, not document XML.
  Future<Uint8List> compressFiles(
    List<FileItem> items, {
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (items.isEmpty) throw const FormatException('Select at least one file.');
    final archive = Archive();
    final names = <String>{};
    for (var index = 0; index < items.length; index++) {
      _throwIfCancelled(isCancelled);
      final name = _uniqueArchiveName(items[index].name, names);
      archive.addFile(ArchiveFile.bytes(name, await readBytes(items[index])));
      onProgress?.call(index + 1, items.length);
    }
    final output = Uint8List.fromList(ZipEncoder().encode(archive));
    if (output.length < 4 || output[0] != 80 || output[1] != 75) {
      throw const PdfToolFailure('The compressed file could not be created.');
    }
    return output;
  }

  Future<Uint8List> officeToPdf(
    FileItem item, {
    bool preserveSpreadsheetLayout = true,
    WordPdfCancellation? cancellation,
    WordPdfProgressCallback? onWordPdfProgress,
  }) async {
    await validateInput(
      item,
      allowedTypes: const {
        DocumentFileType.docx,
        DocumentFileType.xlsx,
        DocumentFileType.pptx,
      },
    );
    if (item.type == DocumentFileType.docx) {
      return wordPdf.convert(
        await readBytes(item),
        cancellation: cancellation,
        onProgress: onWordPdfProgress,
      );
    }
    if (item.type == DocumentFileType.xlsx) {
      cancellation?.check();
      final bytes = await OfficePdfExporter.spreadsheet(
        await _withExistingFile(
          item,
          (file) => const XlsxEngine().open(Uri.file(file.path)),
        ),
        preserveLayout: preserveSpreadsheetLayout,
      );
      cancellation?.check();
      _validatePdfOutput(bytes);
      return bytes;
    }
    if (item.type == DocumentFileType.pptx) {
      cancellation?.check();
      final bytes = await OfficePdfExporter.presentation(
        await _withExistingFile(
          item,
          (file) => const PptxEngine().open(Uri.file(file.path)),
        ),
      );
      cancellation?.check();
      _validatePdfOutput(bytes);
      return bytes;
    }
    final text = await _readOfficeText(item);
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Header(level: 0, text: item.name),
          pw.Text(text.isEmpty ? 'No readable text was found.' : text),
        ],
      ),
    );
    return document.save();
  }

  Future<Uint8List> pdfToWord(
    FileItem item, {
    String password = '',
    PdfWordCancellation? cancellation,
    void Function(PdfWordProgress)? onProgress,
  }) async {
    await validateInput(
      item,
      allowedTypes: const {DocumentFileType.pdf},
      password: password,
    );
    return _withExistingFile(item, (file) async {
      return (await const PdfWordService().convert(
        file.path,
        password: password,
        cancellation: cancellation,
        onProgress: onProgress,
      )).bytes;
    });
  }

  Future<bool> needsPdfPassword(FileItem item) async {
    final bytes = await readBytes(item);
    ToolFileValidator.validateBytes(DocumentFileType.pdf, bytes);
    try {
      _openPdf(bytes);
      return false;
    } on CosPasswordException {
      return true;
    }
  }

  Future<List<Uint8List>> pdfToImages(
    FileItem item, {
    String password = '',
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
    PdfImageExportOptions options = const PdfImageExportOptions(),
  }) async {
    final batch = await pdfToImageFiles(
      item,
      password: password,
      onProgress: onProgress,
      isCancelled: isCancelled,
      options: options,
    );
    try {
      final images = <Uint8List>[];
      for (final page in batch.pages) {
        images.add(await page.file.readAsBytes());
      }
      return images;
    } finally {
      await batch.dispose();
    }
  }

  /// Renders every page independently at [options.dpi] and stages each PNG in
  /// app-private temporary storage. The caller owns the returned batch and
  /// must dispose it after preview/save completes.
  Future<PdfImageExportBatch> pdfToImageFiles(
    FileItem item, {
    String password = '',
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
    void Function(PdfImagePageMetrics metrics)? onPageMetrics,
    PdfImageExportOptions options = const PdfImageExportOptions(),
  }) async {
    await validateInput(
      item,
      allowedTypes: const {DocumentFileType.pdf},
      password: password,
    );
    final document = await _withExistingFile(
      item,
      (file) => PdfDocument.openFile(
        file.path,
        passwordProvider: () => password,
        firstAttemptByEmptyPassword: password.isEmpty,
      ),
    );
    try {
      return await _exportPdfImagePages(
        document,
        pageIndexes: [
          for (var index = 0; index < document.pages.length; index++) index,
        ],
        options: options,
        onProgress: onProgress,
        isCancelled: isCancelled,
        onPageMetrics: onPageMetrics,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<Uint8List> pdfToImage(
    FileItem item, {
    int pageNumber = 1,
    String password = '',
    bool Function()? isCancelled,
    PdfImageExportOptions options = const PdfImageExportOptions(),
  }) async {
    await validateInput(
      item,
      allowedTypes: const {DocumentFileType.pdf},
      password: password,
    );
    final document = await _withExistingFile(
      item,
      (file) => PdfDocument.openFile(
        file.path,
        passwordProvider: () => password,
        firstAttemptByEmptyPassword: password.isEmpty,
      ),
    );
    try {
      if (document.pages.isEmpty ||
          pageNumber < 1 ||
          pageNumber > document.pages.length) {
        throw const FormatException('The PDF has no renderable pages.');
      }
      final batch = await _exportPdfImagePages(
        document,
        pageIndexes: [pageNumber - 1],
        options: options,
        isCancelled: isCancelled,
      );
      try {
        return await batch.pages.single.file.readAsBytes();
      } finally {
        await batch.dispose();
      }
    } finally {
      await document.dispose();
    }
  }

  Future<PdfImageExportBatch> _exportPdfImagePages(
    PdfDocument document, {
    required List<int> pageIndexes,
    required PdfImageExportOptions options,
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
    void Function(PdfImagePageMetrics metrics)? onPageMetrics,
  }) async {
    if (pageIndexes.isEmpty) {
      throw const PdfToolFailure('The PDF has no renderable pages.');
    }
    if (options.maxTotalPixels <= 0 ||
        options.maxEncodedBytesPerPage <= 0 ||
        options.maxTotalEncodedBytes <= 0) {
      throw const PdfToolFailure('The PDF image export limits are invalid.');
    }

    final sizes = <PdfImagePixelSize>[];
    var totalPixels = 0;
    for (final index in pageIndexes) {
      if (index < 0 || index >= document.pages.length) {
        throw const PdfToolFailure('The PDF page number is invalid.');
      }
      final page = document.pages[index];
      final size = pdfImagePixelSize(
        pageWidthPoints: page.width,
        pageHeightPoints: page.height,
        options: options,
      );
      totalPixels += size.pixels;
      if (totalPixels > options.maxTotalPixels) {
        throw PdfToolFailure(
          'This PDF has too many pixels to export safely at ${options.dpi} DPI.',
        );
      }
      sizes.add(size);
    }

    _throwIfCancelled(isCancelled);
    final root = pdfImageTemporaryDirectory ?? await getTemporaryDirectory();
    await root.create(recursive: true);
    final directory = await root.createTemp(pdfImageStagingPrefix);
    await File(
      '${directory.path}${Platform.pathSeparator}.active',
    ).writeAsString('DocumentApp PDF image staging', flush: true);
    final outputs = <PdfImageExportPage>[];
    var totalEncodedBytes = 0;
    try {
      for (
        var outputIndex = 0;
        outputIndex < pageIndexes.length;
        outputIndex++
      ) {
        _throwIfCancelled(isCancelled);
        final pageIndex = pageIndexes[outputIndex];
        final page = document.pages[pageIndex];
        final size = sizes[outputIndex];
        final rssBefore = ProcessInfo.currentRss;
        final cancellationToken = page.createCancellationToken();
        final cancellationPoll = isCancelled == null
            ? null
            : Timer.periodic(const Duration(milliseconds: 16), (_) {
                if (isCancelled()) cancellationToken.cancel();
              });
        final renderWatch = Stopwatch()..start();
        PdfImage? rendered;
        try {
          rendered = await page.render(
            fullWidth: size.width.toDouble(),
            fullHeight: size.height.toDouble(),
            cancellationToken: cancellationToken,
          );
        } finally {
          cancellationPoll?.cancel();
        }
        final renderMilliseconds = renderWatch.elapsedMilliseconds;
        if (rendered == null) {
          _throwIfCancelled(isCancelled);
          throw const PdfToolFailure('A PDF page could not be rendered.');
        }
        if (rendered.width != size.width || rendered.height != size.height) {
          rendered.dispose();
          throw const PdfToolFailure(
            'A PDF page was rendered at an unexpected size.',
          );
        }

        final rssAfterRender = ProcessInfo.currentRss;
        late Uint8List png;
        final encodeWatch = Stopwatch()..start();
        try {
          final image = await rendered.createImage();
          try {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            if (data == null) {
              throw const PdfToolFailure('PNG encoding failed.');
            }
            png = data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          } finally {
            image.dispose();
          }
        } finally {
          rendered.dispose();
        }
        final encodeMilliseconds = encodeWatch.elapsedMilliseconds;
        final rssAfterEncode = ProcessInfo.currentRss;
        _throwIfCancelled(isCancelled);
        if (!_isPng(png)) {
          throw const PdfToolFailure('PNG encoding produced invalid output.');
        }
        if (png.lengthInBytes > options.maxEncodedBytesPerPage) {
          throw const PdfToolFailure(
            'A rendered PDF page is too large to save safely.',
          );
        }
        totalEncodedBytes += png.lengthInBytes;
        if (totalEncodedBytes > options.maxTotalEncodedBytes) {
          throw const PdfToolFailure(
            'The rendered PDF images are too large to save safely.',
          );
        }

        final name = 'page-${(pageIndex + 1).toString().padLeft(6, '0')}.png';
        final partial = File(
          '${directory.path}${Platform.pathSeparator}$name.part',
        );
        final output = File('${directory.path}${Platform.pathSeparator}$name');
        final writeWatch = Stopwatch()..start();
        await partial.writeAsBytes(png, flush: true);
        _throwIfCancelled(isCancelled);
        await partial.rename(output.path);
        final writeMilliseconds = writeWatch.elapsedMilliseconds;
        final stat = await output.stat();
        if (stat.size != png.lengthInBytes) {
          throw const PdfToolFailure(
            'A rendered PDF page was not saved fully.',
          );
        }
        outputs.add(
          PdfImageExportPage(
            pageNumber: pageIndex + 1,
            file: output,
            width: size.width,
            height: size.height,
            sizeBytes: stat.size,
          ),
        );
        onPageMetrics?.call(
          PdfImagePageMetrics(
            pageNumber: pageIndex + 1,
            width: size.width,
            height: size.height,
            renderMilliseconds: renderMilliseconds,
            encodeMilliseconds: encodeMilliseconds,
            writeMilliseconds: writeMilliseconds,
            rssBefore: rssBefore,
            rssAfterRender: rssAfterRender,
            rssAfterEncode: rssAfterEncode,
            rssAfterWrite: ProcessInfo.currentRss,
          ),
        );
        onProgress?.call(outputs.length, pageIndexes.length);
      }
      return PdfImageExportBatch._(List.unmodifiable(outputs), directory);
    } on Object {
      try {
        if (await directory.exists()) await directory.delete(recursive: true);
      } on FileSystemException {
        // Preserve the original conversion failure when cleanup also fails.
      }
      rethrow;
    }
  }

  Future<Uint8List> mergePdfs(
    List<FileItem> items, {
    Map<String, String> passwords = const <String, String>{},
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (items.length < 2) {
      throw const FormatException('Select at least two PDF files to merge.');
    }
    for (final item in items) {
      await validateInput(
        item,
        allowedTypes: const {DocumentFileType.pdf},
        password: passwords[item.id] ?? '',
      );
    }
    final sources = <document_pdf.PdfDocument>[];
    var expectedPages = 0;
    for (var index = 0; index < items.length; index++) {
      _throwIfCancelled(isCancelled);
      final source = _openPdf(
        await readBytes(items[index]),
        password: passwords[items[index].id] ?? '',
      );
      if (source.pageCount == 0) {
        throw const PdfToolFailure('The PDF has no pages.');
      }
      sources.add(source);
      expectedPages += source.pageCount;
      onProgress?.call(index + 1, items.length);
    }
    return _assembleMerged(
      sources,
      expectedPages: expectedPages,
      onProgress: onProgress,
      isCancelled: isCancelled,
      inputCount: items.length,
    );
  }

  Future<List<Uint8List>> splitPdf(
    FileItem item, {
    int? startPage,
    int? endPage,
    String password = '',
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    await validateInput(
      item,
      allowedTypes: const {DocumentFileType.pdf},
      password: password,
    );
    final bytes = await readBytes(item);
    return splitPdfBytes(
      bytes,
      startPage: startPage,
      endPage: endPage,
      password: password,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
  }

  /// Merges pages in the exact order supplied by [inputs].
  ///
  /// Pages are imported with [document_pdf.PdfEditor], which deep-copies page
  /// resources, annotations, dimensions, and rotation. The output is rebuilt
  /// as a standalone PDF so encrypted inputs do not leak their security state.
  Future<Uint8List> mergePdfBytes(
    List<Uint8List> inputs, {
    List<String> passwords = const <String>[],
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (inputs.length < 2) {
      throw const FormatException('Select at least two PDF files to merge.');
    }
    if (passwords.isNotEmpty && passwords.length != inputs.length) {
      throw ArgumentError('A password must be supplied for each input.');
    }
    final sources = <document_pdf.PdfDocument>[];
    var expectedPages = 0;
    for (var index = 0; index < inputs.length; index++) {
      _throwIfCancelled(isCancelled);
      final source = _openPdf(
        inputs[index],
        password: passwords.isEmpty ? '' : passwords[index],
      );
      if (source.pageCount == 0) {
        throw const PdfToolFailure('The PDF has no pages.');
      }
      sources.add(source);
      expectedPages += source.pageCount;
      onProgress?.call(index + 1, inputs.length);
    }

    return _assembleMerged(
      sources,
      expectedPages: expectedPages,
      onProgress: onProgress,
      isCancelled: isCancelled,
      inputCount: inputs.length,
    );
  }

  Uint8List _assembleMerged(
    List<document_pdf.PdfDocument> sources, {
    required int expectedPages,
    required int inputCount,
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) {
    final first = document_pdf.PdfDocument.open(
      sources.first.extractPages([
        for (var index = 0; index < sources.first.pageCount; index++) index,
      ]),
    );
    final editor = document_pdf.PdfEditor(first);
    for (var index = 1; index < sources.length; index++) {
      _throwIfCancelled(isCancelled);
      editor.appendPagesFrom(sources[index]);
      onProgress?.call(inputCount + index, inputCount * 2);
    }
    final output = editor.save();
    _validatePageCount(output, expectedPages);
    return output;
  }

  /// Extracts one inclusive page range, or every page as a separate PDF when
  /// no range is supplied. Page numbers exposed to the UI are one-based.
  Future<List<Uint8List>> splitPdfBytes(
    Uint8List input, {
    int? startPage,
    int? endPage,
    String password = '',
    void Function(int completed, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if ((startPage == null) != (endPage == null)) {
      throw const FormatException('Both start and end pages are required.');
    }
    final source = _openPdf(input, password: password);
    final pageCount = source.pageCount;
    if (pageCount == 0) throw const PdfToolFailure('The PDF has no pages.');
    if (startPage != null && endPage != null) {
      if (startPage < 1 || endPage > pageCount || endPage < startPage) {
        throw FormatException('Page range must be between 1 and $pageCount.');
      }
      _throwIfCancelled(isCancelled);
      final output = source.extractPageRange(startPage - 1, endPage - 1);
      _validatePageCount(output, endPage - startPage + 1);
      onProgress?.call(1, 1);
      return [output];
    }

    final outputs = <Uint8List>[];
    for (var index = 0; index < pageCount; index++) {
      _throwIfCancelled(isCancelled);
      final output = source.extractPages([index]);
      _validatePageCount(output, 1);
      outputs.add(output);
      onProgress?.call(index + 1, pageCount);
    }
    return outputs;
  }

  /// Encrypts a PDF with AES-256 and optional permissions.
  Future<Uint8List> lockPdf(
    FileItem item, {
    required String userPassword,
    String? ownerPassword,
    PdfLockOptions options = const PdfLockOptions(),
  }) async {
    await validateInput(item, allowedTypes: const {DocumentFileType.pdf});
    final input = await readBytes(item);
    return lockPdfBytes(
      input,
      userPassword: userPassword,
      ownerPassword: ownerPassword,
      options: options,
    );
  }

  Future<Uint8List> lockPdfBytes(
    Uint8List input, {
    required String userPassword,
    String? ownerPassword,
    PdfLockOptions options = const PdfLockOptions(),
  }) async {
    if (userPassword.trim().isEmpty) {
      throw const FormatException('A user password is required.');
    }
    final document = _openSyncfusion(input);
    try {
      final security = document.security;
      security.algorithm = sf.PdfEncryptionAlgorithm.aesx256Bit;
      security.userPassword = userPassword;
      if (ownerPassword != null && ownerPassword.trim().isNotEmpty) {
        security.ownerPassword = ownerPassword;
      }
      security.permissions.clear();
      final permissions = <sf.PdfPermissionsFlags>[
        if (options.allowPrinting) sf.PdfPermissionsFlags.print,
        if (options.allowFullQualityPrinting)
          sf.PdfPermissionsFlags.fullQualityPrint,
        if (options.allowCopying) sf.PdfPermissionsFlags.copyContent,
        if (options.allowEditing) sf.PdfPermissionsFlags.editContent,
        if (options.allowAnnotations) sf.PdfPermissionsFlags.editAnnotations,
        if (options.allowFormFilling) sf.PdfPermissionsFlags.fillFields,
        if (options.allowAccessibilityCopying)
          sf.PdfPermissionsFlags.accessibilityCopyContent,
        if (options.allowAssembly) sf.PdfPermissionsFlags.assembleDocument,
      ];
      if (permissions.isNotEmpty) security.permissions.addAll(permissions);
      final output = Uint8List.fromList(await document.save());
      _validateEncryptedPdf(output, userPassword);
      return output;
    } catch (error) {
      if (error is PdfToolFailure) rethrow;
      throw const PdfToolFailure('The PDF could not be encrypted.');
    } finally {
      document.dispose();
    }
  }

  /// Authenticates [password], removes PDF encryption, and exports a new file.
  Future<Uint8List> unlockPdf(FileItem item, {required String password}) async {
    await validateInput(
      item,
      allowedTypes: const {DocumentFileType.pdf},
      password: password,
    );
    final input = await readBytes(item);
    return unlockPdfBytes(input, password: password);
  }

  Future<Uint8List> unlockPdfBytes(
    Uint8List input, {
    required String password,
  }) async {
    if (password.isEmpty) {
      throw const FormatException('A PDF password is required.');
    }
    final document = _openSyncfusion(input, password: password);
    try {
      final security = document.security;
      security.userPassword = '';
      security.ownerPassword = '';
      security.permissions.clear();
      final output = Uint8List.fromList(await document.save());
      _validateUnencryptedPdf(output);
      return output;
    } catch (error) {
      throw const PdfToolFailure(
        'The password is incorrect or this encryption format is unsupported.',
      );
    } finally {
      document.dispose();
    }
  }

  document_pdf.PdfDocument _openPdf(Uint8List bytes, {String password = ''}) {
    try {
      return document_pdf.PdfDocument.open(bytes, password: password);
    } on CosPasswordException {
      rethrow;
    } catch (_) {
      throw PdfToolFailure(
        password.isEmpty
            ? 'The PDF is corrupted, encrypted, or unsupported.'
            : 'The PDF password is incorrect or the encryption format is unsupported.',
      );
    }
  }

  sf.PdfDocument _openSyncfusion(Uint8List bytes, {String? password}) {
    try {
      return sf.PdfDocument(inputBytes: bytes, password: password);
    } catch (_) {
      throw const PdfToolFailure(
        'The PDF is corrupted, encrypted, or the supplied password is incorrect.',
      );
    }
  }

  void _validatePageCount(Uint8List bytes, int expected) {
    final document = _openPdf(bytes);
    if (document.pageCount != expected) {
      throw const PdfToolFailure(
        'The generated PDF has an unexpected page count.',
      );
    }
  }

  void _validateEncryptedPdf(Uint8List bytes, String password) {
    try {
      document_pdf.PdfDocument.open(bytes);
      throw const PdfToolFailure(
        'The generated PDF is not password protected.',
      );
    } on PdfToolFailure {
      rethrow;
    } catch (_) {
      _openPdf(bytes, password: password);
    }
  }

  void _validateUnencryptedPdf(Uint8List bytes) {
    _openPdf(bytes);
  }

  void _validatePdfOutput(Uint8List bytes) {
    final document = _openPdf(bytes);
    if (document.pageCount < 1) {
      throw const PdfToolFailure('The generated PDF has no pages.');
    }
  }

  String _uniqueArchiveName(String original, Set<String> used) {
    final safe = sanitizeFileName(original);
    var candidate = safe;
    var suffix = 1;
    while (!used.add(candidate)) {
      final dot = safe.lastIndexOf('.');
      final stem = dot > 0 ? safe.substring(0, dot) : safe;
      final extension = dot > 0 ? safe.substring(dot) : '';
      candidate = '$stem ($suffix)$extension';
      suffix++;
    }
    return candidate;
  }

  void _throwIfCancelled(bool Function()? isCancelled) {
    if (isCancelled?.call() ?? false) throw const PdfToolCancelled();
  }

  bool _isPng(Uint8List bytes) =>
      bytes.lengthInBytes >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a;

  Future<String> _readOfficeText(FileItem item) async {
    return _withExistingFile(item, (file) async {
      switch (item.type) {
        case DocumentFileType.docx:
          final document = await const DocxEngine().open(Uri.file(file.path));
          return document.plainText;
        case DocumentFileType.xlsx:
          final document = await const XlsxEngine().open(Uri.file(file.path));
          final rows = <String>[];
          for (var row = 1; row <= 50; row++) {
            final values = <String>[];
            for (var column = 0; column < 12; column++) {
              final address = '${String.fromCharCode(65 + column)}$row';
              final value = document.readCell(address).value;
              if (value != null && value.isNotEmpty) values.add(value);
            }
            if (values.isNotEmpty) rows.add(values.join('    '));
          }
          return rows.join('\n');
        case DocumentFileType.pptx:
          final document = await const PptxEngine().open(Uri.file(file.path));
          return document.slideTexts
              .asMap()
              .entries
              .map((entry) {
                return 'Slide ${entry.key + 1}\n${entry.value}';
              })
              .join('\n\n');
        case DocumentFileType.pdf:
        case DocumentFileType.image:
        case DocumentFileType.zip:
        case DocumentFileType.unknown:
          throw UnsupportedFileFailure(
            '${item.type.name} is not an Office file',
          );
      }
    });
  }
}
