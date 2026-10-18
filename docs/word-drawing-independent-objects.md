# Bàn giao: nét vẽ độc lập

## Nguyên nhân và thay đổi

Khung chọn cũ lấy mọi stroke; vòng kéo cập nhật mọi points. Nút Chèn còn gom
bản vẽ thành một ảnh neo tại paragraph đầu tiên. Layout cũ chỉ báo điểm đầu
paragraph, không có hình học trang/fragment, nên dễ chọn sai anchor.

Các file chính:

- `lib/engines/docx/src/drawing/word_drawing_model.dart`: selection theo ID,
  migration và history; `word_drawing_stroke.dart`: dữ liệu nét/anchor.
- `word_drawing_geometry.dart`: hit test đường nét, bounds riêng, resize giữ tỷ lệ.
- `word_drawing_layer.dart`: repaint và clipping; `word_drawing_preview.dart`:
  PNG riêng từng nét; `docx_drawing_codec.dart`: preview neo tại ký tự.
  `word_drawing_object.dart` giữ nguyên từng nét khi hoàn tất thay vì gộp.
- `lib/engines/docx/src/docx_run_utils.dart`: chèn run giữ nội dung/định dạng.
- `lib/src/screens/word_drawing_overlay.dart`, `word_drawing_hit_region.dart`:
  pointer, chọn/kéo/resize/cancel, cho cuộn ngoài nét và xóa bằng phím.
- `document_editor_page.dart`, `word_editor_ui.dart`, ARB/localizations: hoàn tất
  mà không gộp ảnh, xóa riêng/xóa tất cả, tách repaint khỏi snapshot lưu.
- `lib/engines/docx/src/web/offline_word_controller.dart`, `docx_engine.dart`:
  nhận hình học web và resolve caret của fallback liên tục.
- `tools/word_editor/src/drawing-geometry.js`, `drawing-layout.js`,
  `drawing-ink.js`: trang/fragment thật và SVG riêng đúng trang; bundle được build.

## Quy tắc sử dụng

Vẽ xong, tắt bút hoặc bấm Chèn vào Word. Chạm gần nét để chọn, kéo nét để di
chuyển, kéo góc để resize giữ tỷ lệ (độ dày cũng nhân cùng tỷ lệ). Chạm trống bỏ
chọn và cuộn. Hai nút xóa có phạm vi riêng: nét được chọn và toàn bộ nét vector.

Tọa độ lưu theo paragraph ID + vị trí ký tự và điểm local chưa scale. Page index
chỉ dùng trong layout hiện tại. Vector v1 cũ giữ nguyên nét, được cấp ID ổn định;
ảnh đã raster hóa từ phiên bản cũ vẫn giữ nguyên dưới dạng ảnh.

## Kết quả kiểm thử

- `flutter test --no-pub --concurrency=1`: **170/170 đạt** (2 phút 18 giây).
- Sau chỉnh sửa giữ cố định góc resize: chạy lại ba file kiểm thử objects,
  objects persistence và drawing UI: **12/12 đạt** (23 giây).
- `npm test -- --workers=1`: **37 đạt, 1 bỏ qua** (cần file DOCX ngoài);
  có tài liệu thật từ fixture trên ít nhất 3 trang và paragraph trải nhiều trang.
- `npm run build`: thành công, bundle cập nhật từ source. Còn cảnh báo Vite
  về kích thước chunk lớn của dependency.
- `git diff --check`: sạch; `flutter analyze --no-pub`: không có lỗi/cảnh báo trên mã cuối cùng.

Lượt regression ban đầu chạy đồng thời browser/native có một ca Save and exit
quá hạn 10 giây; lượt Flutter chạy riêng đạt toàn bộ mà không tăng timeout.
Không sử dụng file cá nhân làm fixture, không reset/clean/stash/commit/push.

Chi tiết kỹ thuật và giới hạn tại
[word-drawing-lifecycle.md](word-drawing-lifecycle.md). Chưa cài bản mới hoặc xác
nhận trên Android/iOS thật, chưa đối chiếu trực quan bằng Word/LibreOffice.
Thu nhỏ viewport trong browser chỉ mô phỏng không gian bàn phím. Fallback Flutter
là tài liệu liên tục, không phân trang giả. Vị trí ký tự hỗ trợ reflow; chưa ánh xạ
identity ký tự qua transaction chèn/xóa trước ký tự đó trong cùng paragraph.
