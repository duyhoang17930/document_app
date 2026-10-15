import 'dart:io';
import 'package:document_app/core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'rename preserves bytes, identity and prevents collision and traversal',
    () async {
      final dir = await Directory.systemTemp.createTemp('office-rename-');
      addTearDown(() => dir.delete(recursive: true));
      final service = SandboxFileService(root: dir);
      final item = await service.importBytes(
        bytes: [1, 2, 3],
        name: 'first.pdf',
      );
      final other = await service.importBytes(
        bytes: [4, 5],
        name: 'second.pdf',
      );
      await expectLater(
        service.rename(item, 'second.pdf'),
        throwsFormatException,
      );
      await expectLater(
        service.rename(item, '../escape.pdf'),
        throwsFormatException,
      );
      await expectLater(
        service.rename(item, 'changed.docx'),
        throwsFormatException,
      );
      expect(await service.read(other), [4, 5]);
      final renamed = await service.rename(item, 'renamed.pdf');
      expect(renamed.id, item.id);
      expect(await service.read(renamed), [1, 2, 3]);
      expect(
        await File((item.location as SandboxLocation).path).exists(),
        isFalse,
      );
    },
  );
}
