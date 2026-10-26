import 'dart:io';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/src/services/office_pdf_exporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

const _contentChecks = <String, List<String>>{
  'assets/templates/raw/pptx/business-productivity.pptx': [
    'Lorem Ipsum is text of the printing and typesetting industry.',
    '45%',
    '10%',
    'Our Team around the world',
    'Sed ut perspiciatis unde omnis iste natus error sit voluptatem accusantium doloremque laudantium, totam rem aperiam, eaque ipsa quae ab illo inventore veritatis et quasi architecto beatae vitae dicta sunt explicabo.',
    'Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum.',
  ],
  'assets/templates/raw/pptx/event-celebration.pptx': [
    'opportunity sizing',
    'mirjam@contoso.com',
    'commences',
    'subscribers',
    'kicks off',
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('preserves the previously missing PPTX text in PDF output', () async {
    for (final entry in _contentChecks.entries) {
      final source = await File(entry.key).readAsBytes();
      final model = PresentationDocument(OoxmlPackage.open(source));

      if (entry.key.contains('business-productivity')) {
        expect(
          model
              .visualObjects('ppt/slides/slide6.xml')
              .any(
                (object) =>
                    object.preset == 'ellipse' &&
                    object.fill == 'FFFFFF' &&
                    (object.fillOpacity - 0.19).abs() < 0.0001,
              ),
          isTrue,
          reason: 'The percentage labels need the source circle transparency.',
        );
      }

      final output = await OfficePdfExporter.presentation(model);
      final pdf = sf.PdfDocument(inputBytes: output);
      try {
        final text = _normalize(sf.PdfTextExtractor(pdf).extractText());
        for (final token in entry.value) {
          expect(
            text,
            contains(_normalize(token)),
            reason: '${entry.key} is missing "$token" from PDF text.',
          );
        }
      } finally {
        pdf.dispose();
      }

      expect(await File(entry.key).readAsBytes(), source);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}

String _normalize(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
