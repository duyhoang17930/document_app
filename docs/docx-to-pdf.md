# Chuyển DOCX sang PDF offline

## Phương án và phạm vi

SuperDoc thực tế là **1.47.2** (`tools/word_editor/package-lock.json`). Kiểu
`ExportType` có `pdf`, nhưng mã `export()` trong
`dist/chunks/create-theme-B6hyklBz.es.js` chỉ tạo DOCX/ZIP. Vì vậy không gọi API
PDF giả định hoặc dùng bộ trích chữ để thay thế bố cục.

Android dùng WebView riêng, tắt virtualization, đợi layout/paint khớp số trang,
font bundled và ảnh decode xong. Mỗi trang DOM được sao chép và in riêng bằng
`PrintDocumentAdapter`, với kích thước giấy thực tế và lề in bằng 0. Sau đó
`pdf_document` ghép tài nguyên các trang thành PDF có text layer. Nét vẽ là SVG;
ảnh gốc vẫn là ảnh. Không chụp màn hình hoặc raster hóa cả trang.

iOS có adapter WKWebView/UIPrintPageRenderer tương ứng, nhưng **chưa biên dịch
hay kiểm thử trên macOS/iPhone**. Desktop dùng LibreOffice cục bộ nếu đã cài,
với profile tạm riêng, macro bị tắt; xử lý mã 81 yêu cầu khởi động lại profile.
Không cài LibreOffice tự động và không có cloud/backend chuyển tài liệu.

Calibri/Cambria/Arial/Times/Courier dùng bộ font thay thế bundled tương ứng.
Không cam kết font độc quyền, emoji, mọi hình dạng/biểu đồ, công thức hoặc mọi
bố cục DOCX đều giống Word. Macro và liên kết tài nguyên ngoài ZIP bị từ chối;
hyperlink thông thường được phép. Canvas không được âm thầm bỏ qua.

Mobile xuất Track Changes ở chế độ final: thấy phần chèn, ẩn phần xóa và không
in comment balloons; không accept/reject hoặc sửa nguồn. Chính sách review của
LibreOffice desktop chưa có kiểm thử tương đương, cần kiểm tra trước khi dùng
cho tài liệu có đánh dấu sửa đổi.

## Snapshot, lưu và lifecycle

Editor lấy snapshot qua hàng đợi xuất DOCX đang có, gồm chữ chưa Save, ảnh,
bảng, PNG preview và vector trong DOCX. Chuyển PDF không gọi Save nguồn hay
markSaved. WebView render riêng không lấy selection/scroll/history của editor.
Snapshot từ danh sách file lấy đúng bytes của file đã chọn.

`prepareWordPdfDocument()` chỉ sửa bản render tạm: tháo PNG preview của app để
không trùng SVG. File DOCX xuất bằng Save/Share vẫn có PNG DrawingML và vector
như trước. Không thay cơ chế encodeDrawingDocument()/lưu nét vẽ.

Trường hợp hồi quy đã xác minh: nét cũ neo vào đoạn chỉ có `<w:br w:type="page">`
không có tọa độ từ layout engine. Chèn một ký tự zero-width vào **bản render
tạm** để engine đo được đoạn trước dấu ngắt trang, giữ nguyên ID và ngắt trang.
Không bỏ nét, không đoán sang một đoạn khác, không thêm ký tự vào DOCX nguồn.

Mỗi tác vụ có cancellation, timeout và chặn yêu cầu trùng. WebView, adapter,
file tạm, process/profile LibreOffice và server loopback được dọn khi kết thúc.
Server chỉ phục vụ token ngẫu nhiên trên localhost, CSP chặn tài nguyên ngoài.
Không ghi nội dung tài liệu hoặc đường dẫn riêng vào log chẩn đoán PDF.

PDF được mở bằng parser, kiểm tra mọi trang/kích thước trước khi công bố và
kiểm tra lại bytes staging. Tên file là duy nhất; ghi atomic rồi đăng ký metadata;
lỗi/hủy trong lúc công bố sẽ thu hồi metadata và xóa riêng output mới.
Trang kết quả hiện có mở PDF, in, chia sẻ hoặc lưu bytes PDF thật ra thiết bị.

## Các file chính

- `lib/src/services/word_pdf/`: renderer, chuẩn bị snapshot, hủy, kiểm tra/ghép,
  công bố atomic và adapter desktop.
- `lib/src/screens/word_editor_pdf.dart`, `document_editor_page.dart`:
  chuyển/in snapshot chưa lưu, progress và retry.
- `offline_document_tool_service.dart`, `tool_input_page.dart`,
  `conversion_result_page.dart`: chuyển từ danh sách, metadata và lưu PDF.
- `tools/word_editor/src/pdf/`, `pdf.html`, `vite.config.js` và bundle rebuild
  trong `assets/word_editor/`.
- Android: `WordPdfChannel.kt`, `WordPdfJob.kt`, `WordPdfPagePrinter.kt`,
  `android/print/WordPdfCallbacks.java`, đăng ký trong `MainActivity.kt`.
