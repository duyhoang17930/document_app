# TASK 03 — Full DocumentApp Tools Audit

Ngày audit: 2026-10-26  
Phạm vi: đọc source, dependency, native integration, test và benchmark an toàn; **không sửa production source, không đổi engine, không thêm package, không đổi SDK/UI**.

## 1. Executive summary

DocumentApp có đủ handler thực cho cả 17 công cụ được liệt kê; không có mục nào chỉ là nút UI rỗng. Tuy nhiên mức hoàn thiện không đồng đều:

| Trạng thái | Số lượng | Công cụ |
|---|---:|---|
| Fully implemented | 9 | Word → PDF, Annotate, Merge PDF, Split PDF, Lock PDF, Unlock PDF, Print, Share, Compress Files (ZIP) |
| Partially implemented | 7 | Excel → PDF, Slides → PDF, PDF → Word, Images → PDF, Scan Document, Sign, Recognize Text |
| Broken | 1 | PDF → Image |
| Placeholder/UI only | 0 | — |

Các nhãn “Fully implemented” ở đây có nghĩa là pipeline và output đúng với phạm vi tính năng hiện tại, không có nghĩa mọi nền tảng/thiết bị đã được kiểm thử. Android có bằng chứng runtime tốt nhất; iOS, desktop và thiết bị Android cấu hình thấp còn nhiều phần chưa xác minh.

Phát hiện quan trọng nhất là lỗi PDF → Image đã được **chứng minh**, không còn là giả thuyết: production chỉ truyền `fullWidth: 3000` cho `PdfPage.render`. `pdfrx_engine 0.4.7` không tự suy ra chiều cao theo tỉ lệ; `fullHeight` bị mặc định về chiều cao trang ở 72 DPI. A4 dọc thực tế xuất `3000 × 841`, tương đương khoảng `362.86 × 71.92 DPI`. Ảnh bị kéo ngang khoảng 5 lần ngay tại bước render bitmap. PNG là lossless, preview chi tiết và file lưu dùng đúng cùng bytes, nên encoder/preview/file writer không phải nguyên nhân chính.

Engine hiện tại đã là **pdfrx → pdfrx_engine → PDFium** và đủ khả năng xuất ảnh đúng 150/200/300 DPI. Hướng ít rủi ro nhất cho task sửa sau này là tính cả `fullWidth` lẫn `fullHeight` từ kích thước page-point và DPI, thêm giới hạn pixel/memory; chưa có bằng chứng cần thay engine.

## 2. Current architecture

### 2.1 App và route

- Flutter `3.47.8 stable`, Dart `3.13.7`; project constraint Dart `^3.11.0`.
- `MaterialApp.router` dùng Riverpod + `go_router`; bốn tab chính nằm trong `StatefulShellRoute.indexedStack`.
- Tools UI tạo danh sách 17 `_ToolSpec`, sau đó đi tới `/tool-input`; Scan đi riêng tới native scanner rồi `/scan-review`.
- `ToolInputPage._execute` là dispatcher UI chính. Nó không tự xử lý binary mà gọi các service/engine cụ thể.
- `ToolContract.forAction` chặn sai loại file/sai cardinality trước khi chạy.
- `ToolFilePicker` đọc file picker với `withData: true`, sau đó import bytes vào sandbox của app. Tool xử lý bản app-owned, không ghi trực tiếp lên file nguồn bên ngoài.
- Output conversion được giữ dưới dạng `Uint8List`, preview bằng `ToolOutputPreviewPage`, rồi `LocalToolOutputStore` ghi file tên duy nhất và đăng ký repository. PDF editor là ngoại lệ hợp lý: save qua sibling temp + validation + atomic replacement.

### 2.2 Nhóm engine thực tế

| Nhóm | Engine/implementation |
|---|---|
| PDF render/view/text | `pdfrx 2.4.8` + `pdfrx_engine 0.4.7` + `pdfium_flutter 0.2.3`/PDFium |
| PDF object mutation | `pdf_document 3.8.0` + `pdf_cos 3.8.0` |
| PDF lock/unlock | `syncfusion_flutter_pdf 33.2.13` |
| PDF generation | `pdf 3.12.0` |
| DOCX → PDF | SuperDoc 1.47.2 trong WebView; Android native print/page assembly; cache exact DOCX snapshot |
| XLSX/PPTX → PDF | Parser/model nội bộ + `OfficePdfExporter` + `pdf`; chart/shape raster có giới hạn |
| PDF → DOCX | PDFium text/geometry + layout heuristic + Tesseract fallback + OOXML builder nội bộ |
| Scan/OCR | `cunning_document_scanner 3.0.3`, `image 4.10.1`, `flutter_tesseract_ocr 0.4.31`, tessdata_fast `eng`/`vie` |
| Print/share | `printing 5.14.3`, `share_plus 11.1.0` |
| ZIP | `archive 4.0.9` |

Mọi processing chính chạy offline. Dữ liệu chỉ rời thiết bị khi người dùng chủ động Share/Print/Export hoặc dùng cloud provider.

## 3. Inventory 17 Tools

