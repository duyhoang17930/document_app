# Cải tiến lưu DOCX: binary transport và một package làm việc

**Cập nhật sau lượt kiểm thử này:** đã tái hiện và sửa lỗi preservation TOC trên DOCX 49 trang lấy từ app. Xem [báo cáo sửa preservation](docx-preservation-fix.md) cho nguyên nhân, kết quả và APK mới nhất; số đo bên dưới là của lượt cải tiến lưu trước đó.

Ngày thực hiện: 19/10/2026. Baseline source `f99d32b`, SuperDoc **1.47.2**. Đã đọc [báo cáo điều tra](docx-save-flow-analysis.md), kiểm tra source/bundle và triển khai các thay đổi dưới đây. Không nâng dependency hoặc tăng giới hạn ZIP. 100 trang là mục tiêu kiểm thử, không phải điều kiện chặn tài liệu lớn hơn.

## 1. Kết luận có bằng chứng và điều còn chưa biết

**Đã xác nhận từ code và regression test:** lỗi export của SuperDoc phát sự kiện `exception`, trong khi hàm export cấp trên có thể trả Blob của file gốc. Lớp tích hợp đã từ chối Blob fallback khi có exception, nhưng cùng sự kiện đó còn đi qua `fail()` dành cho lỗi mở tài liệu, gửi `error` và làm surface che WebView đang sửa. Đã tách tình huống export khỏi lỗi mở: thất bại export vẫn trả lỗi Save, giữ model/focus để sửa và thử lại. `export-failure.spec.js` cố ý làm converter thất bại, xác nhận không có `exportDone`/lỗi mở, nội dung chưa lưu còn nguyên và retry thành công.

**Đã xác nhận từ code:** đường Android/iOS cũ giữ các chuỗi base64 rồi `join` và decode một payload lớn trên UI isolate. Đường ứng dụng hiện tại dùng binary POST tới loopback server, staging theo stream và kiểm checksum; không truyền DOCX base64 qua WordBridge. Worker nhận đường dẫn candidate và baseline riêng, không nhận toàn bộ bytes upload trên UI isolate. Baseline được ghi một lần theo phiên; bản sao riêng của controller được giải phóng sau khi staging thành công.

**Đã xác nhận từ code:** các helper trước đây mở/nén lại package nhiều lần. Worker mới giữ một package làm việc để preserve, đặt tracking preference, cập nhật drawing/sources và stamp rồi nén **một lần**. CRC/XML đầu vào và validation đầy đủ ứng viên cuối vẫn có; file staging cuối trước rename cũng được validate như trước.

**Đã xác nhận khi chạy:** fixture dài đến 100 trang đã đi qua Chromium và `OfflineWordServer` Dart thật, được sửa đầu/giữa/cuối, lưu hai lần, mở lại, Save As và draft. Có ca 100 ảnh PNG riêng biệt, đầu vào khoảng 14,8 MB. Số trang được lấy từ layout SuperDoc, không lấy từ `docProps/app.xml`. Chi tiết lượt cuối và artifact đo ở mục 5.

**Chưa xác nhận:** không có DOCX/trace gây lỗi trên 20 trang ban đầu, nên chưa chứng minh nguyên nhân gốc của sự cố đó. Không có thiết bị Android kết nối (`adb devices -l` trả danh sách rỗng sau khi chạy ngoài sandbox). Chromium/Linux và APK build không chứng minh PSS, UI responsiveness hoặc thời gian Save trên Android thật. Các thay đổi xử lý những điểm yếu có bằng chứng; không bảo đảm mọi DOCX 100 trang.

## 2. Kiến trúc trước và sau

