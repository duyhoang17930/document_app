# Task 05.2 — Print Data Integrity & Output Synchronization

**Kết luận tổng thể: PARTIAL.** Hai lỗi đã được sửa theo reproduction đã kiểm tra. FA-05 có kiểm chứng raster độc lập cho image-stamp signature ở trang thường và trang xoay 90°. Một số subtype/layout và các luồng OS/native chưa được kiểm chứng nên không đánh dấu toàn task là DONE.

## Tóm tắt

- **FA-05:** Print preparation trước đây dùng page template/content nhưng bỏ annotation appearance stream. Nay tạo bản PDF tạm riêng cho print, flatten appearance của annotation được phép in vào page content, giữ vector/text và kiểm tra lại annotation còn sót trước khi tiếp tục.
- **FA-06:** Result screen trước đây giữ draft bytes sau khi file được lưu và sửa. Nay resolve theo repository ID hiện tại, đọc qua `FileService`, cập nhật preview khi repository đổi và resolve lại ngay trước Open/Print/Share.
- Không đổi document engine, storage architecture, UI print sheet hay native printer picker. Không thêm dependency.

## FA-05 — Signature/annotation bị mất khi Print

### Root cause và cách sửa

`buildWordPrintPdf` trong `lib/src/services/word_print_settings.dart` lấy `createTemplate()` của từng page. Template này chứa page content/resources nhưng không chứa annotation appearance stream (`/AP /N`), vì vậy stamp chữ ký nhìn thấy trên PDF nguồn biến mất khỏi PDF được gửi tới printer.

Trước khi tạo template, pipeline hiện tại:

1. Chọn page indexes theo page range, N-up/booklet và layout settings.
2. Mở bản copy bằng `pdf_document`, giữ lại annotation có Print flag và không Hidden.
3. Gỡ Print/Hidden annotations và Popup khỏi bản print. Với annotation có `NoView` nhưng có Print flag, xóa `NoView` trên bản copy để nó được flatten.
4. Gọi `flattenAnnotations` cho các trang được chọn. Appearance stream được vẽ vào page content; không rasterize toàn trang.
5. Mở lại bản đã flatten và kiểm tra. Nếu còn annotation visible/printable chưa flatten được, ném lỗi thay vì phát hành PDF thiếu nội dung.
6. Dùng Syncfusion template/layout hiện có, kiểm tra lại page count và so sánh source bytes trước/sau.

PDF nguồn không bị sửa. Nội dung text/vector gốc vẫn nằm trong template. Các chế độ range, copies, N-up, booklet, scale và border tiếp tục dùng cùng pipeline.

### Rotation và render evidence

PDFium trên Android đã cho thấy nhánh `/Rotate=90` cần chiều transform phù hợp với rotation trong PDF. Sau khi sửa, pixel measurement của stamp khớp với phép chiếu dự kiến trong dung sai raster 3 px.

| Trường hợp | PDFium bounds (px) | Bounds dự kiến (px) |
|---|---:|---:|
| Trang thường | left 72, top 291, 101×51 | Khớp trong 1.5 px |
| Trang xoay 90° | left 355, top 261, 36×72 | left 353.33, top 261.22, 35.34×70.63 |

Ảnh nguồn do PDFium raster không vẽ annotation; PDF chuẩn bị in có chữ ký đỏ đúng vị trí. Đây là reproduction trực quan của lỗi đã audit.

- [PDF nguồn raster](artifacts/task_05_2/signed-source.png)
- [PDF sau print preparation](artifacts/task_05_2/signed-prepared.png)
- [PDF sau print preparation, trang xoay 90°](artifacts/task_05_2/signed-rotated-prepared.png)
- [Pixel metrics](artifacts/task_05_2/print-pixel-metrics.json)

### Phạm vi annotation đã kiểm tra

| Loại/trạng thái | Kết quả |
|---|---|
| Image Stamp dùng làm chữ ký | **PASS** — appearance và vị trí xác nhận bằng PDFium Android |
| App-authored Ink, Highlight, FreeText, Text Stamp | **PASS cấu trúc host** — fixture có normal appearance và annotation được flatten; chưa có pixel-region assertion độc lập cho từng loại |
| Annotation không có Print flag | **PASS** — bị loại khỏi bản in |
| Printable `NoView` | **PASS cấu trúc host** — bỏ `NoView` trên copy rồi flatten |
| Annotation printable nhưng thiếu appearance/không flatten được | Có guard để print preparation báo lỗi; chưa có fixture malformed riêng |
| Popup | Bị loại khỏi bản print |
| Widget/form appearances, links, shapes, redaction và subtype từ PDF bên ngoài | **NOT TESTED** đầy đủ |
| N-up/booklet/range/flip với pixel-position của chữ ký | **NOT TESTED** độc lập; host tests xác nhận page count/text/layout dimensions, không raster signature ở từng layout |
| CropBox/mixed page sizes | **NOT TESTED** bằng fixture pixel riêng |

Image signature của app là appearance annotation, không phải chữ ký số mật mã. Việc flatten/rewrite có thể làm mất hiệu lực chữ ký số PDF hiện hữu; task này không xác minh chữ ký số.

## FA-06 — Print/Share/Preview dùng output cũ

### Root cause và policy nguồn dữ liệu

Sau Save, `_savedItems` giữ `FileItem`, nhưng preview/action vẫn đọc `ToolOutputPart` immutable từ draft. Vì vậy editor có thể lưu phiên bản mới trong library trong khi Result screen vẫn gửi bytes ban đầu.