| # | Tool | UI action | Handler/service chính | Input → output | Trạng thái |
|---:|---|---|---|---|---|
| 1 | Word to PDF | `wordToPdf` | `ToolInputPage` → `OfflineDocumentToolService.officeToPdf` → `WordPdfService` | DOCX → PDF | Fully implemented; Android đã có profile/E2E |
| 2 | Excel to PDF | `excelToPdf` | `OfficePdfExporter.spreadsheet` | XLSX → PDF | Partial: model/layout nội bộ, fidelity không tương đương Excel |
| 3 | Slides to PDF | `pptToPdf` | `OfficePdfExporter.presentation` | PPTX → PDF | Partial: static slide; chart/shape raster; không animation/transition |
| 4 | PDF to Word | `pdfToWord` | `PdfWordService.convert` | PDF → DOCX | Partial: editable reconstruction theo heuristic/OCR |
| 5 | PDF to Image | `pdfToImage` | `OfflineDocumentToolService.pdfToImages` | PDF → một PNG/trang | **Broken P0: sai aspect ratio/DPI** |
| 6 | Images to PDF | `imageToPdf` | `DefaultImageToPdfService` | nhiều ảnh → A4 PDF | Partial: cơ bản, thiếu policy orientation/page-size/quality |
| 7 | Scan Document | `scan` | `CunningScannerService` → `ScanReviewPage` | camera pages → PNG/PDF/OCR | Partial: edge/perspective do plugin; app chỉ crop/rotate/grayscale |
| 8 | Annotate | `annotate` | PDF editor + `PdfEditingMutationAdapter` | PDF → PDF | Fully implemented core annotations/redaction/flatten |
| 9 | Sign | `sign` | signature capture/repository + image stamp | PDF + PNG signature → PDF | Partial: appearance signature, không phải digital signature |
| 10 | Merge PDF | `merge` | `pdf_document.PdfEditor.appendPagesFrom` | nhiều PDF → PDF | Fully implemented |
| 11 | Split PDF | `split` | `extractPageRange`/`extractPages` | PDF → PDF range/mỗi trang | Fully implemented |
| 12 | Lock PDF | `lock` | Syncfusion security | PDF → AES-256 PDF | Fully implemented |
| 13 | Unlock PDF | `unlock` | Syncfusion load/clear security | protected PDF → unprotected PDF | Fully implemented |
| 14 | Print | `print` | `printablePdf` → `printing`/`WordPrintService` | supported file → system print | Fully implemented; OS latency ở ngoài app |
| 15 | Share | `share` | `DocumentHandoff.share`/`share_plus` | original bytes → OS share sheet | Fully implemented; MIME không đặt tường minh |
| 16 | Compress Files | `compress` | `archive.ZipEncoder` | nhiều file → ZIP | Fully implemented **as ZIP**, không phải PDF compression |
| 17 | Recognize Text | `ocr` | `OfflineOcrService` → OCR review/searchable PDF | ảnh/PDF → editable text + TXT/searchable PDF | Partial; Android/iOS only, placement approximate |

## 4. Priority P0 — PDF to Image blurry output investigation

### 4.1 Pipeline thực tế

1. User chọn một PDF ở `ToolInputPage`.
2. `ToolContract` yêu cầu đúng một `DocumentFileType.pdf`.
3. File picker import toàn bộ bytes vào sandbox; không xử lý thumbnail/cached preview.
4. `ToolInputPage._execute`, case `pdfToImage`, gọi `OfflineDocumentToolService.pdfToImages`.
5. Service validate bằng PDF engine, mở file local qua `pdfrx.PdfDocument.openFile` và truyền password nếu có.
6. Không có UI chọn page/DPI: service lặp **mọi trang**.
7. Mỗi trang gọi `page.render(fullWidth: 3000)`; không truyền `fullHeight`.
8. `pdfrx_engine` dùng PDFium `FPDF_RenderPageBitmap`, mặc định render annotations/forms và nền trắng.
9. `PdfImage.createImage()` tạo `ui.Image`, sau đó `toByteData(format: png)`.
10. Toàn bộ PNG page được giữ trong `List<Uint8List>` và đưa vào preview.
11. Thumbnail dùng `BoxFit.cover`; preview chi tiết dùng `BoxFit.contain`. Cả hai dùng đúng output bytes.
12. Khi Save, `LocalToolOutputStore` ghi đúng `part.bytes`; không resize/downsample lại.

Kết luận theo từng tầng:

| Tầng | Kết quả audit |
|---|---|
| PDF input | Fixture gốc hợp lệ; không phải ảnh thumbnail |
| PDF render | **Sai**: width 3000 px, height bị mặc định ở 72-DPI page height |
| Pixel buffer | Kích thước đã sai trước encode |
| Encoder | PNG lossless, không có JPEG quality |
| Preview | Detailed preview không resize bytes; chỉ layout `BoxFit.contain` |
| Save/export | Ghi nguyên PNG bytes, không downsample |

### 4.2 Chứng minh từ source engine

Production:

```dart
final rendered = await page.render(fullWidth: 3000);
```

Resolved `pdfrx_engine 0.4.7`:

```dart
fullWidth ??= this.width;
fullHeight ??= this.height;
width ??= fullWidth.toInt();
height ??= fullHeight.toInt();
```

`PdfPage.width/height` là point, tức pixel tại 72 DPI. Vì vậy truyền một chiều **không** có nghĩa “fit width và giữ aspect ratio”. PDFium nhận hai pixel dimensions độc lập.

Với A4 dọc fixture `595.276 × 841.890 pt`:

- Production width: `3000 px` → `3000 / 595.276 × 72 = 362.86 DPI`.
- Production height: `841 px` → `841 / 841.890 × 72 = 71.92 DPI`.
- Aspect đúng: `595.276 / 841.890 = 0.7071`.
- Aspect output: `3000 / 841 = 3.5672`.

Đây là lỗi scale/anamorphic bitmap, không phải chỉ “DPI thấp”. Chữ/vector bị kéo ngang, ảnh nhúng và bố cục cũng biến dạng.

### 4.3 Benchmark độc lập trên emulator

