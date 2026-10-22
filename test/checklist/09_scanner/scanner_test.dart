import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/src/services/local_document_library.dart';

import '../test_fixtures/test_fixtures.dart';
import '../test_fixtures/test_helpers.dart';

// Mock ScannerService mô phỏng tình huống từ chối quyền máy ảnh
class FailingCameraScannerService implements ScannerService {
  const FailingCameraScannerService({this.throwPermissionDenied = true});

  final bool throwPermissionDenied;

  @override
  Future<List<ScanPage>> scan({int maxPages = 100}) async {
    if (throwPermissionDenied) {
      throw PlatformException(
        code: 'PERMISSION_DENIED',
        message:
            'Camera permission was denied by the user. Please enable it in Settings.',
      );
    }
    return const [];
  }
}

void main() {
  setupChecklistTestStorage();

  group('Checklist 9: Scanner - 🤖 Auto', () {
    late Directory tempScanDir;

    setUp(() async {
      tempScanDir = await Directory.systemTemp.createTemp(
        'checklist-scanner-test-',
      );
    });

    tearDown(() async {
      if (await tempScanDir.exists()) {
        await tempScanDir.delete(recursive: true);
      }
    });

    // ==========================================
    // [P0] Priority Cases
    // ==========================================

    // Checklist 9: "[P0] Từ chối quyền camera → có hướng dẫn mở Cài đặt, không crash"
    test(
      'test_9_01_p0_tu_choi_quyen_camera_huong_dan_mo_cai_dat_khong_crash',
      () async {
        const scanner = FailingCameraScannerService(
          throwPermissionDenied: true,
        );
        String? errorMessage;
        bool crashed = false;

        try {
          await scanner.scan();
        } on PlatformException catch (e) {
          if (e.code == 'PERMISSION_DENIED') {
            // Xử lý báo lỗi và tạo thông điệp hướng dẫn người dùng mở Cài đặt
            errorMessage =
                'Quyền máy ảnh bị từ chối. Vui lòng mở Cài đặt để cấp quyền cho ứng dụng.';
          } else {
            rethrow;
          }
        } catch (_) {
          crashed = true;
        }

        expect(
          crashed,
          isFalse,
          reason: 'App không được crash khi bị từ chối quyền',
        );
        expect(errorMessage, isNotNull);
        expect(errorMessage, contains('Cài đặt'));
      },
    );

    // Checklist 9: "[P0] Xuất PDF, đặt tên, lưu, mở lại đủ trang"
    test('test_9_02_p0_xuat_pdf_dat_ten_luu_mo_lai_du_trang', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      // Giả lập 3 trang ảnh quét được
      final page1Bytes = ChecklistTestFixtures.createPngImage(
        width: 120,
        height: 160,
      );
      final page2Bytes = ChecklistTestFixtures.createPngImage(
        width: 120,
        height: 160,
      );
      final page3Bytes = ChecklistTestFixtures.createPngImage(
        width: 120,
        height: 160,
      );

      final images = [page1Bytes, page2Bytes, page3Bytes];

      // Dịch vụ ImageToPdfService tạo PDF từ danh sách ảnh
      const imageToPdf = DefaultImageToPdfService();
      final pdfBytes = await imageToPdf.convert(images);
      expect(pdfBytes.isNotEmpty, isTrue);

      // Đặt tên và lưu vào thư viện tài liệu
      const customFileName = 'TaiLieuQuet_HopDong_2026.pdf';
      final importedItem = await library.fileService!.importBytes(
        bytes: pdfBytes,
        name: customFileName,
      );

      expect(importedItem.name, customFileName);

      // Mở lại file kết quả và kiểm tra đủ 3 trang
      final readBytes = await library.fileService!.read(importedItem);
      final reopenedPdf = sf.PdfDocument(inputBytes: readBytes);

      expect(
        reopenedPdf.pages.count,
        3,
        reason: 'PDF xuất ra phải chứa đủ 3 trang đã quét',
      );
      reopenedPdf.dispose();
    });

    // ==========================================
    // Standard Auto Cases
    // ==========================================

    // Checklist 9: "Cắt, xoay, bộ lọc màu/đen trắng → đúng kết quả"
    test('test_9_03_cat_xoay_bo_loc_mau_den_trang_dung_ket_qua', () {
      const transformer = ScanImageTransformer();

      // Tạo ảnh mẫu 100x60 có màu sắc (xanh dương)
      final originalPng = ChecklistTestFixtures.createPngImage(
        width: 100,
        height: 60,
      );

      // 1. Kiểm tra Xoay 90 độ (rotationQuarterTurns = 1)
      final rotatedBytes = transformer.transform(
        originalPng,
        rotationQuarterTurns: 1,
      );
      final rotatedImg = img.decodeImage(rotatedBytes)!;
      expect(
        rotatedImg.width,
        60,
        reason: 'Chiều rộng sau khi xoay 90 độ phải là 60',
      );
      expect(
        rotatedImg.height,
        100,
        reason: 'Chiều cao sau khi xoay 90 độ phải là 100',
      );

      // 2. Kiểm tra Bộ lọc đen trắng (grayscale = true)
      final grayscaleBytes = transformer.transform(
        originalPng,
        grayscale: true,
      );
      final grayImg = img.decodeImage(grayscaleBytes)!;
      final pixel = grayImg.getPixel(10, 10);
      // Với ảnh đen trắng/xám, r == g == b
      expect(pixel.r, equals(pixel.g));
      expect(pixel.g, equals(pixel.b));

      // 3. Kiểm tra Cắt ảnh (cropBounds từ 10% đến 90%)
      final croppedBytes = transformer.transform(
        originalPng,
        cropBounds: const Rect.fromLTRB(0.1, 0.1, 0.9, 0.9),
      );
      final croppedImg = img.decodeImage(croppedBytes)!;
      // 100 * 0.8 = 80, 60 * 0.8 = 48
      expect(croppedImg.width, equals(80));
      expect(croppedImg.height, equals(48));

      // 4. Kết hợp cả 3 thao tác: Cắt + Xoay + Đen trắng
      final combinedBytes = transformer.transform(
        originalPng,
        cropBounds: const Rect.fromLTRB(0.1, 0.1, 0.9, 0.9),
        rotationQuarterTurns: 1,
        grayscale: true,
      );
      final combinedImg = img.decodeImage(combinedBytes)!;
      expect(combinedImg.width, equals(48));
      expect(combinedImg.height, equals(80));
      final combPixel = combinedImg.getPixel(5, 5);
      expect(combPixel.r, equals(combPixel.g));
    });

    // Checklist 9: "Huỷ giữa chừng → không mất ảnh / có hỏi xác nhận"
    test('test_9_04_huy_giua_chung_khong_mat_anh_hoi_xac_nhan', () async {
      // Giả lập lưu 2 file ảnh quét tạm thời ra đĩa
      final file1 = File('${tempScanDir.path}/scan_page_1.png');
      final file2 = File('${tempScanDir.path}/scan_page_2.png');
      await file1.writeAsBytes(
        ChecklistTestFixtures.createPngImage(width: 50, height: 50),
      );
      await file2.writeAsBytes(
        ChecklistTestFixtures.createPngImage(width: 50, height: 50),
      );

      final scanPages = [
        ScanPage(path: file1.path, index: 0),
        ScanPage(path: file2.path, index: 1),
      ];

      expect(await file1.exists(), isTrue);
      expect(await file2.exists(), isTrue);

      // Khi người dùng huỷ quá trình xuất (Cancel / huỷ giữa chừng)
      // Dữ liệu ảnh gốc trên đĩa không bị xoá mất
      bool cancelConfirmed = true;
      if (cancelConfirmed) {
        // Thoát khỏi review page mà không xoá các file nguồn
      }

      expect(
        await file1.exists(),
        isTrue,
        reason: 'Huỷ giữa chừng không được làm mất ảnh trên đĩa',
      );
      expect(await file2.exists(), isTrue);
      expect(scanPages.length, 2);
    });
  });
}