```mermaid
flowchart LR
  subgraph Before[Trước: mobile]
    O[Model SuperDoc] --> B[Blob và buffer đủ DOCX]
    B --> S[Binary string, base64, list chunks, join]
    S --> UI[Decode trên Dart UI isolate]
    UI --> P[Preserve ZIP]
    P --> T[Tracking ZIP]
    T --> D[Prepare drawing ZIP rồi encode drawing ZIP]
    D --> M[Sources và stamp ZIP]
    M --> W[Validate staging, backup, rename]
  end
  subgraph After[Sau: mobile]
    N[Model SuperDoc: snapshot boundary] --> NB[Blob đủ DOCX và SHA-256]
    NB --> HTTP[Binary POST cùng origin và token phiên]
    HTTP --> F[Đọc stream, await ghi file, flush]
    F --> H[Worker kiểm length và SHA-256]
    H --> E[Bridge gửi receipt, revision và settled]
    E --> Worker[Worker đọc candidate và baseline theo path]
    Worker --> Package[CRC/XML, preserve, tracking, drawing, sources, stamp]
    Package --> ZIP[Một ZIP encode và validation đầy đủ]
    ZIP --> Commit[Conflict hash, validate staging, backup, rename]
    Commit --> Saved[Mark đúng revision đã commit]
  end
```

**Chỉ phía nhận HTTP được stream xuống file.** SuperDoc vẫn tạo đủ Blob; WebCrypto SHA-256 cần một ArrayBuffer tạm thời đầy đủ. Sau đó `fetch` gửi Blob trực tiếp; không còn tạo binary/base64 string cho payload native. Worker vẫn mở package đầy đủ trong RAM, tạo ZIP cuối đầy đủ và trả bytes cuối về Dart để dùng chung Save/Save As/draft/PDF. Không gọi toàn bộ pipeline là streaming và chưa chuyển mọi API sang file-to-file.

Receiver ràng buộc đường dẫn token ngẫu nhiên của server, session capability riêng, export ID đang đăng ký và `Origin` đúng server. Mỗi request chỉ được nhận một lần; request chưa đăng ký, trùng, khác session/origin hoặc sai method bị từ chối. Khai báo `Content-Length`, `X-Word-Bytes` và SHA-256 phải hợp lệ; độ dài thực tế không được vượt khai báo. Giới hạn upload 250 MiB là bảo vệ bytes, không phải số trang; các giới hạn giải nén 50 MiB/part, 250 MiB tổng và 20.000 entry giữ nguyên.

Receiver `await` từng lần `RandomAccessFile.writeFrom` trước khi đọc tiếp, không gom body bằng `fold`/`join` hoặc để `IOSink.add` tích lũy toàn ZIP. Hash file staging chạy trong worker. Candidate chỉ được công nhận sau length/checksum/flush; JSON receipt và `exportDone` phải khớp ID, session, bytes và checksum. Dispose/timeout/error dọn candidate; close dọn baseline. Không nhận đường dẫn file do JavaScript gửi lên.

Các host/test cũ gọi JS không cấp capability vẫn có nhánh tương thích base64; đây **không phải đường Flutter WebView đang dùng**. Nhánh Dart tương thích không còn `_chunks.join()`: decode chunk giới hạn kích thước bằng `compute`, giới hạn hàng chờ và tổng bytes. Nó không được quảng cáo là protocol upload mới có integrity; production không nhận `exportChunk` khi đã gắn binary transport. Một số test browser cũ tiếp tục dùng nhánh này để giữ regression hiện có, còn ma trận binary dùng server Dart thật riêng.

## 3. Tính đúng đắn, vòng đời và autosave

### Snapshot và dirty

JS gửi boundary tại lúc chốt revision và chuẩn bị JSON, sau khi composition kết thúc. Các thông báo `changed` trước đó được Dart nhận trước boundary. Flutter chốt coordinator revision, ink, drawing sources và stamp ngay tại callback boundary; preview được tạo từ ink đã chốt. Không lấy stamp/ink sớm trước khi JS phải chờ IME. Desktop copy package parts trước await rồi dùng cùng bộ metadata đã chốt. Preview không đổi được cache theo chuỗi snapshot ink, không tái raster khi chỉ sửa chữ.

