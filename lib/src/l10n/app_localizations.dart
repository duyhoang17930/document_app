import 'package:flutter/material.dart';

class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const delegate = _AppLocalizationsDelegate();
  static const supportedLocales = [Locale('en'), Locale('vi')];

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('en'));
  }

  bool get _isVietnamese => locale.languageCode == 'vi';

  String get appName => 'DocumentApp';
  String get home => _isVietnamese ? 'Trang chủ' : 'Home';
  String get files => _isVietnamese ? 'Tệp' : 'Files';
  String get favorites => _isVietnamese ? 'Yêu thích' : 'Favorites';
  String get favorite => _isVietnamese ? 'Yêu thích' : 'Favorite';
  String get loading => _isVietnamese ? 'Đang tải…' : 'Loading…';
  String get noFiles => _isVietnamese
      ? 'Nhập tài liệu để xem tài liệu ở đây.'
      : 'Import a document to see it here.';
  String get tools => _isVietnamese ? 'Công cụ' : 'Tools';
  String get templates => _isVietnamese ? 'Mẫu' : 'Templates';
  String get settings => _isVietnamese ? 'Cài đặt' : 'Settings';
  String get create => _isVietnamese ? 'Tạo hoặc nhập' : 'Create or import';
  String get importFile => _isVietnamese ? 'Nhập tệp' : 'Import file';
  String get recentDocuments =>
      _isVietnamese ? 'Tài liệu gần đây' : 'Recent documents';
  String get noRecentDocuments => _isVietnamese
      ? 'Tài liệu gần đây sẽ xuất hiện ở đây.'
      : 'Your recent documents will appear here.';
  String get welcome => _isVietnamese
      ? 'Biến mọi tài liệu thành công việc của bạn.'
      : 'Make every document work for you.';
  String get welcomeMessage => _isVietnamese
      ? 'Chỉnh sửa, sắp xếp, quét và xuất trong một không gian riêng tư.'
      : 'Edit, organize, scan, and export from one private workspace.';
  String get openFiles => _isVietnamese ? 'Duyệt tệp' : 'Browse files';
  String get toolsMessage => _isVietnamese
      ? 'Các thao tác tài liệu hữu ích, sẵn sàng khi bạn cần.'
      : 'Useful document actions, ready when you need them.';
  String get templatesMessage => _isVietnamese
      ? 'Bắt đầu nhanh với mẫu sạch và có thể chỉnh sửa.'
      : 'Start quickly with a clean, editable template.';
  String get blankDocument =>
      _isVietnamese ? 'Tài liệu trống' : 'Blank document';
  String get meetingNotes =>
      _isVietnamese ? 'Biên bản cuộc họp' : 'Meeting notes';
  String get budgetSheet => _isVietnamese ? 'Bảng ngân sách' : 'Budget sheet';
  String get projectSlides =>
      _isVietnamese ? 'Trang trình bày dự án' : 'Project slides';
  String get settingsMessage => _isVietnamese
      ? 'Cá nhân hóa không gian làm việc và quyền riêng tư.'
      : 'Personalize the workspace and privacy choices.';
  String get language => _isVietnamese ? 'Ngôn ngữ' : 'Language';
  String get theme => _isVietnamese ? 'Giao diện' : 'Theme';
  String get systemTheme => _isVietnamese ? 'Theo hệ thống' : 'System';
  String get lightTheme => _isVietnamese ? 'Sáng' : 'Light';
  String get darkTheme => _isVietnamese ? 'Tối' : 'Dark';
  String get privacy => _isVietnamese ? 'Quyền riêng tư' : 'Privacy';
  String get networkConversion => _isVietnamese
      ? 'Cho phép chuyển đổi qua mạng'
      : 'Allow network conversion';
  String get networkConversionDescription => _isVietnamese
      ? 'Tệp chỉ được gửi đến dịch vụ chuyển đổi tự chủ sau khi bạn xác nhận.'
      : 'Files are uploaded to your self-hosted converter only after consent.';
  String get showThumbnails =>
      _isVietnamese ? 'Hiển thị ảnh xem trước' : 'Show thumbnails';
  String get showThumbnailsDescription => _isVietnamese
      ? 'Hiển thị ảnh xem trước trong thư viện tệp.'
      : 'Show document previews in the file library.';
  String get appLock => _isVietnamese ? 'Khóa ứng dụng' : 'App lock';
  String get appLockDescription => _isVietnamese
      ? 'Bộ chuyển đổi sinh trắc học đang được lên kế hoạch.'
      : 'Biometric adapter is planned and remains disabled for now.';
  String get aboutPrivacy => _isVietnamese
      ? 'Không quảng cáo, không theo dõi, không thanh toán.'
      : 'No ads, tracking, payments, or paywalls.';
  String get close => _isVietnamese ? 'Đóng' : 'Close';
  String get comingSoon => _isVietnamese
      ? 'Không gian này sẵn sàng cho giai đoạn tính năng tiếp theo.'
      : 'This workspace is ready for the next feature phase.';
  String get createDocument =>
      _isVietnamese ? 'Tạo tài liệu' : 'Create document';
  String get scanDocument => _isVietnamese ? 'Quét tài liệu' : 'Scan document';
  String get pdfTool => 'PDF';
  String get printTool => _isVietnamese ? 'In' : 'Print';
  String get shareTool => _isVietnamese ? 'Chia sẻ' : 'Share';
  String get cancel => _isVietnamese ? 'Hủy' : 'Cancel';
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales.any(
    (item) => item.languageCode == locale.languageCode,
  );

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
