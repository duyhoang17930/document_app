# DocumentApp — TASK 03.6: Sign PDF, Unified Print UI và Word Image Resize

## Phạm vi và baseline

Task được audit trên source hiện tại của DocumentApp, giữ nguyên các thay đổi dirty có sẵn.

- Flutter 3.47.8 stable / Dart 3.13.7.
- PDF editor dùng `pdf_document` 3.8.0.
- Word editor dùng SuperDoc bundle hiện tại, bridge WebView và native OOXML model.
- Print dùng `printing` 5.14.3; `WordPrintSheet` và `WordPrintService` đã tồn tại trước task.
- Không thêm package, không đổi document engine, không tích hợp cryptographic signing.

## A. Sign PDF

### Root cause

Luồng ký hiện tại là image-based handwritten signature, không phải chữ ký số PKI. Có hai lỗi thực tế:

1. `SignatureCaptureDialog` lưu pointer theo kích thước hiển thị thực tế nhưng render thẳng vào canvas canonical `640×260`. Trên điện thoại, nét có thể bị co/lệch và vùng PNG trong suốt bị dư nhiều.
2. `_SignaturePainter.shouldRepaint` chỉ so sánh identity của list. Các stroke được mutate trong cùng list nên canvas có thể không repaint khi đang rê bút.
3. `PdfEditingMutationAdapter.addImage` dùng default rectangle có width/height độc lập. Với chữ ký hoặc ảnh có tỉ lệ khác, image stamp có thể bị kéo méo.

### Fixes

- Thêm `renderHandwrittenSignaturePng` trong `lib/src/widgets/signature_capture_dialog.dart`.
  - Scale từ display coordinates sang canvas canonical.
  - Tính bounds của nét, thêm padding nhỏ và crop vùng rỗng.
  - Render PNG với nền mặc định trong suốt; không đổ nền trắng vào bytes.
  - Trả `null` nếu không có nét hợp lệ.
- Canvas lưu kích thước display thực tế lúc bắt đầu stroke.
- Painter luôn repaint khi state stroke thay đổi.
- `PdfEditingMutationAdapter.addImage` decode ảnh một lần và dùng kích thước ảnh để tạo default placement theo aspect ratio.
- Default placement fit trong CropBox, có giới hạn kích thước và không thay đổi rectangle do người dùng chọn. Rectangle explicit vẫn được tôn trọng.

### Coordinate fidelity

`PdfPlacementOverlay` đang map theo logical display coordinates → normalized coordinates → CropBox, sau đó áp dụng rotation 0/90/180/270. Mapping không dùng pixel ratio lần hai; đây là đúng vì `GestureDetector` và overlay cùng dùng logical Flutter coordinates.

Đã bổ sung kiểm thử cho rotation 180/270 và display không vuông, ngoài các case CropBox/rotation 0/90 đã có. Page index được giữ qua `activePageIndex` và annotation được lưu trong PDF bằng `addImageStamp`.

### PDF integrity và semantics

- Chữ ký được lưu là image stamp có alpha, không được gọi là cryptographic digital signature.
- Adapter vẫn commit vào byte stream hiện tại; Save/Save As dùng đường lưu PDF hiện có và `markSaved`.
- Không rasterize toàn bộ PDF.
- Không thay đổi bytes nguồn ngoài phần annotation mutation.
- Các annotation khác, text và image hiện có tiếp tục đi qua `pdf_document` editor.
- Signature repository chỉ lưu PNG/base64 ở app-support local storage, không public gallery.

### Tests

- `test/widgets/signature_capture_dialog_test.dart`: scale theo kích thước phone, transparent crop, empty input.
- `test/engine_pdf/pdf_placement_test.dart`: CropBox và rotation 0/90/180/270.
- `test/engine_pdf/pdf_engine_test.dart`: signature save/reopen, move/resize, annotation integrity và default image aspect ratio.
- Kết quả focused Sign/PDF: **16 tests passed**.

### Giới hạn còn lại