Thiết bị: Android 17 emulator, 1080×2400, Profile mode. Fixture được tạo riêng trong report folder, gồm A4 portrait + landscape, tiếng Việt có dấu, chữ 6 pt, bảng, embedded gradient image, vector fine lines, transparency và stamp annotation. Mỗi DPI render trực tiếp từ PDF gốc; không upscale từ 72 DPI.

| Output | Pixel dimensions | DPI thực X/Y | PNG bytes | Render | PNG encode | RSS delta quan sát* |
|---|---:|---:|---:|---:|---:|---:|
| Portrait 72 DPI | 595×841 | 71.97 / 71.92 | 58,858 | 52 ms | 152 ms | 2.59 MiB |
| Portrait 150 DPI | 1240×1753 | 149.98 / 149.92 | 150,508 | 86 ms | 294 ms | 12.63 MiB |
| Portrait 200 DPI | 1653×2338 | 199.93 / 199.95 | 221,720 | 35 ms | 239 ms | 16.19 MiB |
| Portrait 300 DPI | 2480×3507 | 299.96 / 299.93 | 235,592 | 44 ms | 544 ms | 52.77 MiB |
| **Production current** | **3000×841** | **362.86 / 71.92** | 115,606 | 20 ms | 161 ms | 9.75 MiB |
| Landscape 300 DPI | 3507×2480 | 299.93 / 299.96 | 227,879 | 37 ms | 505 ms | 49.00 MiB |

\* RSS là point samples trước/sau, không phải peak-memory trace. Mỗi cấu hình chỉ đo một lần; timing có nhiễu rõ (200 DPI nhanh hơn 150 DPI trong sample), nên không dùng bảng này để tuyên bố tốc độ tương đối.

Quan sát ảnh thật:

- 72 DPI: bố cục đúng, text nhỏ bị giới hạn số pixel và fine lines kém rõ nhất.
- 150 DPI: chữ, bảng và line-art đọc được tốt hơn rõ rệt.
- 200 DPI: text nhỏ và line-art sắc, chi phí vừa hơn 300 DPI.
- 300 DPI: sắc nhất trong fixture; annotation, embedded image, A4 portrait/landscape đều đúng hình học.
- Production current: trang bị ép thành dải ngang `3000×841`; annotation, text, bảng, ảnh và vector đều kéo ngang. Đây chính là biểu hiện “bể/mờ/khó đọc”.
- Annotation được render vì default mode là `annotationAndForms`; stamp xuất hiện trong output.
- Rotation/orientation landscape đúng khi cả hai chiều được truyền.
- Default background là trắng, nên transparency được composited lên trắng; PNG không giữ nền page trong suốt. Đây là behavior hiện tại, không phải nguyên nhân blur.
- Chưa đo ΔE/SSIM/PSNR; đánh giá màu/chi tiết ở đây là visual inspection, không phải phép đo colorimetric.

Artifacts:

- [metrics.json](artifacts/pdf_to_image_benchmark/metrics.json)
- [fixture.pdf](artifacts/pdf_to_image_benchmark/fixture.pdf)
- [production current](artifacts/pdf_to_image_benchmark/portrait-current-fullwidth-3000.png)
- [72 DPI](artifacts/pdf_to_image_benchmark/portrait-72dpi.png), [150 DPI](artifacts/pdf_to_image_benchmark/portrait-150dpi.png), [200 DPI](artifacts/pdf_to_image_benchmark/portrait-200dpi.png), [300 DPI](artifacts/pdf_to_image_benchmark/portrait-300dpi.png), [landscape 300 DPI](artifacts/pdf_to_image_benchmark/landscape-300dpi.png)
- Benchmark source: [test](artifacts/pdf_to_image_quality_benchmark_test.dart), [driver](artifacts/pdf_to_image_quality_benchmark_driver.dart)

### 4.4 Memory, cancellation và large-page risks

- Production giữ mọi PNG page trong RAM trước khi hiển thị preview. PDF nhiều trang có thể tăng memory tuyến tính.
- Trong từng page có thể đồng thời tồn tại PDFium bitmap, `ui.Image`, PNG encoder buffer và output PNG.
- Cancellation chỉ được kiểm tra giữa các page; call render/encode của một page lớn không bị ngắt giữa chừng.
- Không có giới hạn page count, total pixels, output bytes hay adaptive DPI.
- `fullWidth: 3000` khiến landscape có x-DPI thấp hơn portrait, ngay cả nếu aspect bug được sửa bằng một chiều suy ra thủ công.

### 4.5 Hướng sửa đề xuất cho task sau

Giữ pdfrx/PDFium và tính kích thước theo DPI:

```text
scale = targetDpi / 72
fullWidth  = page.width  * scale
fullHeight = page.height * scale
```

Khuyến nghị A/B sau audit:

1. Default 200 DPI cho cân bằng chất lượng/memory; cho chọn 150/200/300 nếu product muốn.
2. Truyền **cả hai** dimensions; không render thấp rồi upscale.
3. Đặt budget theo `width × height × 4`, max dimension/total pixels và page count; giảm DPI có thông báo nếu vượt budget.
4. Stream từng page tới temp/app output thay vì giữ toàn bộ raw outputs trong list; đảm bảo cleanup/cancel.
5. Giữ annotations mặc định hoặc cho option rõ ràng; quyết định white/transparent background theo contract.
6. Thêm regression test assert A4 aspect ratio, expected dimensions ở từng DPI, portrait/landscape/rotation/annotation.

Không nên thay engine trước khi thử sửa hai dimensions: current pdfrx đã gọi đúng PDFium API và benchmark 300 DPI cho output tốt.

## 5. Detailed audit for each tool

### 5.1 Word to PDF — Fully implemented