- iOS: `WordPdfChannel.swift`, `AppDelegate.swift` và project Xcode.
- Chuỗi VI/EN trong ARB; các test mới trong `test/word_pdf/`, fixture trong
  `test/support/word_pdf_fixture.dart`, Playwright và `integration_test/`.

## Bằng chứng kiểm thử ngày 18/10/2026

- `flutter analyze`: **No issues found**.
- PDF + atomic storage: **21 test qua**; snapshot chữ/nét chưa Save, nguồn giữ
  nguyên, dirty/selection/undo, lỗi/hủy/retry, bytes staging hỏng, rollback và
  tên duy nhất. Test riêng xác minh zero-width chỉ có trong bản render và không
  nhân đôi khi chuẩn bị lại.
- Hồi quy DOCX, lưu/mở lại, PNG/vector, undo/redo, autosave, các editor khác:
  **142 test qua**. Cập nhật test setup dùng SQLite trong thư mục tạm sau merge;
  không thay cơ chế lưu Word để làm test qua.
- Playwright: prototype 3 trang; fixture 3 trang; trang ngang/dọc; bảng 95 hàng
  qua nhiều trang; nét neo vào đoạn chỉ có ngắt trang. Chặn mọi yêu cầu ngoài
  localhost trong fixture offline. Kiểm tra text extraction, thứ tự/không lặp
  marker, đủ hàng, header/footer, số trang và số nét. Prototype còn kiểm tra
  danh sách đánh số và Track Changes final.
- Hồi quy WebView sau rebuild: **8 test qua, 1 test Android export bridge bị
  skip** vì không có endpoint debug tương ứng; bao gồm focus/composition khi
  xuất, snapshot trong lúc tiếp tục gõ, undo/redo đối tượng vẽ, scroll/zoom và
  resize viewport bàn phím. Không tính test bị skip là đã nghiệm thu.
- Android thật, bằng **gói thử riêng** `.pdfacceptance`: 3 trang có ảnh, bảng,
  tiếng Việt, header/footer và nét trên đoạn ngắt trang; xuất lặp lại, hủy và
  tài liệu dài **13 trang**, đủ 95 hàng. PDF sau ghép render được bằng Poppler;
  kiểm tra màu nét ở đoạn ngắt trang. Thời gian lần đo cuối: layout khoảng
  0,9–1,4 giây; in khoảng 0,1–1,6 giây; ghép khoảng 0,02–0,12 giây. Đây là số đo
  fixture trên máy thử, không phải cam kết cho mọi tài liệu.
- Bản sao DOCX người dùng đã cho phép kiểm tra: tái hiện `pdfInkAnchorMissing`,
  sửa xong xuất **17 trang/17 nét**, ghép PDF được parser đọc, trích xuất được
  chữ. Không đưa bản sao/nội dung riêng vào repo. LibreOffice ngoài app đã mở
  PDF và render trang đầu thành công (headless, exit 0).
- Đã xem ảnh render các trang đầu/giữa/cuối của PDF tổng hợp, đối chiếu trang
  đầu với LibreOffice. Thử mở Android viewer/WPS chưa có xác nhận hình ảnh đúng
  tài liệu, nên **không tuyên bố đã nghiệm thu WPS/Word trên điện thoại**.

Chưa kiểm thử iOS, macOS/Windows, mọi tình huống review desktop, bàn phím/cuộn
của editor WebView trên tài liệu thực sau khi cập nhật app chính, hoặc tắt radio
mạng trên điện thoại. Browser test đã xác minh chỉ cần tài nguyên localhost.
Native acceptance dùng applicationId riêng. Không chạy `flutter drive` ở chế độ
tự build khi APK app chính còn ở đường dẫn output: Flutter có thể đọc ID từ APK
cũ rồi tự uninstall ID đó ở cuối test. Luôn prebuild, xác minh package bằng aapt,
và truyền `--use-application-binary` trỏ đúng APK thử đã xác minh.

## Chạy lại

```sh
flutter analyze
flutter test test/word_pdf test/core/atomic_file_writer_test.dart
flutter test test/engine_docx test/core/atomic_file_writer_test.dart test/office_pdf_test.dart test/nonword_ui_regressions_test.dart
cd tools/word_editor
npm run build
WORD_PDF_FIXTURES=/tmp/document-app-pdf-acceptance npx playwright test tests/pdf-prototype.spec.js --workers=1
```

Test desktop tạo fixture tổng hợp trong thư mục `/tmp` nêu trên. Test chẩn đoán
file riêng chỉ chạy khi truyền biến môi trường/dart-define rõ ràng; không có
file cá nhân được mặc định dùng làm fixture. Native acceptance chạy bằng script
`tools/word_editor/tests/run-android-pdf-acceptance.sh DEVICE_ID`; script buộc
prebuild với `ORG_GRADLE_PROJECT_wordPdfAcceptance=true`, xác minh ID và truyền
APK thử tường minh cho Flutter Driver.
