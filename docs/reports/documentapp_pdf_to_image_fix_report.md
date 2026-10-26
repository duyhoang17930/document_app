# TASK 03.1 — PDF to Image A/B Benchmark & Targeted Fix

## 1. Kết luận

Lỗi kéo ngang đã được sửa trong đúng pipeline PDF → Image, không đổi PDF engine, SDK hay giao diện Tools. Production hiện render trực tiếp từng trang ở **200 DPI**, truyền đồng thời `fullWidth` và `fullHeight`, giữ đúng aspect ratio và ghi từng PNG vào thư mục tạm riêng của ứng dụng thay vì giữ toàn bộ tài liệu trong `List<Uint8List>`.

Các PNG production thực tế đã được tạo trên Android emulator và mở kiểm tra. Fixture sáu trang bao gồm portrait, landscape, rotation 90/180/270 độ, chữ Việt 6 pt, bảng, ảnh gradient, vector line, stamp annotation và trang trong suốt. Không còn biến dạng hình học; annotation hiện diện; transparency tiếp tục được PDFium compositing lên nền trắng theo behavior cũ.

Engine resolved không thay đổi:

- `pdfrx 2.4.8`.
- `pdfrx_engine 0.4.7`.
- Native renderer bên dưới là PDFium.

## 2. Root cause đã xác minh

Code cũ ở cả multi-page và single-page helper gọi:

```dart
page.render(fullWidth: 3000)
```

Trong `pdfrx_engine 0.4.7`, hai kích thước render độc lập. Khi không truyền `fullHeight`, engine dùng chiều cao page-point gần tương đương 72 DPI; nó không tự suy ra chiều cao theo width. A4 dọc `595.276 × 841.890 pt` vì vậy thành `3000 × 841 px`, tương đương khoảng `362.86 × 71.92 DPI`. Aspect ratio đổi từ `0.7071` thành `3.5672`, làm text, ảnh và vector bị kéo ngang ngay trong bitmap trước bước PNG encode.

PNG encoder, preview và output store không resize lại dữ liệu, nên chúng không phải nguyên nhân ban đầu.

## 3. A/B 150/200/300 DPI

Benchmark chạy Android Profile Mode trên `emulator-5554`, Android 17, 1080×2400. Mỗi phương án render trực tiếp từ PDF gốc theo công thức:

```text
scale = dpi / 72
pixelWidth = round(page.width × scale)
pixelHeight = round(page.height × scale)
```

Không có bước render thấp rồi upscale. Đây là single-run profile sample; timing có nhiễu và không được dùng như p50/p95.

| Phương án A4 portrait | Output | DPI thực X/Y | PNG | Render | Encode | RSS delta quan sát* |
|---|---:|---:|---:|---:|---:|---:|
| Cũ: chỉ `fullWidth: 3000` | 3000×841 | 362.86 / 71.92 | 115,606 B | 16 ms | 159 ms | 10.44 MiB |
| 150 DPI, đủ 2 chiều | 1240×1753 | 149.98 / 149.92 | 150,508 B | 145 ms | 296 ms | 8.75 MiB |
| 200 DPI, đủ 2 chiều | 1653×2338 | 199.93 / 199.95 | 221,720 B | 121 ms | 298 ms | 15.34 MiB |
| 300 DPI, đủ 2 chiều | 2480×3507 | 299.96 / 299.93 | 235,592 B | 60 ms | 523 ms | 57.69 MiB |

Standalone benchmark cũ dùng conversion sang integer bên trong `pdfrx`, nên kích thước ở bảng trên được floor. Production fix làm tròn một lần trước khi gọi engine, vì vậy A4 từ `pdf` package ở 200 DPI được xuất nhất quán thành **1654×2339 px**; landscape là **2339×1654 px**. Sai số aspect ratio dưới `0.001`.

