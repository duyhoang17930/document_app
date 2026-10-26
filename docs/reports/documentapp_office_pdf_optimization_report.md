# DocumentApp — Task 03.4: Excel & PowerPoint → PDF Fidelity Optimization

## 1. Phạm vi và mục tiêu

Task này chỉ audit và sửa pipeline XLSX/PPTX → PDF. Các phần DOCX, PDF → Image, Images → PDF, Scanner/OCR, PDF editor, UI, Liquid Glass, animation và document engine khác không được thay đổi.

Mục tiêu thực tế là:

- Không crash khi workbook có chart cache hợp lệ nhưng chart metadata không nằm trong tập con cũ.
- Không phát sinh PDF matrix `NaN` khi PPTX chứa placeholder/trang trí kích thước bằng 0.
- Không âm thầm bỏ qua visible text/image/chart có bounds không hợp lệ.
- Giữ số slide của PPTX, giữ text có thể kiểm tra được, không sửa bytes nguồn.
- Có benchmark độc lập và ghi rõ giới hạn vì môi trường không có Excel, PowerPoint hoặc LibreOffice để render reference.

## 2. Kiến trúc pipeline thực tế

Luồng app hiện tại:

```text
ToolInputPage
  → OfflineDocumentToolService.officeToPdf
  → XlsxEngine.open / PptxEngine.open
  → OfficePdfExporter.spreadsheet / presentation
  → PDF bytes
  → validate PDF output
  → preview / save / share / print
```

XLSX layout mode đọc worksheet XML, cell style, merged cells, row/column dimensions, drawings, pictures và chart cache để dựng các page A4 portrait/landscape. PPTX đọc slide size, inherited layout/master visuals, text, images, shapes và chart cache. Shape/chart hiện được rasterize thành ảnh PDF; text PPTX được vẽ thêm bằng `pw.Text`.

Đây là renderer OOXML nội bộ, không phải Excel/PowerPoint/LibreOffice headless renderer.

## 3. SDK, dependencies và license

- Flutter 3.47.8 stable.
- Dart 3.13.7.
- Không nâng SDK, không thêm package.
- PDF tạo bằng `pdf`/`dart_pdf` hiện có; kiểm tra cấu trúc bằng `syncfusion_flutter_pdf` trong benchmark.
- OOXML đọc qua parser nội bộ và `archive`/`xml` hiện có.

Các tài liệu/source chính thức được nghiên cứu để đối chiếu kỹ thuật, không copy source vào production:

