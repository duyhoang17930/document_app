import 'package:flutter/material.dart';

class WordLocalizations {
  const WordLocalizations(this.locale);

  final Locale locale;

  static const delegate = _WordLocalizationsDelegate();
  static const supportedLocales = [Locale('en'), Locale('vi')];

  static WordLocalizations of(BuildContext context) {
    return Localizations.of<WordLocalizations>(context, WordLocalizations) ??
        WordLocalizations(
          Localizations.maybeLocaleOf(context) ?? const Locale('en'),
        );
  }

  bool get _isVietnamese => locale.languageCode == 'vi';

  String get wordPdfConverting => _isVietnamese
      ? "Đang chuyển tài liệu sang PDF…"
      : "Converting document to PDF\u2026";
  String get wordPdfFailed => _isVietnamese
      ? "Không thể tạo PDF đầy đủ. Nội dung Word vẫn được giữ; hãy thử lại."
      : "Could not create a complete PDF. Word changes are retained; please retry.";
  String get wordPdfFailedTitle => _isVietnamese
      ? 'Không thể chuyển sang PDF'
      : 'Could not convert to PDF';
  String get wordPdfUnavailable => _isVietnamese
      ? "Chưa có bộ chuyển đổi PDF offline trên thiết bị này."
      : "An offline PDF renderer is unavailable on this device.";
  String get wordPdfDownload =>
      _isVietnamese ? "Lưu PDF ra thiết bị" : "Save PDF to device";

  String get wordConvertToPdf =>
      _isVietnamese ? 'Chuyển đổi sang PDF' : 'Convert to PDF';
  String get wordPdfConversionTitle => _isVietnamese
      ? 'Đang chuyển đổi Word sang PDF...'
      : 'Converting Word to PDF...';
  String get wordPdfConversionHint => _isVietnamese
      ? 'Điều này có thể mất vài giây.'
      : 'This may take a few seconds.';
  String get wordFileInfo =>
      _isVietnamese ? 'Thông tin tệp' : 'File information';
  String get wordEditLabel => _isVietnamese ? 'Chỉnh sửa' : 'Edit';
  String get wordReviewLabel => _isVietnamese ? 'Đánh giá' : 'Review';
  String get wordPageNavigation =>
      _isVietnamese ? 'Điều hướng trang' : 'Page navigation';
  String get wordSelectMode => _isVietnamese ? 'Chọn công cụ' : 'Select tools';
  String get wordToolsTitle => _isVietnamese ? 'Công cụ' : 'Tools';
  String get wordDrawThickness => _isVietnamese ? 'Độ dày' : 'Thickness';
  String get wordDrawColors => _isVietnamese ? 'Màu sắc' : 'Colors';
  String get wordCustomColor => _isVietnamese ? 'Màu tùy chọn' : 'Custom color';
  String get wordAllReview =>
      _isVietnamese ? 'Danh sách đánh giá' : 'Review list';
  String wordPageLabel(int page) =>
      _isVietnamese ? 'Trang $page' : 'Page $page';
  String get wordPreview => _isVietnamese ? 'Xem trước' : 'Preview';
  String get wordSearchDone => _isVietnamese ? 'Hoàn thành' : 'Done';
  String get wordSearchClear => _isVietnamese ? 'Xóa tìm kiếm' : 'Clear search';
  String get wordSavePromptTitle => _isVietnamese ? 'Lưu' : 'Save';
  String get wordSavePromptMessage => 'Document has been modified!';
  String get wordFullScreen => _isVietnamese ? 'Toàn màn hình' : 'Full screen';
  String get wordExitFullScreen =>
      _isVietnamese ? 'Thoát toàn màn hình' : 'Exit full screen';
  String wordPageCounter(int current, int total) =>
      _isVietnamese ? '$current trong số $total' : '$current of $total';