- Pipeline: DOCX snapshot thực → SHA-256/cache check → SuperDoc 1.47.2 WebView layout/pagination → Android native page print → PDF page validation/assembly.
- Input/output: một DOCX → một PDF; source không bị sửa. Cache chỉ giữ một exact snapshot, tối đa 8 MiB, trả defensive copy.
- Chất lượng: các integration fixtures bao phủ tiếng Việt, bảng, ảnh/ink, header/footer, page size, margins và orientation. Đây là conversion layout thật, không phải screenshot toàn document.
- Performance: tái sử dụng static WebView assets, không tái sử dụng document state. Phase 2 đo 3-page cache-miss median sau warm resource cache 926 ms; cold standalone sample 4290 ms; 13 pages 4357 ms. Không coi single-run variance là cam kết.
- Nút thắt: SuperDoc layout/pagination và native page rendering, không phải Dart merge/file writing.
- Rủi ro: Android có bằng chứng mạnh; iOS/desktop chưa được audit runtime trong task này. WebView mới cho mỗi PDF job tránh lẫn dữ liệu nhưng cold cost còn cao.

### 5.2 Excel to PDF — Partially implemented

- `OfficePdfExporter.spreadsheet` rebuild PDF bằng model XLSX nội bộ và package `pdf`, có mode preserve-layout.
- Cell text/style, grid/layout, embedded pictures và chart có cached values được xử lý; chart raster tối đa 4096 px theo chiều.
- Không chạy Microsoft Excel/LibreOffice; fidelity formula display, complex drawings, unsupported chart, print area, page breaks và font substitution không thể mặc định bằng Excel.
- Chart không có cached values gây failure thay vì âm thầm bỏ nội dung — đúng về data integrity nhưng làm compatibility chưa đầy đủ.
- Model/PDF được giữ trong memory; chưa có benchmark file workbook lớn trong audit này.

### 5.3 Slides to PDF — Partially implemented

- `OfficePdfExporter.presentation` dựng mỗi slide theo kích thước model; ảnh được embed; chart/shape được raster thành PNG tối đa 4096 px; text shape còn được overlay khi phù hợp.
- Unsupported chart/diagram không có drawing/cache gây lỗi rõ ràng, tránh tạo PDF thiếu nội dung không báo.
- Output chỉ là static PDF; animation, transition, media playback, comments/notes và interactive behavior không có ý nghĩa trong output.
- Fidelity phức tạp phụ thuộc parser/shape renderer nội bộ; chưa có benchmark deck lớn/đa font trên thiết bị.

### 5.4 PDF to Word — Partially implemented

- PDFium trích text + character geometry; classifier xử lý text/mixed/scan/damaged/blank theo page.
- Scan/damaged text có thể dùng Tesseract OCR. Page graphics không chồng text có thể raster riêng; không đặt screenshot toàn trang phía sau text để giả editable.
- Layout heuristic dựng paragraph, columns và chỉ nhận table khi có ruled rectangular grid đầy đủ; không suy đoán table từ aligned prose, merged cells hay join table qua page.
- OOXML builder tạo DOCX editable với sections/orientation, paragraph/table/picture và Noto Sans fallback.
- Giới hạn được báo rõ: font substitution, reflow/page count có thể đổi, header/footer còn trong body, complex vector/forms/graphics không tái tạo đầy đủ.
- Có caps/guard trong analyzer nhưng conversion vẫn nặng; OCR phụ thuộc Android/iOS Tesseract.
- Windows test suite hiện bị cấu hình native asset PDFium trỏ nhầm Linux; Android integration test tồn tại nhưng không được rerun trong audit này.

### 5.5 PDF to Image — Broken

Xem mục P0. Engine tốt nhưng production parameters sai. Ngoài lỗi aspect ratio còn thiếu page/DPI selection, pixel budget, streaming và mid-page cancellation.

### 5.6 Images to PDF — Partially implemented

- Mỗi image bytes được validate rồi `DefaultImageToPdfService` đặt `pw.Image(MemoryImage(...))` ở giữa một trang A4.
- Không raster lại qua screenshot, nhưng policy hiện tại không thể hiện rõ EXIF orientation, margins, fit/contain, page-size theo ảnh, compression/quality hoặc preserve original DPI.
- Tất cả source bytes được đọc trước; file nhiều/ảnh lớn có nguy cơ RAM cao.
- Test xác nhận output PDF hợp lệ một trang; chưa có acceptance về EXIF, transparent PNG, ảnh rất lớn hay mixed portrait/landscape.

### 5.7 Scan Document — Partially implemented

- Camera/native capture do `cunning_document_scanner.getPictures(noOfPages, asPdf:false)`.
- Edge detection và perspective correction, nếu có, thuộc native plugin; source app không tự chạy thuật toán edge/perspective.
- App post-process bằng `image`: rotate 90°, normalized manual crop, optional grayscale, encode PNG.
- Review có reorder/crop/rotate và đi tiếp sang PDF/OCR.
- Thiếu evidence cho auto enhancement, dewarp, shadow removal, contrast/adaptive threshold. Temp image paths từ plugin không thấy lifecycle cleanup được quản lý rõ ở service wrapper.

### 5.8 Annotate — Fully implemented core

- Editor dùng PDF object mutation thực, không sidecar overlay-only.
- Có FreeText, Ink, Highlight/Underline/Squiggly/StrikeOut, note, link, stamp, image stamp/attachment, redaction và flatten.
- Save mutation trả PDF bytes mới; binary save validate sibling temp rồi atomic replacement. Redaction rewrite content; flatten bỏ editable annotation nhưng giữ appearance.
- Undo/redo lưu full `Uint8List` snapshot cho mỗi mutation và không thấy cap, nên PDF lớn/nhiều thao tác có nguy cơ memory cao.
- Unit tests xác nhận annotation survive save/reopen, redaction loại source text, flatten và password-protected edit.

