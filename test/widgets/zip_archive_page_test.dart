import 'dart:io';
import 'package:archive/archive.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/screens/zip_archive_page.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('ZIP browser lists entries and opens extracted supported files', (
    tester,
  ) async {
    late Directory root;
    late SandboxFileService files;
    late FileItem zip;
    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('zip-browser-');
      files = SandboxFileService(root: root);
      zip = await files.importBytes(
        name: 'Archive.zip',
        bytes: ZipEncoder().encode(
          Archive()
            ..addFile(ArchiveFile.bytes('folder/report.pdf', [37, 80, 68, 70]))
            ..addFile(ArchiveFile.bytes('notes.xyz', [1])),
        ),
      );
    });
    FileItem? opened;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => ZipArchivePage(item: zip, fileService: files),
        ),
        GoRoute(
          path: '/editor',
          builder: (_, state) {
            opened = state.extra! as FileItem;
            return Scaffold(body: Text('Opened ${opened!.name}'));
          },
        ),
      ],
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    expect(find.text('folder/report.pdf'), findsOneWidget);
    expect(find.text('notes.xyz'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('folder/report.pdf'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Opened report.pdf'), findsOneWidget);
    expect(opened!.type, DocumentFileType.pdf);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    await tester.runAsync(() => root.delete(recursive: true));
  });
}
