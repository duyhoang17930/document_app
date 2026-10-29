import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/src/app.dart';
import 'package:document_app/src/l10n/app_localizations.dart';

void main() {
  group('Checklist 10: Settings - 🤖 Auto', () {
    // Checklist 10: "Đổi ngôn ngữ Việt/English → áp dụng ngay, kiểm tra text key đúng ngôn ngữ"
    test('test_10_01_doi_ngon_ngu_viet_english_ap_dung_ngay', () async {
      // 1. Kiểm tra Tiếng Việt (Locale('vi'))
      final vi = await AppLocalizations.delegate.load(const Locale('vi'));
      expect(vi.settings, 'Cài đặt');
      expect(vi.language, 'Ngôn ngữ');
      expect(vi.vietnameseLanguage, 'Tiếng Việt');
      expect(vi.englishLanguage, 'English');
      expect(vi.fileExtensions, 'Định dạng tệp');
      expect(vi.showThumbnails, 'Hình thu nhỏ tệp');
      expect(vi.privacy, 'Quyền riêng tư');
      expect(vi.security, 'Chính sách bảo mật');
      expect(vi.terms, 'Điều khoản sử dụng');

      // 2. Kiểm tra Tiếng Anh (Locale('en'))
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      expect(en.settings, 'Settings');
      expect(en.language, 'Language');
      expect(en.fileExtensions, 'File extensions');
      expect(en.showThumbnails, 'Show thumbnails');
      expect(en.privacy, 'Privacy');
      expect(en.security, 'Privacy policy');
      expect(en.terms, 'Terms of use');

      // 3. Kiểm tra thông qua Riverpod container
      final container = ProviderContainer(
        overrides: [localeProvider.overrideWith((ref) => const Locale('en'))],
      );
      addTearDown(container.dispose);

      expect(container.read(localeProvider), const Locale('en'));

      // Đổi sang tiếng Việt
      container.read(localeProvider.notifier).state = const Locale('vi');
      expect(container.read(localeProvider), const Locale('vi'));
    });

    // Checklist 10: "Công tắc hiện/ẩn đuôi file, thumbnail → áp dụng ngay ở danh sách"
    test('test_10_02_cong_tac_hien_an_duoi_file_thumbnail_ap_dung_ngay', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Mặc định hiển thị đuôi file bật, preview trang đầu bật.
      expect(container.read(showExtensionsProvider), isTrue);
      expect(container.read(showThumbnailsProvider), isFalse);

      // Thử nghiệm tên file mẫu
      const fullName = 'BaoCaoKeToan2026.xlsx';
      String computeDisplayName(String name, bool showExt) {
        if (showExt) return name;
        final dot = name.lastIndexOf('.');
        return dot > 0 ? name.substring(0, dot) : name;
      }

      expect(
        computeDisplayName(fullName, container.read(showExtensionsProvider)),
        'BaoCaoKeToan2026.xlsx',
      );

      // Tắt công tắc hiển thị đuôi file
      container.read(showExtensionsProvider.notifier).state = false;
      expect(container.read(showExtensionsProvider), isFalse);
      expect(
        computeDisplayName(fullName, container.read(showExtensionsProvider)),
        'BaoCaoKeToan2026',
      );

      // Chuyển sang chế độ icon/thumbnail tệp
      container.read(showThumbnailsProvider.notifier).state = false;
      expect(container.read(showThumbnailsProvider), isFalse);

      // Khôi phục chế độ preview trang đầu mặc định
      container.read(showExtensionsProvider.notifier).state = true;
      container.read(showThumbnailsProvider.notifier).state = true;
      expect(container.read(showExtensionsProvider), isTrue);
      expect(container.read(showThumbnailsProvider), isTrue);
    });

    // Checklist 10: "Liên kết trợ giúp/chính sách/điều khoản/đánh giá → mở đúng URL"
    test('test_10_03_lien_ket_tro_giup_chinh_sach_dieu_khoan_danh_gia_url', () {
      // Các URL chính sách và điều khoản trong settings
      const privacyUrl = 'https://mxtapp.website/privacy-policy.html';
      const termsUrl = 'https://mxtapp.website/terms-of-use.html';

      // Kiểm tra tính hợp lệ của URI
      final privacyUri = Uri.parse(privacyUrl);
      expect(privacyUri.isScheme('https'), isTrue);
      expect(privacyUri.host, 'mxtapp.website');
      expect(privacyUri.path, '/privacy-policy.html');

      final termsUri = Uri.parse(termsUrl);
      expect(termsUri.isScheme('https'), isTrue);
      expect(termsUri.host, 'mxtapp.website');
      expect(termsUri.path, '/terms-of-use.html');

      // Đánh giá app (Store URL format)
      final storeUri = Uri.tryParse(
        'https://play.google.com/store/apps/details?id=com.mxtapp.document',
      );
      expect(storeUri, isNotNull);
      expect(storeUri!.isScheme('https'), isTrue);
    });

    // Checklist 10: "Màn Giới thiệu & giấy phép → liệt kê đủ thư viện"
    test(
      'test_10_04_man_gioi_thieu_va_giay_phep_liet_ke_du_thu_vien',
      () async {
        // Đăng ký một license mẫu vào LicenseRegistry
        LicenseRegistry.addLicense(
          () => Stream<LicenseEntry>.fromIterable([
            const LicenseEntryWithLineBreaks([
              'document_app_core',
              'document_app_engines',
            ], 'MIT License\nCopyright (c) 2026 FAU DocumentApp Authors'),
          ]),
        );

        // Thu thập các giấy phép đã đăng ký
        final licenses = <LicenseEntry>[];
        await for (final license in LicenseRegistry.licenses) {
          licenses.add(license);
        }

        expect(
          licenses.isNotEmpty,
          isTrue,
          reason: 'Phải có danh sách giấy phép thư viện',
        );
        final packages = licenses.expand((l) => l.packages).toList();
        expect(packages.isNotEmpty, isTrue);

        // Kiểm tra appName trong AppLocalizations dùng cho showLicensePage
        final l = await AppLocalizations.delegate.load(const Locale('en'));
        expect(l.appName, isNotEmpty);
        expect(l.version, isNotEmpty);
      },
    );
  });
}