### 5.9 Sign — Partially implemented

- User vẽ signature; repository lưu PNG appearance offline; PDF editor chèn PNG bằng image-stamp annotation và cho move/resize.
- Đây **không phải cryptographic digital signature**: không certificate, CMS/PAdES, trust chain, timestamp hay tamper validation.
- UI/marketing cần dùng từ “handwritten signature appearance” nếu muốn tránh hiểu nhầm pháp lý.
- Test xác nhận appearance persist và repository reload được.

### 5.10 Merge PDF — Fully implemented

- Mở từng PDF/password rồi deep-copy page objects qua `appendPagesFrom`; không rasterize.
- Page size/order/resources/annotations được giữ theo page object. Output page count được validate.
- Input và output cùng ở memory; nhiều PDF lớn có thể tăng peak RAM. Chưa có stress benchmark hàng nghìn page.

### 5.11 Split PDF — Fully implemented

- `extractPageRange` hoặc `extractPages`; không rasterize, giữ page object.
- Range inclusive được validate; mode every-page trả list PDF bytes và vì vậy giữ toàn bộ outputs trong RAM.
- Test bao phủ range, every-page, corrupted input và no-partial-output.

### 5.12 Lock PDF — Fully implemented

- Syncfusion thiết lập `PdfEncryptionAlgorithm.aesx256Bit`, user/owner password và permission flags, sau đó validate output encrypted.
- Empty user password bị chặn. Source không bị overwrite bởi Tool Hub.
- Compatibility phụ thuộc PDF reader và Syncfusion implementation; không audit cryptographic implementation độc lập.
- Có rủi ro license/commercial compliance của Syncfusion cần quản lý release.

### 5.13 Unlock PDF — Fully implemented

- Load bằng password, clear user/owner password và permissions, save PDF mới, validate output không còn encrypted.
- Wrong password được map thành failure; test xác nhận không tiết lộ/chấp nhận password sai.
- Không “phá” mã hóa; chỉ hoạt động khi người dùng cung cấp password mà engine chấp nhận.

### 5.14 Print — Fully implemented

- Existing PDF đi byte-for-byte nếu không cần unlock; image/Office được chuyển PDF trước; DOCX dùng cùng `WordPdfService` và exact-snapshot cache.
- `printing` gọi native print UI; PDF được inspect trước khi giao plugin.
- Phase 2 Android E2E: app sheet preview 1417 ms ở cache miss và 229 ms ở cache hit trong run cuối; Android `PrintActivity` displayed thêm 816/315 ms sau activity start. Android preview page 1/3 được xác nhận bằng screenshot/UI hierarchy.
- Thời gian sau native invocation phụ thuộc Android Print Service/printer; future có thể chỉ hoàn tất khi activity đóng, không được hiểu là app processing latency.
- iOS/physical printer chưa được đo.

### 5.15 Share — Fully implemented

- Share tool đọc original bytes và gọi `SharePlus` bằng `XFile.fromData`, `fileNameOverrides` và iPad origin.
- Không conversion, không thay bytes. Temp/URI permission lifecycle do plugin quản lý.
- Không truyền MIME type rõ trong call hiện tại; receiving app có thể dựa extension/inference. Cần device matrix nếu interoperability là acceptance criterion.

### 5.16 Compress Files — Fully implemented as ZIP

- Dùng `Archive` + `ArchiveFile.bytes` + `ZipEncoder`; tên entry được làm unique/sanitized; output `.zip`.
- Không phải “compress PDF”: không recompress image/font/content stream, không thay chất lượng PDF.
- Tất cả input và output archive ở RAM, không streaming; không password/encryption; cancellation chỉ giữa files.
- Test xác nhận ZIP chứa đủ selected sources và output không overwrite input.

### 5.17 Recognize Text — Partially implemented

- Android/iOS dùng bundled Tesseract 4 bridge, models `eng` + `vie`; không network/model download.
- Image đi thẳng OCR. PDF raster từng page ở scale 2 với mỗi dimension clamp 2400 px, tức chất lượng biến thiên theo page size và tối đa xấp xỉ 144 DPI cho A4 trước clamp.
- Android backend có hOCR line boxes; backend không hỗ trợ hOCR sẽ fallback plain text với synthetic line boxes, nên searchable PDF placement chỉ approximate.
- Searchable PDF dùng original page image + invisible Noto Sans text layer; TXT UTF-8 companion. PDF building chạy isolate.
- Temp OCR image được xóa best-effort trong `finally`. Tesseract backend dùng queue vì native plugin có mutable shared API.
- Không có preprocessing nâng cao trong service (deskew/dewarp/adaptive threshold/noise removal). Cancellation kiểm tra giữa page/job, không chắc ngắt native recognition tức thì.
- Web/Windows/macOS/Linux được báo unsupported; multi-page chạy sequential và chưa benchmark tài liệu dài.

## 6. Shared processing engines

