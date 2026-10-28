# TASK 05.4 — PDF Signature Aspect Ratio

## Trạng thái

**PASS — FA-04 đã được sửa và kiểm chứng trên PDF save/reopen cùng Android PDFium print raster.** Phạm vi chỉ gồm chèn/co giãn chữ ký viết tay và kiểm thử liên quan. Generic image stamp và print service dùng chung không đổi.

## Root cause

`PdfEditingMutationAdapter.addImage()` chuyển thẳng selected rectangle cho `PdfEditor.addImageStamp()`. API này vẽ ảnh phủ kín rectangle, nên PNG 200×50 bị kéo thành 100×100 khi người dùng chọn một vùng vuông. `resizeSelected()` cũng ghi trực tiếp width/height được nhập, làm chữ ký méo khi hai giá trị không cùng tỷ lệ.

Trước Task 05.4, chữ ký lịch sử và ảnh thông thường đi qua cùng API; adapter không có metadata để phân biệt chúng khi resize.

## Thay đổi

- Thêm `addSignatureImage()`: giải mã kích thước PNG/JPEG, từ chối ảnh hỏng và bounds không hữu hạn/không có diện tích, sau đó fit chữ ký trong selected bounds và căn giữa.
- Chữ ký mới có annotation name prefix riêng `document-app-signature-`. Khi resize, width/height nhập vào được hiểu là bounds tối đa; chữ ký giữ tỷ lệ, giữ tâm hiện tại và được giới hạn trong CropBox của trang.
- Hai luồng tạo chữ ký và chọn chữ ký từ history chuyển sang API chữ ký mới.
- `addImage()` và resize các annotation khác tiếp tục stretch đúng như trước.
- Tọa độ được giữ trong PDF page space. Placement dùng CropBox, còn screen-to-page tiếp tục dùng phép đổi tọa độ hiện có; không thêm offset theo zoom, device pixel ratio hay rotation.

## Tỷ lệ và geometry

Với ảnh nguồn `iw × ih` và bounds `bw × bh`, scale dùng `min(bw / iw, bh / ih)`. Kích thước đầu ra là `iw × scale` và `ih × scale`; rectangle được đặt quanh tâm bounds. Ví dụ 200×50 trong vùng 100×100 cho rectangle 100×25, căn giữa theo cả hai trục. Ảnh 50×200 trong vùng vuông cho 25×100.

Resize dùng tỷ lệ rectangle chữ ký hiện tại và giữ tâm; nếu bounds yêu cầu vượt trang thì kích thước được giới hạn trong CropBox rồi dịch tâm vào vùng hợp lệ. Bounds NaN, infinite, đảo chiều, zero-size hoặc nằm ngoài CropBox bị từ chối trước khi PDF bytes thay đổi.

`pdfPlacementPoint`/`pdfPlacementRect` được kiểm tra với CropBox có origin khác 0, page rotation 0/90/180/270 và display size đã scale 2.5×. Rectangle annotation trong PDF vẫn theo page coordinates. Khi toàn trang xoay 90°/270°, footprint raster hiển thị cũng xoay nên tỷ lệ ngang/dọc quan sát được trở thành nghịch đảo; đó là phép xoay trang, không phải kéo méo.

## Save, dữ liệu và print

- `PdfBinarySaveService` lưu file; mở lại một lần và lưu/mở lại lần nữa đều giữ một chữ ký, `/NM` signature marker và tỷ lệ rectangle 4:1.
- PDF nguồn được so sánh byte-for-byte và không đổi. Bản lưu giữ text gốc, annotation gốc và image stamp mới; PDF mở lại hợp lệ.
- PNG signature có alpha được nhúng thành image stamp có `/SMask`. `pdf_document` giải mã/re-encode mẫu ảnh khi nhúng, nên PNG bytes trong file không giống nguyên byte stream đầu vào; pixel và alpha được giữ trong appearance.
- Print test đọc bytes đã Save/Reopen, gọi `buildWordPrintPdf()` hiện có của Task 05.2 rồi raster bằng Android PDFium. Annotation được flatten đúng một lần, PDF in giữ text gốc, không làm thay đổi bytes đầu vào.

### Android pixel evidence

Emulator Android 17/API 37, 1080×2400; Profile mode; renderer `printing.raster / PDFium Android`. Fixture PNG 200×50 có alpha và vùng màu 198×48. Bounds pixel đo được:

| Page rotation | Pixel aspect của vùng màu | Expected sau rotation |
|---:|---:|---:|
| 0° | 4.061:1 | 4.125:1 |
| 90° | 0.262:1 | 0.242:1 |
| 180° | 4.061:1 | 4.125:1 |
| 270° | 0.255:1 | 0.242:1 |

Dung sai raster test là 0.1 để tính antialias/độ phân giải pixel. Rectangle annotation lưu trong cả bốn file vẫn là 200×50. Ảnh kết quả: [`rotation-0.png`](artifacts/task_05_4/rotation-0.png), [`rotation-90.png`](artifacts/task_05_4/rotation-90.png), [`rotation-180.png`](artifacts/task_05_4/rotation-180.png), [`rotation-270.png`](artifacts/task_05_4/rotation-270.png). Số đo đầy đủ ở [`android_rotation_metrics.json`](artifacts/task_05_4/android_rotation_metrics.json).

## Verification

| Kiểm tra | Kết quả |
|---|---|
| `dart format` trên file đã sửa | **PASS** |
| Focused PDF/signature/placement/print tests | **PASS — 28 tests** |
| Android Profile integration (`print_annotation_android_test.dart`) | **PASS — 2 integration tests**, gồm PDFium raster sau print preparation |
| `flutter analyze --no-pub` | **PASS — No issues found** |
| `git diff --check` | **PASS**; chỉ có cảnh báo LF→CRLF từ các file worktree khác đã dirty trước đó |
| iOS runtime | **NOT TESTED** — không có môi trường iOS trong lượt này |
| Android system print dialog / máy in vật lý | **NOT TESTED** — đã kiểm tra PDF print-preparation và raster, không mở system print UI |
| Storage safety tests Task 05.1 | **SKIPPED** — task không sửa storage hoặc file replacement |

## Files

- `lib/engines/pdf/src/pdf_mutation.dart`
- `lib/src/screens/document_editor_pdf.dart`
- `test/engine_pdf/pdf_engine_test.dart`
- `test/engine_pdf/pdf_placement_test.dart`
- `test/word_ui/word_print_settings_test.dart` — bổ sung kiểm tra sau Save/Reopen vào test file vốn đã có thay đổi Task 05.2.
- `integration_test/print_annotation_android_test.dart` — thêm pixel test chữ ký ở bốn rotation vào integration test hiện có.
- `integration_test/task_05_4_driver.dart`
- `docs/reports/artifacts/task_05_4/*`

## Giới hạn

- Các chữ ký cũ được lưu với annotation name chung không thể phân biệt an toàn với generic image stamp. Chữ ký mới tạo từ capture hoặc history được nhận diện bằng prefix riêng; ảnh chữ ký cũ đã bị stretch không thể khôi phục tỷ lệ ban đầu nếu file không còn dữ liệu nguồn.
- Pixel proof chạy trên một Android emulator. Chưa đo thiết bị vật lý/iOS hoặc mở Android system print dialog; print verification dừng ở PDF đã chuẩn bị và render PDFium.
- Hành vi Cancel của signature dialog không đổi: dialog đóng không gọi API chèn và không gọi Save. Lượt này kiểm tra API từ chối dữ liệu/bounds lỗi mà không sửa PDF, không chạy UI automation riêng cho nút Cancel.