\* RSS là các điểm lấy mẫu trước/sau phase, không phải peak-memory trace. Render 200 DPI chậm hơn 300 DPI trong sample đơn này là nhiễu warm-up/scheduling; không kết luận 300 DPI render nhanh hơn.

Artifacts A/B: [metrics](artifacts/pdf_to_image_benchmark/metrics.json), [output cũ bị kéo ngang](artifacts/pdf_to_image_benchmark/portrait-current-fullwidth-3000.png), [150 DPI](artifacts/pdf_to_image_benchmark/portrait-150dpi.png), [200 DPI](artifacts/pdf_to_image_benchmark/portrait-200dpi.png), [300 DPI](artifacts/pdf_to_image_benchmark/portrait-300dpi.png).

## 4. Quyết định 200 DPI

Chọn **200 DPI mặc định** vì:

- Chữ Việt 6 pt, bảng, vector line, ảnh và annotation đều rõ trong PNG đã kiểm tra.
- Hình học portrait/landscape/rotation đúng.
- A4 chỉ cần khoảng 3.87 triệu pixel/trang, so với 8.70 triệu ở 300 DPI.
- Trong tải 50 trang, 200 DPI mất 15.24 giây và RSS delta quan sát 17.98 MiB; 300 DPI mất 30.22 giây và 35.47 MiB.
- 150 DPI nhẹ hơn nhưng có ít pixel hơn đáng kể cho text nhỏ/zoom; phù hợp hơn với một low-size mode trong tương lai.
- 300 DPI sắc hơn nhưng chi phí encode và bitmap cao; chưa phù hợp làm mặc định trên Android phổ thông.

Task này không thêm DPI selector vì cấu trúc Tools hiện không có quality settings và yêu cầu không redesign UI. API đã có `PdfImageExportOptions` để một task UI sau có thể expose 150/300 DPI mà không đổi renderer.

## 5. Pixel dimensions và chất lượng trước/sau

| Trường hợp | Trước | Sau mặc định |
|---|---:|---:|
| A4 portrait | 3000×841, kéo ngang | 1654×2339, đúng tỉ lệ |
| A4 landscape | width cố định, height 72-DPI | 2339×1654, đúng tỉ lệ |
| Rotation 90° | không có regression gate | 2339×1654, nội dung xoay đúng |
| Rotation 180° | không có regression gate | 1654×2339, nội dung xoay đúng |
| Rotation 270° | không có regression gate | 2339×1654, nội dung xoay đúng |

Production artifacts đã kiểm tra trực quan: [fixture PDF](artifacts/pdf_to_image_fix_benchmark/quality-fixture.pdf), [page 1 + annotation](artifacts/pdf_to_image_fix_benchmark/page-1-200dpi.png), [landscape](artifacts/pdf_to_image_fix_benchmark/page-2-200dpi.png), [90°](artifacts/pdf_to_image_fix_benchmark/page-3-200dpi.png), [180°](artifacts/pdf_to_image_fix_benchmark/page-4-200dpi.png), [270°](artifacts/pdf_to_image_fix_benchmark/page-5-200dpi.png), [transparency composited white](artifacts/pdf_to_image_fix_benchmark/page-6-200dpi.png).

Không đo SSIM/PSNR/Delta-E. Kết luận quality dựa trên pixel-dimension assertions, PNG decode, semantic pixel checks và visual inspection ảnh thật; không tuyên bố colorimetric fidelity.

## 6. Memory, staging và atomic output

### Trước

Multi-page conversion thêm mọi PNG vào `List<Uint8List>` rồi mới mở preview. Encoded output memory tăng theo số trang, ngoài bitmap PDFium, `ui.Image` và buffer encoder của trang đang xử lý.

### Sau

