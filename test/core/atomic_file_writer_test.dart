import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

const _storePrefix = '.documentapp-storage-v1';
const _storeMarker = '.documentapp-storage-owner.json';
const _transactionFormat = 'documentapp.atomic-write.v1';
const _transactionManifest = 'transaction.json';

void main() {
  late Directory root;
  late File target;
  late File backup;
  late File staged;
  const writer = AtomicFileWriter();
  Future<void> validate(File file) async {
    if (!(await file.readAsString()).startsWith('valid:')) {
      throw const FormatException('Invalid test document');
    }
  }

  Future<Directory> createOwnedTransaction(
    File destination, {
    List<int>? payload,
    List<int>? original,
  }) async {
    final storage = Directory('${destination.parent.path}/$_storePrefix');
    await storage.create();
    final storagePath = await storage.resolveSymbolicLinks();
    final parentPath = await destination.parent.resolveSymbolicLinks();
    await File('${storage.path}/$_storeMarker').writeAsString(
      jsonEncode({
        'format': 'documentapp.storage.v1',
        'version': 1,
        'parent': parentPath,
        'directory': storagePath,
      }),
      flush: true,
    );
    final operations = Directory('${storage.path}/operations');
    await operations.create();
    const id = '0123456789abcdef0123456789abcdef';
    final transaction = Directory('${operations.path}/$id');
    await transaction.create();
    final targetPath =
        '$parentPath${Platform.pathSeparator}'
        '${destination.uri.pathSegments.last}';
    await File('${transaction.path}/$_transactionManifest').writeAsString(
      jsonEncode({
        'format': _transactionFormat,
        'version': 1,
        'id': id,
        'target': targetPath,
      }),
      flush: true,
    );
    if (payload != null) {
      await File(
        '${transaction.path}/payload',
      ).writeAsBytes(payload, flush: true);
    }
    if (original != null) {
      await File(
        '${transaction.path}/backup',
      ).writeAsBytes(original, flush: true);
    }
    return transaction;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('atomic-save-');
    target = File('${root.path}/document');
    backup = File('${target.path}.bak');
    staged = File('${target.path}.tmp');
  });
  tearDown(() => root.delete(recursive: true));

  test('invalid staged bytes never replace the source', () async {
    await target.writeAsString('valid:original');
    await expectLater(
      writer.write(target, utf8.encode('broken'), validate: validate),
      throwsFormatException,
    );
    expect(await target.readAsString(), 'valid:original');
    expect(await backup.exists(), isFalse);
    expect(await staged.exists(), isFalse);
    await writer.write(target, utf8.encode('valid:retry'), validate: validate);
    expect(await target.readAsString(), 'valid:retry');
  });

  test('legacy backup path cannot block or be overwritten by a save', () async {
    await target.writeAsString('valid:original');
    final blockedBackup = Directory(backup.path);
    await blockedBackup.create();
    final sentinel = File('${blockedBackup.path}/sentinel')
      ..writeAsBytesSync([9, 8, 7]);

    await writer.write(target, utf8.encode('valid:new'), validate: validate);
    expect(await target.readAsString(), 'valid:new');
    expect(await sentinel.readAsBytes(), [9, 8, 7]);
    expect(await staged.exists(), isFalse);
  });

  for (final missing in [false, true]) {
    test(
      'restores backup when target is ${missing ? 'missing' : 'corrupt'}',
      () async {
        if (!missing) await target.writeAsString('broken');
        final transaction = await createOwnedTransaction(
          target,
          payload: utf8.encode('partial'),
          original: utf8.encode('valid:original'),
        );
        expect(await writer.recover(target, validate: validate), isTrue);
        expect(await target.readAsString(), 'valid:original');
        expect(await transaction.exists(), isFalse);
      },
    );
  }

  test('a completed commit wins over a stale backup and staged file', () async {
    await target.writeAsString('valid:committed');
    final transaction = await createOwnedTransaction(
      target,
      payload: utf8.encode('valid:uncommitted'),
      original: utf8.encode('valid:older'),
    );
    expect(await writer.recover(target, validate: validate), isFalse);
    expect(await target.readAsString(), 'valid:committed');
    expect(await transaction.exists(), isFalse);
  });

  test('interruption before commit retains the valid original', () async {
    await target.writeAsString('valid:original');
    final transaction = await createOwnedTransaction(
      target,
      payload: utf8.encode('valid:new'),
      original: utf8.encode('partial-backup'),
    );
    await writer.recover(target, validate: validate);
    expect(await target.readAsString(), 'valid:original');
    expect(await transaction.exists(), isFalse);
  });

  test('promotes a validated staged first save without an original', () async {
    final transaction = await createOwnedTransaction(
      target,
      payload: utf8.encode('valid:first-save'),
    );
    expect(await writer.recover(target, validate: validate), isTrue);
    expect(await target.readAsString(), 'valid:first-save');
    expect(await transaction.exists(), isFalse);
  });

  test('unrecoverable files are retained and a new save is refused', () async {
    await target.writeAsString('broken-current');
    final transaction = await createOwnedTransaction(
      target,
      payload: utf8.encode('partial'),
      original: utf8.encode('broken-backup'),
    );
    await expectLater(
      writer.write(target, utf8.encode('valid:new'), validate: validate),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.readAsString(), 'broken-current');
    expect(
      await File('${transaction.path}/backup').readAsString(),
      'broken-backup',
    );
    expect(await File('${transaction.path}/payload').readAsString(), 'partial');
  });

  test(
    'an inaccessible target does not trigger replacement from backup',
    () async {
      await target.writeAsString('valid:current');
      final transaction = await createOwnedTransaction(
        target,
        payload: utf8.encode('valid:new'),
        original: utf8.encode('valid:older'),
      );
      await expectLater(
        writer.recover(
          target,
          validate: (_) {
            throw const FileSystemException('permission denied');
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await target.readAsString(), 'valid:current');
      expect(await transaction.exists(), isTrue);
    },
  );

  test(
    'concurrent writers and recovery serialize; caller buffer is captured',
    () async {
      final entered = Completer<void>();
      final release = Completer<void>();
      final first = writer.write(
        target,
        utf8.encode('valid:first'),
        validate: (file) async {
          entered.complete();
          await release.future;
          await validate(file);
        },
      );
      await entered.future;
      final buffer = utf8.encode('valid:second');
      final second = const AtomicFileWriter().write(
        target,
        buffer,
        validate: validate,
      );
      buffer.fillRange(0, buffer.length, 0);
      final recovering = writer.recover(target, validate: validate);
      release.complete();
      await Future.wait([first, second, recovering]);
      expect(await target.readAsString(), 'valid:second');
      expect(await backup.exists(), isFalse);
      expect(await staged.exists(), isFalse);
    },
  );

  test('a failed write releases the queue for the next save', () async {
    await target.writeAsString('valid:original');
    final failed = expectLater(
      writer.write(target, utf8.encode('broken'), validate: validate),
      throwsFormatException,
    );
    final next = writer.write(
      target,
      utf8.encode('valid:next'),
      validate: validate,
    );
    await Future.wait([failed, next]);
    expect(await target.readAsString(), 'valid:next');
  });

  test(
    'legacy sibling symlink is preserved and never used as staging',
    () async {
      final unrelated = File('${root.path}/unrelated');
      await unrelated.writeAsString('valid:unrelated');
      await target.writeAsString('valid:original');
      await Link(staged.path).create(unrelated.path);
      await writer.write(target, utf8.encode('valid:new'), validate: validate);
      expect(await target.readAsString(), 'valid:new');
      expect(await unrelated.readAsString(), 'valid:unrelated');
      expect(await Link(staged.path).exists(), isTrue);
    },
    skip: Platform.isWindows,
  );

  test('legacy .tmp and .bak files are never adopted or removed', () async {
    await target.writeAsString('valid:original');
    await backup.writeAsBytes([9, 8, 7]);
    await staged.writeAsBytes([6, 5, 4]);

    await writer.write(
      target,
      utf8.encode('valid:updated'),
      validate: validate,
    );
    expect(await writer.recover(target, validate: validate), isFalse);

    expect(await target.readAsString(), 'valid:updated');
    expect(await backup.readAsBytes(), [9, 8, 7]);
    expect(await staged.readAsBytes(), [6, 5, 4]);
  });

  test('a user file occupying the namespace name is preserved', () async {
    final namespaceCollision = File('${root.path}/$_storePrefix')
      ..writeAsBytesSync([31, 32, 33]);
    await target.writeAsString('valid:original');

    await writer.write(
      target,
      utf8.encode('valid:updated'),
      validate: validate,
    );

    expect(await target.readAsString(), 'valid:updated');
    expect(await namespaceCollision.readAsBytes(), [31, 32, 33]);
  });
}