JS revision, coordinator revision và OOXML `w:ins/w:del` là các khái niệm riêng. Save chỉ mark text revision và ink của snapshot đã commit. Nếu gõ/vẽ thêm trong lúc export/nén/ghi, thay đổi mới vẫn dirty; không lấy revision cuối tác vụ để đánh dấu toàn bộ là đã lưu. Không tự Accept/Reject hoặc xóa comment/drawing để làm nhẹ tài liệu.

### Deadline và cleanup

- Một controller chỉ có một export/processing pipeline. Sau timeout, khóa xử lý Dart được dọn, nhưng trạng thái JS còn đang export vẫn được giữ riêng. `isExporting` bao gồm cả trạng thái đang chờ JS kết thúc.
- Chỉ `exportSettled` đúng ID/session hoặc trả lời status xác nhận JS đã idle mới giải phóng trạng thái JS. Retry trong lúc đó trả phase `export-settling` và probe status; không force-unlock, không reload editor. Review mutation cũng bị chặn khi JS cũ còn chạy.
- Không await platform execution future như bằng chứng export hoàn tất: kết quả protocol có deadline riêng. Một `runJavaScript` future không kết thúc không thể giữ coordinator chờ vô hạn; lỗi execution vẫn được quan sát.
- Tách chờ IME, serialize và transport. Ngân sách serialize vẫn 60s; chờ composition 60s (JS tự dừng chờ ở 55s), transport 30s không tiến tới completion; tổng response tối đa 150s. Không chỉ thay 60s thành một timeout lớn. Các ca thử desktop nằm dưới ngân sách; cần hiệu chỉnh bằng đo thiết bị thật trước khi cam kết độ trễ.
- Receiver có timeout chờ dữ liệu 30s. Worker package có giới hạn 2 phút, được kill khi hết hạn và chỉ sở hữu ứng viên, không có quyền ghi file nguồn. Đây là giới hạn phòng treo, không phải kết quả benchmark Android.
- Preview chờ tối đa 30s tại controller. Raster `dart:ui`/OS I/O không có API abort tùy ý; một công việc nền đã gửi tới engine có thể settle muộn, nhưng không được commit kết quả sau khi await đã thất bại.
- Không đặt timeout giả thành công/hủy lên atomic commit. Rename/write đang chạy phải settle thật; filesystem/OS bị treo vẫn là giới hạn cần log, không có biện pháp JS timeout bảo đảm chữa được.

### Autosave

Giữ full-DOCX draft và manifest phục hồi. Vẫn bỏ yêu cầu khi revision đã được source/draft bao phủ; manual đứng trước draft; yêu cầu tự động đang chờ được coalesce. Nếu có thay đổi trong một draft tốn thời gian, yêu cầu tự động mới chờ thêm quiet interval thay vì lập tức nối một full export nữa. Flush có waiter/manual giữ hành vi chờ công việc cần thiết.

Lỗi tạm retry có backoff 3/6/12/24/48s, tối đa hệ số 16. `WordSnapshotFailure` của ZIP/XML/preservation/final validation có tính deterministic dừng retry tự động cho revision đã thử; chỉnh sửa mới hoặc Save thủ công được thử lại. Lỗi I/O/timeout không bị gắn nhầm là lỗi cấu trúc cố định. Không đổi draft thành text thuần/journal.

### Commit, PDF và lỗi sau commit

Giữ source hash conflict check, staged validation, flush, backup/recovery và rename. Không dùng source bytes làm kết quả Save khi export lỗi. Save As tạo bản sao và không clear dirty nguồn. PDF dùng snapshot chung nhưng thả queue trước render; renderer riêng không đổi live editor hay mark DOCX saved. PDF publication dùng file riêng.

