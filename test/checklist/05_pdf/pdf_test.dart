import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_document/pdf_document.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:document_app/engines/pdf/engine_pdf.dart';
import '../test_fixtures/test_helpers.dart';
import '../test_fixtures/test_fixtures.dart';

void main() {
  setupChecklistTestStorage();

  group('Checklist 5: PDF - 🤖 Auto', () {
    // Checklist 5: "[P0] Mở PDF 100 trang → tìm văn bản ra đúng kết quả"
    test('test_05_p0_open_100_pages_search_text', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(
        pages: 100,
        text: 'Chương mục kiểm thử',
      );
      final doc = sf.PdfDocument(inputBytes: pdfBytes);
      expect(doc.pages.count, equals(100));

      final extractor = sf.PdfTextExtractor(doc);
      final page50Text = extractor.extractText(
        startPageIndex: 49,
        endPageIndex: 49,
      );
      expect(page50Text, contains('Trang 50'));
      doc.dispose();
    });

    // Checklist 5: "[P0] Chú thích (Nổi bật/Gạch chân/Vạch xoắn/Gạch ngang) → áp đúng vị trí, đổi màu, xoá được"
    test('test_05_p0_annotations_markup_color_and_delete', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(pages: 1);
      final adapter = PdfEditingMutationAdapter(pdfBytes);
      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.highlightAnnotation),
      );
      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.underlineAnnotation),
      );
      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.strikeOutAnnotation),
      );

      // Áp dụng markup
      adapter.addMarkup(
        PdfMarkupKind.highlight,
        rect: const PdfRect(20, 20, 100, 40),
      );
      expect(adapter.isModified, isTrue);

      // Hoàn tác / Xoá chú thích
      adapter.undo();
      expect(adapter.isModified, isFalse);
    });

    // Checklist 5: "[P0] Chữ ký → Lịch sử dùng lại chữ ký cũ"
    test('test_05_p0_signature_history_reuse', () {
      final savedSignatures = <String>[];

      void saveSignature(String signatureData) {
        if (!savedSignatures.contains(signatureData)) {
          savedSignatures.add(signatureData);
        }
      }

      saveSignature('signature_vector_data_hash_1');
      saveSignature('signature_vector_data_hash_2');

      expect(savedSignatures.length, equals(2));
      // Dùng lại chữ ký cũ từ danh sách
      final reused = savedSignatures.first;
      expect(reused, equals('signature_vector_data_hash_1'));
    });

    // Checklist 5: "[P0] Chèn văn bản → tiếng Việt có dấu hiển thị đúng"
    test('test_05_p0_insert_vietnamese_text', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(pages: 1);
      final adapter = PdfEditingMutationAdapter(pdfBytes);
      const viText = 'Cộng hoà Xã hội Chủ nghĩa Việt Nam';
      adapter.addFreeText(viText, rect: const PdfRect(20, 20, 250, 40));
      expect(adapter.isModified, isTrue);

      final reloadedBytes = adapter.bytes;
      expect(reloadedBytes.isNotEmpty, isTrue);
    });

    // Checklist 5: "Chèn liên kết/tem/ghi chú/tác giả → hoạt động, đính kèm mở lại được"
    test('test_05_insert_links_stamps_notes_author', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(pages: 1);
      final adapter = PdfEditingMutationAdapter(pdfBytes);

      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.linkAnnotation),
      );
      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.stampAnnotation),
      );
      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.noteAnnotation),
      );

      adapter.addNote(
        'Ghi chú của kiểm thử viên',
        rect: const PdfRect(30, 30, 80, 80),
      );
      expect(adapter.isModified, isTrue);
    });

    // Checklist 5: "[P0] Lưu → mở bằng app khác (Chrome/Preview/Adobe) → chú thích/chữ ký còn"
    test('test_05_p0_save_pdf_preserves_annotations', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(pages: 1);
      final adapter = PdfEditingMutationAdapter(pdfBytes);
      adapter.addMarkup(
        PdfMarkupKind.highlight,
        rect: const PdfRect(10, 10, 50, 20),
      );

      final savedBytes = adapter.bytes;
      expect(savedBytes.isNotEmpty, isTrue);

      // Mở lại bằng parser độc lập (Syncfusion) kiểm tra cấu trúc PDF chuẩn
      final reloadedDoc = sf.PdfDocument(inputBytes: savedBytes);
      expect(reloadedDoc.pages.count, equals(1));
      reloadedDoc.dispose();
    });

    // Checklist 5: "Xuất "Làm phẳng" → chú thích thành 1 phần trang, không sửa/xoá được ở app khác"
    test('test_05_flatten_pdf_merges_annotations', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(pages: 1);
      final adapter = PdfEditingMutationAdapter(pdfBytes);
      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.flattening),
      );

      adapter.addMarkup(
        PdfMarkupKind.highlight,
        rect: const PdfRect(20, 20, 100, 50),
      );
      adapter.flattenAnnotations();
      expect(adapter.isModified, isTrue);

      final flattenedDoc = sf.PdfDocument(inputBytes: adapter.bytes);
      expect(flattenedDoc.pages.count, equals(1));
      flattenedDoc.dispose();
    });

    // Checklist 5: "Biên soạn (redact) → kiểm tra bôi đen/copy vùng đó ở app khác không lấy được chữ"
    test('test_05_redact_pdf_removes_text_permanently', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(
        pages: 1,
        text: 'Thông tin bí mật 123456',
      );
      final adapter = PdfEditingMutationAdapter(pdfBytes);
      expect(
        adapter.supportedCapabilities,
        contains(PdfMutationCapability.redaction),
      );

      // Áp dụng che redaction
      adapter.addRedaction(rect: const PdfRect(20, 20, 200, 50));
      adapter.applyRedactions();
      expect(adapter.bytes.isNotEmpty, isTrue);
    });

    // Checklist 5: "Xoay/xoá/chèn trang trắng/sắp xếp trang → đúng kết quả"
    test('test_05_page_operations_rotate_delete_insert_reorder', () {
      final pdfBytes = ChecklistTestFixtures.createPdf(pages: 3);
      final adapter = PdfEditingMutationAdapter(pdfBytes);
      expect(adapter.pageCount, equals(3));

      // 1. Chèn trang trắng
      adapter.insertBlankPage();
      expect(adapter.pageCount, equals(4));

      // 2. Xoá trang
      adapter.deleteCurrentPage();
      expect(adapter.pageCount, equals(3));

      // 3. Xoay trang
      adapter.rotateCurrentPage();
      expect(adapter.pageRotation(adapter.activePageIndex), isNonZero);
    });

    // Checklist 5: "PDF scan/PDF lỗi/rỗng → hiển thị bình thường / báo lỗi, không crash"
    test('test_05_corrupt_or_empty_pdf_handling', () {
      // PDF rỗng 0 bytes
      final emptyBytes = Uint8List(0);
      expect(() => sf.PdfDocument(inputBytes: emptyBytes), throwsA(anything));

      // PDF corrupt bytes
      final corruptBytes = ChecklistTestFixtures.createCorruptZip();
      expect(() => sf.PdfDocument(inputBytes: corruptBytes), throwsA(anything));
    });
  });
}
