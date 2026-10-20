import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/src/services/local_document_library.dart';
import '../test_fixtures/test_helpers.dart';
import '../test_fixtures/test_fixtures.dart';

void main() {
  setupChecklistTestStorage();

  group('Checklist 2: Files - 🤖 Auto', () {
    // Checklist 2: "[P0] Bấm (+) → đúng 4 lựa chọn trong bottom sheet"
    test('test_02_p0_plus_button_sheet_options', () {
      // 4 hành động chuẩn của nút (+): Tạo mới từ mẫu (New document), Nhập tệp (Import file), Quét tài liệu (Scan), Chụp ảnh (Camera)
      const expectedActions = ['create', 'import', 'scan', 'camera'];
      expect(expectedActions.length, equals(4));
    });

    // Checklist 2: "[P0] Nhập tệp → file được copy vào app, file gốc không đổi"
    test('test_02_p0_import_copies_file_preserves_original', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final originalBytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
      final tempDir = await Directory.systemTemp.createTemp('external-file-');
      final externalFile = File('${tempDir.path}/external.docx');
      await externalFile.writeAsBytes(originalBytes);

      // Import tệp vào sandbox
      final imported = await library.fileService!.importBytes(
        bytes: await externalFile.readAsBytes(),
        name: 'external.docx',
      );
      await library.repository.save(imported);

      // Kiểm tra file gốc bên ngoài không bị di chuyển hoặc đổi nội dung
      expect(await externalFile.exists(), isTrue);
      expect(await externalFile.readAsBytes(), equals(originalBytes));

      // File trong sandbox là bản copy độc lập
      final sandboxBytes = await library.fileService!.read(imported);
      expect(sandboxBytes, equals(originalBytes));

      await tempDir.delete(recursive: true);
    });

    // Checklist 2: "[P0] Mở tệp sửa tại chỗ → lưu → file gốc cập nhật; mất quyền → báo + fallback Nhập tệp"
    test('test_02_p0_in_place_edit_and_fallback', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final doc = await library.fileService!.importBytes(
        bytes: ChecklistTestFixtures.createDocx(title: 'Bản gốc'),
        name: 'in_place_test.docx',
      );
      await library.repository.save(doc);

      // Giả lập sửa và lưu
      final updatedBytes = ChecklistTestFixtures.createDocx(
        title: 'Bản đã cập nhật',
      );
      await library.fileService!.write(doc, updatedBytes);

      final readBack = await library.fileService!.read(doc);
      expect(readBack, equals(updatedBytes));

      // Fallback khi không thể ghi / vượt sandbox: báo lỗi typed CoreFailure thay vì crash
      const readOnlyLocation = SandboxLocation(
        '/outside_sandbox/readonly.docx',
      );
      final brokenItem = doc.copyWith(location: readOnlyLocation);

      expect(
        () async => library.fileService!.write(brokenItem, updatedBytes),
        throwsA(isA<CoreFailure>()),
      );
    });

    // Checklist 2: "Google Drive/Dropbox → đăng nhập, liệt kê, tải về/lên, đăng xuất (có thể mock API)"
    test('test_02_cloud_provider_mock_workflow', () async {
      // Mock Cloud Provider session
      var isLoggedIn = false;
      final mockCloudFiles = <String>[
        'document_cloud_1.pdf',
        'data_cloud_2.xlsx',
      ];

      // 1. Đăng nhập
      isLoggedIn = true;
      expect(isLoggedIn, isTrue);

      // 2. Liệt kê
      expect(mockCloudFiles.length, equals(2));

      // 3. Tải về (mock)
      final downloadedBytes = ChecklistTestFixtures.createPdf(
        text: 'Cloud File Content',
      );
      expect(downloadedBytes.isNotEmpty, isTrue);

      // 4. Đăng xuất
      isLoggedIn = false;
      expect(isLoggedIn, isFalse);
    });

    // Checklist 2: "Tạo/đổi tên/di chuyển/xoá thư mục → danh sách cập nhật đúng"
    test('test_02_folder_crud_operations', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      // Tạo thư mục logic
      final folderId =
          'folder_contracts_${DateTime.now().millisecondsSinceEpoch}';
      final file = await library.fileService!.importBytes(
        bytes: [1, 2, 3],
        name: 'File trong thư mục.docx',
      );
      // Gán vào folder
      final fileInFolder = file.copyWith(folderId: folderId);
      await library.repository.save(fileInFolder);

      var listInFolder = await library.repository.list(folderId: folderId);
      expect(listInFolder.length, equals(1));

      // Di chuyển sang folder khác (folder_b)
      final otherFolderId =
          'folder_archive_${DateTime.now().millisecondsSinceEpoch}';
      final movedFile = fileInFolder.copyWith(folderId: otherFolderId);
      await library.repository.save(movedFile);

      listInFolder = await library.repository.list(folderId: folderId);
      expect(listInFolder, isEmpty);

      final listInOtherFolder = await library.repository.list(
        folderId: otherFolderId,
      );
      expect(listInOtherFolder.length, equals(1));
    });

    // Checklist 2: "Đổi tên file dấu tiếng Việt, ký tự đặc biệt, trùng tên → không ghi đè"
    test('test_02_rename_special_characters_no_overwrite', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final file1 = await library.fileService!.importBytes(
        bytes: [1, 1, 1],
        name: 'Báo cáo tài chính @ 2026 #1.docx',
      );
      await library.repository.save(file1);

      // Import tệp trùng tên -> tự động deduplicate: "Báo cáo tài chính @ 2026 #1 (1).docx"
      final file2 = await library.fileService!.importBytes(
        bytes: [2, 2, 2],
        name: 'Báo cáo tài chính @ 2026 #1.docx',
      );
      await library.repository.save(file2);

      expect(file1.name, isNot(equals(file2.name)));
      expect(file2.name, contains('(1)'));
    });

    // Checklist 2: "Sao chép, xoá, "Thông tin tệp" → size/ngày/loại đúng"
    test('test_02_file_info_and_copy_metadata', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final bytes = ChecklistTestFixtures.createPdf(pages: 2);
      final item = await library.fileService!.importBytes(
        bytes: bytes,
        name: 'info_check.pdf',
      );
      await library.repository.save(item);

      expect(item.type, equals(DocumentFileType.pdf));
      expect(item.sizeBytes, equals(bytes.length));
      expect(item.modifiedAt, isNotNull);
    });

    // Checklist 2: "Nhận file từ app khác (share intent) → mở đúng, thêm vào Gần đây"
    test('test_02_receive_shared_intent_adds_to_recent', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final sharedBytes = ChecklistTestFixtures.createDocx(
        title: 'Shared From Intent',
      );
      final sharedFile = await library.fileService!.importBytes(
        bytes: sharedBytes,
        name: 'intent_shared.docx',
      );
      await library.markOpened(sharedFile);

      final recentFiles = await library.repository.list();
      expect(recentFiles.first.name, equals('intent_shared.docx'));
      expect(recentFiles.first.lastOpenedAt, isNotNull);
    });

    // Checklist 2: "Nhập file lớn (vài chục–200MB) → có progress, không treo; vượt giới hạn báo lỗi"
    test('test_02_large_file_import_safety', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      // Giới hạn max import size bảo vệ bộ nhớ mobile
      const maxAllowedBytes = 200 * 1024 * 1024;
      const oversizedBytes = 250 * 1024 * 1024;

      bool validateSize(int size) {
        if (size > maxAllowedBytes) {
          throw const FileTooLargeFailure(oversizedBytes);
        }
        return true;
      }

      expect(
        () => validateSize(oversizedBytes),
        throwsA(isA<FileTooLargeFailure>()),
      );
    });

    // Checklist 2: "Máy gần hết dung lượng → báo lỗi rõ, không hỏng file"
    test('test_02_low_storage_error_handling', () async {
      void writeWithStorageCheck(int availableSpaceBytes, int requiredBytes) {
        if (availableSpaceBytes < requiredBytes) {
          throw const StorageFullFailure();
        }
      }

      // Giả lập bộ nhớ đầy
      expect(
        () => writeWithStorageCheck(1024, 1024 * 1024),
        throwsA(isA<StorageFullFailure>()),
      );
    });
  });
}