  String wordPagePrompt(int total) => _isVietnamese
      ? 'Vui lòng nhập số trang (1-$total)'
      : 'Please enter a page number (1-$total)';
  String get wordPageNumber => _isVietnamese ? 'Số trang' : 'Page number';
  String get wordPageGo => _isVietnamese ? 'Đi' : 'Go';
  String get wordFileName => _isVietnamese ? 'Tên tệp' : 'File name';
  String get wordNewFileName =>
      _isVietnamese ? 'Nhập tên tệp mới' : 'Enter a new file name';
  String get wordConfirm => _isVietnamese ? 'Xác nhận' : 'Confirm';
  String get wordClearFileName =>
      _isVietnamese ? 'Xóa tên tệp' : 'Clear file name';
  String get wordFileInformation =>
      _isVietnamese ? 'Thông tin tập tin' : 'File information';
  String get wordInfoName => _isVietnamese ? 'Tên' : 'Name';
  String get wordInfoSize => _isVietnamese ? 'Kích thước' : 'Size';
  String get wordInfoType => _isVietnamese ? 'Loại' : 'Type';
  String get wordInfoLocation => _isVietnamese ? 'Vị trí' : 'Location';
  String get wordInApp => _isVietnamese ? 'Trong ứng dụng' : 'In app';
  String get wordExternalLocation =>
      _isVietnamese ? 'Ngoài ứng dụng' : 'External';
  String get wordMissingLocation =>
      _isVietnamese ? 'Không khả dụng' : 'Unavailable';

  String get wordGoToPageTitle => _isVietnamese ? "Đi đến Trang" : "Go to page";
  String wordGoToPageSubtitle(int current, int total) => _isVietnamese
      ? "Trang hiện tại: $current / $total"
      : "Current page: $current of $total";
  String wordGoToPageHint(int total) => _isVietnamese
      ? "Nhập số trang (1–$total)"
      : "Enter page number (1–$total)";
  String get wordGoToPageAction => _isVietnamese ? "Đi đến" : "Go";
  String wordGoToPageInvalid(int total) => _isVietnamese
      ? "Vui lòng nhập số trang hợp lệ từ 1 đến $total."
      : "Please enter a valid page number between 1 and $total.";
  String wordGoToPageMoved(int page, int total) => _isVietnamese
      ? "Đã chuyển đến trang $page / $total."
      : "Moved to page $page of $total.";
  String get wordGoToPageFailed => _isVietnamese
      ? "Không thể di chuyển đến trang đã chọn."
      : "Could not navigate to the requested page.";

  String wordMode(String mode) => _isVietnamese
      ? {
              'Edit': 'Chỉnh sửa',
              'Insert': 'Chèn',
              'Draw': 'Vẽ',
              'Review': 'Đánh giá',
            }[mode] ??
            mode
      : mode;

  String wordUi(String key) =>
      (_isVietnamese
          ? {
              'chooseMode': 'Chọn chế độ',
              'viewMode': 'Chế độ xem',
              'save': 'Lưu',
              'saveAs': 'Lưu thành',
              'convertPdf': 'Chuyển đổi sang PDF',
              'goToPage': 'Đi đến trang',
              'print': 'In',
              'share': 'Chia sẻ',
              'fileInfo': 'Thông tin tệp',
              'delete': 'Xóa',
              'cut': 'Cắt',
              'paste': 'Dán',
              'copy': 'Sao chép',
              'bulletList': 'Danh sách dấu đầu dòng',
              'numberedList': 'Danh sách đánh số',
              'decreaseIndent': 'Giảm thụt lề',
              'increaseIndent': 'Tăng thụt lề',
              'draw': 'Vẽ',
              'color': 'Màu sắc',
              'thickness': 'Độ dày',
              'fontColor': 'Màu chữ',
              'highlightColor': 'Màu tô sáng',
              'noColor': 'Không màu',
              'black': 'Đen',
              'darkGray': 'Xám đậm',
              'red': 'Đỏ',
              'blue': 'Xanh lam',
              'green': 'Xanh lục',
              'orange': 'Cam',
              'purple': 'Tím',
              'yellow': 'Vàng',
              'brightGreen': 'Xanh lá sáng',
              'cyan': 'Xanh lơ',
              'pink': 'Hồng',
              'darkYellow': 'Vàng đậm',
              'drawColor': 'Màu vẽ',
              'fitEnabled': 'View fitted to screen',
            }
          : {
              'chooseMode': 'Choose mode',
              'viewMode': 'View mode',
              'save': 'Save',
              'saveAs': 'Save as',
              'convertPdf': 'Convert to PDF',
              'goToPage': 'Go to page',
              'print': 'Print',
              'share': 'Share',
              'fileInfo': 'File information',
              'delete': 'Delete',
              'cut': 'Cut',
              'paste': 'Paste',
              'copy': 'Copy',
              'bulletList': 'Bulleted list',
              'numberedList': 'Numbered list',
              'decreaseIndent': 'Decrease indent',
              'increaseIndent': 'Increase indent',
              'draw': 'Draw',
              'color': 'Color',
              'thickness': 'Thickness',
              'fontColor': 'Font color',
              'highlightColor': 'Highlight color',
              'noColor': 'No color',
              'black': 'Black',
              'darkGray': 'Dark gray',
              'red': 'Red',
              'blue': 'Blue',
              'green': 'Green',
              'orange': 'Orange',
              'purple': 'Purple',
              'yellow': 'Yellow',
              'brightGreen': 'Bright green',
              'cyan': 'Cyan',
              'pink': 'Pink',
              'darkYellow': 'Dark yellow',
              'drawColor': 'Drawing color',
              'fitEnabled': 'View fitted to screen',
            })[key] ??
      key;