| Shared path | Tool consumers | Nhận xét |
|---|---|---|
| pdfrx/PDFium render | Viewer, PDF → Image, PDF → Word analysis/raster, OCR PDF raster | Tái sử dụng engine tốt; nhưng ba consumer đang có ba policy resolution khác nhau. Nên thống nhất utility tính pixel/DPI + budget, không thống nhất output semantics một cách máy móc. |
| `pdf_document`/`pdf_cos` | Annotate, Sign, Merge, Split, validation/page assembly | Object-level mutation tránh rasterization. Full-byte snapshots và all-in-memory outputs là memory hotspot. |
| `WordPdfService` | Word → PDF, Print/share DOCX | Cache exact snapshot và static WebView assets đã giảm warm/miss latency; không lặp conversion khi snapshot không đổi. |
| `OfficePdfExporter` | Excel → PDF, Slides → PDF | Shared PDF generator, nhưng fidelity phụ thuộc riêng XLSX/PPTX model. |
| Scan image pipeline | Scan, Images → PDF, OCR | Có cơ hội dùng chung orientation/normalization policy; hiện OCR quality còn phụ thuộc raw scan/image. |
| Tool storage/contracts | Hầu hết Tool Hub | Input import sandbox, validation, preview-first, unique output; đây là nền integrity tốt. |

Duplicated/expensive work đáng chú ý:

- PDF → Image tạo PDFium bitmap → `ui.Image` → PNG bytes; giữ tất cả pages. Có thể stream sau khi contract output thay đổi, nhưng không được bỏ validation/preview tùy tiện.
- OCR raster PDF rồi ghi mỗi page ra temp PNG cho native Tesseract; đây là bridge requirement hiện tại. Cleanup best-effort có nhưng nên có recovery sweep.
- Annotate undo/redo nhân bản toàn PDF mỗi action.
- Merge/Split/Lock/Unlock và ZIP đều whole-file in-memory.
- XLSX/PPTX object raster có thể tạo bitmap tới 4096 px; không thấy global memory scheduler chung.

## 7. Dependencies and licenses

| Dependency | Resolved | License đã kiểm tra | Lưu ý |
|---|---:|---|---|
| pdfrx | 2.4.8 | MIT | Viewer/render API |
| pdfrx_engine | 0.4.7 | theo pdfrx stack | PDFium wrapper thực tế |
| pdfium_flutter | 0.2.3 | PDFium/BSD-style notices cần bundle đầy đủ | Native PDFium packaging |
| pdf / printing | 3.12.0 / 5.14.3 | Apache-2.0 | PDF generation/native print |
| pdf_document / pdf_cos | 3.8.0 | Apache-2.0 | PDF object mutation/password parsing |
| syncfusion_flutter_pdf | 33.2.13 | Syncfusion Community hoặc commercial | Release gate/license entitlement |
| image / archive | 4.10.1 / 4.0.9 | MIT | Raster transforms/ZIP |
| cunning_document_scanner | 3.0.3 | MIT | Mobile scanner |
| flutter_tesseract_ocr | 0.4.31 | BSD-3-Clause | Native bridge |
| tessdata_fast eng/vie | bundled | Apache-2.0 theo project matrix | Không runtime download |
| Noto Sans | bundled | SIL OFL 1.1 | Vietnamese OCR/PDF/DOCX fallback |
| share_plus | 11.1.0 | BSD-3-Clause | OS share |
| SuperDoc 1.47.2 bundle | bundled | AGPL text có trong assets | Cần duy trì notice/source-disclosure review; không phải tư vấn pháp lý |

Syncfusion và SuperDoc là hai điểm cần release/compliance review rõ nhất. Package licenses trên được kiểm tra từ resolved Pub cache và `docs/package-license-matrix.md`; cần tiếp tục bundle third-party notices tương ứng.

## 8. Performance bottlenecks

1. **P0 PDF → Image memory/geometry:** hiện nhanh một phần vì chỉ cao 841 px ở chiều dọc, nhưng output sai. Sửa 300 DPI sẽ tăng raw bitmap A4 lên khoảng 34.8 MiB (`2480×3507×4`) trước overhead; benchmark quan sát RSS delta khoảng 52.8 MiB/page.
2. **DOCX cold conversion:** SuperDoc layout/pagination và native page rendering; cold standalone vẫn khoảng 4.3 s trong Phase 2 sample.
3. **PDF → Word:** text geometry/layout + OCR/raster; large-page and OCR paths nặng, host test setup hiện không đáng tin trên Windows.
4. **OCR:** sequential native calls + temp PNG; PDF raster policy không theo target OCR DPI rõ ràng.
5. **Full-byte memory:** annotation history, split every-page, PDF-to-image all pages, ZIP and office exports.
6. **XLSX/PPTX raster:** chart/shape conversion tới 4096 px có thể gây spikes.

Không có bằng chứng merge/final file writing là bottleneck chính cho DOCX → PDF. Không nên tối ưu lại phần đã được Phase 1/2 chứng minh tốt như exact-snapshot cache.

## 9. Data integrity and security risks

Điểm tốt:

- Inputs được import vào sandbox và validate theo magic/engine; tool output dùng unique name, không overwrite source.
- Merge/Split giữ page objects, không làm mất nội dung do rasterization.
- PDF editor validate và atomic-save; failure giữ original.
- Lock dùng AES-256; wrong password path được test.
- Redaction được apply vào content stream, không chỉ che bằng rectangle.
- DOCX PDF cache key dùng full snapshot hash + renderer version, defensive copy.

Rủi ro/giới hạn:

- Handwritten Sign không phải digital signature; không cung cấp tính xác thực/chống sửa.
- Share không đặt MIME explicit; cần kiểm thử app nhận/URI permission trên device.
- ZIP không encrypt và giữ dữ liệu nhạy cảm nguyên bản trong archive.
- OCR temp cleanup là best-effort; scanner plugin temp lifecycle chưa rõ.
- PDF/image/OCR/OOXML parsers xử lý input không tin cậy; caps chưa thống nhất và một số flow không có total memory/page budget.
- Full PDF bytes trong undo/redo có thể gây OOM/DoS bằng file lớn.
- Syncfusion license entitlement và SuperDoc AGPL obligations phải được xác minh cho distribution model.

