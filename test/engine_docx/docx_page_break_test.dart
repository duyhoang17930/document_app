import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

DocxDocument doc([String text = 'Đầu giữa cuối 😀']) =>
    DocxDocument(OoxmlPackage.open(LocalDocumentFactory.docx(text: text)));
int breaks(DocxDocument d) => d.xml
    .findAllElements('w:br')
    .where((e) => e.getAttribute('type', namespace: e.namespaceUri) == 'page')
    .length;
void main() {
  for (final offset in [0, 4, 16]) {
    test(
      'real page break at $offset preserves text, caret, snapshot and reopen',
      () {
        final d = doc();
        final original = d.plainText;
        final at = offset.clamp(0, original.length);
        d.selectText(0, at, at);
        final before = d.package.snapshot();
        d.insertPageBreak();
        expect(
          d.plainText,
          '${original.substring(0, at)}\n${original.substring(at)}',
        );
        expect(d.selectionRange, (at + 1, at + 1));
        expect(breaks(d), 1);
        final after = d.package.snapshot();
        d.package.restore(before);
        expect(breaks(d), 0);
        d.package.restore(after);
        expect(breaks(d), 1);
        final bytes = d.package.encode();
        validateDocxBytes(bytes);
        final reopened = DocxDocument(OoxmlPackage.open(bytes));
        expect(breaks(reopened), 1);
        expect(reopened.plainText, d.plainText);
      },
    );
  }
  for (final accept in [true, false]) {
    test(
      'tracked selection replacement ${accept ? 'accepts' : 'rejects'} the break and removed text',
      () {
        final d = doc('Đầu giữa cuối 😀');
        d.reviewAuthor = 'Nguyễn B';
        d.selectText(0, 4, 8);
        final comment = d.addReviewComment('Góp ý');
        d.setTrackChanges(true);
        d.selectText(0, 4, 8);
        d.insertPageBreak();
        expect(
          d.reviewState.changes.any((e) => e.kind == 'ins' && e.text == '\f'),
          isTrue,
        );
        expect(
          d.reviewState.changes.every((e) => e.author == 'Nguyễn B'),
          isTrue,
        );
        final reopened = DocxDocument(OoxmlPackage.open(d.package.encode()));
        reopened.decideAllChanges(accept: accept);
        expect(
          reopened.plainText,
          accept ? 'Đầu \n cuối 😀' : 'Đầu giữa cuối 😀',
        );
        expect(breaks(reopened), accept ? 1 : 0);
        expect(reopened.reviewComments.single.id, comment);
      },
    );
  }
  test(
    'replacing an existing line break creates an actual tracked page revision',
    () {
      final d = doc('A\nB');
      d.setTrackChanges(true);
      d.selectText(0, 1, 2);
      d.insertPageBreak();
      expect(breaks(d), 1);
      expect(d.reviewState.changes, hasLength(2));
      d.decideAllChanges(accept: false);
      expect(breaks(d), 0);
      expect(d.plainText, 'A\nB');
    },
  );
  test(
    'repeated newline insertion uses exact anchor rather than diff ambiguity',
    () {
      final d = doc('\nB');
      d.selectText(0, 0, 0);
      d.insertPageBreak();
      final nodes = DocxDocument.paragraphContent(d.paragraphs.first).toList();
      expect(
        nodes.first.getAttribute('type', namespace: nodes.first.namespaceUri),
        'page',
      );
      expect(
        nodes[1].getAttribute('type', namespace: nodes[1].namespaceUri),
        isNull,
      );
    },
  );
  test('table position is refused before changing document', () {
    final d = doc();
    d.insertTable(2, 2);
    // The table insertion selects its first cell.
    expect(d.isInTable, isTrue);
    final before = d.documentXml;
    expect(() => d.insertPageBreak(), throwsUnsupportedError);
    expect(d.documentXml, before);
  });
  test(
    'Save As preserves page break in the copy without overwriting source',
    () async {
      final root = await Directory.systemTemp.createTemp('page-break-save-as-');
      addTearDown(() => root.delete(recursive: true));
      final original = LocalDocumentFactory.docx(text: 'Original source');
      final source = await File(
        '${root.path}/original.docx',
      ).writeAsBytes(original);
      final d = doc('BEFORE AFTER');
      d.selectText(0, 7, 7);
      d.insertPageBreak();
      final files = SandboxFileService(root: Directory('${root.path}/copies'));
      final copy = await const DocxFileStore().saveAs(
        files,
        bytes: d.package.encode(),
        name: 'Page break copy',
      );
      final reopened = DocxDocument(OoxmlPackage.open(await files.read(copy)));
      expect(breaks(reopened), 1);
      expect(reopened.plainText, 'BEFORE \nAFTER');
      expect(await source.readAsBytes(), original);
    },
  );

  testWidgets(
    'save/open and real PDF retain inline page pagination',
    (tester) async {
      await tester.runAsync(() async {
        final d = doc('BEFORE AFTER');
        d.selectText(0, 7, 7);
        d.insertPageBreak();
        final root = await Directory.systemTemp.createTemp('page-break-');
        try {
          final file = Uri.file('${root.path}/break.docx');
          await const DocxEngine().save(d, file);
          final reopened = await const DocxEngine().open(file);
          expect(breaks(reopened), 1);
          final original = reopened.package.encode();
          final result = await const WordPdfService().convert(original);
          final rendered = pdf.PdfDocument(inputBytes: result);
          expect(rendered.pages.count, 2);
          final text = pdf.PdfTextExtractor(rendered);
          expect(
            text.extractText(startPageIndex: 0, endPageIndex: 0),
            contains('BEFORE'),
          );
          expect(
            text.extractText(startPageIndex: 0, endPageIndex: 0),
            isNot(contains('AFTER')),
          );
          expect(
            text.extractText(startPageIndex: 1, endPageIndex: 1),
            contains('AFTER'),
          );
          rendered.dispose();
          expect(breaks(reopened), 1);
        } finally {
          await root.delete(recursive: true);
        }
      });
    },
    skip:
        !Platform.isLinux ||
        !File('/usr/lib/libreoffice/program/soffice.bin').existsSync(),
  );
}