- Render tuần tự một trang.
- Validate PNG signature và byte budget.
- Ghi vào file `.part` trong app-private temporary directory, flush rồi rename thành `.png`.
- Chỉ trả `PdfImageExportBatch` sau khi toàn bộ trang hoàn tất.
- Preview dùng `Image.file`; Save đọc/copy từng file theo thứ tự, không gom toàn bộ PNG vào RAM.
- Route preview sở hữu batch và cleanup khi rời route.
- Cancel/failure xóa cả staging directory; không publish output chưa hoàn chỉnh.
- File nguồn chỉ đọc và được test bất biến.
- Process kill có thể để lại private temp data đến khi OS dọn cache; không có file nào được ghi vào public storage trước khi user Save.

Safety budgets mặc định:

- `maxDimension`: 8192 px mỗi chiều.
- `maxPixelsPerPage`: 24,000,000.
- `maxTotalPixels`: 250,000,000.
- `maxEncodedBytesPerPage`: 64 MiB.
- `maxTotalEncodedBytes`: 512 MiB.

Trang/tài liệu vượt budget trả lỗi rõ ràng ở DPI hiện tại; không tự giảm DPI âm thầm.

Cancellation được kiểm tra giữa các phase/trang và `pdfrx` render nhận cancellation token, được polling mỗi 16 ms trong lúc native render chạy. Mọi `PdfDocument`, `PdfImage`, `ui.Image`, timer và temp batch đều có dispose/cleanup path.

## 7. Profile matrix 1/10/50 trang

Fixture memory là A4 text đơn giản để tách ảnh hưởng page count. Mỗi cấu hình chạy một lần bằng production `pdfToImageFiles`; output được dispose sau từng run.

| DPI | Trang | Wall time | Render tổng | PNG encode tổng | Write tổng | RSS delta quan sát* |
|---:|---:|---:|---:|---:|---:|---:|
| 150 | 1 | 202 ms | 6 ms | 161 ms | 16 ms | 8.31 MiB |
| 150 | 10 | 1,869 ms | 71 ms | 1,609 ms | 137 ms | 8.53 MiB |
| 150 | 50 | 9,050 ms | 374 ms | 7,841 ms | 649 ms | 11.31 MiB |
| 200 | 1 | 318 ms | 11 ms | 268 ms | 13 ms | 14.75 MiB |
| 200 | 10 | 3,029 ms | 117 ms | 2,712 ms | 146 ms | 15.05 MiB |
| 200 | 50 | 15,241 ms | 567 ms | 13,789 ms | 675 ms | 17.98 MiB |
| 300 | 1 | 682 ms | 23 ms | 617 ms | 15 ms | 33.19 MiB |
| 300 | 10 | 6,205 ms | 229 ms | 5,780 ms | 139 ms | 33.52 MiB |
| 300 | 50 | 30,218 ms | 1,174 ms | 28,137 ms | 705 ms | 35.47 MiB |

Ở 200 DPI/50 trang, PNG encode chiếm khoảng 90.5% wall time đã phân phase. RSS quan sát tăng ít từ 1 lên 50 trang, phù hợp với thiết kế chỉ giữ working set của một trang và file references. Tuy nhiên đây không phải bằng chứng peak heap tuyệt đối hoặc leak profiler.

Không có CPU profiler sample đủ tin cậy trong run này, nên báo cáo không đưa CPU %. Wall-time theo phase cho thấy PNG encode là phần chi phối. Artifacts chi tiết: [production metrics](artifacts/pdf_to_image_fix_benchmark/metrics.json).

## 8. Quality và safety gates

Đã pass trên Android Profile integration:

- Portrait và landscape.
- Rotation metadata 90/180/270 độ.
- Chữ Việt 6 pt.
- Bảng, vector fine lines, embedded raster image.
- Stamp annotation có trong bitmap.
- Transparent PDF composited lên trắng như behavior PDFium hiện tại.
- Multi-page đúng thứ tự 1–6.
- PNG mở được và dimensions đúng.
- Encrypted PDF với password đúng; password sai bị từ chối.
- Corrupt PDF không để lại staging output.
- Cancel sau trang đầu xóa partial files; retry sau đó thành công.
- Huge page bị chặn trước render theo pixel/dimension budget.
- Source bytes không thay đổi.
- Preview source và file Save có bytes giống nhau.
- Batch cleanup idempotent.