Chưa có thiết bị stylus thật hoặc test camera/handwriting hardware riêng. Coordinate mapping và PNG/PDF round-trip đã được kiểm bằng test engine; thao tác touch end-to-end trong màn hình PDF chưa được ghi video trong task này.

## B. Unified Print UI

### Print entry points đã tìm thấy

Các entry point thực sự tồn tại trong source:

- File actions / file viewer.
- PDF editor menu.
- Word editor, gồm DOCX current snapshot và PDF đang mở.
- XLSX/PPTX/Office editor qua `WordPrintSheet`.
- Tools input và tool output preview.
- Conversion result.
- Home bulk print cho một PDF được chọn.
- Word → PDF và các flow conversion khác dùng `preparePdf` của print sheet.

Trước task, một số điểm vẫn gọi trực tiếp `printPdfBytes` hoặc `Printing.layoutPdf`, nên bỏ qua print sheet riêng của app. Các điểm đó là conversion result, tool output preview, Home bulk print và PDF branch trong Word editor.

### Thay đổi wiring

Các điểm trên nay đều gọi `WordPrintSheet.show`:

- File/output bytes hiện tại được truyền qua `pdf`.
- Conversion cần tạo PDF được truyền qua `preparePdf` hoặc tạo đúng output bytes trước khi mở sheet.
- `WordPrintService` nhận một immutable snapshot, inspect page geometry một lần rồi gọi native `Printing.layoutPdf` ở boundary cuối.
- Native Android/iOS print dialog vẫn là bước cuối; không giả lập native sheet bằng Flutter.

### Correct print target

- Conversion result in bytes do `OfflineDocumentToolService.printablePdf(widget.item)` tạo cho output đang xem.
- Tool output in đúng output part đang được chọn.
- Home in bytes của PDF được chọn, không lấy cache/result cũ.
- PDF đang mở trong Word editor đọc bytes từ path hiện tại rồi mở print sheet.
- DOCX editor tiếp tục dùng luồng snapshot/conversion hiện có, không tự save tài liệu chỉ vì nhấn Print.

### Tests và runtime

- `test/word_ui/word_print_service_test.dart`: immutable snapshot, invalid PDF không chạm OS, native failure propagation.
- `test/word_ui/word_print_sheet_test.dart`: preview, page range, copies, paper/layout options, cancel và dispatch.
- Kết quả hai file print core: **3 tests passed**.
- Các print flow trong `word_workspace_test.dart` cũng chạy qua print preview, lỗi renderer, retry và snapshot hiện tại trong focused run.
- Android Profile integration `integration_test/word_pdf_android_test.dart`: build/install emulator `emulator-5554` thành công, PDF 3/13 trang và print service/preview boundary pass; kết thúc `All tests passed`.

### Giới hạn native

Chưa chạy `word_print_e2e_android_test.dart` vì test đó yêu cầu hộp thoại Print hệ thống thật được mở và người dùng/automation phải dismiss activity native. Vì vậy báo cáo chỉ kết luận đến boundary `WordPrintService`/native invocation trên Android, không tuyên bố đã đo thời gian Android Print UI hiển thị. iOS runtime chưa chạy.

`lib/src/services/document_printing.dart` và `DefaultPdfExportService.printDocument` vẫn là adapter cấp engine không có `BuildContext`, không được dùng bởi các print entry point UI đã audit. Không đổi adapter này thành UI để tránh trộn engine layer với navigation/UI.

## C. Word Image Resize

### Capability thực tế

Resize ảnh đã được triển khai an toàn trước Task 03.6 và audit lại từ đầu đến cuối:

1. `WordMediaActions.resizeImage` giữ selection qua WebView và mở `WordDimensionsDialog`.
2. Dialog cập nhật chiều còn lại theo tỉ lệ gốc và giới hạn 1–2000.
3. Native `DocxDocument.resizeSelectedImage` cập nhật đồng thời `wp:extent` và `a:xfrm/a:ext` trong `word/document.xml`.
4. WebView bridge gọi `window.wordEditor.mediaAction('resizeImage', ...)`; bundle SuperDoc hiện tại cập nhật image node/drawing XML thật, không phải overlay giả.
5. Save/Reopen đọc lại kích thước từ OOXML và giữ relationship/media bytes.

