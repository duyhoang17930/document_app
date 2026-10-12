import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import 'local_document_library.dart';

/// Offline transformations that can be performed without a backend.
///
/// The service intentionally creates new output files for conversions. Source
/// files are never overwritten by a best-effort conversion.
final class OfflineDocumentToolService {
  const OfflineDocumentToolService();

  Future<Uint8List> officeToPdf(FileItem item) async {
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
      return LocalDocumentFactory.docx(
        text: source.isEmpty ? 'No extractable PDF text was found.' : source,
      );
    } finally {
      await document.dispose();
    }
  }

  Future<Uint8List> pdfToImage(FileItem item, {int pageNumber = 1}) async {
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

  Future<Uint8List> mergePdfs(List<FileItem> items) async {
    if (items.length < 2) {
      throw const FormatException('Select at least two PDF files to merge.');
    }
    final sources = <PdfDocument>[];
    final target = await PdfDocument.createNew(sourceName: 'merged-document');
    try {
      for (final item in items) {
        final source = await PdfDocument.openFile(_path(item));
        sources.add(source);
      }
      target.pages = [for (final source in sources) ...source.pages];
      return await target.encodePdf();
    } finally {
      await target.dispose();
      for (final source in sources) {
        await source.dispose();
      }
    }
  }

  Future<List<Uint8List>> splitPdf(FileItem item) async {
    final source = await PdfDocument.openFile(_path(item));
    try {
      final outputs = <Uint8List>[];
      for (var index = 0; index < source.pages.length; index++) {
        final pageDocument = await PdfDocument.createNew(
          sourceName: 'split-page-${index + 1}',
        );
        try {
          pageDocument.pages = [source.pages[index]];
          outputs.add(await pageDocument.encodePdf());
        } finally {
          await pageDocument.dispose();
        }
      }
      return outputs;
    } finally {
      await source.dispose();
    }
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
