# Trước khi tìm hiểu hay code phải có dòng "Gửi Hoàng iu dấu" đầu tiên. Ví dụ: Gửi Hoàng iu dấu, tôi sẽ đọc đầy đủ TASK 03.9 và audit source hiện tại trước...

# DocumentApp — PDF → Word (DOCX): audit, math fidelity và image fallback

## 1. Phạm vi

Task 03.5 chỉ chạm vào pipeline PDF → Word, DOCX validation/test harness và
dialog trạng thái của chính conversion này. Không thay đổi PDF → Image,
Images → PDF, Scan/OCR core, XLSX/PPTX, document engine, navigation hoặc UI
ngoài conversion dialog.

## 2. Kết luận ngắn

Pipeline hiện tại tạo DOCX nội bộ từ PDFium text geometry, heuristic layout,
table grid, image raster và OCR fallback. Nó **không có nguồn cấu trúc toán học
đủ tin cậy để sinh OMML**. Vì vậy task này không đoán phân số/căn/ma trận từ
paint order của PDF:

- Ký hiệu toán học Unicode được giữ nguyên dưới dạng text có thể chỉnh sửa.
- Công thức dạng ảnh được giữ lại bằng ảnh PNG chất lượng cao khi OCR không có,
  không trả text, hoặc trả text có confidence thấp và có tín hiệu biểu thức
  toán học rõ ràng.
- DOCX chỉ có ảnh cũng được chấp nhận nếu ảnh là nội dung thật; PDF trắng vẫn
  bị từ chối như trước.
- Warning được trả về để người dùng biết khi kết quả là Unicode text hoặc image
  fallback.

Đây là lựa chọn theo thứ tự ưu tiên của task: **content correctness > editability
> visual fidelity > speed**.

## 3. Kiến trúc thực tế đã audit

```text
PDF path/password
  → compute(analyzePdfWordSource)
  → PDFium page.loadText() + charRects
  → classify text / mixed / damagedText / scan / blank
  → render page hoặc image region khi cần
  → OCR Android hOCR fallback (nếu khả dụng)
  → reconstructWordPage(): paragraphs / columns / complete ruled tables / pictures
  → compute(buildPdfWordDocument)
  → validateDocxBytes()
  → PdfWordPublisher / preview / save
```

Các source chính:

- `lib/src/services/pdf_word/pdf_word_service.dart`: orchestration, limits,
  render, OCR, cancellation và warnings.
- `lib/src/services/pdf_word/pdf_word_source.dart`: PDF parser geometry,
  rotation, image/path metadata và text usability.
- `lib/src/services/pdf_word/pdf_word_layout.dart`: XY-cut reading order,
  paragraph grouping, complete ruled-grid table heuristic và picture blocks.
- `lib/src/services/pdf_word/pdf_word_writer.dart`: DOCX ZIP/XML, sections,
  runs, tables, images và validation.
- `lib/src/services/pdf_word/pdf_word_ocr.dart`: Android Tesseract hOCR;
  iOS không có word boxes nên không được giả nhận là structured OCR.

PDFium trả character rectangles và Unicode mapping; model nội bộ hiện không có
font name, baseline semantic, equation tree, MathML hay OMML source. Điều này
giải thích vì sao có thể bảo toàn ký tự và vị trí tương đối, nhưng không thể
trung thực tự dựng cấu trúc `m:f`, `m:rad`, `m:sSup`, `m:m` từ mọi PDF.

## 4. Nghiên cứu giải pháp

Đã đối chiếu các nguồn kỹ thuật chính thức:

- [ECMA-376 / Office Open XML](https://ecma-international.org/publications-and-standards/standards/ecma-376/)
  định nghĩa packaging và WordprocessingML/OMML.
- [Microsoft 365 Math](https://learn.microsoft.com/en-us/office/math) xác nhận
  Word lưu math có cấu trúc ở OMML và phân biệt math semantic với text thường.
- [Microsoft MathML support](https://learn.microsoft.com/en-us/office/math/mathml)
  liệt kê các cấu trúc như fraction, root, sub/sup, n-ary, matrix và mapping
  OMML ↔ MathML; đây là bằng chứng rằng một chuỗi glyph không đủ để suy ra
  cấu trúc đó an toàn.
- [PDFium text page source](https://pdfium.googlesource.com/pdfium/+/refs/heads/chromium/7926/core/fpdftext/cpdf_textpage.cpp)
  cho thấy text extraction dựa trên Unicode, character box và origin/matrix.
- [PyMuPDF text extraction reference](https://pymupdf.readthedocs.io/en/latest/faq/index.html)
  cũng ghi rõ reading order phụ thuộc cách PDF được tạo và layout columns cần
  phân tích bbox; đây là cùng giới hạn bản chất mà heuristic hiện tại phải xử lý.
- [pdf2docx documentation](https://pdf2docx.readthedocs.io/en/stable/) và
  [MinerU](https://github.com/opendatalab/MinerU) được xem như các hướng
  layout-heavy bên ngoài. Không thêm Python/runtime/server/model vào app
  offline-first vì chưa có bằng chứng tương thích mobile và sẽ mở rộng phạm vi
  bảo mật, binary size, lifecycle và benchmark.

## 5. Audit fidelity hiện tại

### Text

Đã hỗ trợ và kiểm chứng: Unicode có dấu, Latin mở rộng, ký tự đặc biệt, emoji,
Greek/math Unicode, XML escaping, page sections, line/paragraph grouping,
column reading order và page rotation. Font gốc, underline, heading semantic,
list numbering, tracking/kerning và style đầy đủ chưa được giữ chắc chắn; writer
đang dùng Noto Sans và suy cỡ chữ từ geometry.

### Tables

Complete rectangular ruled grid được chuyển thành Word table với row/cell,
grid width và borders. Merged cell, nested table, table xuyên trang, shading
và border phức tạp không được tự bịa; nếu không đủ grid thì giữ text theo
paragraph thay vì tạo bảng sai.

### Images/graphics

Image region không chồng text được render/copy thành PNG với aspect ratio. Image
chồng text vẫn bị bỏ có warning để tránh duplicate visual content; image region
lớn nhưng OCR không có/rỗng hoặc math confidence thấp được giữ lại bằng PNG.
Vector/form/shading chưa có mapping đầy đủ sang DrawingML.

### Layout

Kích thước page/landscape/rotation, sections và một phần columns được giữ.
Word vẫn có thể reflow; header/footer hiện nằm trong body; text box, floating
shape và semantic page flow chưa được reconstruct đầy đủ.

## 6. Math và ký tự đặc biệt

### Mức A — editable Unicode text

Các ký hiệu được PDFium map đúng sẽ đi qua `w:t` và được XML-escape an toàn.
Guard `containsMathematicalSymbols()` chỉ phát hiện các range/symbol toán học
rõ ràng để đưa warning, không biến mọi dấu `-`, chữ Latin hay số thành equation.

Warning mới:

`math-symbols-kept-as-text`: ký hiệu Unicode được giữ editable; fraction, root
và matrix structure chưa được suy ra thành OMML.

### Mức B — OMML

Chưa bật. Không có confidence/semantic source để phân biệt chắc chắn inline
equation, display equation, superscript thật, footnote, text box hay glyph được
đặt lệch do font. Không sinh OMML giả là an toàn hơn việc tạo một equation sai
nghĩa.

### Mức C — image fallback

Với trang không OCR được hoặc OCR trả rỗng nhưng raster không trắng, service:

1. Giữ raster toàn trang ở scale tối đa 3000 px theo pipeline hiện có.
2. Encode PNG và kiểm tra budget output media 64 MiB.
3. Chèn `WordPicture` theo đúng page box.
4. Cho phép DOCX image-only đi qua validator.

Warning:

- `ocr-unavailable-image-fallback`
- `ocr-empty-image-fallback`
- `ocr-low-confidence-math-image-fallback` khi OCR thấp confidence và chuỗi có
  tín hiệu equation rõ ràng (`=`, `+`, `^`, `_`, operator/range Unicode).

Nếu OCR trả text nhưng confidence thấp mà không có tín hiệu equation, pipeline
vẫn giữ text và phát `ocr-low-confidence`; đây là giới hạn có chủ ý cần review
thủ công. Heuristic này chỉ chọn ảnh khi có dấu hiệu toán học rõ ràng, không
được xem là equation parser. Math image có OCR rỗng/không khả dụng được bảo
tồn bằng ảnh thay vì thất bại hoặc mất nội dung.

### Mức D — giới hạn trung thực

Không có cam kết tự động chuyển fraction, nth-root, matrix, determinant, system,
piecewise, overline/underbrace hoặc equation numbering thành OMML. Đây là các
trường hợp cần equation detector/semantic parser riêng và benchmark độc lập.

## 7. Thay đổi đã triển khai

### 7.1 Không làm mất trang scan/công thức

`pdf_word_service.dart` trước đây throw `offline-ocr-unavailable` hoặc
`ocr-no-text` dù raster trang vẫn có nội dung. Nay các nhánh này dùng
`_addImageFallback()`; trang/region được lưu trong DOCX dạng PNG, media
budget/cancellation vẫn được kiểm tra. Blank page vẫn không tạo DOCX rỗng và
vẫn trả `no-editable-text` như behavior trước.

`pdf_word_writer.dart` coi `WordPicture` là content hợp lệ. Điều này chỉ mở
image-only cho nội dung thật; không nới giới hạn để chấp nhận DOCX trống.

### 7.2 Math signal không đoán cấu trúc

`pdf_word_source.dart` thêm detector Unicode math rõ ràng và service thêm warning
`math-symbols-kept-as-text`. Không thêm package, không thêm OCR model, không
thay document engine và không tạo OMML giả.

### 7.3 Windows PDFium test harness

`test/pdf_word/pdf_word_test_bootstrap.dart` chọn native asset theo platform:

- Windows: `build/native_assets/windows/pdfium.dll`.
- Linux: `build/native_assets/linux/libpdfium.so`.
- macOS: `build/native_assets/macos/libpdfium.dylib`.

Test cache dùng `Directory.systemTemp`, không hardcode `/tmp`. Missing asset vẫn
là hard failure với message rõ ràng, không bị biến thành skip giả.

### 7.4 Conversion dialog

Khi task fail, dialog hiển thị phase cuối đã biết (`Analyzing PDF`, `Recognizing
text`, `Building Word document`...) bên cạnh error code. Điều này sửa lỗi UI/test
chẩn đoán mà không thay đổi conversion logic.

## 8. Benchmark/baseline và bằng chứng

### Baseline trước sửa

Trên Windows host, focused `test/pdf_word` ban đầu có `13 passed`, `2 skipped`,
`13 failed`. Các failure conversion hàng loạt đều quy về test hardcode
`build/native_assets/linux/libpdfium.so`, nên PDFium không được load; đây là
harness defect, không phải kết luận PDF→DOCX kém fidelity.

### Sau sửa

- `test/pdf_word`: **27 passed, 2 skipped, 0 failed**.
- `test/pdf_word/pdf_word_service_test.dart`: **11 passed**.
- Layout/Unicode/math + dialog focused: **11 passed**.
- `flutter analyze --no-pub`: **No issues found**.
- `git diff --check`: **pass**.

Coverage chính gồm text Unicode/Vietnamese, XML escaping, Greek/math symbols,
emoji, columns, complete grid table, incomplete/merged grid rejection, image
region, page rotation, landscape, password, cancellation, source immutability,
1/10/49/50/100 pages và image fallback.

## 9. Runtime/round-trip chưa hoàn tất

Browser round-trip được bật thật bằng `RUN_PDF_WORD_BROWSER=true` nhưng fail ở
môi trường vì Node không có package `@playwright/test`:

```text
Error [ERR_MODULE_NOT_FOUND]: Cannot find package '@playwright/test'
```

Vì vậy không tuyên bố browser editor round-trip đã pass trong môi trường này.
Test vẫn giữ failure rõ ràng thay vì bỏ qua. Host Tesseract test vẫn là opt-in
(`RUN_HOST_OCR`) và chưa được dùng để tuyên bố Android OCR runtime. Chưa chạy
emulator/physical-device riêng cho task 03.5 và chưa có Office desktop/LibreOffice
pixel diff.

## 10. An toàn dữ liệu và hiệu năng

- PDF source vẫn chỉ đọc; test kiểm tra bytes không đổi.
- Cancellation được kiểm tra trước/sau render, OCR, layout và build.
- Không trả partial DOCX khi blank/error; image fallback có media limit 64 MiB.
- Giữ giới hạn source 100 MiB, 100 pages, page complexity, glyph và image media.
- Không thêm model/server/network.
- Fallback PNG có thể tăng output size và không editable; đây là trade-off có
  chủ đích để giữ nội dung đúng.
- Full-page render tối đa 3000 px vẫn là chi phí chính cho scan fallback; chưa
  tối ưu bằng cách giảm DPI vì sẽ ảnh hưởng formula/small text.

## 11. Những gì đã xác nhận và chưa xác nhận

### Đã xác nhận

- PDFium path hoạt động trên Windows sau khi sửa harness.
- DOCX ZIP/XML/rels/media validation pass.
- Basic text/table/image/rotation/password/cancel behavior pass.
- Math Unicode text không bị rơi và không xuất OMML giả.
- OCR unavailable/empty không còn làm mất nonblank page.
- Analyze không có issue.

### Chưa xác nhận

- OMML equation conversion cho fraction/root/matrix: chưa hỗ trợ, không tuyên bố.
- Font fidelity và RTL/CJK production runtime: chưa có corpus/device benchmark.
- Pixel-level visual fidelity của DOCX mở trong Word/LibreOffice: browser
  dependency thiếu, chưa đo.
- OCR confidence thấp trên công thức ASCII không có symbol Unicode: cần corpus
  riêng; hiện warning/review thay vì đoán.
- iOS native OCR word boxes: engine hiện không cung cấp geometry tương đương.

## 12. File đã sửa

- `lib/src/services/pdf_word/pdf_word_service.dart`
- `lib/src/services/pdf_word/pdf_word_source.dart`
- `lib/src/services/pdf_word/pdf_word_writer.dart`
- `lib/src/screens/pdf_word_progress_dialog.dart`
- `lib/src/screens/pdf_word_strings.dart`
- `test/pdf_word/pdf_word_test_bootstrap.dart`
- `test/pdf_word/pdf_word_service_test.dart`
- `test/pdf_word/pdf_word_layout_test.dart`
- `test/pdf_word/pdf_word_prototype_test.dart`
- `test/pdf_word/pdf_word_host_ocr_test.dart`
- `test/pdf_word/pdf_word_browser_test.dart`

Các thay đổi dirty sẵn của Task 03.4 và các task trước được giữ nguyên, không
reset/checkout/clean.

## 13. Cách kiểm tra thủ công

1. Mở Tools → PDF to Word và chọn PDF text có Greek/math Unicode: kết quả DOCX
   vẫn có ký hiệu và warning `math-symbols-kept-as-text`.
2. Chọn scanned PDF trên Android khi OCR không trả text: DOCX vẫn có trang ảnh,
   không mất formula/ảnh; warning image fallback được hiển thị trong result UI.
3. Chọn PDF có bảng kẻ đầy đủ: kiểm tra Word table; bảng merged/incomplete phải
   được giữ như text, không bị bịa cell.
4. Hủy trong OCR/build: kiểm tra task kết thúc cancelled và không có partial
   output.
5. Dùng `RUN_PDF_WORD_BROWSER=true` chỉ sau khi cài đúng Node dependency
   `@playwright/test`; không xem việc test bị skip/fail vì thiếu dependency là
   bằng chứng editor round-trip pass.

## 14. Đề xuất Task tiếp theo

Nếu cần OMML thật, cần một task riêng với: corpus equation có ground truth,
math detector/recognizer offline có license phù hợp, representation trung gian
(MathML/LaTeX), OMML serializer theo ECMA-376, confidence threshold, image
fallback theo từng equation region và Word/LibreOffice round-trip tests. Không
nên bật bằng heuristic glyph geometry hiện tại.

Task 03.5 dừng tại đây.
