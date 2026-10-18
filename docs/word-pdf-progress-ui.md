# UI tiến trình DOCX → PDF

Modal dùng chung cho mục chuyển PDF trong editor và danh sách file. Nền tối,
thẻ bo tròn, Word → PDF, tên file tối đa hai dòng, công đoạn, phần trăm, thanh
tiến trình và nút hủy theo ảnh tham chiếu. Không thêm toolbar/status bar giả;
preview dùng editor thật với tài liệu tổng hợp.

## Tiến độ lấy từ đâu

- Chuẩn bị: snapshot hiện tại qua hàng đợi xuất DOCX sẵn có, kiểm tra ZIP/XML,
  chuẩn bị nét vẽ và khởi tạo renderer. Chưa biết tổng trang: indeterminate.
- Dựng trang trên Android: native nhận danh sách trang sau khi layout/paint,
  font và ảnh sẵn sàng, phát `progress(id, 0, total)`. Chỉ tăng số đã xử lý sau
  `PrintDocumentAdapter.WriteResultCallback.onWriteFinished` của từng trang.
- iOS: phát cùng event sau khi mỗi trang đã vẽ và kết thúc PDF context; có
  guard nhận diện WebView/job để bỏ callback cũ. Chưa kiểm thử runtime iOS.
- Dart nhận event qua MethodChannel `document_app/word_pdf`, kiểm tra đúng ID
  và số trang hợp lệ. UI tính `completed / total`; 8/12 làm tròn thành **67%**.
  Không dùng timer, trọng số công đoạn hoặc giới hạn giả 99%.
- Ghép/kiểm tra PDF: indeterminate. 100% dựng trang không đồng nghĩa hoàn tất.
- Lưu staging/atomic và metadata: indeterminate. Chỉ hoàn tất và mở kết quả
  khi kiểm tra PDF và công bố file thành công.
- Desktop LibreOffice chưa có callback từng trang: công đoạn dựng trang vẫn
  indeterminate. Không suy ra số trang từ thời gian chạy process.

## Lifecycle và hủy

`WordPdfTask` dùng ValueNotifier riêng; mỗi retry tạo identity và token mới.
Chặn gọi trùng, callback lùi công đoạn, page count giảm và callback từ job cũ.
Mỗi frame chỉ dialog cần rebuild, không rebuild editor theo từng event.

Hủy và Back cùng gửi yêu cầu cancellation, vô hiệu hóa nút hủy và hiển thị
đang hủy. Snapshot hoặc compute không ngắt được giữa chừng thì chờ nó hoàn
tất và bỏ kết quả. Native chờ response/error/timeout thực sau khi yêu cầu hủy;
không đóng modal chỉ dựa vào việc đã gửi cancel. Publisher giữ rollback cho
file/metadata mới khi hủy trong lúc ghi; không đụng DOCX nguồn.

Dialog thất bại vẫn mở với thông báo VI/EN, Thử lại và Đóng. Retry chụp snapshot
mới. Thành công/hủy chỉ đóng đúng route của job; dispose hủy và bỏ mọi kết quả
đến muộn. Không thay selection, dirty state, history hoặc tự Save nguồn.

Progressbar có nhãn và giá trị số cho accessibility; dòng số trang đọc được
riêng. Chỉ tên công đoạn dùng live region, không dùng live region cho phần
trăm. Nội dung cuộn được trên màn hình thấp/text scaling lớn.

## Các file thay đổi cho UI này

- `lib/src/services/word_pdf/word_pdf_progress.dart`: trạng thái/event trang.
- `lib/src/services/word_pdf/word_pdf_task.dart`: job, retry/cancel/stale guards.
- `lib/src/services/word_pdf/word_pdf_service.dart`: chuyển event native sang
  callback, công đoạn và chờ cancellation thực.
- `lib/src/screens/word_pdf_progress_dialog.dart`, `word_pdf_dialog_progress.dart`,
  `word_pdf_dialog_session.dart`: UI và quản lý route.
- `word_editor_pdf.dart`, `document_editor_page.dart`: tích hợp editor.
- `tool_input_word_pdf.dart`, `tool_input_page.dart`, `app_pages.dart`,
  `offline_document_tool_service.dart`: tích hợp danh sách file.
- `WordPdfChannel.kt`, `WordPdfJob.kt`, `WordPdfChannel.swift`: event sau mỗi
  trang và kiểm tra identity.
- ARB Việt/Anh và localization sinh lại; các test PDF/controller/dialog/editor/
  danh sách file và integration test Android cập nhật protocol assertions.

## Kiểm tra trên máy tính

- `flutter analyze`.
- `flutter test --no-pub test/word_pdf test/core/atomic_file_writer_test.dart
  test/engine_docx/word_save_flow_test.dart test/engine_docx/word_output_ui_test.dart`.
- Widget/controller: 8/12 = 67%, chưa có total, chuyển bước, đợi publish, Back,
  barrier, hủy lặp, lỗi render/ghi file, retry và callback cũ, nhanh/dispose,
  pause/resume, mở đúng file mới và bảo toàn nguồn/dirty/selection/history.
- Layout 320×568, 568×320, 280×400, 640×240; text scaling 1×/2×; VI/EN và
  light/dark. Kiểm tra accessibility có nhãn/value và chỉ công đoạn là live.
- `./gradlew :app:compileDebugKotlin`: biên dịch thành công trên máy. Lần chạy
  `--offline` thiếu metadata cache androidx.test nên đã chạy lại cấu hình bình
  thường; không thay dependency/SDK để xử lý việc này.
- Preview widget thật tại `/tmp/word-pdf-progress-preview/editor-vi-light.png`
  và `editor-en-dark.png`. Số 8/12 trong preview là event test được kiểm soát,
  không phải số liệu một tác vụ LibreOffice desktop.

Theo yêu cầu, **không chạy/cài APK hoặc kiểm thử trên điện thoại trong đợt UI
này**. iOS chưa biên dịch/kiểm thử trên macOS. Kiểm thử native progress runtime
trên Android/iOS còn dành cho lần chạy thiết bị sau; chỉ có protocol/unit test
và biên dịch Kotlin trong đợt này. Không thay web source nên không cần rebuild
bundle editor cho riêng thay đổi UI tiến trình.

Build lại APK để có bridge progress native mới; hot reload Dart không cập nhật
Kotlin/Swift. Không cần engine hoặc backend chuyển đổi mới.
