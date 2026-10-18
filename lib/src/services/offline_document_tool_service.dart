import 'dart:io';
import 'package:pdf_cos/pdf_cos.dart' show CosPasswordException;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as document_pdf;
import 'package:pdfrx/pdfrx.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import 'local_document_library.dart';
import 'tool_file_picker.dart';
import 'office_pdf_exporter.dart';
import 'word_pdf/word_pdf_service.dart';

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
  const OfflineDocumentToolService({this.wordPdf = const WordPdfService()});
  final WordPdfService wordPdf;

  /// Reads a file only after checking that its app-owned path still exists.
  /// External/device files are materialized into the app sandbox by
  /// [ToolFilePicker] before this service is called.
  Future<Uint8List> readBytes(FileItem item) async {
    final file = File(_path(item));
    if (!await file.exists()) throw NotFoundFailure(item.name);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) throw const CorruptFileFailure();
      return Uint8List.fromList(bytes);
    } on FileSystemException {
      throw const PermissionFailure();
    }
  }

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
          await const DocxEngine().open(Uri.file(_path(item)));
        case DocumentFileType.xlsx:
          await const XlsxEngine().open(Uri.file(_path(item)));
        case DocumentFileType.pptx:
          await const PptxEngine().open(Uri.file(_path(item)));
        case DocumentFileType.image:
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
  }) async {
    if (items.isEmpty) {
      throw const FormatException('Select at least one image.');
    }
    final images = <Uint8List>[];
    for (var index = 0; index < items.length; index++) {
      _throwIfCancelled(isCancelled);
      await validateInput(
        items[index],
        allowedTypes: const {DocumentFileType.image},
      );
      images.add(await readBytes(items[index]));
      onProgress?.call(index + 1, items.length + 1);
    }
    final output = await const DefaultImageToPdfService().convert(images);
    _validatePdfOutput(output);
    onProgress?.call(items.length + 1, items.length + 1);
    return output;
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
        await File(_path(item)).readAsBytes(),
        cancellation: cancellation,
        onProgress: onWordPdfProgress,
      );
    }
    if (item.type == DocumentFileType.xlsx) {
      return OfficePdfExporter.spreadsheet(
        await const XlsxEngine().open(Uri.file(_path(item))),
        preserveLayout: preserveSpreadsheetLayout,
      );
    }
    if (item.type == DocumentFileType.pptx) {
      return OfficePdfExporter.presentation(
        await const PptxEngine().open(Uri.file(_path(item))),
      );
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

  Future<Uint8List> pdfToWord(FileItem item) async {
    await validateInput(item, allowedTypes: const {DocumentFileType.pdf});
    final document = await PdfDocument.openFile(_path(item));
    try {
      final pages = <String>[];
      for (final page in document.pages) {
        final text = await page.loadText();
        if (text != null && text.fullText.trim().isNotEmpty) {
          pages.add(text.fullText.trim());
        }
      }
      final source = pages.join('\n\n');
      final output = LocalDocumentFactory.docx(
        text: source.isEmpty ? 'No extractable PDF text was found.' : source,
      );
      try {
        final package = OoxmlPackage.open(output);
        if (!package.partNames.contains('word/document.xml')) {
          throw const CorruptFileFailure();
        }
      } on CoreFailure {
        rethrow;
      } on Object {
        throw const PdfToolFailure('The generated DOCX is invalid.');
      }
      return output;
    } finally {
      await document.dispose();
    }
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
  }) async {
    await validateInput(
      item,
      allowedTypes: const {DocumentFileType.pdf},
      password: password,
    );
    final document = await PdfDocument.openFile(
      _path(item),
      passwordProvider: () => password,
      firstAttemptByEmptyPassword: password.isEmpty,
    );
    try {
      final images = <Uint8List>[];
      for (final page in document.pages) {
        _throwIfCancelled(isCancelled);
        final rendered = await page.render(fullWidth: 1600);
        if (rendered == null) {
          throw const PdfToolFailure('A PDF page could not be rendered.');
        }
        try {
          final image = await rendered.createImage();
          try {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            if (data == null) {
              throw const PdfToolFailure('PNG encoding failed.');
            }
            images.add(data.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        } finally {
          rendered.dispose();
        }
        onProgress?.call(images.length, document.pages.length);
      }
      return images;
    } finally {
      await document.dispose();
    }
  }

  Future<Uint8List> pdfToImage(FileItem item, {int pageNumber = 1}) async {
    await validateInput(item, allowedTypes: const {DocumentFileType.pdf});
    final document = await PdfDocument.openFile(_path(item));
    try {
      if (document.pages.isEmpty ||
          pageNumber < 1 ||
          pageNumber > document.pages.length) {
        throw const FormatException('The PDF has no renderable pages.');
      }
      final rendered = await document.pages[pageNumber - 1].render(
        fullWidth: 1600,
      );
      if (rendered == null) {
        throw const FormatException('The PDF page could not be rendered.');
      }
      final image = await rendered.createImage();
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw const FormatException('PNG encoding failed.');
        return data.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      await document.dispose();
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
        Uint8List.fromList(await File(_path(items[index])).readAsBytes()),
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
    final bytes = Uint8List.fromList(await File(_path(item)).readAsBytes());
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
    final input = Uint8List.fromList(await File(_path(item)).readAsBytes());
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
    final input = Uint8List.fromList(await File(_path(item)).readAsBytes());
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

  Future<String> _readOfficeText(FileItem item) async {
    final path = _path(item);
    switch (item.type) {
      case DocumentFileType.docx:
        final document = await const DocxEngine().open(Uri.file(path));
        return document.plainText;
      case DocumentFileType.xlsx:
        final document = await const XlsxEngine().open(Uri.file(path));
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
        final document = await const PptxEngine().open(Uri.file(path));
        return document.slideTexts
            .asMap()
            .entries
            .map((entry) {
              return 'Slide ${entry.key + 1}\n${entry.value}';
            })
            .join('\n\n');
      case DocumentFileType.pdf:
      case DocumentFileType.image:
      case DocumentFileType.unknown:
        throw UnsupportedFileFailure('${item.type.name} is not an Office file');
    }
  }

  String _path(FileItem item) {
    final location = item.location;
    if (location is SandboxLocation) return location.path;
    throw const UnsupportedFileFailure('The selected file is not local.');
  }
}
