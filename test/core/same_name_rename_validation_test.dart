import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;
  late Directory sandbox;
  late SandboxFileService service;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'document-app-same-name-rename-',
    );
    sandbox = Directory(
      '${temporaryRoot.path}${Platform.pathSeparator}sandbox',
    );
    await sandbox.create();
    service = SandboxFileService(root: sandbox);
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  FileItem itemAt(String path, String name) => FileItem(
    id: 'fixture-${name.hashCode}-${path.hashCode}',
    name: name,
    type: DocumentFileType.fromFileName(name),
    location: SandboxLocation(path),
    sizeBytes: 3,
    modifiedAt: DateTime.utc(2026),
  );

  Future<String> hash(File file) async =>
      sha256.convert(await file.readAsBytes()).toString();

  test('same-name rename rejects an external sentinel before commit', () async {
    final sentinel = File(
      '${temporaryRoot.path}${Platform.pathSeparator}sentinel.pdf',
    )..writeAsBytesSync([7, 8, 9]);
    final externalItem = itemAt(sentinel.path, 'sentinel.pdf');
    final hashBefore = await hash(sentinel);
    final repositoryRows = <String, FileItem>{externalItem.id: externalItem};
    var commitCalls = 0;

    await expectLater(
      service.rename(
        externalItem,
        externalItem.name,
        commit: (renamed) async {
          commitCalls++;
          repositoryRows[renamed.id] = renamed;
        },
      ),
      throwsA(isA<PermissionFailure>()),
    );

    expect(commitCalls, 0);
    expect(identical(repositoryRows[externalItem.id], externalItem), isTrue);
    expect(await hash(sentinel), hashBefore);
    expect(await sentinel.readAsBytes(), [7, 8, 9]);
  });

  test('valid same-name rename is a side-effect-free no-op', () async {
    final item = await service.importBytes(
      bytes: [1, 2, 3, 4],
      name: 'same-name.pdf',
    );
    final source = File((item.location as SandboxLocation).path);
    final hashBefore = await hash(source);
    final repositoryRows = <String, FileItem>{item.id: item};
    final entriesBefore =
        (await sandbox
              .list(followLinks: false)
              .map((entry) => entry.path)
              .toList())
          ..sort();
    var commitCalls = 0;

    final result = await service.rename(
      item,
      item.name,
      commit: (renamed) async {
        commitCalls++;
        repositoryRows[renamed.id] = renamed;
      },
    );

    expect(identical(result, item), isTrue);
    expect(commitCalls, 0);
    expect(identical(repositoryRows[item.id], item), isTrue);
    expect(result.id, item.id);
    expect(result.name, item.name);
    expect(result.location, item.location);
    expect(result.sizeBytes, item.sizeBytes);
    expect(result.modifiedAt, item.modifiedAt);
    expect(await hash(source), hashBefore);
    final entriesAfter =
        (await sandbox
              .list(followLinks: false)
              .map((entry) => entry.path)
              .toList())
          ..sort();
    expect(entriesAfter, entriesBefore);
  });

  test('same-name traversal and sibling-prefix paths are rejected', () async {
    final traversalSentinel = File(
      '${temporaryRoot.path}${Platform.pathSeparator}sentinel.pdf',
    )..writeAsBytesSync([11, 12, 13]);
    final siblingRoot = Directory('${sandbox.path}-backup');
    await siblingRoot.create();
    final siblingSentinel = File(
      '${siblingRoot.path}${Platform.pathSeparator}sentinel.pdf',
    )..writeAsBytesSync([21, 22, 23]);
    final traversalItem = itemAt(
      '${sandbox.path}${Platform.pathSeparator}..'
          '${Platform.pathSeparator}sentinel.pdf',
      'sentinel.pdf',
    );
    final siblingItem = itemAt(siblingSentinel.path, 'sentinel.pdf');
    final traversalHash = await hash(traversalSentinel);
    final siblingHash = await hash(siblingSentinel);

    await expectLater(
      service.rename(traversalItem, traversalItem.name),
      throwsA(isA<PermissionFailure>()),
    );
    await expectLater(
      service.rename(siblingItem, siblingItem.name),
      throwsA(isA<PermissionFailure>()),
    );

    expect(await hash(traversalSentinel), traversalHash);
    expect(await hash(siblingSentinel), siblingHash);
    expect(await traversalSentinel.readAsBytes(), [11, 12, 13]);
    expect(await siblingSentinel.readAsBytes(), [21, 22, 23]);
  });

  test(
    'same-name symlink escapes are rejected',
    skip: Platform.isWindows
        ? 'Creating symlinks requires administrator privileges in this Windows environment.'
        : false,
    () async {
      final outside = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}outside',
      );
      await outside.create();
      final sentinel = File(
        '${outside.path}${Platform.pathSeparator}sentinel.pdf',
      )..writeAsBytesSync([24, 25, 26]);
      final sentinelHash = await hash(sentinel);
      final parentLink = Link(
        '${sandbox.path}${Platform.pathSeparator}linked-parent',
      );
      await parentLink.create(outside.path);
      final fileLink = Link(
        '${sandbox.path}${Platform.pathSeparator}sentinel.pdf',
      );
      await fileLink.create(sentinel.path);

      final linkedParentItem = itemAt(
        '${parentLink.path}${Platform.pathSeparator}sentinel.pdf',
        'sentinel.pdf',
      );
      final linkedFileItem = itemAt(fileLink.path, 'sentinel.pdf');
      await expectLater(
        service.rename(linkedParentItem, linkedParentItem.name),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.rename(linkedFileItem, linkedFileItem.name),
        throwsA(isA<PermissionFailure>()),
      );
      expect(await hash(sentinel), sentinelHash);
      expect(await sentinel.readAsBytes(), [24, 25, 26]);
    },
  );

  test(
    'same-name rename rejects missing, directory and mismatched metadata',
    () async {
      final missing = itemAt(
        '${sandbox.path}${Platform.pathSeparator}missing.pdf',
        'missing.pdf',
      );
      final directory = Directory(
        '${sandbox.path}${Platform.pathSeparator}folder.pdf',
      );
      await directory.create();
      final directoryItem = itemAt(directory.path, 'folder.pdf');
      final actual = File('${sandbox.path}${Platform.pathSeparator}actual.pdf')
        ..writeAsBytesSync([31, 32, 33]);
      final mismatchedMetadata = itemAt(actual.path, 'claimed.pdf');
      final actualHash = await hash(actual);

      await expectLater(
        service.rename(missing, missing.name),
        throwsA(isA<NotFoundFailure>()),
      );
      await expectLater(
        service.rename(directoryItem, directoryItem.name),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        service.rename(mismatchedMetadata, mismatchedMetadata.name),
        throwsA(isA<PermissionFailure>()),
      );
      expect(await hash(actual), actualHash);
      expect(await actual.readAsBytes(), [31, 32, 33]);
    },
  );

  test('same-name Unicode and platform case behavior are preserved', () async {
    final unicodeItem = await service.importBytes(
      bytes: [41, 42, 43],
      name: 'résumé_日本.pdf',
    );
    final unicodeResult = await service.rename(unicodeItem, unicodeItem.name);
    expect(identical(unicodeResult, unicodeItem), isTrue);

    final source = await service.importBytes(
      bytes: [51, 52, 53],
      name: 'CaseName.pdf',
    );
    final sourcePath = (source.location as SandboxLocation).path;
    if (Platform.isWindows) {
      final caseAlias = source.copyWith(
        location: SandboxLocation(sourcePath.toUpperCase()),
      );
      final caseResult = await service.rename(caseAlias, caseAlias.name);
      expect(identical(caseResult, caseAlias), isTrue);
      expect(await service.read(caseResult), [51, 52, 53]);
      await expectLater(
        service.rename(source, 'casename.pdf'),
        throwsA(isA<FormatException>()),
      );
      expect(await service.read(source), [51, 52, 53]);
    } else {
      final caseResult = await service.rename(source, 'casename.pdf');
      expect(caseResult.name, 'casename.pdf');
      expect(await service.read(caseResult), [51, 52, 53]);
    }
  });

  test(
    'same-name rename does not consume suffix files or namespace collisions',
    () async {
      final namespaceCollision = File(
        '${sandbox.path}${Platform.pathSeparator}.documentapp-storage-v1',
      )..writeAsBytesSync([61, 62, 63]);
      final backup = await service.importBytes(
        bytes: [71, 72, 73],
        name: 'document.txt.bak',
      );
      final temporary = await service.importBytes(
        bytes: [81, 82, 83],
        name: 'document.txt.tmp',
      );
      final primary = await service.importBytes(
        bytes: [91, 92, 93],
        name: 'document.txt',
      );
      final collisionHash = await hash(namespaceCollision);

      final result = await service.rename(primary, primary.name);

      expect(identical(result, primary), isTrue);
      expect(await service.read(backup), [71, 72, 73]);
      expect(await service.read(temporary), [81, 82, 83]);
      expect(await service.read(primary), [91, 92, 93]);
      expect(await hash(namespaceCollision), collisionHash);
      expect(await namespaceCollision.readAsBytes(), [61, 62, 63]);
    },
  );
}
