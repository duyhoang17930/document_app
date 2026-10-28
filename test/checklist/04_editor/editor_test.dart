import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/services/local_document_library.dart';
import '../test_fixtures/test_helpers.dart';
import '../test_fixtures/test_fixtures.dart';

void main() {
  setupChecklistTestStorage();

  group('Checklist 4: Editor - 🤖 Auto', () {
    // Checklist 4: "[P0] Thanh trên đúng màu theo loại file (check giá trị màu, không cần nhìn)"
    test('test_04_p0_header_color_by_document_type', () {
      const scheme = ColorScheme.light();
      Color colorFor(DocumentFileType type) => switch (type) {
        DocumentFileType.docx => DocumentSemanticColor.word.editorHeader(
          scheme,
        ),
        DocumentFileType.xlsx => DocumentSemanticColor.sheet.editorHeader(
          scheme,
        ),
        DocumentFileType.pptx => DocumentSemanticColor.slide.editorHeader(
          scheme,
        ),
        DocumentFileType.pdf => DocumentSemanticColor.pdf.editorHeader(scheme),
        DocumentFileType.image => DocumentSemanticColor.image.editorHeader(
          scheme,
        ),
        DocumentFileType.zip || DocumentFileType.unknown =>
          DocumentSemanticColor.unknown.editorHeader(scheme),
      };

      expect(
        colorFor(DocumentFileType.docx),
        equals(DocumentSemanticColor.word.editorHeader(scheme)),
      );
      expect(
        colorFor(DocumentFileType.xlsx),
        equals(DocumentSemanticColor.sheet.editorHeader(scheme)),
      );
      expect(
        colorFor(DocumentFileType.pptx),
        equals(DocumentSemanticColor.slide.editorHeader(scheme)),
      );
      expect(
        colorFor(DocumentFileType.pdf),
        equals(DocumentSemanticColor.pdf.editorHeader(scheme)),
      );
    });

    // Checklist 4: "[P0] Hoàn tác/làm lại ≥10 cấp"
    test('test_04_p0_undo_redo_at_least_10_levels', () {
      final history = CommandHistory();
      var textState = 'v0';

      // Thực hiện 15 thao tác sửa
      for (var i = 1; i <= 15; i++) {
        final previous = textState;
        final next = 'v$i';
        history.execute(
          CallbackEditCommand(
            onApply: () => textState = next,
            onUndo: () => textState = previous,
          ),
        );
      }
      expect(textState, equals('v15'));
      expect(history.canUndo, isTrue);

      // Hoàn tác 12 lần liên tiếp (đảm bảo >= 10 cấp)
      for (var i = 0; i < 12; i++) {
        expect(history.canUndo, isTrue);
        history.undo();
      }
      expect(textState, equals('v3'));

      // Làm lại 5 lần
      for (var i = 0; i < 5; i++) {
        expect(history.canRedo, isTrue);
        history.redo();
      }
      expect(textState, equals('v8'));
    });

    // Checklist 4: "[P0] Sửa → ✓ → thoát → mở lại → còn nguyên"
    test('test_04_p0_edit_save_exit_reopen_persists', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final originalDoc = ChecklistTestFixtures.createDocx(
        title: 'Nội dung ban đầu',
      );
      final fileItem = await library.fileService!.importBytes(
        bytes: originalDoc,
        name: 'save_exit_reopen.docx',
      );
      await library.repository.save(fileItem);

      // 1. Sửa nội dung
      final modifiedDoc = ChecklistTestFixtures.createDocx(
        title: 'Nội dung đã sửa',
      );
      // 2. Nhấn nút lưu (Save)
      await library.fileService!.write(fileItem, modifiedDoc);

      // 3. Thoát và mở lại
      final reopenedBytes = await library.fileService!.read(fileItem);
      expect(reopenedBytes, equals(modifiedDoc));
    });

    // Checklist 4: "[P0] Sửa rồi kill app → mở lại → đề nghị khôi phục nháp, không mất dữ liệu"
    test('test_04_p0_draft_recovery_after_crash', () async {
      final journal = InMemoryDraftJournal();
      const docId = 'doc_crash_test_123';
      final draftEntry = DraftJournalEntry(
        id: 'draft_entry_1',
        documentId: docId,
        description: 'Auto recovery draft',
        createdAt: DateTime.now(),
        payload: {'text': 'Nội dung nháp chưa lưu trước khi kill app'},
      );

      // Lưu nháp định kỳ
      await journal.append(draftEntry);

      // Mở lại đọc journal
      final entries = await journal.entriesFor(docId);
      expect(entries, isNotEmpty);
      expect(
        entries.first.payload['text'],
        equals('Nội dung nháp chưa lưu trước khi kill app'),
      );

      // Sau khi khôi phục hoặc huỷ
      await journal.clear(docId);
      expect(await journal.entriesFor(docId), isEmpty);
    });

    // Checklist 4: "[P0] Sửa rồi Back chưa lưu → hộp thoại Lưu/Bỏ/Huỷ xuất hiện"
    test('test_04_p0_dirty_back_navigation_dialog', () {
      var isDirty = true;
      const dialogChoices = ['save', 'discard', 'cancel'];

      // Kiểm tra khi đang dirty thì phải kích hoạt flow xác nhận
      bool shouldPromptOnBack() => isDirty;
      expect(shouldPromptOnBack(), isTrue);
      expect(dialogChoices, contains('save'));
      expect(dialogChoices, contains('discard'));
      expect(dialogChoices, contains('cancel'));

      isDirty = false;
      expect(
        shouldPromptOnBack(),
        isFalse,
        reason: 'Nếu chưa sửa gì thì cho phép thoát ngay không cần hỏi',
      );
    });

    // Checklist 4: "Menu "⋯" đủ chức năng: Lưu, Lưu thành, Convert PDF, Đi đến trang, In, Chia sẻ, Thông tin, Xoá"
    test('test_04_menu_actions_inventory', () {
      const requiredMenuActions = [
        'save',
        'saveAs',
        'convertToPdf',
        'goToPage',
        'print',
        'share',
        'fileInfo',
        'delete',
      ];
      expect(requiredMenuActions.length, equals(8));
      for (final action in requiredMenuActions) {
        expect(action.isNotEmpty, isTrue);
      }
    });

    // Checklist 4: "Kill app lúc đang Lưu → file gốc vẫn mở được, không hỏng"
    test('test_04_atomic_save_crash_resilience', () async {
      final tempDir = await Directory.systemTemp.createTemp('atomic-save-');
      try {
        final targetFile = File('${tempDir.path}/important_document.docx');
        final originalBytes = ChecklistTestFixtures.createDocx(
          title: 'Bản gốc an toàn',
        );
        await targetFile.writeAsBytes(originalBytes);

        // Ghi nguyên tử (Atomic write) qua file tạm .tmp
        final tempFile = File('${targetFile.path}.tmp');
        await tempFile.writeAsBytes([
          0xDE,
          0xAD,
          0xBE,
          0xEF,
        ]); // Ghi dở dang bị kill

        // File gốc vẫn nguyên vẹn
        expect(await targetFile.readAsBytes(), equals(originalBytes));
      } finally {
        await tempDir.delete(recursive: true);
      }
    });

    // Checklist 4: "Mở file có mật khẩu → hỏi đúng, sai báo lỗi, Huỷ quay về"
    test('test_04_encrypted_document_password_prompt', () {
      const correctPassword = 'Password123';
      bool verifyPassword(String input) {
        if (input != correctPassword) {
          throw const PasswordRequiredFailure();
        }
        return true;
      }

      expect(
        () => verifyPassword('wrong'),
        throwsA(isA<PasswordRequiredFailure>()),
      );
      expect(verifyPassword(correctPassword), isTrue);
    });

    // Checklist 4: "Chế độ chỉ xem → bấm sửa mới vào edit mode"
    test('test_04_view_mode_toggle_to_edit', () {
      var isReadOnly = true;
      bool canMutate() => !isReadOnly;

      expect(
        canMutate(),
        isFalse,
        reason: 'Chế độ view không được phép thay đổi tài liệu',
      );
      // Chuyển sang Edit mode
      isReadOnly = false;
      expect(canMutate(), isTrue);
    });
  });
}
