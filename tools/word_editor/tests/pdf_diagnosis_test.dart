import 'dart:io';
import 'package:document_app/src/services/word_pdf/word_pdf_prepare.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const input = String.fromEnvironment('WORD_PDF_DIAGNOSTIC_INPUT');
  const root = String.fromEnvironment('WORD_PDF_DIAGNOSTIC_OUTPUT');
  test(
    'prepare an explicitly supplied diagnostic copy without logging content',
    () async {
      final bytes = await File(input).readAsBytes();
      validateWordPdfInput(bytes);
      final prepared = prepareWordPdfDocument(bytes);
      await Directory(root).create(recursive: true);
      await File('$root/render.docx').writeAsBytes(prepared.bytes);
      await File(
        '$root/ink.json',
      ).writeAsString(prepared.ink ?? '{"version":1,"strokes":[]}');
      if (const bool.fromEnvironment('WORD_PDF_DIAGNOSTIC_MERGE')) {
        final pages =
            Directory(root)
                .listSync()
                .whereType<File>()
                .where((f) => RegExp(r'/page-\d+\.pdf$').hasMatch(f.path))
                .toList()
              ..sort(
                (a, b) =>
                    int.parse(
                      RegExp(r'page-(\d+)').firstMatch(a.path)![1]!,
                    ).compareTo(
                      int.parse(RegExp(r'page-(\d+)').firstMatch(b.path)![1]!),
                    ),
              );
        final output = assembleWordPdfPages([
          for (final page in pages) await page.readAsBytes(),
        ]);
        expect(validateWordPdf(output), pages.length);
        await File('$root/converted.pdf').writeAsBytes(output);
      }
    },
    skip: input.isEmpty || root.isEmpty,
  );
}
