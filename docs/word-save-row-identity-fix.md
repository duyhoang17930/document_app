# Sửa lỗi lưu DOCX do định danh hàng bảng

## Nguyên nhân đã tái hiện

Trên một tài liệu thực tế được cho phép kiểm tra, xuất DOCX từ engine web thành
công nhưng `preserveDocxExport` từ chối kết quả vì `w14:paraId` trên một `w:tr`
bị engine tạo lại. Các đoạn văn bên trong vẫn giữ định danh ổn định. Cùng bước
xuất/bảo toàn này được dùng cho autosave và lưu nguồn, nên cả hai đều thất bại.
Thông báo trước đây chỉ nói không lưu được, không chỉ ra bước gây lỗi.

## Thay đổi

- Khôi phục riêng định danh hàng từ nguồn khi các định danh đoạn văn xác định
  duy nhất cùng hàng trong bản xuất. Không đối chiếu theo thứ tự hàng hay nội
  dung chữ; không chép lại chữ cũ, ô bảng hay toàn bộ hàng.
- Không khôi phục nếu đoạn văn bị trùng định danh, bị chuyển khỏi hàng, chỉ ra
  nhiều hàng, hoặc nhiều hàng nguồn cùng trỏ vào một hàng đích. Các trường hợp
  không khớp vẫn đi qua bộ kiểm tra bảo toàn XML như trước.
- Tạo binding namespace không đụng các prefix có sẵn; không sửa hàng khi mã đã
  đúng. Lưu lặp lại không tự thêm namespace vào hàng không thay đổi.
- Giữ bước thất bại của mỗi lần lưu và hiển thị trong thông báo autosave/lưu
  thủ công. Chỉ hiển thị tên bước cố định; không đưa đường dẫn, văn bản tài liệu
  hay nội dung ngoại lệ thô vào thông báo.
- Luồng nhúng PNG/vector của nét vẽ và bước ghi file nguyên tử giữ nguyên.

## Kiểm chứng

- Tái hiện trước bản sửa: xuất từ web thành công, bộ bảo toàn native báo mất
  thuộc tính `w14:paraId`, trước khi ghi file.
- Sau sửa: thử nghiệm browser dùng bản sao tài liệu thực tế, sửa chữ, xuất qua
  bridge Dart, ghi bằng `DocxFileStore`, mở lại và lưu lần hai thành công.
- 38 kiểm thử hồi quy đạt: bảo toàn XML, hàng đợi lưu, autosave/phục hồi,
  lưu và thoát, Save As, xử lý lỗi xuất và lưu/mở/sửa nét vẽ nhiều lần.
- Phân tích tĩnh sạch. APK debug được tạo để kiểm tra trên Android.

Chưa cài bản sửa lên điện thoại để thử thao tác thực tế. Chưa dùng Word/WPS/
LibreOffice kiểm tra riêng bản sửa này. Kiểm thử browser + Dart không thay thế
kiểm thử WebView, bàn phím và lưu trữ thực tế trên thiết bị.

```sh
flutter test --no-pub --concurrency=1 \
  test/engine_docx/docx_export_preserver_test.dart \
  test/engine_docx/word_save_coordinator_test.dart \
  test/engine_docx/word_persistence_ui_test.dart \
  test/engine_docx/word_autosave_ui_test.dart \
  test/engine_docx/word_export_failure_test.dart \
  test/engine_docx/word_drawing_objects_persistence_test.dart
flutter analyze --no-pub
# Chỉ dùng đường dẫn tài liệu đã được chủ sở hữu cho phép kiểm tra:
cd tools/word_editor
WORD_SAVE_SOURCE=/absolute/path/to/authorized-copy.docx \
  npm test -- save-document.spec.js --workers=1
```