## 9. Files thay đổi

- `lib/src/services/offline_document_tool_service.dart`: DPI sizing, cả hai render dimensions, budget, native cancellation, page-at-a-time temp staging, validation, metrics và cleanup; sửa cả multi-page lẫn single-page helper.
- `lib/src/services/tool_output_store.dart`: output part hỗ trợ file-backed image; Save đọc từng staged file; draft có cleanup ownership.
- `lib/src/screens/tool_input_page.dart`: PDF → Image dùng staged production path và cleanup theo vòng đời preview.
- `lib/src/screens/tool_output_preview_page.dart`: preview staged PNG bằng `Image.file`; share/print đọc bytes theo nhu cầu.
- `test/services/pdf_to_image_export_test.dart`: DPI/aspect/budget và preview-save byte consistency/cleanup.
- `integration_test/pdf_to_image_android_test.dart`: production quality/safety/memory matrix.
- `integration_test/pdf_to_image_driver.dart`: xuất fixture, PNG và metrics benchmark.
- `docs/reports/artifacts/pdf_to_image_benchmark/*`: A/B artifacts.
- `docs/reports/artifacts/pdf_to_image_fix_benchmark/*`: production artifacts.
- Báo cáo này.

Không đổi dependency, SDK, engine, DOCX pipeline, Bottom Navigation, Liquid Glass hoặc Global Background.

## 10. Verification thực tế

| Lệnh/phạm vi | Kết quả |
|---|---|
| A/B Android Profile benchmark | Pass; tạo current/150/200/300 DPI PNG và metrics |
| Production Android Profile integration | Pass; quality, encrypted/corrupt/cancel/retry/huge-page và 1/10/50-page matrix |
| Focused service tests | **14/14 pass** |
| `dart format` trên files task | Pass |
| Full `flutter analyze --no-pub` | Không có error/warning trong files task; còn 2 existing infos tại `cloud_files_page.dart:161–162` |

Một run mở rộng có thêm `test/report_ui_regressions_test.dart` đạt 14 test service trước khi ba UI tests có sẵn fail: localization được gọi trong `initState` ở `non_word_document_editor_page.dart`, output-selector không tìm text cũ, và color-control không tìm `TextField`. Các file đó không được sửa trong task này; golden/unrelated tests không bị chỉnh để ép pass.

Gradle từng cảnh báo incremental Kotlin cache có source ở ổ `C:` và project ở `D:`; Gradle fallback non-incremental và build Profile vẫn thành công. Đây không phải exception từ PDF → Image.

## 11. Giới hạn còn lại

- Profile chạy trên một Android emulator; chưa đo thiết bị Android cấu hình thấp, iOS hay desktop.
- RSS chỉ là point samples; chưa có allocation/heap peak trace, thermal, battery hoặc long-soak leak test.
- CPU % không được đo đáng tin cậy; chỉ có wall-time phase.
- Fixture chưa bao phủ ICC/CMYK/spot color, overprint, complex blend groups, malformed/adversarial corpus hoặc mọi annotation subtype.
- PNG transparency tiếp tục được compositing lên nền trắng; task này giữ behavior cũ, không thêm tùy chọn alpha background.
- Compatibility method `pdfToImages` vẫn trả `List<Uint8List>` cho caller cũ, nhưng production UI đã chuyển sang file-backed `pdfToImageFiles`. Caller mới nên dùng staged API cho tài liệu nhiều trang.
- Nếu app process bị kill giữa preview, OS/app cache cleanup chịu trách nhiệm thu hồi private temp directory; chưa có startup scavenger riêng.

Với evidence hiện có, lỗi biến dạng PDF → Image đã được sửa trong production path. Chưa có bằng chứng cần thay pdfrx/PDFium.
