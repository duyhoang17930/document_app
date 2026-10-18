# Sửa mất khả năng vuốt lên sau khi chuyển trang

## Nguyên nhân tái hiện

`goToPage()` gọi `scrollContainersTo()`, cuộn đồng thời cửa sổ và nhiều phần tử
cha, kể cả phần tử có `overflow: hidden`. Trên fixture DOCX 8 trang ở viewport
390 × 500, chuyển đến trang 5 làm `.super-editor.scrollTop` tăng đến 2247 px.
Khung ẩn cắt phần đầu tài liệu, trong khi thao tác vuốt chỉ tác động đến khung
cuộn bên ngoài. Vì vậy cuộn lên không thể khôi phục các trang trước đó. Chọn
trang 1 lại gán vị trí khung ẩn về đầu, nên có thể xem lại được.

Đây là lỗi chọn khung cuộn khi điều hướng, không phải bằng chứng rằng các trang
trước đã mất khỏi DOCX hoặc rằng số trang gây lỗi lưu.

## Bản sửa

- Chỉ cuộn phần tử cha gần nhất có overflow cho phép người dùng cuộn, hoặc
  cửa sổ nếu không có phần tử như vậy.
- Tính đích theo tọa độ khung trang và khung cuộn thực tế; không gán cùng một
  `scrollTop` cho mọi phần tử cha.
- Giữ nguyên cơ chế căn trang sau khi virtualized page được dựng lại.
- Không thay đổi export, validation, ghi nguyên tử hoặc nhúng PNG/vector.

## Kiểm tra

`tools/word_editor/tests/page-navigation.spec.js` tạo tài liệu tổng hợp 8 trang.
Kiểm tra chuyển đến trang 5/trang 8, vuốt ngược qua từng trang đến trang 1
bằng Chromium CDP touch events, và so sánh model tài liệu trước/sau. Có trường
hợp cuộn cửa sổ và khung cuộn lồng nhau. Bài kiểm tra trước bản sửa thất bại vì
khung `overflow: hidden` bị cuộn 2247 px.

Các kiểm tra bổ sung gồm hủy gesture trên Android, viewport/bàn phím, neo nét
vẽ, xuất/mở lại nét vẽ, chia sẻ DOCX và PDF. Chromium giả lập điện thoại không
thay thế thử trên Android WebView thật. Không cài đè hay khởi động lại ứng dụng
trên điện thoại trong lần sửa này.

Kết quả lần kiểm tra này:

- Nhóm viewport, touch cancellation và drawing viewport: 20 lượt đạt.
- Nhóm điều hướng mở rộng, drawing layout và PDF: 9 đạt; 4 trường hợp PDF dùng
  fixture tùy chọn không chạy vì không truyền thư mục fixture.
- Flutter controller, lưu/mở/sửa nét và Share/Download: 8 đạt.
- `flutter analyze --no-pub`: không có vấn đề; Vite build thành công.
- Chưa tạo APK mới: yêu cầu thực thi `flutter build apk --debug --no-pub`
  không được cấp phép. APK có sẵn trước đó không đại diện cho bản sửa này.