Receiver giữ lỗi gốc/stack theo request và chuyển phase `transport-write`/`transport-checksum`/`transport-metadata` về caller; không biến mọi upload failure thành một lỗi chung mất nguyên nhân. Trace receiver/controller dùng chung diagnostic session ID, tách khỏi capability xác thực và không log capability hoặc checksum nội dung.

Trace phân biệt `file-committed` với lỗi `post-commit-cleanup-error`/`post-commit-metadata-error`. Một draft cleanup hoặc library metadata failure không biến một lần rename đã xong thành thông báo “chưa ghi nguồn”.

## 4. Các file thay đổi và chi phí đã giảm

| Nhóm | File chính | Thay đổi |
|---|---|---|
| Binary receiver | `lib/engines/docx/src/web/word_export_inbox.dart` (mới), `offline_word_server.dart`, `offline_word_surface.dart` cùng thư mục | Capability, stream staging, checksum worker, baseline theo file, nối WebView production |
| Controller/diagnostics | `offline_word_controller.dart`, `offline_word_export_diagnostics.dart`, `offline_word_review.dart` | Path-based worker input, snapshot boundary, pending JS/settled, deadlines, bounded legacy decode, metrics |
| Package worker | `lib/engines/docx/src/persistence/word_snapshot_builder.dart` (mới) | Một package, một encode; kiểm đầu vào và ứng viên cuối; worker killable, giữ cause/frames |
| Helper OOXML | `docx_export_preserver.dart`, `drawing/docx_drawing_codec.dart`, `drawing/word_drawing_object.dart`, `persistence/word_draft_codec.dart` dưới `lib/engines/docx/src/` | Thêm hàm patch package tại chỗ; wrapper bytes giữ API cũ; draft tận dụng package đã validate |
| Validation file | `lib/engines/docx/src/docx_file_store.dart` | Đọc file staging và CRC/XML trong worker theo đường dẫn, tránh đọc đủ bytes staging trên UI isolate |
| Thống kê ZIP | `lib/engines/ooxml/src/ooxml_package.dart` | Đếm bytes giải nén không copy từng part chỉ để đo |
| Coordinator/UI | `lib/engines/docx/src/persistence/word_save_coordinator.dart`, `lib/src/screens/{document_editor_page,word_editor_persistence}.dart` | Trace, retry/backoff, chốt metadata đúng boundary, preview cache, post-commit diagnostics |
| JS/bundle | `tools/word_editor/src/main.js`, `assets/word_editor/index.js` | Binary POST/receipt/settled, snapshot revision, export failure không thành open failure; rebuild bằng Vite |
| Test mới | `test/engine_docx/{word_export_binary_test,word_long_binary_test}.dart`, `tools/word_editor/tests/{binary-client.mjs,long-save-fixture.py,long-save.spec.js,export-failure.spec.js}` | HTTP thật, binary end-to-end, fixture dài/ảnh riêng, failure/retry |
| Test điều chỉnh | `word_save_coordinator_test.dart`, `word_autosave_ui_test.dart` dưới `test/engine_docx/`; `tools/word_editor/tests/{native_export_test,native_export_baseline_test}.dart` | Quiet interval/backoff/deterministic failure, helper dùng worker chung và ghi timing |
| Tài liệu/đo | File này; `docs/benchmarks/docx-save-results.json` | Kết quả kiểm chứng, giới hạn, số đo fixture và trước/sau |

Không thay implementation atomic writer/conflict/PDF renderer để né kiểm tra; các đường đó được chạy regression.

| Đường | Trước (encode Dart/snapshot, ngoài ZIP của SuperDoc) | Sau |
|---|---:|---:|
| Mobile, tracking preference, không sources/draft recovery | 5: preserve + tracking + prepare drawing + encode drawing + stamp | 1 |
| Mobile có drawing sources | 6 | 1 |
| Mobile thêm draft manifest phục hồi | Có thể thêm một encode để bỏ manifest | Vẫn 1, bỏ manifest trong package đang làm việc |
| Native snapshot thông thường | 4: native ZIP + prepare drawing + drawing + stamp | 2: native part snapshot ZIP + worker ZIP |
| Full-DOCX draft | Thêm encode manifest sau snapshot | Vẫn thêm 1; dùng package input validation sẵn có, không mở input thêm lần nữa |