  String wordMedia(String key) =>
      (_isVietnamese
          ? {
              "insertImage": "Hình ảnh",
              "insertDrawing": "Chèn vào Word",
              "downloadDocx": "Tải xuống DOCX",
              "outputFailed":
                  "Không thể xuất hoặc chia sẻ DOCX. Nội dung đang sửa vẫn được giữ.",
              "deleteDrawing": "Xóa nét được chọn",
              "clearDrawings": "Xóa tất cả nét",
              "drawing": "Nét vẽ",
              "drawingFailed":
                  "Không thể chèn nét vẽ. Bản vẽ vẫn được giữ để thử lại.",
              "camera": "Máy ảnh",
              "replaceImage": "Thay ảnh",
              "resizeImage": "Kích thước ảnh",
              "insertTable": "Chèn bảng",
              "tableActions": "Sửa bảng",
              "addRowBefore": "Thêm hàng phía trên",
              "addRowAfter": "Thêm hàng phía dưới",
              "deleteRow": "Xóa hàng",
              "addColumnBefore": "Thêm cột bên trái",
              "addColumnAfter": "Thêm cột bên phải",
              "deleteColumn": "Xóa cột",
              "mergeRight": "Gộp với ô bên phải",
              "splitCell": "Tách ô đã gộp",
              "deleteTable": "Xóa bảng",
              "rows": "Số hàng (1–20)",
              "columns": "Số cột (1–10)",
              "width": "Chiều rộng (px)",
              "height": "Chiều cao (px)",
              "keepRatio": "Giữ tỷ lệ ảnh",
              "apply": "Áp dụng",
              "cancel": "Hủy",
              "invalidDimensions":
                  "Nhập kích thước hợp lệ trong giới hạn hiển thị.",
              "mediaFailed":
                  "Không thể thực hiện. Hãy chọn ảnh hoặc ô bảng phù hợp; ảnh phải là PNG/JPEG/WebP/BMP, tối đa 20 MB và 16 triệu điểm ảnh.",
              "complexTable":
                  "Bảng này có ô gộp dọc hoặc lưới phức tạp. Hiện chỉ hỗ trợ sửa nội dung và xóa bảng này.",
            }
          : {
              "insertImage": "Image",
              "insertDrawing": "Insert into Word",
              "downloadDocx": "Download DOCX",
              "outputFailed":
                  "Could not export or share DOCX. Your edits are retained.",
              "deleteDrawing": "Delete selected drawing",
              "clearDrawings": "Clear all drawings",
              "drawing": "Drawing",
              "drawingFailed":
                  "Could not insert the drawing. Your sketch is kept so you can retry.",
              "camera": "Camera",
              "replaceImage": "Replace image",
              "resizeImage": "Image size",
              "insertTable": "Insert table",
              "tableActions": "Edit table",
              "addRowBefore": "Add row above",
              "addRowAfter": "Add row below",
              "deleteRow": "Delete row",
              "addColumnBefore": "Add column left",
              "addColumnAfter": "Add column right",
              "deleteColumn": "Delete column",
              "mergeRight": "Merge with right cell",
              "splitCell": "Split merged cell",
              "deleteTable": "Delete table",
              "rows": "Rows (1–20)",
              "columns": "Columns (1–10)",
              "width": "Width (px)",
              "height": "Height (px)",
              "keepRatio": "Keep aspect ratio",
              "apply": "Apply",
              "cancel": "Cancel",
              "invalidDimensions":
                  "Enter valid dimensions within the displayed limits.",
              "mediaFailed":
                  "Could not complete the action. Select a suitable image or table cell; images must be PNG/JPEG/WebP/BMP, up to 20 MB and 16 megapixels.",
              "complexTable":
                  "This table has vertical merges or an irregular grid. Only content editing and table deletion are currently supported.",
            })[key] ??
      key;

