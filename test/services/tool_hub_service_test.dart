import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:document_app/src/services/tool_output_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_document/pdf_document.dart' as pdf_doc;

const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=';

Future<FileItem> _file(
  Directory directory,
  String name,
  List<int> bytes,
) async {
  final target = File('${directory.path}${Platform.pathSeparator}$name');
  await target.writeAsBytes(bytes);
  return FileItem(
    id: target.path,
    name: name,
    type: DocumentFileType.fromFileName(name),
    location: SandboxLocation(target.path),
    sizeBytes: bytes.length,
    modifiedAt: DateTime.now(),
  );
}

void main() {
  test('printable PDF uses the selected PDF bytes', () async {
    final directory = await Directory.systemTemp.createTemp('tool-hub-print-');
    addTearDown(() => directory.delete(recursive: true));
    final tools = OfflineDocumentToolService(
      fileService: SandboxFileService(root: directory),
    );
    final sourceBytes = await const DefaultPdfExportService()
        .createBlankDocument(title: 'Selected content');
    final source = await _file(directory, 'selected.pdf', sourceBytes);

    expect(await tools.printablePdf(source), sourceBytes);
  });

  test('image-to-PDF produces a valid PDF with one page', () async {
    final directory = await Directory.systemTemp.createTemp('tool-hub-image-');
    addTearDown(() => directory.delete(recursive: true));
    final tools = OfflineDocumentToolService(
      fileService: SandboxFileService(root: directory),
    );
    final image = await _file(
      directory,
      'source.png',
      base64Decode(_onePixelPng),
    );

    final output = await tools.imagesToPdf([image]);
    expect(pdf_doc.PdfDocument.open(output).pageCount, 1);
  });

  test('compression creates a ZIP containing every selected source', () async {
    final directory = await Directory.systemTemp.createTemp('tool-hub-zip-');
    addTearDown(() => directory.delete(recursive: true));
    final tools = OfflineDocumentToolService(
      fileService: SandboxFileService(root: directory),
    );
    final first = await _file(directory, 'first.txt', <int>[1, 2, 3]);
    final second = await _file(directory, 'second.bin', <int>[4, 5, 6]);

    final output = await tools.compressFiles([first, second]);
    final archive = ZipDecoder().decodeBytes(output);
    expect(
      archive.files.map((file) => file.name),
      containsAll(['first.txt', 'second.bin']),
    );
    expect(
      archive.files.firstWhere((file) => file.name == 'first.txt').content,
      <int>[1, 2, 3],
    );
  });

  test('corrupt selected formats fail before conversion', () async {
    final directory = await Directory.systemTemp.createTemp(
      'tool-hub-invalid-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final tools = OfflineDocumentToolService(
      fileService: SandboxFileService(root: directory),
    );
    final source = await _file(directory, 'broken.pdf', <int>[1, 2, 3]);

    expect(
      () => tools.printablePdf(source),
      throwsA(isA<CorruptFileFailure>()),
    );
  });

  test(
    'generated output is saved and registered without overwriting input',
    () async {
      final directory = await Directory.systemTemp.createTemp('tool-hub-save-');
      addTearDown(() => directory.delete(recursive: true));
      final database = DocumentAppDatabase.memory();
      addTearDown(database.close);
      final repository = DriftFileRepository(database);
      final service = SandboxFileService(root: directory);
      final source = await _file(directory, 'source.pdf', <int>[
        37,
        80,
        68,
        70,
      ]);
      final output = ToolOutputPart(
        name: 'source-copy.pdf',
        type: DocumentFileType.pdf,
        bytes: Uint8List.fromList(<int>[37, 80, 68, 70, 1]),
      );

      final saved = await LocalToolOutputStore(
        fileService: service,
        repository: repository,
        persistMetadata: () async {},
      ).save([output]);

      expect(saved, hasLength(1));
      expect(await repository.findById(saved.single.id), isNotNull);
      expect(
        await File((source.location as SandboxLocation).path).readAsBytes(),
        <int>[37, 80, 68, 70],
      );
    },
  );
}
