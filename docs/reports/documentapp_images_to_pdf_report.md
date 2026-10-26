# DocumentApp — Images → PDF: chất lượng, hiệu năng và dọn temporary

## Phạm vi

Task này chỉ sửa pipeline Images → PDF và cơ chế dọn staging temporary đã được tạo cho PDF → Image. Không thay document engine, UI Tools, PDF → Image renderer/DPI, OCR, XLSX/PPTX, Liquid Glass hoặc animation.

Các thay đổi trước đó trong worktree thuộc DOCX, background, navigation và PDF → Image được giữ nguyên.

## Audit pipeline hiện tại

Luồng thực tế là:

```text
ToolInputPage
  → OfflineDocumentToolService.imagesToPdf
  → đọc từng FileItem một lần
  → validate magic bytes + decode metadata
  → pw.MemoryImage
  → pw.Document / pw.Page
  → _validatePdfOutput
  → preview / save / share / print
```

Implementation cũ dùng `pdf`/`dart_pdf`, A4 portrait cố định và `pw.Center(child: pw.Image(...))`. `PdfPageFormat.a4` mặc định có margin 2 cm. `pw.MemoryImage` của phiên bản đang lock là đường đi quan trọng:

- JPEG được đưa trực tiếp vào `PdfImage.file` khi không yêu cầu resize, giữ stream JPEG và `/DCTDecode`.
- PNG/non-JPEG được decode bởi package `image`; alpha được chuyển thành `/SMask`.
- EXIF orientation được đọc và áp dụng qua transformation matrix của PDF image.
- `pw.Image` dùng `BoxFit.contain`, nên không crop và không stretch ảnh.

Trước sửa, service đọc toàn bộ bytes vào một `List<Uint8List>` sau khi validation, rồi mới tạo PDF. Output được validate page count, nhưng page orientation luôn là portrait và chưa có pixel/total-size budget rõ ràng cho ảnh đầu vào.

## Nghiên cứu thuật toán và giấy phép

Đã đối chiếu source chính thức, không copy code vào production:

- [`img2pdf`](https://github.com/myollie/img2pdf) và [`img2pdf.py`](https://github.com/myollie/img2pdf/blob/master/src/img2pdf.py): mô hình direct JPEG embedding, `/DCTDecode`, page matrix và fit/contain.
- [`image`](https://github.com/brendan-duncan/image): MIT; cung cấp decoder metadata và EXIF/orientation support. Project hiện đã có dependency này.
- [`dart_pdf`](https://github.com/DavBfr/dart_pdf): Apache-2.0; `MemoryImage` và `BoxFit.contain` đã đáp ứng direct JPEG, alpha PNG và transformation matrix nên không cần thêm package hoặc đổi PDF engine.

Kết luận: không cần viết engine mới. Giải pháp phù hợp là dùng khả năng có sẵn của `dart_pdf`, chuẩn hóa page orientation và bỏ bản sao input trung gian.

## Baseline A/B

Baseline được chạy trước implementation trên cùng bộ fixture host: portrait/landscape JPEG, EXIF rotated/mirrored, transparent PNG, high-resolution JPEG và fine-detail pattern. Mỗi mốc là một lần đo; đây không phải median/p95.

| Số ảnh | Baseline | Sau sửa | Thay đổi |
|---:|---:|---:|---:|
| 1 | 5 ms | 6 ms | +1 ms |
| 10 | 50 ms | 44 ms | -6 ms |
| 30 | 132 ms | 107 ms | -25 ms |
| 50 | 252 ms | 204 ms | -48 ms |

Output của bộ 8 fixture gần như không đổi: **1,408,657 → 1,408,643 bytes**. Đây là tín hiệu rằng không có JPEG recompression hoặc giảm chất lượng để đổi tốc độ. Dao động nhỏ ở mốc 1 ảnh và RSS có thể do GC/process scheduling; không dùng một lần đo để tuyên bố p95.

Artifacts giữ trong repository:

- [`baseline_metrics.json`](artifacts/images_to_pdf_benchmark/baseline_metrics.json)
- [`after_metrics.json`](artifacts/images_to_pdf_benchmark/after_metrics.json)
- [`android_profile_metrics.json`](artifacts/images_to_pdf_benchmark/android_profile_metrics.json)

### Page geometry sau sửa

`PdfPageFormat.a4` = `595.27559 × 841.88976` points; landscape = `841.88976 × 595.27559`.

- Ảnh có hướng hiển thị portrait → A4 portrait.
- Ảnh có hướng hiển thị landscape → A4 landscape.
- Ảnh luôn nằm trong vùng page bằng `BoxFit.contain`.
- Không crop, không kéo méo và không resize đầu vào trước khi nhúng.

Bộ quality test trước đây cho tất cả page portrait; sau sửa các fixture landscape/EXIF swap đã chuyển đúng sang landscape. JPEG direct embedding và PNG alpha đều được kiểm tra trong PDF bytes (`/DCTDecode`, `/SMask`) cùng với `sourceUnchanged`.

## Những gì đã triển khai

### 1. Orientation và layout

`DefaultImageToPdfService` giờ tạo page format theo kích thước hiển thị của `pw.MemoryImage`, sau khi PDF package đọc EXIF. Vì vậy orientation 1–8 không bị xoay/lật hai lần; page 5–8 trong bộ portrait-pixel fixture trở thành landscape đúng theo EXIF.

### 2. Đọc input một lần và giới hạn an toàn

`OfflineDocumentToolService.imagesToPdf` dùng async stream `_readImagesForPdf`:

- Mỗi file được đọc một lần.
- Không còn gom toàn bộ input bytes vào `List<Uint8List>` trước khi tạo document.
- `pw.MemoryImage` được tạo một lần và dùng luôn cho page, tránh parse metadata hai lần.
- Giữ đúng thứ tự user chọn.
- Source không bị ghi đè.

`ImageToPdfOptions` đặt budget mặc định:

- 64 MiB cho một ảnh.
- 512 MiB tổng bytes ảnh.
- 40 triệu pixels cho một ảnh.
- 250 triệu pixels cho một conversion.

Ảnh rỗng, format không hỗ trợ, malformed, vượt bytes hoặc vượt pixels bị từ chối trước khi phát hành PDF. PDF output vẫn được mở lại và kiểm tra page count bằng `pdf_document`.

### 3. Cancel, failure và concurrency

- Cancellation được kiểm tra trước mỗi ảnh và trước bước save PDF.
- `ImageToPdfCancelled` được map về `PdfToolCancelled` của Tool layer.
- Lỗi không trả partial output.
- Hai conversion đồng thời có document riêng và output riêng; test concurrent isolation đã pass.
- Các input bytes trên disk được kiểm tra không thay đổi.

### 4. Temporary lifecycle

Images → PDF hiện tạo PDF trong memory, không tạo staging file riêng.

Đối với PDF → Image, ownership hiện có của `PdfImageExportBatch` vẫn được giữ:

- Mỗi operation tạo directory có prefix riêng `documentapp-pdf-images-`.
- Preview giữ staging cho tới khi batch dispose; Save/store không bị scavenger xóa.
- Cancel/failure và rời preview dọn batch của chính operation đó.
- Mỗi staging directory có marker `.active`; marker được tạo sau khi directory được tạo.
- Khi app khởi động, `cleanupStalePdfImageStaging` chỉ quét direct children có đúng namespace, không follow symlink, và xóa directory quá TTL 24 giờ. Directory cũ không có marker dùng mtime của directory để tương thích.
- Cleanup là best-effort, idempotent và chạy `unawaited` để không block app startup.
- Không quét/xóa system temp toàn bộ, cache chung, autosave, saved documents hoặc reports.

## Memory và giới hạn thực tế

Việc chuyển sang `convertStream` loại bỏ list bytes trung gian và đọc trùng, nhưng **không phải streaming PDF hoàn toàn**. `pw.Document` vẫn giữ các page/image objects cho tới khi `save()` và cuối cùng trả một `Uint8List` PDF; vì vậy peak memory vẫn tăng theo số ảnh và kích thước output.

Host RSS delta trong lần đo sau sửa:

| Ảnh | RSS delta |
|---:|---:|
| 1 | +0.50 MiB |
| 10 | -4.90 MiB |
| 30 | +36.64 MiB |
| 50 | +16.49 MiB |

RSS âm là GC/reclaim giữa hai lần đọc, không phải memory âm thực. Android Profile dùng fixture nhỏ hơn và cho kết quả runtime: 1 ảnh 40 ms, 10 ảnh 200 ms, 30 ảnh 362 ms, 50 ảnh 541 ms. RSS Android cũng bị GC chi phối, nên chưa dùng làm peak-memory benchmark.

Nếu cần xử lý hàng trăm ảnh độ phân giải camera, bước tiếp theo hợp lý là page-by-page writer/native PDF backend có incremental output. Task này không làm vì `dart_pdf` hiện vẫn build document trong memory và thay engine có rủi ro data integrity.

## Android Profile verification

Đã chạy:

```text
flutter drive \
  --driver=integration_test/images_to_pdf_driver.dart \
  --target=integration_test/images_to_pdf_android_test.dart \
  -d emulator-5554 --profile
```

Môi trường: emulator `emulator-5554`, Android 17/API 37, target `android-x64`.

Kết quả pass:

- 9 fixture pages tạo đúng 9 PDF pages.
- EXIF 1–4 portrait và 5–8 landscape đúng page geometry.
- JPEG direct bytes + `/DCTDecode` được xác nhận.
- PNG transparency + `/SMask` được xác nhận.
- Benchmark 1/10/30/50 ảnh pass page count.
- Không có exception từ service hoặc PDF parser.

Profile log có skipped frames lúc app startup và warm-up; đó là startup workload, không phải benchmark FPS của Images → PDF. Task này không thêm loading delay giả và không kết luận 60 FPS.

## Files đã thêm/sửa cho Task 03.2

- [`lib/engines/scan/src/image_to_pdf_service.dart`](../../lib/engines/scan/src/image_to_pdf_service.dart) — options, stream conversion, orientation-aware A4, limits, cancel.
- [`lib/src/services/offline_document_tool_service.dart`](../../lib/src/services/offline_document_tool_service.dart) — đọc stream một lần, map cancel, staging namespace và scavenger.
- [`lib/src/app.dart`](../../lib/src/app.dart) — startup cleanup best-effort.
- [`test/services/images_to_pdf_quality_test.dart`](../../test/services/images_to_pdf_quality_test.dart) — baseline/after benchmark, JPEG/PNG, source immutability, safety, cancel, concurrency, EXIF 1–8.
- [`test/services/pdf_to_image_export_test.dart`](../../test/services/pdf_to_image_export_test.dart) — startup orphan cleanup với marker.
- [`integration_test/images_to_pdf_android_test.dart`](../../integration_test/images_to_pdf_android_test.dart) — Android Profile quality/performance gates.
- [`integration_test/images_to_pdf_driver.dart`](../../integration_test/images_to_pdf_driver.dart) — lưu runtime metrics.
- `docs/reports/artifacts/images_to_pdf_benchmark/*` — benchmark evidence.
- File report này.

## Verification summary

- `dart format`: pass cho các file Task 03.2.
- Focused Flutter tests: pass, gồm quality/cleanup/tool service/scan contract; sau lần tối ưu cuối, quality + PDF cleanup tests cũng pass lại.
- Android Profile integration: pass trên emulator.
- `git diff --check`: pass cho các file tracked được chỉnh sửa.
- `flutter analyze --no-pub`: không có error/warning mới. Lệnh vẫn exit code 1 vì hai `info` có sẵn tại `lib/src/screens/cloud_files_page.dart:161–162` (`use_build_context_synchronously`), không thuộc phạm vi Task 03.2 và không sửa để tránh mở rộng scope.

## Chưa thể kết luận

- Chưa đo iOS hoặc Android physical low-end.
- Chưa có pixel-diff render PDF trên nhiều viewer; hiện đã kiểm tra PDF structure, page geometry, direct JPEG bytes và alpha mask.
- Chưa benchmark ICC/color profile, CMYK JPEG, WebP và ảnh camera rất lớn trên thiết bị thật.
- Chưa có incremental PDF writer; memory của `pw.Document` vẫn là giới hạn chính.
- Profile timings là từng lần đo trên một emulator, không phải median/p95.

## Các cải tiến tiếp theo đáng làm

1. Thêm render pixel-diff trên Android/iOS cho bộ ảnh có chữ/fine detail.
2. Đo median/p95 trong profile với cùng process warm-up và fixture camera thật.
3. Thiết kế bounded/incremental PDF writer nếu sản phẩm cần 100+ ảnh độ phân giải cao.
4. Cân nhắc UI setting cho paper size/margins chỉ khi có yêu cầu sản phẩm rõ ràng; mặc định A4/contain hiện đã giữ behavior chính và không làm crop/stretch.