Không cộng source read/hash, validation hay atomic rename thành một ZIP encode. Harness baseline cuối mô phỏng tracking, drawing và stamp qua các API cũ: 5 encode cho các fixture text/rich không có drawing sources. Harness mới dùng worker 1 encode; không đồng nhất benchmark legacy transport với toàn pipeline HTTP production.

Baseline theo phiên tốn thêm một file cache DOCX; cùng candidate, `.tmp` và `.bak`, cần dung lượng trống lớn hơn kích thước file nguồn. Chi phí đĩa này đổi lấy ít buffer RAM hơn, không phải tối ưu miễn phí.

RAM: đã loại bỏ binary/base64 string và joined string lớn khỏi đường native; không giữ raw upload bytes trên Dart UI isolate; baseline controller chuyển thành file sau lần đầu; worker dùng chung package thay vì chuỗi bytes-package-bytes giữa các helper. Vẫn còn Blob/buffer WebCrypto, source bytes của HTTP document server, package parts/XML, ZIP cuối và bytes cuối qua isolate. Không mặc định mọi message isolate là zero-copy; chưa dùng worker sống lâu/TransferableTypedData khi chưa có số đo chứng minh lợi ích thêm.

Input envelope phải có các part DOCX bắt buộc, ZIP/CRC hợp lệ và XML parse được. Relationship tới opaque part có thể tạm thiếu trong projection của exporter; preserver phục hồi đúng part có sẵn trong baseline trước khi kiểm references đầy đủ. Regression kiểm tình huống đó. Không chấp nhận target mới không thể khôi phục hoặc XML bảo vệ bị mất; guard và final validation vẫn từ chối.

## 5. Kiểm thử và benchmark thực tế

Môi trường Linux x86_64, Flutter 3.47.7/Dart 3.13.5; SuperDoc 1.47.2, Playwright 1.58.2 với Chromium cài cùng package. Fixture khai báo Arial, được ánh xạ bằng font Liberation Sans đóng gói; có các alias Calibri/Carlito và Cambria/Caladea trong `fonts.css`. Ma trận chờ font ready và lấy page count từ layout renderer.

### Ma trận binary

`word_long_binary_test.dart` khởi tạo server Dart thật và cho Chromium kết nối trực tiếp. Không mock HTTP receiver hoặc dựng pageCount metadata. Ở từng fixture: sửa đầu/giữa/cuối, Save hai lần và mở lại; kiểm text/ZIP/references, ảnh byte-for-byte, số bảng, comment/revision/ink nếu có; Save As và full draft recovery. Ca Review bật Track Changes. Trên Linux có LibreOffice, giữa hai Save còn kiểm PDF success, input failure và pre-cancel, xác nhận source không đổi rồi tiếp tục Save. Hủy đang render và queue coordination được kiểm riêng, không đánh đồng với pre-cancel.

<!-- MATRIX -->
**Đạt 10/10 case trong 3 phút 31 giây**, mỗi case hai lần Save; ca Review còn được chạy riêng và xác minh ID/tác giả/nội dung ba revision gốc.