Vì source đã có document-model integration thật, không thêm layer resize giả và không patch minified vendor bundle. Workstream C được hoàn thiện bằng regression coverage bổ sung thay vì thay đổi engine không cần thiết.

### Fidelity và persistence

Test bổ sung kiểm tra `a:ext` sau resize là `1524000×762000` EMU tương ứng `160×80`, ngoài các assertion đã có cho `wp:extent`, bytes ảnh, relationship IDs, replace, restore và reopen.

Kích thước được lưu vào DOCX thật; không có tình trạng chỉ đổi preview rồi mất sau Save/Reopen.

### Tests và giới hạn

- `test/engine_docx/word_media_test.dart` pass, gồm insertion, resize, replace, strict/default namespace, media preservation và reopen.
- Native OOXML round-trip đã được xác minh.
- WebView bridge và SuperDoc integration đã được source-audit; chưa có dedicated Android touch drag/handle test trong task này.
- Chưa có benchmark riêng cho resize ảnh rồi export PDF/print trên thiết bị thật; các đường export/print hiện dùng document snapshot hiện hành.
- Không kết luận resize handle touch trên mọi loại ảnh/thiết bị nếu chưa chạy UI WebView trực tiếp.

## Overall

### Files thay đổi cho Task 03.6

Production:

- `lib/src/widgets/signature_capture_dialog.dart`
- `lib/engines/pdf/src/pdf_mutation.dart`
- `lib/src/screens/app_pages.dart`
- `lib/src/screens/home_page.dart`
- `lib/src/screens/conversion_result_page.dart`
- `lib/src/screens/tool_output_preview_page.dart`
- `lib/src/screens/document_editor_word_output_actions.dart`

Tests:

- `test/widgets/signature_capture_dialog_test.dart`
- `test/engine_pdf/pdf_placement_test.dart`
- `test/engine_pdf/pdf_engine_test.dart`
- `test/engine_docx/word_media_test.dart`

Report:

- `docs/reports/documentapp_task_03_6_sign_print_word_image_report.md`

Các file dirty từ task trước được giữ nguyên; không reset/clean/checkout và không sửa XLSX/PPTX conversion, scanner/OCR, PDF→Image, background, Liquid Glass hoặc navigation appearance.

### Verification summary

- `dart format`: pass cho file Task 03.6.
- `flutter analyze --no-pub`: **No issues found**.
- Sign/PDF focused tests: **16 passed**.
- Print service/sheet focused tests: **3 passed**.
- Word media regression suite: **pass**.
- Android Profile `word_pdf_android_test.dart`: **pass**, emulator `emulator-5554` / Android 17 API 37.
- `git diff --check`: pass; Git vẫn hiển thị cảnh báo line-ending ở một file dirty unrelated.
- iOS runtime: **not tested**.
- Native system print activity end-to-end: **not tested in automated run**; native invocation boundary được test.

### Regression và impact

Không có analyzer error/warning mới. Print từ UI thêm một lớp print preview/options thống nhất đối với các route trước đây gọi native trực tiếp; đây là thay đổi UX có chủ đích, còn PDF bytes/engine và native print boundary không đổi. Signature export thêm scale/crop nhẹ trên canvas; không thêm network, package hoặc backend.

### Blockers còn lại

1. Cần manual QA trên Android physical device cho touch/stylus sign, zoom/scroll, portrait/landscape và native print activity.
2. Cần iOS device/simulator để xác nhận native print sheet và PDF signature appearance.
3. Cần WebView UI test trên Android cho drag/resize handles của SuperDoc nếu muốn tuyên bố đầy đủ C2/C3; engine persistence hiện đã pass ở native OOXML.

Task 03.6 dừng tại đây; không chuyển sang Task 03.7/03.8.