Policy hiện tại:

- **Chưa Save:** Preview/Print/Share tiếp tục dùng output draft hiện hành.
- **Đã Save:** stable repository ID là identity; tên/vị trí/bytes hiện tại lấy từ `findById` rồi đọc bằng `FileService.read` (SandboxFileService kiểm tra path). Không mở file trực tiếp theo một path cũ.
- **Quay lại từ Editor hoặc repository báo thay đổi:** refresh selected output; generation counter ngăn async request cũ ghi đè lựa chọn mới.
- **Rename:** resolve cùng ID về metadata/location mới.
- **Delete/missing file:** resolver trả lỗi; Preview báo lỗi và Print/Share không fallback về draft bytes.
- **Open/Print/Share:** resolve lại ngay trước action để không dựa vào bản bytes được cache trong state.
- **Nhiều output parts:** resolver dùng selected index tương ứng trong draft và saved items; selector vẫn giữ nguyên. Kịch bản nhiều part sau edit/rename chưa có regression riêng.

### Regression thực hiện

Widget regression mô phỏng Save → Open editor → sửa bytes → đổi tên cùng ID → Back, sau đó:

- PDF Preview đọc text marker phiên bản mới, không còn marker bản cũ.
- Print và Share callbacks nhận bytes mới và tên mới; test parse PDF để so semantic content, không chỉ kiểm tra callback được gọi.
- Sau Delete, Print không nhận draft bytes thay thế.

Thêm test resolver với `SandboxFileService` và Drift memory repository: ghi nội dung mới, rename qua transaction commit, resolve theo ID cũ ra path/bytes hiện tại, rồi xóa file và xác nhận `NotFoundFailure`.

Các test này dùng editor route stub và callback injection; chưa chạy thao tác sửa/lưu bằng editor thật trên emulator. Save As và multi-output sau edit chưa được kiểm thử end-to-end.

## Print entry points và hệ thống in

Đã rà các entry points liên quan: PDF viewer/file action, Word editor, non-Word editor, Tool Input, Tool Output Preview và Conversion Result. Các flow người dùng này gọi `WordPrintSheet`/`WordPrintService`, nên đều dùng chung `buildWordPrintPdf` khi chuẩn bị layout. Hàm `printPdfBytes` còn được dùng bởi blank-PDF export service, nhận PDF vừa tạo chứ không phải luồng in PDF đã annotate.

Integration test gọi `Printing.raster` (PDFium Android), không mở Android system print sheet/preview và không gửi tới printer. iOS runtime/native print chưa chạy. Không có benchmark latency hoặc peak memory trong task này.

## Safety và compatibility

- Source bytes được giữ nguyên trong test và được so sánh trước/sau print preparation.
- Print PDF là output mới trong memory; bước lỗi không trả partial PDF.
- Output phải mở lại được và page count khớp layout/copies.
- Saved output đọc qua `FileService`; không bypass sandbox bằng `File(path)`.
- Task 05.1 file safety/storage contract tests chạy cùng regression suite. Một Windows-inapplicable symlink test bị skip theo điều kiện sẵn có của suite.
- Rapid double Print, back trong lúc prepare, concurrent Print/Share và lỗi native print service **NOT TESTED**.

## Verification

| Kiểm tra | Kết quả |
|---|---|
| `flutter analyze --no-pub` | **PASS — No issues found** |
| Focused PDF/print/output-sync + Task 05.1 safety/contract tests | **56 passed, 1 skipped** (skip do `Platform.isWindows`) |
| Android Profile integration, emulator `emulator-5554`, PDFium raster 72 DPI | **PASS** — signature trang thường và trang xoay 90° |
| Source bytes/text/page count và annotation flags | **PASS** theo host assertions |
| `git diff --check` | **PASS**; Git có cảnh báo line-ending `LF → CRLF` cho một số file dirty có trước task |
| Android system Print UI / actual printer | **NOT TESTED** |
| iOS runtime/native print | **NOT TESTED** |

## Files thuộc Task 05.2

- `lib/src/services/word_print_settings.dart`
- `lib/src/services/tool_output_store.dart`
- `lib/src/screens/tool_output_preview_page.dart`
- `test/word_ui/word_print_settings_test.dart`
- `test/report_ui_regressions_test.dart`
- `test/services/tool_output_store_test.dart`
- `integration_test/print_annotation_android_test.dart`
- `integration_test/driver.dart`
- `docs/reports/artifacts/task_05_2/*`

Worktree đã có dirty changes từ Task 05.1 và các task trước; chúng được giữ nguyên. Không sửa storage architecture, các finding khác, hay thực hiện Task 05.3.

## Trạng thái acceptance

- **Đạt cho reproduction đã xác minh:** FA-05 image-stamp default + xoay 90°; source unchanged; text/page count còn; FA-06 single saved PDF edit/save/rename/back rồi preview/print/share; delete không fallback.
- **Chưa đủ bằng chứng để DONE toàn task:** pixel fidelity cho CropBox, N-up/booklet/range/mixed page sizes; pixel render cho mọi annotation subtype; multi-output/Save As; editor thật; Android system Print UI/printer; iOS/native print; race/concurrent/cancel scenarios.

Vì vậy report đánh dấu **PARTIAL**, không tuyên bố đã vượt qua các gate chưa chạy.