| Trang yêu cầu / renderer | Loại | Bytes nén | Bytes giải nén | Part nguồn | Worker ms (lần 1 / 2) | PDF giữa hai Save |
|---|---|---:|---:|---:|---:|---|
| 1 / 1 | text | 3,279 | 5,985 | 10 | 159 / 39 | Đạt |
| 20 / 20 | text | 3,948 | 28,253 | 10 | 86 / 90 | Đạt |
| 21 / 21 | text | 3,978 | 29,425 | 10 | 78 / 113 | Đạt |
| 50 / 50 | text | 4,807 | 63,413 | 10 | 152 / 161 | Đạt |
| 100 / 100 | text | 6,144 | 122,013 | 10 | 236 / 252 | Đạt |
| 50 / 50 | rich | 7,367 | 134,845 | 10 | 434 / 481 | Đạt |
| 100 / 100 | rich | 10,866 | 264,897 | 10 | 882 / 972 | Đạt |
| 50 / 50 | sections | 7,817 | 135,969 | 10 | 431 / 510 | Đạt |
| 100 / 100 | review | 12,531 | 267,939 | 13 | 1103 / 1012 | Đạt |
| 100 / 100 | media | 14,805,097 | 15,055,167 | 110 | 2453 / 2352 | Đạt |

Worker ms chỉ là xử lý package, không bao gồm launch Chromium, preview UI, toàn bộ commit/copy/draft/PDF. Artifact ghi riêng `saveAndChecksMs`, `browserMs` và `jsHeapUsed`.
<!-- /MATRIX -->

Fixture `rich` có một ảnh nhỏ được tham chiếu lặp lại và một bảng mỗi trang; `media` có 100 ảnh PNG nhiễu riêng biệt 256×192, không phải cùng một ảnh lặp. Fixture Review có ba insertion ban đầu, comment, field PAGE, nhiều section, header/footer và ink; edit mới khi tracking bật phải còn revision sau Save. Đây vẫn là tài liệu tổng hợp, không đại diện mọi tổ hợp TOC/OLE/chart/ảnh điện thoại độ phân giải lớn.

### Regression, analyze và build

<!-- CHECKS -->
- `flutter analyze --no-pub`: **No issues found**.
- Suite DOCX + atomic write + PDF + UI: **233 passed**, 10 case ma trận opt-in skip trong lượt này; không cộng skip thành pass.
- Lượt tập trung cuối cho binary/dirty/Review/timeout/autosave/Save As: **44 passed**, chồng lấp suite trên, không cộng thành 277 test độc lập.
- Ma trận HTTP binary thật: **10 passed**, chạy opt-in riêng; kiểm Review IDs/authors/text bổ sung: **1 passed**.
- Browser export failure/focus, open/export, preservation, typing trong export, Review: **13 passed**; bundle đóng gói thực được phục vụ, không chạy dev source.
- Benchmark đúng API: baseline **2 passed**, pipeline mới **2 passed**, mỗi case Save hai lần.
- `npm run build`: **đạt**; Vite có cảnh báo chunk lớn vốn có.
- `flutter build apk --profile --no-pub`: **đạt**, APK khoảng 202,6 MB. Kiểm cả `index.js`, `fonts.js`, `pdf.js` trong APK bằng bytes/hash: khớp workspace. Xem fingerprint trong artifact.
- Build đầu bị hết dung lượng khi copy APK, Gradle còn in thông báo lỗi tải artifact chung. Đã dọn 51 cache test `.dill` cũ có thể tái tạo (khoảng 2,7 GB), dừng đúng lượt test bị kẹt do hết đĩa và chạy lại. Không thay dependency/bỏ validation để qua build.
- Build còn cảnh báo Gradle/Kotlin/AGP sắp hết hỗ trợ và font CupertinoIcons chưa khai báo như trước; không coi build thành công là xác minh mọi chi tiết UI. Có cảnh báo Helvetica từ fixture PDF trong test.
- `git diff --check`, JS syntax và Python fixture compile: đạt. Không có thiết bị Android nên chưa chạy app profile/release, đo PSS hoặc frame responsiveness trên Android/iOS thật.
<!-- /CHECKS -->

