import 'dart:convert';
import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:document_app/src/services/tool_output_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=';

void main() {
  test('calculates independent 150, 200 and 300 DPI pixel dimensions', () {
    for (final expected in const [
      (dpi: 150, width: 1240, height: 1754),
      (dpi: 200, width: 1654, height: 2339),
      (dpi: 300, width: 2480, height: 3508),
    ]) {
      final size = pdfImagePixelSize(
        pageWidthPoints: PdfPageFormat.a4.width,
        pageHeightPoints: PdfPageFormat.a4.height,
        options: PdfImageExportOptions(dpi: expected.dpi),
      );
      expect(size.width, expected.width);
      expect(size.height, expected.height);
      expect(
        size.width / size.height,
        closeTo(PdfPageFormat.a4.width / PdfPageFormat.a4.height, 0.001),
      );
    }
  });

  test('preserves portrait and landscape aspect ratios', () {
    final portrait = pdfImagePixelSize(
      pageWidthPoints: PdfPageFormat.a4.width,
      pageHeightPoints: PdfPageFormat.a4.height,
      options: const PdfImageExportOptions(),
    );
    final landscape = pdfImagePixelSize(
      pageWidthPoints: PdfPageFormat.a4.height,
      pageHeightPoints: PdfPageFormat.a4.width,
      options: const PdfImageExportOptions(),
    );

    expect(portrait.width, landscape.height);
    expect(portrait.height, landscape.width);
  });

  test('rejects invalid and over-budget page sizes before rendering', () {
    expect(
      () => pdfImagePixelSize(
        pageWidthPoints: double.nan,
        pageHeightPoints: PdfPageFormat.a4.height,
        options: const PdfImageExportOptions(),
      ),
      throwsA(isA<PdfToolFailure>()),
    );
    expect(
      () => pdfImagePixelSize(
        pageWidthPoints: PdfPageFormat.a4.width,
        pageHeightPoints: PdfPageFormat.a4.height,
        options: const PdfImageExportOptions(dpi: 300, maxDimension: 2000),
      ),
      throwsA(isA<PdfToolFailure>()),
    );
  });

  test('staged preview and saved file use identical PNG bytes', () async {
    final staging = await Directory.systemTemp.createTemp('pdf-image-preview-');
    final library = await Directory.systemTemp.createTemp('pdf-image-library-');
    final source = File('${staging.path}${Platform.pathSeparator}page.png');
    final png = base64Decode(_onePixelPng);
    await source.writeAsBytes(png, flush: true);
    final database = DocumentAppDatabase.memory();
    final repository = DriftFileRepository(database);
    var cleanupCalls = 0;
    final draft = ToolOutputDraft(
      primary: ToolOutputPart.staged(
        name: 'page-1.png',
        type: DocumentFileType.image,
        stagedFile: source,
      ),
      cleanup: () async {
        cleanupCalls++;
        if (await staging.exists()) await staging.delete(recursive: true);
      },
    );
    addTearDown(() async {
      await draft.dispose();
      await database.close();
      if (await library.exists()) await library.delete(recursive: true);
    });

    expect(draft.primary.stagedFile, source);
    expect(await draft.primary.readBytes(), png);
    final store = LocalToolOutputStore(
      fileService: SandboxFileService(root: library),
      repository: repository,
      persistMetadata: () async {},
    );
    await store.save(draft.parts);

    final saved = await repository.list();
    expect(saved, hasLength(1));
    final savedPath = (saved.single.location as SandboxLocation).path;
    expect(await File(savedPath).readAsBytes(), png);
    expect(await source.readAsBytes(), png);

    await draft.dispose();
    await draft.dispose();
    expect(cleanupCalls, 1);
    expect(await staging.exists(), isFalse);
  });

  test(
    'startup cleanup removes only stale PDF image staging directories',
    () async {
      final root = await Directory.systemTemp.createTemp('pdf-image-cleanup-');
      addTearDown(() async {
        if (await root.exists()) await root.delete(recursive: true);
      });
      final now = DateTime(2026, 10, 26, 12);
      final stale = await root.createTemp(
        OfflineDocumentToolService.pdfImageStagingPrefix,
      );
      final staleMarker = File('${stale.path}${Platform.pathSeparator}.active');
      await staleMarker.writeAsString('orphan', flush: true);
      await staleMarker.setLastModified(now.subtract(const Duration(days: 2)));
      final active = await root.createTemp(
        OfflineDocumentToolService.pdfImageStagingPrefix,
      );
      await File(
        '${active.path}${Platform.pathSeparator}.active',
      ).writeAsString('active', flush: true);
      final unrelated = Directory(
        '${root.path}${Platform.pathSeparator}other-temp-directory',
      );
      await unrelated.create();

      final removed =
          await OfflineDocumentToolService.cleanupStalePdfImageStaging(
            temporaryDirectory: root,
            now: now,
          );

      expect(removed, 1);
      expect(await stale.exists(), isFalse);
      expect(await active.exists(), isTrue);
      expect(await unrelated.exists(), isTrue);
    },
  );
}
