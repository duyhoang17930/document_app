import 'dart:io';
import 'package:archive/archive.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/zip_archive_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('truncated archives are rejected rather than displayed as empty', () {
    final bytes = ZipEncoder().encode(
      Archive()..addFile(ArchiveFile.bytes('file.txt', [1, 2, 3])),
    );
    expect(
      () => ZipArchiveService().read(bytes.sublist(0, bytes.length - 22)),
      throwsFormatException,
    );
  });
  test('corrupt CRC and forged sizes are rejected before import', () async {
    final root = await Directory.systemTemp.createTemp('zip-corrupt-');
    addTearDown(() => root.delete(recursive: true));
    final service = ZipArchiveService();
    final files = SandboxFileService(root: root);
    final bytes = ZipEncoder().encode(
      Archive()
        ..addFile(ArchiveFile.bytes('data.png', List.filled(100000, 42))),
    );
    final corrupt = service.read(bytes).single..crc32 = 0;
    await expectLater(service.extract(corrupt, files), throwsFormatException);
    final forged = service.read(bytes).single..size = 1;
    await expectLater(service.extract(forged, files), throwsFormatException);
    expect(await root.list().toList(), isEmpty);
  });
  test(
    'ZIP detection handles uppercase extensions and old unknown records',
    () async {
      expect(
        DocumentFileType.fromFileName('Archive.ZIP'),
        DocumentFileType.zip,
      );
      final db = DocumentAppDatabase.memory();
      addTearDown(db.close);
      final repository = DriftFileRepository(db);
      await repository.save(
        FileItem(
          id: 'legacy',
          name: 'Archive.ZIP',
          type: DocumentFileType.unknown,
          location: const MissingLocation('archive'),
          sizeBytes: 0,
          modifiedAt: DateTime.now(),
        ),
      );
      expect((await repository.findById('legacy'))!.type, DocumentFileType.zip);
      expect(await repository.list(type: DocumentFileType.zip), hasLength(1));
    },
  );

  test(
    'archive extraction stays in sandbox and preserves duplicate files',
    () async {
      final root = await Directory.systemTemp.createTemp('zip-extract-');
      addTearDown(() => root.delete(recursive: true));
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('../../same.png', [1, 2, 3]))
        ..addFile(ArchiveFile.bytes(r'C:\outside\same.png', [4, 5]))
        ..addFile(ArchiveFile.directory('empty/'));
      final service = ZipArchiveService();
      final entries = service.read(ZipEncoder().encode(archive));
      expect(entries, hasLength(2));
      final files = SandboxFileService(root: root);
      final first = await service.extract(entries[0], files);
      final second = await service.extract(entries[1], files);
      expect(first.type, DocumentFileType.image);
      expect(second.name, isNot(first.name));
      expect(await files.read(first), [1, 2, 3]);
      expect(await files.read(second), [4, 5]);
      expect(
        File((first.location as SandboxLocation).path).parent.path,
        root.path,
      );
      expect(
        File((second.location as SandboxLocation).path).parent.path,
        root.path,
      );
    },
  );

  test(
    'empty archives open; oversized entries and symlinks cannot extract',
    () async {
      final service = ZipArchiveService();
      expect(service.read(ZipEncoder().encode(Archive())), isEmpty);
      final root = await Directory.systemTemp.createTemp('zip-limits-');
      addTearDown(() => root.delete(recursive: true));
      final oversized = ArchiveFile(
        'large.bin',
        ZipArchiveService.maxEntrySize + 1,
        [0],
      );
      await expectLater(
        service.extract(oversized, SandboxFileService(root: root)),
        throwsFormatException,
      );
      final link = ArchiveFile.bytes('link', [])
        ..symbolicLink = '../../outside';
      await expectLater(
        service.extract(link, SandboxFileService(root: root)),
        throwsFormatException,
      );
    },
  );
}
