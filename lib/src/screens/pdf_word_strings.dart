import 'package:flutter/widgets.dart';
import '../services/pdf_word/pdf_word_model.dart';

class PdfWordStrings {
  PdfWordStrings(BuildContext context)
    : vi = Localizations.localeOf(context).languageCode == 'vi';
  final bool vi;
  String get title => vi ? 'Đang chuyển sang Word' : 'Converting to Word';
  String get policy => vi
      ? 'Tạo văn bản Word chỉnh sửa được. Bố cục có thể dàn lại; bảng phức tạp, font gốc và đồ họa có thể không giữ nguyên. OCR Việt/Anh offline cho trang scan chỉ hỗ trợ Android.'
      : 'Creates editable Word text. Layout may reflow; complex tables, original fonts and graphics may change. Offline Vietnamese/English OCR for scans is supported on Android.';
  String get cancel => vi ? 'Hủy' : 'Cancel';
  String get close => vi ? 'Đóng' : 'Close';
  String get retry => vi ? 'Thử lại' : 'Retry';
  String get limits =>
      vi ? 'Kết quả và giới hạn chuyển đổi' : 'Conversion results and limits';
  String stage(PdfWordStage stage) => switch (stage) {
    PdfWordStage.analyzing => vi ? 'Phân tích PDF' : 'Analyzing PDF',
    PdfWordStage.recognizing => vi ? 'Nhận diện văn bản' : 'Recognizing text',
    PdfWordStage.building =>
      vi ? 'Dựng tài liệu Word' : 'Building Word document',
    PdfWordStage.publishing => vi ? 'Kiểm tra và lưu' : 'Validating and saving',
    PdfWordStage.cancelling =>
      vi
          ? 'Đang hủy; chờ tác vụ hiện tại kết thúc an toàn…'
          : 'Cancelling; waiting for current work to finish safely…',
    PdfWordStage.failed => vi ? 'Chuyển đổi thất bại' : 'Conversion failed',
    PdfWordStage.completed => vi ? 'Đã lưu DOCX' : 'DOCX saved',
    PdfWordStage.cancelled => vi ? 'Đã hủy' : 'Cancelled',
  };
  String pages(int completed, int total) => vi
      ? 'Đã xử lý $completed/$total trang'
      : 'Processed $completed/$total pages';
  String failure(Object? error) {
    final code = error is PdfWordFailure ? error.code : 'conversion-failed';
    final page = error is PdfWordFailure ? error.page : null;
    final message = switch (code) {
      'offline-ocr-unavailable' || 'mixed-page-needs-offline-ocr' =>
        vi
            ? 'Trang này cần OCR offline. Chức năng hiện hỗ trợ Android với model Việt/Anh có sẵn.'
            : 'This page needs offline OCR, currently available on Android with bundled Vietnamese/English models.',
      'ocr-no-text' =>
        vi
            ? 'OCR không tìm thấy chữ trên trang có nội dung. Chưa tạo DOCX; hãy kiểm tra chất lượng bản scan.'
            : 'OCR found no text on a nonblank page. No DOCX was created; check scan quality.',
      'password-required-or-incorrect' =>
        vi
            ? 'Cần mật khẩu PDF đúng. Đóng và chọn lại để nhập mật khẩu.'
            : 'A valid PDF password is required. Close and select again to enter it.',
      'no-editable-text' =>
        vi
            ? 'Không tìm thấy văn bản có thể chuyển. Chưa tạo DOCX.'
            : 'No editable text found. No DOCX was created.',
      'page-limit-100' ||
      'source-too-large' ||
      'output-media-limit' ||
      'text-resource-limit' ||
      'page-too-complex' =>
        vi
            ? 'Tài liệu vượt giới hạn xử lý (100 trang, PDF 100 MiB, ảnh đầu ra 64 MiB). Hãy chia nhỏ tài liệu.'
            : 'Document exceeds processing limits (100 pages, 100 MiB PDF, 64 MiB output images). Split the document.',
      'deadline-exceeded' =>
        vi
            ? 'Đã hết thời gian chuyển đổi. Chưa lưu kết quả; hãy thử tài liệu nhỏ hơn.'
            : 'Conversion deadline exceeded. No result saved; try a smaller document.',
      _ =>
        vi
            ? 'Không thể hoàn tất bước này. Chưa có kết quả được lưu.'
            : 'This step could not be completed. No result has been saved.',
    };
    return '$message${page == null
        ? ''
        : vi
        ? ' (Trang $page)'
        : ' (Page $page)'}\n[$code]';
  }

  String warning(String code) => switch (code) {
    'layout-reflows' =>
      vi
          ? 'Word có thể dàn lại trang; không bảo đảm số trang giống PDF.'
          : 'Word may reflow pages; page count can differ from PDF.',
    'font-substitution' =>
      vi
          ? 'Dùng Noto Sans thay font gốc; không nhúng font PDF.'
          : 'Uses Noto Sans instead of original fonts; PDF fonts are not embedded.',
    'complex-tables-and-vector-limit' =>
      vi
          ? 'Chỉ nhận bảng có lưới đầy đủ; ô gộp, bảng qua trang và đồ họa vector chưa được tái dựng.'
          : 'Only complete ruled grids become tables; merged cells, tables across pages and vector graphics are not reconstructed.',
    'headers-footers-remain-in-body' =>
      vi
          ? 'Header/footer được giữ trong thân bài; không tự xóa dòng lặp.'
          : 'Headers/footers remain in the body; repeated lines are not removed.',
    'style-inference-limited' =>
      vi
          ? 'Cỡ chữ được ước lượng từ tọa độ; chưa giữ chắc chắn bold, italic, màu, heading và danh sách.'
          : 'Font size is inferred from geometry; bold, italic, color, headings and lists are not reliably retained.',
    'ocr-check-text' =>
      vi
          ? 'Đã dùng OCR. Hãy soát lại dấu tiếng Việt, số và thứ tự đọc.'
          : 'OCR was used. Check Vietnamese accents, numbers and reading order.',
    'ocr-low-confidence' =>
      vi
          ? 'Có từ OCR độ tin cậy thấp hoặc thiếu confidence; cần kiểm tra lại.'
          : 'Some OCR words have low or missing confidence; review them.',
    'ocr-unavailable-image-fallback' ||
    'ocr-empty-image-fallback' ||
    'ocr-low-confidence-math-image-fallback' =>
      vi
          ? 'OCR không thể tạo văn bản an toàn; đã giữ trang dạng hình ảnh để không mất nội dung.'
          : 'OCR could not safely produce editable text; the page was kept as an image to preserve its content.',
    'math-symbols-kept-as-text' =>
      vi
          ? 'Ký hiệu toán học Unicode được giữ dạng văn bản có thể chỉnh sửa; cấu trúc phân số, căn và ma trận chưa được tự động tạo OMML.'
          : 'Unicode math symbols were kept as editable text; fractions, roots and matrix structure were not inferred as OMML.',
    'ocr-page-graphics-not-reconstructed' ||
    'ocr-region-graphics-not-reconstructed' =>
      vi
          ? 'Vùng OCR được chuyển thành chữ; hình và bảng bên trong chưa được giữ đầy đủ.'
          : 'OCR regions become text; graphics and tables within them are not fully retained.',
    'overlapping-image-not-copied' || 'page-sized-image-not-copied' =>
      vi
          ? 'Không chép ảnh nền phủ chữ hoặc ảnh toàn trang để tránh trùng nội dung.'
          : 'Backgrounds overlapping text or page-sized images were omitted to avoid duplication.',
    'unmapped-graphics' =>
      vi
          ? 'Có vector, form hoặc vùng đồ họa chưa tái dựng được.'
          : 'Some vector, form or graphic regions could not be reconstructed.',
    _ => code,
  };
}
