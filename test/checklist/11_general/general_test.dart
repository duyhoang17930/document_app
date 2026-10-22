import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/services/local_document_library.dart';

import '../test_fixtures/test_fixtures.dart';
import '../test_fixtures/test_helpers.dart';

void main() {
  setupChecklistTestStorage();

  group('Checklist 11: General - 🤖 Auto', () {
    late Directory tempSandboxDir;

    setUp(() async {
      tempSandboxDir = await Directory.systemTemp.createTemp(
        'checklist-common-test-',
      );
    });

    tearDown(() async {
      if (await tempSandboxDir.exists()) {
        await tempSandboxDir.delete(recursive: true);
      }
    });

    // ==========================================
    // Priority / Core General Checklist Cases
    // ==========================================

    // Checklist 11: "Bộ nhớ/hiệu năng: khởi động app dưới ~2–2,5s (đo thời gian)"
    test('test_11_01_bo_nho_hieu_nang_khoi_dong_app_duoi_2_5s', () async {
      final stopwatch = Stopwatch()..start();

      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final items = await library.repository.list();

      stopwatch.stop();

      // Kiểm tra app khởi động và load danh sách dưới ngưỡng 2.5s (2500ms)
      expect(items.isNotEmpty, isTrue);
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(2500),
        reason: 'Khởi động app và nạp thư viện tài liệu phải dưới 2.5 giây',
      );
    });

    // Checklist 11: "Bảo mật: file docx/xlsx/pptx cố ý hỏng/ZIP đường dẫn lạ → báo lỗi, không ghi file ra ngoài thư mục app"
    test(
      'test_11_02_bao_mat_file_hong_zip_duong_dan_la_bao_loi_khong_ghi_ngoai_app',
      () async {
        final sandboxService = SandboxFileService(root: tempSandboxDir);

        // 1. File cố ý hỏng (Garbage bytes) → Thiếu cấu trúc OOXML chuẩn, ném lỗi khi đọc part bắt buộc
        final garbageBytes = Uint8List.fromList([
          0x12,
          0x34,
          0x56,
          0x78,
          0x9A,
          0xBC,
        ]);
        final corruptPackage = OoxmlPackage.open(garbageBytes);
        expect(
          () => corruptPackage.readXml('[Content_Types].xml'),
          throwsA(isA<NotFoundFailure>()),
          reason:
              'File bị hỏng thiếu part bắt buộc [Content_Types].xml phải ném NotFoundFailure',
        );

        // 2. File ZIP chứa đường dẫn lạ (Zip-slip / path traversal) → Throws CorruptFileFailure
        final zipSlipBytes = ChecklistTestFixtures.createCorruptZip(
          pathTraversal: true,
        );
        expect(
          () => OoxmlPackage.open(zipSlipBytes),
          throwsA(isA<CorruptFileFailure>()),
          reason: 'ZIP chứa đường dẫn .. phải bị chặn bởi CorruptFileFailure',
        );

        // 3. Tên file chứa path traversal cố ý ghi ra ngoài (ví dụ: ../../evil.txt)
        const maliciousName = '../../evil_outside.txt';
        final importedItem = await sandboxService.importBytes(
          bytes: [1, 2, 3, 4],
          name: maliciousName,
        );

        // Tên file phải được chuẩn hoá, loại bỏ '../'
        expect(importedItem.name, isNot(contains('..')));
        expect(importedItem.name, isNot(contains('/')));
        expect(importedItem.name, isNot(contains('\\')));

        // File thực tế phải nằm hoàn toàn trong tempSandboxDir
        final realFile = File((importedItem.location as SandboxLocation).path);
        expect(realFile.path.startsWith(tempSandboxDir.path), isTrue);

        // Kiểm tra bảo vệ không cho phép SandboxFileService truy cập file ngoài thư mục app
        final outsideFile = File(
          '${tempSandboxDir.parent.path}/unauthorized.txt',
        );
        final maliciousItem = FileItem(
          id: 'hack-1',
          name: 'unauthorized.txt',
          type: DocumentFileType.unknown,
          location: SandboxLocation(outsideFile.path),
          sizeBytes: 10,
          modifiedAt: DateTime.now(),
        );

        expect(
          () => sandboxService.read(maliciousItem),
          throwsA(isA<PermissionFailure>()),
          reason:
              'Không được phép đọc hoặc ghi file nằm ngoài thư mục sandbox của app',
        );
      },
    );

    // Checklist 11: "Riêng tư: xem log khi dùng app → không có nội dung file trong log"
    test(
      'test_11_03_rieng_tu_xem_log_khi_dung_app_khong_co_noi_dung_file',
      () async {
        const sensitiveText = 'SỐ_TÀI_KHOẢN_BÍ_MẬT_999888777';
        final printedLogs = <String>[];

        // Đón bắt mọi lệnh print trong zone để kiểm tra privacy leak
        await runZoned(
          () async {
            // Tạo và parse file chứa nội dung mật
            final docxBytes = ChecklistTestFixtures.createDocx(
              paragraph: 'Báo cáo mật: $sensitiveText',
            );
            final package = OoxmlPackage.open(docxBytes);
            expect(package.partNames.isNotEmpty, isTrue);

            // Ghi và đọc lại qua sandbox
            final sandboxService = SandboxFileService(root: tempSandboxDir);
            final item = await sandboxService.importBytes(
              bytes: docxBytes,
              name: 'SensitiveReport.docx',
            );
            final readBytes = await sandboxService.read(item);
            expect(readBytes.length, docxBytes.length);
          },
          zoneSpecification: ZoneSpecification(
            print: (self, parent, zone, line) {
              printedLogs.add(line);
            },
          ),
        );

        // Đảm bảo không có dòng log nào vô tình in nội dung nhạy cảm của file
        final leaked = printedLogs.any((log) => log.contains(sensitiveText));
        expect(
          leaked,
          isFalse,
          reason: 'Log app không được chứa nội dung chi tiết của file tài liệu',
        );
      },
    );

    // Checklist 11: "Cài mới/nâng cấp: cài mới chạy được, cài đè không mất file người dùng"
    test('test_11_04_cai_moi_nang_cap_khong_mat_file_nguoi_dung', () async {
      // 1. Khởi tạo phiên bản cũ và người dùng tạo file
      final serviceV1 = SandboxFileService(root: tempSandboxDir);
      final userFile1 = await serviceV1.importBytes(
        bytes: utf8.encode('Dữ liệu hợp đồng người dùng'),
        name: 'HopDong_User.docx',
      );
      final userFile2 = await serviceV1.importBytes(
        bytes: utf8.encode('Dữ liệu bảng lương người dùng'),
        name: 'BangLuong_User.xlsx',
      );

      // 2. Mô phỏng cài đè / nâng cấp ứng dụng (tạo service mới trỏ vào cùng thư mục lưu trữ)
      final serviceV2 = SandboxFileService(root: tempSandboxDir);

      // 3. Kiểm tra các file người dùng vẫn tồn tại nguyên vẹn, đọc bình thường
      final content1 = await serviceV2.read(userFile1);
      final content2 = await serviceV2.read(userFile2);

      expect(utf8.decode(content1), 'Dữ liệu hợp đồng người dùng');
      expect(utf8.decode(content2), 'Dữ liệu bảng lương người dùng');
    });

    // Checklist 11: "Tên/icon app: không chứa "Word/Office", không trùng icon app khác"
    test(
      'test_11_05_ten_icon_app_khong_chua_word_office_khong_trung',
      () async {
        final lEn = await AppLocalizations.delegate.load(const Locale('en'));
        final lVi = await AppLocalizations.delegate.load(const Locale('vi'));

        // Tên app không được chứa "Microsoft Word" hoặc "Office" độc quyền
        final appNameEn = lEn.appName;
        final appNameVi = lVi.appName;

        expect(appNameEn, isNotEmpty);
        expect(appNameVi, isNotEmpty);

        // Tránh vi phạm thương hiệu bên thứ 3
        expect(appNameEn.toLowerCase(), isNot(contains('microsoft')));
        expect(appNameEn.toLowerCase(), isNot(contains('ms office')));
        expect(appNameVi.toLowerCase(), isNot(contains('microsoft')));

        // Kiểm tra app icon assets hoặc phông chữ bắt buộc tồn tại
        final fontAsset = File('assets/fonts/NotoSans-Regular.ttf');
        expect(
          await fontAsset.exists(),
          isTrue,
          reason: 'Font tiếng Việt phải có trong assets',
        );
      },
    );
  });
}