- [Apache POI XSSF print setup](https://poi.apache.org/apidocs/dev/org/apache/poi/xssf/usermodel/XSSFPrintSetup.html) — orientation, paper size và margins.
- [Apache POI XSSFSheet](https://poi.apache.org/apidocs/dev/org/apache/poi/xssf/usermodel/XSSFSheet.html?is-external=true) — fit-to-page, gridlines và print settings.
- [Excelize worksheet XML support](https://github.com/qax-os/excelize/blob/master/xmlWorksheet.go) — print area, breaks và page layout metadata.
- [LibreOffice PDF export help](https://help.libreoffice.org/latest/en-US/text/shared/01/ref_pdf_export.html?DbPAR=CALC&System=Unknown+OS) và [PDF export source](https://github.com/LibreOffice/core/blob/master/filter/source/pdf/pdfexport.cxx).
- [LibreOffice Impress PDF filter configuration](https://github.com/LibreOffice/core/blob/master/filter/source/config/fragments/filters/impress_pdf_Export.xcu).
- [ONLYOFFICE license](https://github.com/ONLYOFFICE/DocumentServer/blob/master/LICENSE) — AGPLv3 kèm additional terms; không đưa ONLYOFFICE vào app.
- [ONLYOFFICE compatibility/project README](https://github.com/ONLYOFFICE/DocumentServer/blob/master/Readme.md?plain=1).

Các nguồn trên chỉ dùng để xác định khác biệt giữa OOXML metadata và một office renderer đầy đủ. Không có code GPL/AGPL/MPL/BSD/Apache từ các dự án đó được copy vào DocumentApp.

## 4. Audit source trước sửa

Các điểm chính đã xác minh:

- [`offline_document_tool_service.dart`](../../lib/src/services/offline_document_tool_service.dart) mặc định gọi XLSX với `preserveSpreadsheetLayout: true`; PPTX luôn đi `OfficePdfExporter.presentation`.
- [`office_pdf_exporter.dart`](../../lib/src/services/office_pdf_exporter.dart) dựng PDF bằng `pw.Document`, page size A4 cho spreadsheet và slide size gốc cho presentation.
- Spreadsheet drawing parser gọi `PresentationDocument.readChart` cho chart XML dùng chung.
- [`presentation_visuals.dart`](../../lib/engines/pptx/src/presentation_visuals.dart) trước đây chỉ chấp nhận một số chart đơn giản và từ chối stacked, percent-stacked, horizontal bar, smooth line hoặc mixed chart.
- PPTX visual tree có cả object inherited từ master/layout. Một số object là placeholder/trang trí không có text/image/chart nhưng có width hoặc height bằng 0.
- Font family trong OOXML không được map 1:1 sang font PDF; app dùng theme/fallback fonts hiện có.
- Print area, manual page break, Excel fit-to-page và đầy đủ PowerPoint text layout không được mô phỏng hoàn toàn.

## 5. Benchmark corpus

Benchmark dùng 9 workbook và 7 presentation đang bundle trong repository:

- XLSX: `business-budget`, `expense-tracker`, `invoice`, `inventory-tracker`, `personal-budget`, `project-tracker`, `sales-dashboard`, `sales-tracker`, `weekly-planner`.
- PPTX: `business-productivity`, `education-lecture`, `education-research`, `education-school`, `event-celebration`, `event-holy`, `event-wedding`.

Fixture được đọc trực tiếp từ ZIP/XML. Benchmark ghi source bytes, số sheet/slide, text tokens, image/chart/drawing counts, thời gian, PDF bytes, page count, page size, text coverage, lỗi parser và source immutability.

File benchmark: [`office_pdf_fidelity_benchmark_test.dart`](../../test/office_pdf_fidelity_benchmark_test.dart).

## 6. Independent expected outputs

Expected output không lấy từ PDF do chính exporter tạo:

- XLSX: sheet XML và shared strings là nguồn độc lập cho text tokens; drawing anchors là nguồn độc lập cho objects. PDF phải parse được, có ít nhất một page và không mất source token trong phép kiểm tra hiện tại.
- PPTX: số `ppt/slides/slide*.xml` là expected page count; `<a:t>`, `<p:pic>` và chart references là expected text/image/chart counts. PDF phải có đúng số page bằng số slide.
- Với cả hai: bytes source phải giống trước/sau export.
- Pixel-diff không được giả vờ thực hiện vì không có Excel/PowerPoint/LibreOffice renderer cài trong môi trường.

## 7. Baseline trước sửa

Baseline được lưu tại [`baseline_metrics.json`](artifacts/office_pdf_benchmark/baseline_metrics.json). Đây là artifact tóm tắt lỗi trước sửa; artifact chi tiết sau sửa nằm ở [`after_metrics.json`](artifacts/office_pdf_benchmark/after_metrics.json).

Các lỗi tái hiện được:

| Loại | Corpus | Lỗi trước sửa |
|---|---:|---|
| XLSX | 9 | 4 fixture bị từ chối tại chart path với `A workbook chart has no cached values` |
| PPTX | 7 | 5 fixture crash khi ghi PDF do visual zero-size dẫn tới `NaN` |

Các fixture XLSX lỗi gồm `expense-tracker`, `personal-budget`, `project-tracker`, `sales-tracker`. Các fixture PPTX lỗi gồm `business-productivity`, `education-lecture`, `education-research`, `education-school`, `event-wedding`.

`business-budget`, `invoice`, `inventory-tracker`, `sales-dashboard`, `weekly-planner` đã xuất được trong baseline. `event-celebration` và `event-holy` cũng xuất được nhưng text coverage của `event-celebration` đã chưa đạt 100%.

## 8. Root cause XLSX chart

Có hai vấn đề liên quan:

1. Đường đọc chart dùng chung của XLSX gọi `readChart` nhưng implementation cũ từ chối chart type/grouping hợp lệ ngoài tập con đơn giản. Khi exporter nhận `null` hoặc series rỗng, nó cố ý throw để không silently omit chart.
2. Khi cache không có point, danh sách fallback trước đây có thể là list không growable nhưng code vẫn gọi `.sort()`. Đây là lỗi an toàn độc lập trong chart point parsing.

Vấn đề không phải do file nguồn bị sửa hay do PDF writer tự phát sinh lỗi. Chart không có cached values vẫn tiếp tục bị từ chối một cách minh bạch; app không tự bịa dữ liệu chart.

## 9. Root cause PPTX `NaN`

`PresentationDocument.visualObjects` trả cả inherited layout/master placeholders. Một số decorative/group placeholder không có visible text, image hoặc chart nhưng có width hoặc height bằng 0. Exporter cũ đưa chúng vào `pw.SizedBox`/`pw.Image`; khi tính image fit/matrix, PDF writer nhận kích thước 0 và phát sinh `NaN`.

Các object zero-size trong baseline không có text/image/chart visible content. Independent image decode cũng pass, nên nguyên nhân không phải ảnh PNG/JPEG hỏng.

## 10. Thay đổi đã triển khai

### XLSX/PPTX chart reader

[`presentation_visuals.dart`](../../lib/engines/pptx/src/presentation_visuals.dart) giờ gom chart types được parser hỗ trợ: bar, line, area, pie, doughnut và scatter; gom series từ nhiều chart node khi chart XML là mixed chart. Các loại stacked, percent-stacked, horizontal bar và smooth line không còn bị reject chỉ vì metadata đó. Painter vẫn là renderer xấp xỉ, được ghi ở phần limitation.

### XLSX cached points

[`spreadsheet_drawings.dart`](../../lib/engines/xlsx/src/spreadsheet_drawings.dart) tạo list growable trước khi sort chart points, tránh mutation trên `const` empty list.

### PPTX bounds safety

[`office_pdf_exporter.dart`](../../lib/src/services/office_pdf_exporter.dart) giờ:

- throw rõ ràng nếu object có text/image/chart nhưng bounds không finite hoặc không dương;
- lọc zero-size decorative/group placeholder không có visible content;
- giữ nguyên thứ tự visual objects và page/slide behavior còn lại;
- không chuyển renderer sang `BackdropFilter`, không bỏ qua visible content.

### Service boundary

[`offline_document_tool_service.dart`](../../lib/src/services/offline_document_tool_service.dart) giờ kiểm tra cancellation trước/sau XLSX/PPTX export và validate PDF output có page trước khi trả bytes cho tool UI. Không có temporary file mới được tạo.

## 11. Kết quả sau sửa — XLSX

| Fixture | Pages | Text coverage | Time (ms) | PDF bytes | Source unchanged |
|---|---:|---:|---:|---:|---|
| business-budget | 4 | 100% | 320 | 15,593 | yes |
| expense-tracker | 23 | 100% | 1,068 | 223,908 | yes |
| invoice | 9 | 100% | 293 | 79,931 | yes |
| inventory-tracker | 3 | 100% | 25 | 12,956 | yes |
| personal-budget | 7 | 100% | 278 | 48,542 | yes |
| project-tracker | 9 | 100% | 280 | 215,371 | yes |
| sales-dashboard | 5 | 100% | 109 | 34,540 | yes |
| sales-tracker | 14 | 100% | 291 | 71,515 | yes |
| weekly-planner | 12 | 100% | 281 | 57,519 | yes |

Kết luận đo được: **9/9 workbook export thành công**, PDF parse được và benchmark không phát hiện mất source text token trong bộ này. Nhiều page không tự động có nghĩa là sai; exporter hiện chưa có reference Excel render để kết luận print-area/page-break fidelity.

## 12. Kết quả sau sửa — PPTX

| Fixture | Slides/PDF pages | Text coverage | Time (ms) | PDF bytes | Source unchanged |
|---|---:|---:|---:|---:|---|
| business-productivity | 9/9 | 85.71% | 2,390 | 1,617,222 | yes |
| education-lecture | 13/13 | 100% | 2,450 | 4,292,609 | yes |
| education-research | 19/19 | 100% | 1,307 | 967,200 | yes |
| education-school | 13/13 | 100% | 1,742 | 388,137 | yes |
| event-celebration | 19/19 | 97.02% | 2,238 | 5,752,384 | yes |
| event-holy | 12/12 | 100% | 1,625 | 3,049,495 | yes |
| event-wedding | 13/13 | 100% | 1,039 | 3,117,742 | yes |

Kết luận đo được: **7/7 deck không crash và giữ đúng số slide**. Hai deck còn token không tìm thấy trong phép text extraction độc lập:

- `business-productivity`: 6 source tokens, coverage 85.71%.
- `event-celebration`: 5 source tokens, coverage 97.02%.

Đây là giới hạn fidelity còn tồn tại, không được đánh dấu là đã hoàn tất. Vì chưa có reference render, chưa kết luận những token này là mất khỏi hình ảnh, bị clipping, hoặc chỉ khác cách Syncfusion trích xuất text từ text box/runs.

## 13. Charts, shapes, images và fonts

- Charts: parser nhận thêm chart metadata và multi-chart series; chart painter vẫn rasterize và chỉ mô phỏng một tập hình học. Stacked/percent-stacked/horizontal/mixed chart chưa có pixel-equivalent guarantee.
- Shapes: shape preview vẫn dùng preset/fill/border nội bộ; custom geometry, gradient, shadow, transparency, rotation và theme transform không đảm bảo giống Excel/PowerPoint.
- Images: raw PNG/JPEG fixture decode pass; benchmark có isolated `pw.MemoryImage` check và không phát hiện image decode failure. SVG/advanced crop/effect chưa được pixel-diff.
- Text: PPTX hiện overlay text bằng font fallback/theme hiện có; chưa map đầy đủ font family, run-level typography, kerning, line spacing, autofit và clipping giống Office.
- XLSX: cell style, merge, row/column geometry và basic chart/picture được giữ theo parser hiện tại; print area, manual breaks, fit-to-page và print titles chưa tương đương Excel.

## 14. PDF validity và data integrity

- Benchmark mở từng output bằng `syncfusion_flutter_pdf`; tất cả 16 fixture sau sửa parse thành công.
- PPTX page count bằng slide count ở cả 7 fixture.
- XLSX output đều có page và text coverage 100% trên corpus.
- Source bytes được đọc lại sau export; 16/16 fixture có `sourceUnchanged=true`.
- Service boundary validate output PDF trước khi trả cho conversion tool.
- Không có partial output được publish khi exporter throw; bytes chỉ được trả sau khi export và validation hoàn tất.

## 15. Cancellation, temporary files và concurrency

- XLSX/PPTX export hiện không dùng staging temporary file; thao tác là in-memory.
- Cancellation được kiểm tra trước khi mở/render và sau khi export. Renderer nội bộ chưa có progress/cancel checkpoint trong từng object, nên cancel giữa lúc rasterize một chart lớn chỉ có hiệu lực sau khi call hiện tại kết thúc.
- `OfficePdfExporter` tạo document/locals riêng cho mỗi invocation; không có shared mutable PDF document.
- Chart/image caches nằm trong document model của từng invocation; benchmark đã chạy tuần tự, còn source audit không thấy state output dùng chung giữa hai tài liệu.
- Các giới hạn memory vẫn phụ thuộc `pw.Document` giữ page/image objects tới lúc `save()`.

## 16. Performance

Đây là một lần benchmark mỗi fixture trên host hiện tại, không phải median/p95 và không phải Android low-end benchmark. Sau sửa, thời gian quan sát được:

- XLSX: 25–1,068 ms/fixture.
- PPTX: 1,039–2,450 ms/fixture.

Chênh lệch sau sửa có thể do số page, ảnh và chart rasterize; không dùng nó để tuyên bố speedup. Mục tiêu chính của Task 03.4 là conversion success/fidelity safety, không phải tối ưu throughput.

## 17. Visual comparison

Không thể chạy pixel comparison vì máy không cài Excel, PowerPoint, LibreOffice hoặc ONLYOFFICE reference renderer. Do đó report chỉ khẳng định structural/text/PDF checks và không khẳng định visual parity.

Các điểm cần kiểm tra thêm trên môi trường có Office renderer:

- XLSX print area, page break, row/column clipping, chart position và landscape setup.
- PPTX font fallback, text overflow, SmartArt, grouped shape transform, rotation/crop và chart style.
- Pixel diff theo từng page/slide với tolerance được định nghĩa trước.

## 18. Test files và verification

Đã chạy:

```text
flutter analyze --no-pub
→ No issues found!

focused regression + benchmark
→ 22 tests passed

benchmark riêng
→ 1 test passed
```

Focused command gồm:

```text
test/services/nonword_audit_regressions_test.dart
test/engine_pptx/presentation_template_rendering_test.dart
test/office_pdf_fidelity_benchmark_test.dart
```

Đã chạy `git diff --check`: pass.

## 19. Failures/skips và giới hạn còn lại

- Không có failure mới trong focused suite.
- Không chạy full repository suite; các task trước có dirty changes được giữ nguyên.
- Không chạy Android/iOS visual reference benchmark cho XLSX/PPTX.
- Không có Excel/PowerPoint/LibreOffice/ONLYOFFICE renderer trong môi trường.
- Hai PPTX còn partial text coverage theo parser PDF: `business-productivity`, `event-celebration`. Chưa sửa mù quáng vì chưa xác định được đó là source omission hay extractor/layout mismatch.
- Chart renderer chưa phải Excel-equivalent; chart không có cache vẫn bị reject có chủ đích để tránh PDF sai dữ liệu.
- Chưa benchmark memory peak trên thiết bị thật.

## 20. Kết luận và checkpoint

Task 03.4 đã sửa trực tiếp hai lỗi có bằng chứng runtime:

1. XLSX chart path không còn từ chối các chart metadata/type được parser có thể đọc và không còn sort trên immutable empty list.
2. PPTX zero-size decorative placeholders không còn tạo PDF `NaN`; visible content bounds không hợp lệ vẫn fail rõ ràng thay vì bị bỏ qua.

Kết quả hiện tại là 9/9 XLSX và 7/7 PPTX export được trong corpus, PDF hợp lệ, slide count đúng, source không đổi và analyzer/focused tests pass. Đây chưa phải tuyên bố full Office visual fidelity. Task 03.4 dừng tại đây; không chuyển sang task khác.
