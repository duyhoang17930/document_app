import 'dart:io';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;

void main() {
  testWidgets(
    'LibreOffice round-trip retains reviews; PDF hides markup without deciding',
    (tester) async {
      await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp('review-interop-');
        try {
          final doc = DocxDocument(
            OoxmlPackage.open(
              LocalDocumentFactory.docx(text: 'OLD REVIEW TEXT'),
            ),
          );
          doc.reviewAuthor = 'Reviewer B';
          doc.selectText(0, 0, 3);
          doc.addReviewComment('Review comment');
          doc.setTrackChanges(true);
          doc.replaceParagraphText(0, 'NEW REVIEW TEXT');
          final source = doc.package.encode();
          final input = File('${root.path}/review.docx');
          await input.writeAsBytes(source);
          final roundtrip = await Directory('${root.path}/roundtrip').create();
          final profile = Directory('${root.path}/profile');
          var result = await Process.run(
            '/usr/lib/libreoffice/program/soffice.bin',
            [
              '-env:UserInstallation=${profile.uri}',
              '--headless',
              '--nologo',
              '--convert-to',
              'docx:Office Open XML Text',
              '--outdir',
              roundtrip.path,
              input.path,
            ],
            environment: {'SAL_USE_VCLPLUGIN': 'svp'},
          );
          if (result.exitCode == 81) {
            result = await Process.run(
              '/usr/lib/libreoffice/program/soffice.bin',
              [
                '-env:UserInstallation=${profile.uri}',
                '--headless',
                '--nologo',
                '--convert-to',
                'docx:Office Open XML Text',
                '--outdir',
                roundtrip.path,
                input.path,
              ],
              environment: {'SAL_USE_VCLPLUGIN': 'svp'},
            );
          }
          expect(result.exitCode, 0, reason: '${result.stderr}');
          final back = DocxDocument(
            OoxmlPackage.open(
              await File('${roundtrip.path}/review.docx').readAsBytes(),
            ),
          );
          expect(
            back.reviewState.changes.length,
            doc.reviewState.changes.length,
          );
          expect(
            back.reviewState.changes.every((e) => e.author == 'Reviewer B'),
            isTrue,
          );
          expect(back.reviewComments.single.text, 'Review comment');
          back.decideAllChanges(accept: false);
          expect(back.plainText, 'OLD REVIEW TEXT');
          final output = await const WordPdfService().convert(source);
          const artifactPath = String.fromEnvironment('REVIEW_ARTIFACT_DIR');
          if (artifactPath.isNotEmpty) {
            final artifacts = await Directory(
              artifactPath,
            ).create(recursive: true);
            await File('${artifacts.path}/review.docx').writeAsBytes(source);
            await File(
              '${artifacts.path}/libreoffice-roundtrip.docx',
            ).writeAsBytes(
              await File('${roundtrip.path}/review.docx').readAsBytes(),
            );
            await File('${artifacts.path}/final.pdf').writeAsBytes(output);
          }
          final rendered = pdf.PdfDocument(inputBytes: output);
          final text = pdf.PdfTextExtractor(rendered).extractText();
          rendered.dispose();
          expect(
            text.replaceAll(RegExp(r'\s+'), ' '),
            contains('NEW REVIEW TEXT'),
          );
          expect(text, isNot(contains('OLD')));
          expect(text, isNot(contains('Review comment')));
          expect(await input.readAsBytes(), source);
          expect(doc.reviewState.changes, isNotEmpty);
          expect(doc.reviewComments, hasLength(1));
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
