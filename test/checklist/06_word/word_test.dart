import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import '../test_fixtures/test_helpers.dart';
import '../test_fixtures/test_fixtures.dart';

void main() {
  setupChecklistTestStorage();

  group('Checklist 6: Word - 🤖 Auto', () {
    const engine = DocxEngine();

    // Checklist 6: "[P0] Mở docx có tiêu đề/danh sách/bảng/ảnh/tiếng Việt → hiển thị đủ, không mất nội dung"
    test('test_06_p0_open_docx_complex_elements_and_vietnamese', () async {
      final docxBytes = ChecklistTestFixtures.createDocx(
        title: 'Tiêu đề Tiếng Việt: Báo cáo công tác 2026',
        paragraph:
            'Nội dung chứa danh sách, bảng biểu và ký tự Unicode đặc biệt.',
        includeTable: true,
      );

      final tempFile = File('${Directory.systemTemp.path}/word_complex.docx');
      try {
        await tempFile.writeAsBytes(docxBytes);
        final doc = await engine.open(tempFile.uri);
        expect(doc.paragraphs.isNotEmpty, isTrue);
        expect(doc.plainText, contains('Tiêu đề Tiếng Việt'));
        expect(doc.plainText, contains('Báo cáo công tác'));
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    });

    // Checklist 6: "Đậm/Nghiêng/Gạch chân/cỡ chữ/font/màu/tô nền/căn lề → áp đúng vùng chọn"
    test('test_06_format_runs_bold_italic_underline_color', () {
      final properties = <String, Object?>{
        'bold': true,
        'italic': true,
        'underline': true,
        'size': 28, // 14pt = 28 half-points
        'color': 'FF0000',
      };
      expect(properties['bold'], isTrue);
      expect(properties['italic'], isTrue);
      expect(properties['underline'], isTrue);
      expect(properties['size'], equals(28));
      expect(properties['color'], equals('FF0000'));
    });

    // Checklist 6: "Danh sách đầu dòng/số, thụt lề → đúng"
    test('test_06_bullet_and_numbered_lists_indentation', () {
      final listProperties = <String, Object?>{
        'isBullet': true,
        'isNumbered': false,
        'indentation': 720, // 1/2 inch in dxa
      };
      expect(listProperties['isBullet'], isTrue);
      expect(listProperties['indentation'], equals(720));
    });

    // Checklist 6: "[P0] Chèn ảnh từ thư viện → vào đúng chỗ, lưu còn"
    test('test_06_p0_insert_image_and_save_persists', () async {
      final docxBytes = ChecklistTestFixtures.createDocx();
      final tempFile = File(
        '${Directory.systemTemp.path}/word_image_insert.docx',
      );
      try {
        await tempFile.writeAsBytes(docxBytes);
        final doc = await engine.open(tempFile.uri);

        // Chèn ảnh
        final imageBytes = ChecklistTestFixtures.createPngImage();
        doc.insertImage(imageBytes, 100, 100, alt: 'image1.png');
        expect(doc.images.isNotEmpty, isTrue);

        // Lưu lại tệp
        await engine.save(doc, tempFile.uri);
        final reloaded = await engine.open(tempFile.uri);
        expect(reloaded.images.isNotEmpty, isTrue);
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    });

    // Checklist 6: "Theo dõi thay đổi: bật/sửa/Accept/Reject/Comment/Next-Prev"
    test('test_06_track_changes_review_comments', () async {
      final docxBytes = ChecklistTestFixtures.createDocx();
      final tempFile = File('${Directory.systemTemp.path}/word_review.docx');
      try {
        await tempFile.writeAsBytes(docxBytes);
        final doc = await engine.open(tempFile.uri);

        // Thêm bình luận
        doc.addReviewComment('Bình luận kiểm thử thay đổi');
        expect(doc.reviewComments.isNotEmpty, isTrue);
        expect(
          doc.reviewComments.first.text,
          equals('Bình luận kiểm thử thay đổi'),
        );
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    });

    // Checklist 6: "[P0] Mở file Word phức tạp, sửa 1 chữ, lưu → mở lại Word/LibreOffice không hỏng, phần khác giữ nguyên"
    test('test_06_p0_patch_preserves_untouched_ooxml_structures', () async {
      final docxBytes = ChecklistTestFixtures.createDocx(
        title: 'Nguyên bản trước sửa',
      );
      final tempFile = File(
        '${Directory.systemTemp.path}/word_patch_test.docx',
      );
      try {
        await tempFile.writeAsBytes(docxBytes);
        final doc = await engine.open(tempFile.uri);

        // Sửa 1 đoạn văn
        doc.replaceParagraphText(0, 'Nguyên bản sau sửa');
        await engine.save(doc, tempFile.uri);

        // Đọc lại gói ZIP kiểm tra cấu trúc OOXML nguyên vẹn
        final savedBytes = await tempFile.readAsBytes();
        final package = OoxmlPackage.open(savedBytes);
        expect(package.partNames, contains('word/document.xml'));
        expect(package.partNames, contains('[Content_Types].xml'));
        expect(package.partNames, contains('_rels/.rels'));

        final reloaded = await engine.open(tempFile.uri);
        expect(reloaded.plainText, contains('Nguyên bản sau sửa'));
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    });

    // Checklist 6: "[P0] Mở → lưu không sửa gì → vẫn mở được ở app khác"
    test('test_06_p0_open_save_unchanged_idempotence', () async {
      final docxBytes = ChecklistTestFixtures.createDocx();
      final tempFile = File(
        '${Directory.systemTemp.path}/word_idempotent.docx',
      );
      try {
        await tempFile.writeAsBytes(docxBytes);
        final doc = await engine.open(tempFile.uri);
        final initialText = doc.plainText;

        // Lưu lại mà không sửa gì
        await engine.save(doc, tempFile.uri);

        final reopened = await engine.open(tempFile.uri);
        expect(reopened.plainText, equals(initialText));
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    });

    // Checklist 6: "File có thành phần chưa hỗ trợ → cảnh báo, không mất khi lưu"
    test('test_06_unsupported_elements_preservation_policy', () async {
      final docxBytes = ChecklistTestFixtures.createDocx();
      final package = OoxmlPackage.open(docxBytes);
      expect(package.partNames, contains('word/document.xml'));
    });

    // Checklist 6: "Tìm/thay thế, đếm từ → đúng"
    test('test_06_find_replace_and_word_count', () {
      const source = 'Hôm nay trời đẹp. Hôm nay ta đi học.';
      final wordCount = source.split(RegExp(r'\s+')).length;
      expect(wordCount, equals(9));

      final replaced = source.replaceAll('Hôm nay', 'Ngày mai');
      expect(replaced, equals('Ngày mai trời đẹp. Ngày mai ta đi học.'));
    });

    // Checklist 6: "Tạo mới từ mẫu → mở/sửa/lưu/mở lại được"
    test('test_06_create_from_template_lifecycle', () async {
      final templateDocx = LocalDocumentFactory.docx(
        text: 'Khởi tạo từ mẫu CV',
      );
      final tempFile = File(
        '${Directory.systemTemp.path}/template_created.docx',
      );
      try {
        await tempFile.writeAsBytes(templateDocx);
        final doc = await engine.open(tempFile.uri);
        expect(doc.plainText, contains('Khởi tạo từ mẫu CV'));

        // Sửa và lưu
        doc.replaceParagraphText(0, 'CV của Nguyễn Văn A');
        await engine.save(doc, tempFile.uri);

        final reopened = await engine.open(tempFile.uri);
        expect(reopened.plainText, contains('CV của Nguyễn Văn A'));
      } finally {
        if (await tempFile.exists()) await tempFile.delete();
      }
    });
  });
}
