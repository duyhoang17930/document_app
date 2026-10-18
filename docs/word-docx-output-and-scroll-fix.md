# DOCX có nét vẽ nhúng và sửa lỗi tự cuộn trên Android

## Nội dung file xuất

Save, Save As, Tải xuống DOCX và Chia sẻ đều gọi pipeline snapshot của phiên
Word hiện tại. Pipeline xuất model Word rồi chạy `_withDrawings()`:

1. Lấy vector đã hoàn tất cùng một revision; không lấy nét tạm hoặc handles.
2. Raster riêng từng nét thành PNG RGBA nền trong suốt.
3. `encodeDrawingDocument()` nhúng media part, image relationship, content type
   và `wp:anchor` với vị trí/kích thước DrawingML; giữ vector trong
   `word/document-app-ink.xml` cùng file DOCX.
4. Validate và ghi bản xuất tạm qua `DocxFileStore`. Không đọc lại file nguồn
   cũ để chia sẻ và không đánh dấu nguồn đã lưu khi chỉ xuất một bản sao.

Preview chỉ được tháo khỏi model làm việc khi mở file trong app. Lúc xuất,
preview được tạo lại từ snapshot mới nhất. Do đó DOCX cuối luôn có ảnh hiển thị
độc lập với app. Text, bảng và ảnh gốc vẫn là các phần OOXML của chúng; không
chụp cả trang. Vector v1 cũ được cấp ID độc lập khi mở lại.

Trước sửa, nút Chia sẻ của Word gọi `_sharePdf()` nên không có đường chia sẻ
DOCX đúng. `word_editor_output.dart` và `WordOutputService` nay dùng
`WordSaveCoordinator.exclusive()` để chụp dữ liệu cho tải xuống và chia sẻ.
Khóa pipeline được thả trước khi chờ hộp thoại hệ thống, để autosave/lifecycle
vẫn flush được khi hộp chia sẻ chưa đóng. Thêm một mục
Tải xuống DOCX trong More; menu cuộn được khi bàn phím đang mở.

Android chia sẻ một content URI chỉ đọc của bản DOCX cache đã validate bằng
FileProvider và MIME DOCX. iOS có adapter UIActivityViewController; chưa biên
dịch/kiểm tra trên macOS. Desktop dùng hộp chọn lưu file cho thao tác xuất/chia
sẻ. Không thêm dependency Dart; dùng file_picker và adapter nền tảng nhỏ.
Bản cache dùng cho share được giữ để app nhận có thể đọc sau khi chooser đóng.

## Lỗi vuốt làm trang tự chạy

Trên Android, native pan gửi `pointercancel` khi nhận quyền cuộn. SuperDoc
1.47.2 kết thúc drag chữ bằng `pointerup` nhưng không kết thúc drag thường bằng
`pointercancel`. Bộ tự cuộn của drag có thể tiếp tục sau khi ngón tay đã nhấc.
Bài tái hiện trước sửa còn tự dịch 364 px sau cancel trong 500 ms.

`touch-scroll.js` nối cancel của touch vào đường release của engine, phục hồi
selection trước gesture nếu document chưa đổi và không tạo text/history edit.
Tap, pointerup thật, chuột và stylus không đi qua nhánh cancel này.

Ngoài ra mỗi scroll trước đây resolve paragraph tọa độ lại trên nhiều trang;
trên điện thoại bộ đo thấy các bước cuộn có độ trễ khoảng 0,7 giây. Cache trong
`drawing-viewport.js` giữ origin theo trang và chỉ chiếu transform khi cuộn.
Document/layout đổi, resize hoặc trang virtualized bị thay thế mới đo lại.
`drawing-geometry.js` memoize mỗi tọa độ và bỏ vòng resolve vô ích cho paragraph
không được mount. Thay đổi này chỉ ảnh hưởng hiển thị; pipeline PNG/DrawingML
trong DOCX được giữ nguyên.

Cổng debug USB chỉ dùng để đo hình học/CPU, không tải tài liệu cá nhân. Bộ đo
đã được gỡ và cổng đã đóng; không restart hoặc cài đè phiên app đang mở.

## Nghiệm thu đã thực hiện

- Regression browser: **40 đạt, 1 bỏ qua** (ca cần DOCX bên ngoài).
  Bao gồm tái hiện pointercancel, scroll không resolve lại toàn bộ paragraph,
  drawing nhiều trang, bàn phím, nhập chữ, export và native preservation bridge.
- Widget test mới `word_output_ui_test.dart`: tạo DOCX ba trang có chữ, bảng,
  ảnh gốc và ba nét. Chia sẻ → sửa nét → tải xuống → mở lại chính file xuất →
  sửa/xuất tiếp. Mỗi bản giữ ba vector, ba PNG nét và ảnh gốc; alpha nền bằng 0;
  nguồn không đổi. Lỗi output không làm mất chỉnh sửa.
- Các kiểm thử drawing/persistence có sẵn kiểm tra Save/Save As, lưu lỗi,
  reopen, sửa và lưu lần hai không nhân đôi preview.
- APK Android debug đã biên dịch với adapter mới; chưa cài lên điện thoại.

Các file nghiệm thu độc lập tại `/tmp/docx-output-acceptance/`:
`share.docx` (bản đầu), `download.docx` (nét xanh đã sửa), `share-2.docx`
(mở lại/sửa/xuất tiếp). Chúng chỉ chứa dữ liệu tổng hợp, không có file cá nhân.
LibreOffice 24.2 đã mở cả ba DOCX bằng profile riêng và render PDF ba trang;
đã xem ảnh render: nét đỏ/xanh dương/xanh lá đúng từng trang, bản mới có nét
xanh đã đổi hình học, bảng vẫn thấy qua nền PNG trong suốt. Không truyền sidecar
hay dữ liệu phiên app cho LibreOffice. Text còn trong text layer của PDF và
OOXML; không phải ảnh chụp trang.

**Phạm vi kết luận:** kiểm tra ZIP/XML/PNG và mở/render bằng LibreOffice headless
là hai kiểm chứng riêng. Chưa kiểm tra GUI Word/WPS, chưa chuyển sang thiết bị
khác, chưa thử share sheet iOS/Android thủ công hoặc kiểm tra bút/cuộn trên APK
mới. Không suy ra tương thích mọi trình đọc hay mọi tài liệu từ fixture này.

Regression Flutter toàn bộ: **171/171 đạt** (2 phút 24 giây). Sau khi tách chờ
share sheet khỏi pipeline, widget output chạy lại đạt (17 giây), gồm kiểm chứng
nhập thêm chữ và flush autosave trong khi output còn chờ người dùng. Analyzer
sạch; `git diff --check` sạch. Android debug build thành công; APK cuối nằm ở
`build/app/outputs/flutter-apk/app-debug.apk`. Không tự cài/restart app đang mở.

Các file chính bổ sung/sửa: `word_editor_output.dart`, `word_output_service.dart`,
`document_editor_page.dart`, `word_editor_ui.dart`, ARB/localizations;
`WordOutputChannel.kt`, AndroidManifest/FileProvider paths và iOS AppDelegate;
`drawing-layout.js`, `drawing-geometry.js`, `drawing-viewport.js`, `touch-scroll.js`,
`mobile-input.js` và bundle build từ source. Test mới: `word_output_ui_test.dart`,
`touch-scroll.spec.js`, `drawing-viewport.spec.js`.
