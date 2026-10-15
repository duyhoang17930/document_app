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

  bool get _vi => locale.languageCode == 'vi';
  String _text(String en, String vi) => _vi ? vi : en;

  String get appName => 'DocumentApp';
  String get workspaceTitle => _text('Word Office', 'Word Office');
  String get search => _text('Search', 'Tìm kiếm');
  String get recent => _text('Recent', 'Gần đây');
  String get recentTools => _text('Recent tools', 'Công cụ gần đây');
  String get viewAll => _text('View all', 'Xem tất cả');
  String get filter => _text('Filter', 'Lọc');
  String get toggleView => _text('Toggle view', 'Đổi kiểu xem');
  String get select => _text('Select', 'Chọn');
  String get selected => _text('Selected', 'Đã chọn');
  String get selectAll => _text('Select all', 'Chọn tất cả');
  String get done => _text('Done', 'Xong');
  String get reset => _text('Reset', 'Đặt lại');
  String get ok => 'OK';
  String get open => _text('Open', 'Mở');
  String get rename => _text('Rename', 'Đổi tên');
  String get duplicate => _text('Duplicate', 'Sao chép');
  String get fileInfo => _text('File info', 'Thông tin tệp');
  String get delete => _text('Delete', 'Xóa');
  String get save => _text('Save', 'Lưu');
  String get deleteConfirmation => _text(
    'This file will be removed from the app.',
    'Tệp này sẽ được xóa khỏi ứng dụng.',
  );
  String get more => _text('More', 'Thêm');
  String get doc => _text('Doc', 'Tài liệu');
  String get sheet => _text('Sheet', 'Bảng tính');
  String get slide => _text('Slide', 'Trang chiếu');
  String get mergePdf => _text('Merge PDF', 'Gộp PDF');
  String get lockPdf => _text('Lock PDF', 'Khóa PDF');
  String get fileExtensions => _text('File extensions', 'Định dạng tệp');
  String get fileExtensionsDescription =>
      _text('Show or hide file extensions.', 'Ẩn/hiện phần mở rộng tệp.');
  String get support => _text('Help & Support', 'Trợ giúp & Hỗ trợ');
  String get security => _text('Privacy policy', 'Chính sách bảo mật');
  String get terms => _text('Terms of use', 'Điều khoản sử dụng');
  String get licenses => _text('Open-source licenses', 'Giấy phép mã nguồn mở');
  String get rateApp => _text('Rate this app', 'Đánh giá chúng tôi');
  String get shareApp => _text('Share app', 'Chia sẻ ứng dụng');
  String get version => _text('Version', 'Phiên bản');
  String get appFolder => _text('In-app folder', 'Thư mục trong ứng dụng');
  String get home => _text('Home', 'Trang chủ');
  String get files => _text('Files', 'Tệp');
  String get favorites => _text('Favorites', 'Yêu thích');
  String get favorite => _text('Favorite', 'Yêu thích');
  String get loading => _text('Loading…', 'Đang tải…');
  String get noFiles => _text(
    'Import a document to see it here.',
    'Nhập tài liệu để xem tài liệu ở đây.',
  );
  String get tools => _text('Tools', 'Công cụ');
  String get templates => _text('Templates', 'Mẫu');
  String get settings => _text('Settings', 'Cài đặt');
  String get create => _text('Create or import', 'Tạo hoặc nhập');
  String get importFile => _text('Import file', 'Nhập tệp');
  String get recentDocuments => _text('Recent documents', 'Tài liệu gần đây');
  String get noRecentDocuments => _text(
    'Your recent documents will appear here.',
    'Tài liệu gần đây sẽ xuất hiện ở đây.',
  );
  String get welcome => _text(
    'Make every document work for you.',
    'Không gian tài liệu của bạn.',
  );
  String get welcomeMessage => _text(
    'Edit, organize, scan, and export from one private workspace.',
    'Chỉnh sửa, sắp xếp, quét và xuất trong một không gian riêng tư.',
  );
  String get openFiles => _text('Browse files', 'Duyệt tệp');
  String get toolsMessage => _text(
    'Useful document actions, ready when you need them.',
    'Các thao tác tài liệu hữu ích, sẵn sàng khi bạn cần.',
  );
  String get templatesMessage => _text(
    'Start quickly with a clean, editable template.',
    'Bắt đầu nhanh với mẫu sạch và có thể chỉnh sửa.',
  );
  String get blankDocument => _text('Blank document', 'Tài liệu trống');
  String get meetingNotes => _text('Meeting notes', 'Biên bản cuộc họp');
  String get budgetSheet => _text('Budget sheet', 'Bảng ngân sách');
  String get projectSlides => _text('Project slides', 'Trang trình bày dự án');
  String get settingsMessage => _text(
    'Personalize the workspace and privacy choices.',
    'Cá nhân hóa không gian làm việc và quyền riêng tư.',
  );
  String get language => _text('Language', 'Ngôn ngữ');
  String get theme => _text('Theme', 'Giao diện');
  String get systemTheme => _text('System', 'Theo hệ thống');
  String get lightTheme => _text('Light', 'Sáng');
  String get darkTheme => _text('Dark', 'Tối');
  String get privacy => _text('Privacy', 'Quyền riêng tư');
  String get showThumbnails => _text('Show thumbnails', 'Hình thu nhỏ tệp');
  String get showThumbnailsDescription => _text(
    'Show document previews in the file library.',
    'Hiện hình thu nhỏ tệp trong thư viện.',
  );
  String get appLock => _text('App lock', 'Khóa ứng dụng');
  String get appLockDescription => _text(
    'Biometric adapter is planned and remains disabled for now.',
    'Tính năng sinh trắc học đang được lên kế hoạch.',
  );
  String get aboutPrivacy => _text(
    'No ads, tracking, payments, or paywalls.',
    'Không quảng cáo, không theo dõi, không thanh toán.',
  );
  String get close => _text('Close', 'Đóng');
  String get comingSoon => _text(
    'This workspace is ready for the next feature phase.',
    'Không gian này sẵn sàng cho tính năng tiếp theo.',
  );
  String get createDocument => _text('Create document', 'Tạo tài liệu');
  String get scanDocument => _text('Scan document', 'Quét tài liệu');
  String get pdfTool => 'PDF';
  String get printTool => _text('Print', 'In');
  String get shareTool => _text('Share', 'Chia sẻ');
  String get cancel => _text('Cancel', 'Hủy');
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
