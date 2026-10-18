import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test(
    'backup I/O failure leaves the source intact and allows retry',
    () async {
      await target.writeAsString('valid:original');
      final blockedBackup = Directory(backup.path);
      await blockedBackup.create();
      await expectLater(
        writer.write(target, utf8.encode('valid:new'), validate: validate),
        throwsA(isA<FileSystemException>()),
      );
      expect(await target.readAsString(), 'valid:original');
      expect(await staged.exists(), isFalse);
      await blockedBackup.delete();
      await writer.write(
        target,
        utf8.encode('valid:retry'),
        validate: validate,
      );
      expect(await target.readAsString(), 'valid:retry');
    },
  );

  for (final missing in [false, true]) {
    test(
      'restores backup when target is ${missing ? 'missing' : 'corrupt'}',
      () async {
        if (!missing) await target.writeAsString('broken');
        await backup.writeAsString('valid:original');
        await staged.writeAsString('partial');
        expect(await writer.recover(target, validate: validate), isTrue);
        expect(await target.readAsString(), 'valid:original');
        expect(await backup.exists(), isFalse);
        expect(await staged.exists(), isFalse);
      },
    );
  }

  test('a completed commit wins over a stale backup and staged file', () async {
    await target.writeAsString('valid:committed');
    await backup.writeAsString('valid:older');
    await staged.writeAsString('valid:uncommitted');
    expect(await writer.recover(target, validate: validate), isFalse);
    expect(await target.readAsString(), 'valid:committed');
    expect(await backup.exists(), isFalse);
    expect(await staged.exists(), isFalse);
  });

  test('interruption before commit retains the valid original', () async {
    await target.writeAsString('valid:original');
    await backup.writeAsString('partial-backup');
    await staged.writeAsString('valid:new');
    await writer.recover(target, validate: validate);
    expect(await target.readAsString(), 'valid:original');
  });

  test('promotes a validated staged first save without an original', () async {
    await staged.writeAsString('valid:first-save');
    expect(await writer.recover(target, validate: validate), isTrue);
    expect(await target.readAsString(), 'valid:first-save');
  });

  test('unrecoverable files are retained and a new save is refused', () async {
    await target.writeAsString('broken-current');
    await backup.writeAsString('broken-backup');
    await staged.writeAsString('partial');
    await expectLater(
      writer.write(target, utf8.encode('valid:new'), validate: validate),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.readAsString(), 'broken-current');
    expect(await backup.readAsString(), 'broken-backup');
    expect(await staged.readAsString(), 'partial');
  });

  test(
    'an inaccessible target does not trigger replacement from backup',
    () async {
      await target.writeAsString('valid:current');
      await backup.writeAsString('valid:older');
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
      expect(await backup.exists(), isTrue);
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

  test('staged symlinks cannot overwrite another file', () async {
    final unrelated = File('${root.path}/unrelated');
    await unrelated.writeAsString('valid:unrelated');
    await target.writeAsString('valid:original');
    await Link(staged.path).create(unrelated.path);
    await expectLater(
      writer.write(target, utf8.encode('valid:new'), validate: validate),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.readAsString(), 'valid:original');
    expect(await unrelated.readAsString(), 'valid:unrelated');
  }, skip: Platform.isWindows);
}