  String get appName => 'DocumentApp';
  String get search => _isVietnamese ? 'TÃ¬m kiáº¿m' : 'Search';
  String get recent => _isVietnamese ? 'Gáº§n Ä‘Ã¢y' : 'Recent';
  String get recentTools =>
      _isVietnamese ? 'CÃ´ng cá»¥ gáº§n Ä‘Ã¢y' : 'Recent tools';
  String get viewAll => _isVietnamese ? 'Xem táº¥t cáº£' : 'View all';
  String get filter => _isVietnamese ? 'Lá»c' : 'Filter';
  String get toggleView => _isVietnamese ? 'Äá»•i kiá»ƒu xem' : 'Toggle view';
  String get select => _isVietnamese ? 'Chá»n' : 'Select';
  String get selected => _isVietnamese ? 'ÄÃ£ chá»n' : 'Selected';
  String get reset => _isVietnamese ? 'Äáº·t láº¡i' : 'Reset';
  String get ok => 'OK';
  String get open => _isVietnamese ? 'Má»Ÿ' : 'Open';
  String get rename => _isVietnamese ? 'Äá»•i tÃªn' : 'Rename';
  String get duplicate => _isVietnamese ? 'Sao chÃ©p' : 'Duplicate';
  String get fileInfo => _isVietnamese ? 'ThÃ´ng tin tá»‡p' : 'File info';
  String get delete => _isVietnamese ? 'XÃ³a' : 'Delete';
  String get save => _isVietnamese ? 'LÆ°u' : 'Save';
  String get deleteConfirmation => _isVietnamese
      ? 'Tá»‡p sáº½ Ä‘Æ°á»£c xÃ³a khá»i thiáº¿t bá»‹.'
      : 'This file will be removed from the app.';
  String get more => _isVietnamese ? 'ThÃªm' : 'More';
  String get doc => 'Doc';
  String get sheet => 'Sheet';
  String get slide => 'Slide';
  String get mergePdf => _isVietnamese ? 'Gá»™p PDF' : 'Merge PDF';
  String get lockPdf => _isVietnamese ? 'KhÃ³a PDF' : 'Lock PDF';
  String get fileExtensions =>
      _isVietnamese ? 'Äá»‹nh dáº¡ng tá»‡p' : 'File extensions';
  String get fileExtensionsDescription => _isVietnamese
      ? 'Hiá»‡n hoáº·c áº©n pháº§n má»Ÿ rá»™ng tá»‡p.'
      : 'Show or hide file extensions.';
  String get support =>
      _isVietnamese ? 'Trá»£ giÃºp & Há»— trá»£' : 'Help & Support';
  String get security =>
      _isVietnamese ? 'ChÃ­nh sÃ¡ch báº£o máº­t' : 'Privacy policy';
  String get terms =>
      _isVietnamese ? 'Äiá»u khoáº£n sá»­ dá»¥ng' : 'Terms of use';
  String get licenses =>
      _isVietnamese ? 'Giáº¥y phÃ©p mÃ£ nguá»“n má»Ÿ' : 'Open-source licenses';
  String get rateApp =>
      _isVietnamese ? 'ÄÃ¡nh giÃ¡ á»©ng dá»¥ng' : 'Rate this app';
  String get shareApp => _isVietnamese ? 'Chia sáº» á»©ng dá»¥ng' : 'Share app';
  String get version => _isVietnamese ? 'PhiÃªn báº£n' : 'Version';
  String get appFolder =>
      _isVietnamese ? 'ThÆ° má»¥c trong á»©ng dá»¥ng' : 'In-app folder';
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
  String get editorSaveAs => _isVietnamese ? 'Lưu thành bản mới' : 'Save as';
  String editorCopyName(String name) =>
      _isVietnamese ? 'Bản sao của $name' : 'Copy of $name';
  String get editorSaved => _isVietnamese
      ? 'Đã lưu tài liệu trên thiết bị.'
      : 'Document saved locally.';
  String get editorSnapshotSaved => _isVietnamese
      ? 'Đã lưu bản chụp tài liệu. Vẫn còn thay đổi mới chưa lưu.'
      : 'Document snapshot saved. Newer changes are still unsaved.';
  String get editorSavedCopy => _isVietnamese
      ? 'Đã lưu thành tệp mới. Tài liệu gốc vẫn đang mở.'
      : 'Saved as a new local file. The original document remains open.';
  String get editorStorageUnavailable => _isVietnamese
      ? 'Bộ nhớ tài liệu chưa sẵn sàng. Hãy thử lại.'
      : 'Document storage is unavailable. Please try again.';
  String get editorSaveFailed => _isVietnamese
      ? 'Không thể lưu tài liệu. Các thay đổi vẫn chưa được lưu; hãy thử lại.'
      : 'Could not save document. Changes remain unsaved; please try again.';
  String wordSaveFailureCode(String phase) =>
      _isVietnamese ? 'Bước gặp lỗi: $phase.' : 'Failed step: $phase.';
  String get wordCopySaveDiagnostics =>
      _isVietnamese ? 'Sao chép chẩn đoán' : 'Copy diagnostics';
  String get editorLibraryUpdateFailed => _isVietnamese
      ? 'Đã lưu tệp nhưng chưa cập nhật được thư viện tài liệu.'
      : 'The file was saved, but the document library could not be updated.';
  String get wordDraftSaving =>
      _isVietnamese ? "Đang lưu bản nháp…" : "Saving draft\u2026";
  String get wordDraftSaved => _isVietnamese
      ? "Đã lưu bản nháp. File nguồn chưa được cập nhật."
      : "Draft saved. The source file has not been updated.";
  String get wordDraftPending => _isVietnamese
      ? "Có thay đổi đang chờ lưu bản nháp."
      : "Changes are waiting to be saved as a draft.";
  String get wordDraftFailed => _isVietnamese
      ? 'Chưa lưu được bản nháp. Các thay đổi vẫn chưa được lưu.'
      : 'Could not save draft. Changes remain unsaved.';
  String get wordDraftBlocked => _isVietnamese
      ? 'Chưa tạo được DOCX an toàn. Đã dừng tự thử lại cho bản này. Hãy giữ tài liệu đang mở; lưu thủ công có thể gặp cùng lỗi.'
      : 'Could not create a safe DOCX. Automatic retries paused for this version. Keep the document open; manual save may encounter the same error.';
  String get wordDraftRetrying => _isVietnamese
      ? 'Chưa tạo được bản nháp. Sẽ tự thử lại; các thay đổi vẫn chưa được lưu.'
      : 'Could not create a draft. Retrying automatically; changes remain unsaved.';
  String get wordDraftWriteFailed => _isVietnamese
      ? 'Chưa ghi được tệp bản nháp. Sẽ tự thử lại; các thay đổi vẫn chưa được lưu.'
      : 'Could not write the draft file. Retrying automatically; changes remain unsaved.';
  String get wordDraftRecovery =>
      _isVietnamese ? "Phục hồi bản nháp Word" : "Recover Word draft";
  String get wordDraftRecoverPrompt => _isVietnamese
      ? "Có bản nháp chứa thay đổi chưa lưu vào file nguồn. Phục hồi vào phiên chỉnh sửa?"
      : "A draft contains changes not saved to the source. Restore it into this editing session?";
  String get wordDraftDiscard =>
      _isVietnamese ? "Bỏ bản nháp" : "Discard draft";
  String get wordDraftRestore => _isVietnamese ? "Phục hồi" : "Restore";
  String get wordDraftConflict => _isVietnamese
      ? "File nguồn đã thay đổi bên ngoài ứng dụng. Bản nháp được giữ riêng; autosave tạm dừng để tránh ghi nhầm phiên bản."
      : "The source changed outside the app. The draft is retained separately; autosave is paused to avoid replacing the wrong version.";
  String get wordDraftOpenSource =>
      _isVietnamese ? "Mở file nguồn" : "Open source";
  String get wordDraftCorrupt => _isVietnamese
      ? "Bản nháp không đọc được. Đã mở file nguồn; bản nháp lỗi không được áp dụng."
      : "The draft could not be read. The source was opened without applying the damaged draft.";
}

class _WordLocalizationsDelegate
    extends LocalizationsDelegate<WordLocalizations> {
  const _WordLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => WordLocalizations.supportedLocales.any(
    (item) => item.languageCode == locale.languageCode,
  );

  @override
  Future<WordLocalizations> load(Locale locale) async =>
      WordLocalizations(locale);

  @override
  bool shouldReload(_WordLocalizationsDelegate old) => false;
}
