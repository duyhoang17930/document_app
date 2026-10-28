import 'dart:io';
import 'dart:typed_data';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('discovers the complete offline template catalog', () {
    final definitions = LocalDocumentTemplateLibrary.definitions;
    expect(definitions, hasLength(27));
    expect(definitions.map((item) => item.id).toSet(), hasLength(27));
    expect(
      definitions.where((item) => item.type == DocumentFileType.docx),
      hasLength(12),
    );
    expect(
      definitions.where((item) => item.type == DocumentFileType.xlsx),
      hasLength(9),
    );
    expect(
      definitions.where((item) => item.type == DocumentFileType.pptx),
      hasLength(6),
    );
  });

  test('every template opens, saves, and preserves its source bytes', () async {
    final directory = await Directory.systemTemp.createTemp(
      'document-app-templates-',
    );
    try {
      for (final definition in LocalDocumentTemplateLibrary.definitions) {
        final sourceBytes = LocalDocumentTemplateLibrary.bytes(definition.id);
        final source = File(
          '${directory.path}${Platform.pathSeparator}source-${definition.id}.${definition.extension}',
        );
        final target = File(
          '${directory.path}${Platform.pathSeparator}output-${definition.id}.${definition.extension}',
        );
        await source.writeAsBytes(sourceBytes, flush: true);

        switch (definition.type) {
          case DocumentFileType.docx:
            final engine = const DocxEngine();
            final document = await engine.open(Uri.file(source.path));
            expect(document.plainText, contains(definition.previewLines.first));
            await engine.save(document, Uri.file(target.path));
            final reopened = await engine.open(Uri.file(target.path));
            expect(reopened.plainText, contains(definition.previewLines.first));
          case DocumentFileType.xlsx:
            final engine = const XlsxEngine();
            final document = await engine.open(Uri.file(source.path));
            expect(document.readCell('A1').value, isNotEmpty);
            await engine.save(document, Uri.file(target.path));
            final reopened = await engine.open(Uri.file(target.path));
            expect(reopened.readCell('A1').value, isNotEmpty);
          case DocumentFileType.pptx:
            final engine = const PptxEngine();
            final document = await engine.open(Uri.file(source.path));
            expect(
              document.slideTexts.first,
              contains(definition.previewLines.first),
            );
            await engine.save(document, Uri.file(target.path));
            final reopened = await engine.open(Uri.file(target.path));
            expect(
              reopened.slideTexts.first,
              contains(definition.previewLines.first),
            );
          case DocumentFileType.pdf:
          case DocumentFileType.image:
          case DocumentFileType.zip:
          case DocumentFileType.unknown:
            fail('Unexpected template type: ${definition.type}');
        }

        expect(await source.readAsBytes(), sourceBytes);
        expect(await target.length(), greaterThan(0));
      }
    } finally {
      if (await directory.exists()) await directory.delete(recursive: true);
    }
  });

  test(
    'created template files register in the persistent repository',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'document-app-template-repository-',
      );
      final database = DocumentAppDatabase.memory();
      final repository = DriftFileRepository(database);
      final service = SandboxFileService(root: directory);
      try {
        final definition = LocalDocumentTemplateLibrary.definition(
          'personal-budget',
        );
        final item = await service.importBytes(
          bytes: LocalDocumentTemplateLibrary.bytes(definition.id),
          name: '${definition.fileName}.${definition.extension}',
        );
        await repository.save(item);
        final restored = await repository.findById(item.id);
        expect(restored?.type, DocumentFileType.xlsx);
        expect(restored?.sizeBytes, greaterThan(0));
        expect(await service.read(restored!), isA<Uint8List>());
      } finally {
        await database.close();
        if (await directory.exists()) await directory.delete(recursive: true);
      }
    },
  );
}