Đã phát hiện và sửa lỗi API của harness: SuperDoc 1.47.2 `setTextSelection` nhận `{from,to}`, không nhận số. Ban đầu các lần chèn dồn cùng vị trí; không dùng lượt đó để xác nhận sửa đầu/giữa/cuối. Harness cuối kiểm command thành công và xác minh marker EDIT trong đúng paragraph PAGE đầu/giữa/cuối sau mở lại. Số đo cũ của harness được ghi rõ phạm vi bên dưới.

Đã gặp và xử lý các lỗi harness: ban đầu bản baseline tạm thiếu asset; lần probe không chuẩn bị identity paragraph gây guard `instrText` từ chối, trong khi app thực có bước chuẩn bị identity. Đã sửa fixture/harness theo prerequisite thật; không bỏ guard để làm test xanh. Không gọi hai lỗi harness này là nguyên nhân sự cố người dùng.

Một lượt regression phát hiện expectation cũ đòi draft thứ hai chạy ngay; đã đổi test thời gian giả theo quiet interval mới và thêm test chặn retry cùng lỗi deterministic. Một test envelope ban đầu phân loại ZIP thiếu main part quá muộn; worker đã kiểm part bắt buộc ở input-validation, với regression riêng. Lượt test gián đoạn do hết dung lượng không được tính là đạt.

### Số đo trước/sau trên cùng fixture

Đã đo lại cả baseline và pipeline mới sau khi sửa API chọn vùng, chèn tại ba paragraph khác nhau. Probe cũ bị thay thế và có nhãn riêng trong artifact.

Baseline được dựng từ source `f99d32b` và bản sao bundle trước thay đổi trong `/tmp`, không đổi source baseline sản phẩm. Harness baseline được lưu tại `tools/word_editor/tests/native_export_baseline_test.dart`; khi chạy trong bản baseline tạm, chép nó thành `native_export_test.dart` để mô phỏng đủ tracking/drawing/stamp. `WORD_SAVE_NATIVE_ROOT` và `WORD_SAVE_BASELINE_ASSETS` chọn bản baseline, `WORD_EDITOR_TEST_PORT` tách cổng; `.dart_tool/package_config.json` đã được xác minh trỏ tới đúng root `/tmp`, không dùng nhầm thư viện mới. Generator dùng ZIP timestamp cố định, SHA-256 input được đối chiếu giữa hai phía. `long-save.spec.js` ghi riêng thời gian JS và stopwatch pipeline native, loại thời gian khởi động/compile Flutter khỏi `pipelineMs`; process wall time vẫn có trong artifact để tránh nhầm lẫn.

<!-- BENCH -->
| Fixture | SHA-256 đầu vào | Bytes nén / giải nén | Pipeline trước (ms) | Sau (ms) |
|---|---|---:|---:|---:|
| 100 trang text | `fed9b7504c931846b466ec72a1092551afa70a56a5331483f95771a2272f87bb` | 6,144 / 122,013 | 1105, 1172 | 804, 811 |
| 100 trang rich | `fb6392860c5caa47690e0855cc9a6343e6d286c8cb284473f976c624255ffd7e` | 10,866 / 264,897 | 2501, 2468 | 1603, 1685 |

Đây là lượt đo lại với API selection đúng và baseline đủ tracking/stamp. Probe cũ không hợp lệ về vị trí edit được giữ với nhãn `supersededProbe` trong artifact; không dùng nó để xác nhận ma trận. Hai mẫu mỗi fixture chưa đủ để cam kết median/p95 hoặc tốc độ trên thiết bị khác.
<!-- /BENCH -->

Các mẫu này có tải build/test khác cùng máy, chỉ hai lần Save/fixture, không phải benchmark thống kê có kiểm soát hay số đo Android. Không suy ra nhanh hơn đồng đều từ số encode giảm: các probe cũ từng cho kết quả trái chiều dưới tải đồng thời, và harness đầu có lỗi selection. Bảng cuối thay bằng lượt đo đúng API, không suy ra tăng tốc đồng đều trên mọi DOCX. Input CRC/XML và validation đầy đủ có chi phí; chưa bỏ kiểm tra để lấy con số đẹp. Bằng chứng chắc chắn là bỏ payload base64 khỏi native, giảm encode, giữ đúng dữ liệu và có completion/cleanup rõ ràng. Cần đo profile/release trên thiết bị để đánh giá CPU/độ trễ thực.