## 10. Test coverage/results

### Đã chạy trong audit này

| Command/scope | Kết quả |
|---|---|
| PDF → Image Profile benchmark trên `emulator-5554` | Pass; tạo fixture, sáu PNG và metrics; visual inspection hoàn tất |
| Analyzer riêng 2 benchmark artifacts | `No issues found` |
| Tool service/contract/hub + Office PDF | **15/15 pass** |
| PDF engine/editor + Scan/OCR/searchable PDF | **24/24 pass** |
| `test/pdf_word` trên Windows host | **13 pass, 2 skipped, 13 failed** |
| Full `flutter analyze --no-pub` | Exit 1 vì 2 existing infos ở `cloud_files_page.dart:161–162` |

PDF → Word failures:

- 12 failures liên quan conversion đi qua PDFium bị `PDFIUM_PATH`/native asset trỏ tới `build/native_assets/linux/libpdfium.so` trong Windows run, gây `analyzing-failed` và cascade expectation failures.
- Một widget assertion không tìm thấy text `Building Word document` ở `pdf_word_dialog_test.dart:98`.
- Vì task audit chỉ thêm files dưới `docs/reports`, các failure này không do production modification của task. Tuy nhiên chưa có baseline run sạch ngay trước audit nên phải phân loại là **existing/test-harness issue hoặc chưa xác định**, không khẳng định regression status tuyệt đối.

Analyzer full chỉ có hai `use_build_context_synchronously` infos đã được báo trong Phase 2; không thuộc files audit.

### Coverage gaps

- Chưa có automated regression cho PDF → Image dimensions/aspect/DPI; artifact test hiện nằm trong report folder và không được thêm vào production test suite theo quy tắc audit-only.
- Chưa benchmark memory thật bằng heap profiler/peak RSS cho multipage 300 DPI.
- Chưa runtime audit 17 tools end-to-end trên iOS/physical low-end Android.
- Chưa có fidelity corpus chuẩn cho XLSX/PPTX/PDF→DOCX.
- Share MIME/URI, scanner camera, print physical printer cần device/manual acceptance.

## 11. Improvement opportunities

### A. Giữ engine hiện tại và tối ưu

Ưu tiên cao nhất:

1. PDF → Image: truyền hai dimensions theo DPI, thêm budget/stream/cancel và tests.
2. Images → PDF: explicit EXIF orientation + fit/margin/page-size policy.
3. OCR: shared DPI policy, preprocessing có benchmark, limits và cancellation behavior rõ.
4. Full-byte outputs/history: cap page/file/history, stream nơi contract cho phép.
5. Share: MIME inference/explicit mapping + device matrix.

### B. Học thuật toán rồi triển khai bằng Dart

- Adaptive DPI/pixel-budget scheduler chung.
- Scan preprocessing: deskew, contrast/threshold, shadow/noise reduction chỉ sau A/B OCR accuracy.
- Incremental/history compaction cho PDF mutation nếu API object-delta khả thi.

### C. Dart + Native/FFI

- Giữ PDFium qua pdfrx; dùng render cancellation/native buffer APIs khi version tương thích và có benchmark.
- Scanner dewarp/edge correction có thể tiếp tục delegated native nếu plugin chứng minh chất lượng.
- Digital signature thực cần CMS/PAdES/certificate native/crypto design riêng; không nên giả bằng image stamp.

### D. Backend riêng

Không bắt buộc cho 17 tools hiện tại. Backend chỉ đáng cân nhắc nếu product yêu cầu fidelity tương đương Microsoft Office cho arbitrary XLSX/PPTX/PDF→DOCX, OCR/AI layout chất lượng server, hoặc ký số có trust service/HSM. Điều này thay đổi privacy/offline/business model và không nên được chọn chỉ vì local implementation khó.

## 12. Current engine vs potential alternatives

| Candidate | Render sizing/DPI | Platform/license | Đánh giá cho DocumentApp |
|---|---|---|---|
| Current pdfrx 2.4.8 | `PdfPage.render(fullWidth, fullHeight)`; page points ở 72 DPI; native path gọi PDFium | Android/iOS/desktop/web; MIT wrapper | **Giữ**. Bug nằm ở caller truyền thiếu height. |
| PDFium direct | `FPDF_RenderPageBitmap` nhận `size_x/size_y` pixels, flags AA/annotation/printing | C/C++; BSD-style + third-party notices | Cùng renderer nền với pdfrx; direct FFI tăng maintenance, không tự tăng chất lượng. Có thể dùng làm API oracle. |
| pdfx | Render PDF page thành image với width/height; multi-platform plugin | Repo ScerIO; license file trong repo | Có thể A/B, nhưng thêm plugin/backend song song mà chưa có evidence hơn PDFium hiện tại. |
| Apache PDFBox | `renderImageWithDPI`; scale thực chất `dpi/72`; Java/AWT renderer | Apache-2.0; JVM-centric | Tốt làm external reference/golden generator trên desktop/CI. Android integration nặng và duplicate engine; không phải lựa chọn đầu tiên. |

Nguồn primary:

- [pdfrx repository/README](https://github.com/espresso3389/pdfrx/blob/master/packages/pdfrx/README.md), [pdfrx initialization](https://github.com/espresso3389/pdfrx/blob/master/doc/pdfrx-Initialization.md), [pdfrx license](https://github.com/espresso3389/pdfrx/blob/master/packages/pdfrx/LICENSE)
- [PDFium public render API](https://pdfium.googlesource.com/pdfium/+/refs/heads/main/public/fpdfview.h)
- [pdfx repository](https://github.com/ScerIO/packages.flutter/tree/main/packages/pdfx), [pdfx license](https://github.com/ScerIO/packages.flutter/blob/main/packages/pdfx/LICENSE)
- [PDFBox `PDFRenderer`](https://github.com/apache/pdfbox/blob/trunk/pdfbox/src/main/java/org/apache/pdfbox/rendering/PDFRenderer.java), [PDFBox license](https://github.com/apache/pdfbox/blob/trunk/LICENSE.txt)

Lưu ý: phiên bản pdfrx upstream hiện có thể mới hơn resolved `2.4.8`; audit kết luận theo **source package đã lock trong app**, không áp behavior của latest package vào production hiện tại.

## 13. Unknowns and missing evidence

- Chưa có peak-memory profile đa trang, thermal/battery benchmark hoặc low-end physical Android.
- Chưa xác minh color management/ICC, spot color, overprint, transparency groups bằng corpus chuyên dụng.
- Chưa xác minh malformed/adversarial PDF/OOXML fuzzing cho toàn bộ parsers.
- Chưa xác minh iOS scanner/OCR/print/share và lifecycle temp files trên device.
- Chưa có compatibility matrix PDF encryption revisions/readers.
- Chưa có legal/compliance sign-off cho Syncfusion/SuperDoc distribution.
- Chưa xác minh all-tools accessibility/progress/cancel bằng runtime; source có progress/cancel nhưng mức interrupt tùy engine.
- Windows PDF→Word host tests đang hỏng native asset path nên không thể dùng làm bằng chứng quality.

## 14. Source references

Các line dưới đây là line tại thời điểm audit:

- Tool inventory/UI: `lib/src/screens/tools_page.dart:243–363`; launcher `:365–378`.
- Dispatcher: `lib/src/screens/tool_input_page.dart:130–425`; PDF → Image `:244–262`; OCR `:357–392`.
- Router: `lib/src/navigation/app_router.dart:64–205`; app root `lib/src/app.dart:25,128`.
- Contracts/storage: `lib/src/services/tool_contract.dart:29–75`; `tool_file_picker.dart:35–65`; `tool_output_store.dart:38–68`.
- Shared tool service: `lib/src/services/offline_document_tool_service.dart:65–615`.
- PDF → Image faulty calls: `offline_document_tool_service.dart:262–307` (`:284`), single-page sibling `:310–341` (`:319–320`).
- Preview bytes: `lib/src/screens/tool_output_preview_page.dart:178–181,253,274–286`.
- Resolved renderer semantics: `%LOCALAPPDATA%/Pub/Cache/hosted/pub.dev/pdfrx_engine-0.4.7/lib/src/pdf_page.dart:24–50`; implementation `src/native/pdfrx_pdfium.dart:1587–1591,1622–1634`.
- Word PDF: `lib/src/services/word_pdf/word_pdf_service.dart:28–123`; prior metrics `TASK_DOCX_PDF_PRINT_PHASE2_REPORT.md`.
- XLSX/PPTX PDF: `lib/src/services/office_pdf_exporter.dart:65–628`.
- PDF → Word: `lib/src/services/pdf_word/pdf_word_service.dart:14–332`; table rule `pdf_word_layout.dart:16–17`.
- Scanner/image PDF: `lib/engines/scan/src/scanner_service.dart:14–35`; `scan_image_transformer.dart:6–57`; `image_to_pdf_service.dart:10–24`.
- OCR/searchable PDF: `lib/engines/scan/src/ocr_service.dart:96–282`; `searchable_pdf_service.dart:16–106`.
- PDF mutation/history: `lib/engines/pdf/src/pdf_mutation.dart:48–566`; atomic save `pdf_binary_save_service.dart:8–46`.
- Signature semantics: `lib/src/services/signature_repository.dart:48–112`.
- Merge/split/encryption/ZIP: `offline_document_tool_service.dart:180–195,344–615`.
- Print/share: `lib/src/services/word_print_service.dart:25–74`; `document_handoff.dart:8–48`.
- Dependency constraints/resolution: `pubspec.yaml:6–37`, `pubspec.lock`; license matrix `docs/package-license-matrix.md`.

## 15. Suggested experiments for a later A/B benchmark

1. **PDF → Image caller fix A/B:** current vs 150/200/300 DPI, 1/10/50 pages, portrait/landscape/90° rotation; assert pixel dimensions/aspect; collect peak RSS, frame jank, time/page and output bytes.
2. **Quality corpus:** born-digital Vietnamese/English/CJK, 4–8 pt text, scanned PDFs, embedded JPEG/PNG, transparency/blend/ICC, vector CAD, forms/annotations. Compare pdfrx/PDFium current, pdfx and PDFBox oracle using SSIM/edge/OCR accuracy plus human 100% zoom review.
3. **Memory policy:** stream page outputs vs all-in-list; cancellation during render/encode; forced low-memory emulator; verify no partial published output/temp leak.
4. **Office fidelity:** standard XLSX/PPTX/DOCX corpus with expected raster/PDF goldens and semantic checks; font missing/substitution matrix.
5. **OCR:** 150/200/300 DPI + preprocessing variants; CER/WER for Vietnamese/English, skew, shadows and camera blur; record latency/RSS.
6. **PDF object tools:** large/encrypted/forms/annotations/corrupt corpus; merge/split round-trip objects, signature status, permissions, incremental updates.
7. **System integrations:** Android/iOS share MIME/URI matrix, native print first-preview timestamp, scanner temp cleanup and app-kill recovery.

## Audit boundary

Task này chỉ thêm report và artifacts dưới `docs/reports/`. Không triển khai bất kỳ đề xuất nào, không sửa production source, không đổi dependency/SDK/engine/UI và không ghi đè dữ liệu người dùng.
