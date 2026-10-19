import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/word_pdf_fixture.dart';

void main() {
  for (final pages in [1, 2, 5, 12]) {
    testWidgets(
      'review round-trip with $pages pages, Vietnamese, media and ink',
      (tester) async {
        await tester.runAsync(() async {
          final bytes = await wordPdfFixture(pages: pages);
          final source = OoxmlPackage.open(bytes);
          final doc = DocxDocument(OoxmlPackage.open(bytes));
          doc.reviewAuthor = 'Nguyễn B 😀';
          final index = doc.paragraphs.indexWhere(
            (p) => DocxDocument.paragraphText(
              p,
            ).startsWith('PAGE-${pages.toString().padLeft(2, '0')}'),
          );
          final original = DocxDocument.paragraphText(doc.paragraphs[index]);
          doc.selectText(index, 0, 7);
          final commentId = doc.addReviewComment('Nhận xét trang $pages');
          doc.setTrackChanges(true);
          doc.replaceParagraphText(index, '$original – bổ sung 😀');
          final encoded = doc.package.encode();
          validateDocxBytes(encoded);
          final reopened = DocxDocument(OoxmlPackage.open(encoded));
          expect(
            reopened.reviewState.changes.any((e) => e.author == 'Nguyễn B 😀'),
            isTrue,
          );
          expect(reopened.reviewComments.single.id, commentId);
          expect(
            reopened.reviewComments.single.anchorText,
            'PAGE-${pages.toString().padLeft(2, '0')}',
          );
          for (final name in source.partNames.where(
            (p) =>
                p.startsWith('word/media/') ||
                p.startsWith('customXml/') ||
                p.contains('header') ||
                p.contains('footer'),
          )) {
            expect(
              reopened.package.partBytes(name),
              source.partBytes(name),
              reason: name,
            );
          }
          reopened.decideAllChanges(accept: false);
          expect(
            DocxDocument.paragraphText(reopened.paragraphs[index]),
            original,
          );
          expect(reopened.reviewComments.single.text, 'Nhận xét trang $pages');
        });
      },
    );
  }
}