`jsHeapUsed` trong artifact là mẫu heap sau export của Chromium, **không phải RAM đỉnh hoặc process PSS**, không bao gồm toàn Dart/native/bitmap/GPU. Lượt 100 ảnh ghi kích thước heap cụ thể theo từng lần trong artifact; không dùng số đó làm giới hạn RAM Android.

## 6. Chạy lại và đo thiết bị còn thiếu

Chạy tuần tự để tránh cạnh tranh compiler/cache khi benchmark:

```sh
cd tools/word_editor
npm run build
npm test -- tests/export-failure.spec.js tests/editor.spec.js tests/preservation.spec.js tests/autosave.spec.js tests/review.spec.js --workers=1
cd ../..
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --reporter expanded test/engine_docx test/core/atomic_file_writer_test.dart test/word_pdf test/widgets/word_review_flow_test.dart test/widgets/word_page_break_test.dart test/widgets/word_editor_ui_test.dart
flutter test --no-pub --concurrency=1 --reporter expanded --dart-define=RUN_LONG_BINARY=true test/engine_docx/word_long_binary_test.dart
flutter build apk --profile --no-pub
```

Ma trận dài được opt-in vì cần Python/lxml, Chromium/Node và thực thi process; mặc định các case đó skip, không được báo là đã chạy chỉ từ suite thường. JSON chi tiết của lượt dài ở `/tmp/docx-save-improvements/`; bản tổng hợp trong repository không chứa bytes/XML/base64/bình luận.

Thiết bị Android cần kiểm tiếp:

1. Cài đúng APK profile/release, xác nhận fingerprint assets khớp. Ghi model thiết bị, RAM, Android và Android System WebView version, storage trống, chế độ IME/bàn phím thật.
2. Dùng đúng fixture và file gây lỗi thực tế nếu có, sửa đầu/giữa/cuối; Save/Save As/draft recovery, PDF success/failure/hủy giữa render, rồi Save tiếp. Gõ/vẽ khi lưu và xác minh dirty của thay đổi mới.
3. Thu phase begin/end, request/attempt/session IDs chẩn đoán, snapshot/text revision, bytes/parts và trạng thái JS pending/cleanup. Không log capability/token URL, XML, text, comment hoặc base64. Lỗi gốc/stack giữ cục bộ, trace chỉ ghi loại lỗi và tên frame đã lọc; phase worker và metadata sau commit tách riêng.
4. Lấy `adb shell dumpsys meminfo <applicationId>` theo thời gian và Perfetto/Flutter DevTools profile để ghi PSS đỉnh, GC/long tasks/frame responsiveness. Snapshot heap JS hiện có không thay thế các phép đo này. Dừng các build/test khác khi benchmark; chạy nhiều lần, báo median/p95 cùng kích thước/độ phức tạp.
5. Test lỗi mạng loopback, receipt sai, upload gián đoạn, thiếu dung lượng, lỗi quyền và callback muộn; không xóa `.tmp/.bak` nguồn trước khi kiểm recovery. Kiểm file nguồn không bị thay khi Save chưa commit và không mất revision/comment/ink sau mở lại.

Giới hạn còn lại: SuperDoc/ZIP/XML vẫn giữ document/package đầy đủ; file/cache có thể còn nếu process bị kill trước finally và phải được OS cache cleanup xử lý; Save atomic không có cơ chế hủy kernel I/O tức thì; chưa đo mọi cấu trúc DOCX phức tạp hay Android/iOS thật. Không xác nhận “mọi DOCX 100 trang được hỗ trợ” từ các test desktop này.
