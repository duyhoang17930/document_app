# Sửa preservation DOCX 49 trang: giữ TOC instruction và so sánh đúng field

Ngày: 19–20/10/2026. Đọc `docx-save-flow-analysis.md`, đối chiếu source hiện tại và giữ toàn bộ thay đổi chưa commit từ đợt trước. SuperDoc trong lockfile/package cài thực tế là **1.47.2**. Không nâng SDK, không thay deadline hay transport để xử lý lỗi này.

## 1. Nguyên nhân đã chứng minh trên tài liệu lấy từ app

Đã đọc đúng hai DOCX mà người dùng cho phép lấy từ dữ liệu app Android. Hai bản giống nhau hoàn toàn: **1.534.527 bytes nén, 2.229.659 bytes giải nén, 41 part**, metadata cache ghi 48 trang nhưng renderer SuperDoc thực trả **49 trang**. Chỉ dùng một bản để tái hiện; không đọc năm tài liệu còn lại. Không commit tài liệu, raw export hoặc nội dung riêng tư. Chẩn đoán riêng ở `/tmp/preservation-private/`; checksum hai nguồn trên thiết bị được kiểm lại và không đổi.

**Đã tái hiện:** sau thêm text ở đầu/giữa/cuối, worker từ chối `protected-structure-changed`, operation `protected-xml`, part `word/document.xml`, element **`w:instrText`**, expected 2 / actual 1. Đây là lỗi thực bên trong phase preservation của bản tài liệu này, không phải phỏng đoán từ số trang. Một phiên import mới, chưa sửa chữ (E0), cũng tái hiện cùng lỗi.

Đối chiếu source/model/raw export cho thấy hai nguyên nhân nối tiếp:

1. SuperDoc 1.47.2 cắt khoảng trắng đầu/cuối instruction của **complex TOC**. Bộ xử lý chung đã thu `instructionTokens` gốc nhưng translator/schema TOC không giữ chúng. Nó xuất lại instruction đã `trim()`. Một số TOC được tạo lại trên paragraph khác, nên helper phục hồi whitespace theo paragraph ID không áp dụng được. Không có bước ZIP/resource-limit/RAM/timeout thất bại trong ca này.
2. Tài liệu có **3 TOC complex và 1 TOC simple**. SDK biểu diễn TOC simple thành complex khi export. Guard cũ coi toàn bộ `w:fldSimple` là XML chưa hỗ trợ, nên từ chối biểu diễn tương đương. Sau khi sửa token, lỗi chuyển chính xác sang `w:fldSimple`, expected 1 / actual 0, chứng minh điều kiện thứ hai. Bốn TOC trong output là đúng số field nguồn, không phải nhân đôi: simple field vốn không có `instrText`/`fldChar` như complex field.

**Đã kiểm chứng sau sửa trên bản 49 trang:** hai vòng sửa → export HTTP thật → ghi → mở lại; renderer vẫn 49 trang ở lần mở lại. Mọi chữ ngoài marker thử giữ nguyên; giữ exact field-instruction strings, bookmark IDs/names, số bảng/row/cell/section và media/opaque bytes. Có draft recovery và bản copy Save As, dirty chỉ clear sau commit. Đây là kiểm thử Chromium + Dart trên bản được lấy từ app, chưa phải thao tác UI trong Android WebView.

**Giới hạn về sự cố ban đầu:** log Flutter của app đang cài không có trace để xác nhận riêng lần autosave mà người dùng mô tả. Ca preservation đã được tái hiện và sửa trên tài liệu 49 trang lấy từ app; không gán mọi lỗi autosave khác thành cùng nguyên nhân. Phiên đang mở trên thiết bị không bị cài đè/khởi động lại và chưa được dùng làm bản phục hồi các chỉnh sửa chưa lưu.

Ngoài ra phát hiện một guard sai độc lập bằng fixture content control: `w:sdtPr` nhạy với indentation và thứ tự các property singleton. SDK giữ giá trị nhưng dựng `id` trước `alias`. Bản sửa hẹp cho trường hợp đó được giữ cùng negative tests; tài liệu 49 trang thực không có `sdt`, nên không gọi đó là nguyên nhân của file thực tế.

## 2. Bản sửa hẹp và chính sách bảo toàn

Bản sửa dùng provenance có sẵn của field importer, bổ sung đúng phần bị thiếu ở TOC. Không dựng engine merge XML tổng quát hoặc lấy nguyên `document.xml` nguồn thay nội dung mới. E0 chỉ dùng một lần trong điều tra trên phiên import mới của bản chẩn đoán, không thêm export E0 vào mỗi Save và không reload phiên người dùng.

### TOC: sửa tại importer/model/exporter và guard

- Build plugin `superdoc-toc-preservation.js` kiểm đúng version **1.47.2**, đúng các đoạn source rồi mới patch; fail build nếu converter/schema thay đổi. Không sửa `node_modules`, không nâng dependency.
- Importer giữ `instructionTokens` từng field; schema TOC giữ tokens và `docxSourceInstruction`. Exporter dùng lại tokens khi instruction hiện tại còn đúng bằng instruction lúc import. Nếu instruction được sửa, dùng instruction mới, không âm thầm phát lại tokens cũ. Split instruction thành nhiều node, whitespace và commands trùng giữa các TOC vẫn được giữ theo chính field đó; không match paragraph theo số thứ tự, fuzzy text hoặc text màn hình.
- Exporter dùng các helper complex-field đã có thật trong SDK (`buildInstructionElements`, `wrapParagraphsAsComplexField`), cùng cách các translator field lân cận sử dụng.
- Guard so sánh simple TOC tương đương complex TOC bằng instruction đầy đủ, ba marker begin/separate/end và toàn result subtree. **Chỉ** áp dụng cho `w:fldSimple` trực tiếp trong paragraph, lệnh TOC, có duy nhất attribute instruction ngoài namespace declarations. Có lock/dirty/extension attributes thì giữ guard opaque và từ chối nếu exporter làm mất. Không normalize mọi field, không bỏ instruction/flags hay phục hồi phần đã xóa.
- So sánh QName hiểu đúng namespace `xml` đã được XML định nghĩa sẵn, dù không có `xmlns:xml` tường minh. Regression cho hai cách khai báo tương đương từng fail trước sửa. Không thay whitespace của `w:t`, `w:delText`, field instruction hay XML chưa biết để làm test qua.

### Content control: guard sai độc lập trên fixture

Trước: signature `w:sdtPr` nhạy với indentation và thứ tự property.

Sau:

- Bỏ qua riêng whitespace XML ASCII giữa các phần tử con của ba container property element-only: `sdtPr`, `docPartObj`, `docPartList`. Không xóa text trong package; chỉ chuẩn hóa phép so sánh.
- `xml:space=preserve` có hiệu lực trực tiếp hoặc qua ancestor sẽ ngăn quy tắc đó. Có xử lý prefix `xml` được XML định nghĩa sẵn dù thư viện không resolve namespace khi không có declaration tường minh. NBSP, text khác, CDATA, comment và XML chưa biết không bị coi là indentation.
- Chỉ so sánh không phụ thuộc thứ tự các property singleton đã biết trong `sdtPr`: `id`, `alias`, `tag`, `richText`, `text`, `docPartObj`, `docPartList`. Mỗi tên phải xuất hiện duy nhất và chỉ có tối đa một loại control. Có property chưa biết, lặp hoặc mixed content thì giữ thứ tự nghiêm ngặt. Namespace URI và mọi giá trị attribute vẫn tham gia signature.
- Không sort run/paragraph, field, section, table hoặc unknown XML; không bỏ so sánh toàn bộ `sdtPr`, `pPr`, `rPr`, `sectPr`; không xóa/đổi ID để qua guard.

Package làm việc vẫn là projection exporter được phục hồi có kiểm tra từ nguồn theo implementation hiện có. Các part opaque được lấy nguyên bytes từ nguồn; part story mới vẫn chứa nội dung vừa sửa. Không dùng lại toàn bộ `document.xml` cũ, không ghép mọi part cũ một cách mù quáng. Không triển khai engine patch node tổng quát và không quảng cáo hỗ trợ mọi unknown structure trong cùng main story. Nếu round-trip làm mất cấu trúc thật hoặc không chứng minh được mapping, vẫn từ chối với lỗi cụ thể; cần fixture riêng để sửa importer/exporter hoặc adapter đó.

Mọi candidate vẫn kiểm ZIP/CRC/XML/references, giữ giới hạn 20.000 entry / 50 MiB mỗi part / 250 MiB giải nén; nguồn vẫn qua conflict check và atomic staged write/flush/validation/backup/rename. Không fallback raw export/source bytes, tự Accept/Reject hoặc bỏ comment/drawing.

## 3. Lỗi có cấu trúc và UI

`PreservationFailure extends StateError` giữ `code`, operation/subphase, part, loại phần tử, expected/actual khi có, cùng cause và stack gốc cục bộ. Giữ `StateError` compatibility cho caller cũ.

| Code | Ý nghĩa |
|---|---|
| `zip-decode` | Đọc ZIP hoặc giải nén thất bại |
| `crc-mismatch` | CRC payload không khớp |
| `unsafe-entry` | Tên entry không an toàn hoặc symlink |
| `resource-limit` | Giới hạn entry/part/tổng bytes; giữ measured/limit |
| `xml-parse`, `invalid-format` | XML không parse được hoặc format/envelope không hợp lệ |
| `protected-structure-changed` | Thiếu/đổi signature cấu trúc được bảo vệ |
| `document-part-missing` | Export bỏ một story part đang có |
| `record-conflict` | Record cùng khóa nhưng Type/Target/ContentType/TargetMode xung đột |
| `relationship-envelope`, `relationship-record`, `relationship-target-missing`, `story-reference-missing` | Lỗi graph/reference cụ thể |
| `compatibility-prefix-unbound` | Prefix trong compatibility declaration không resolve được |
| `file-io`, `timeout`, `other` | Không được gán nhầm thành unsupported XML |

`OoxmlOpenDiagnostics` chỉ bổ sung thông tin tại nơi phát hiện lỗi; không thay loại exception/validation/limits của `OoxmlPackage.open`. Worker phân biệt `source-open`, `document-envelope`, `discover-stories`, `rtl-inheritance`, `restore-story`, `protected-xml`, `retain-parts`, `merge-records`, `relationships`, `story-references`.

Trace controller có diagnostic session/request ID; coordinator có save session/attempt/snapshot revision. Revision được ghi ngay tại snapshot boundary, kể cả khi candidate thất bại. Chỉ log metadata có giới hạn; không log message cause tùy ý, XML/text/comment/tác giả, relationship ID/target, base64, URL token hoặc tên file nguồn. Part không thuộc tên chuẩn được che thành `other-part`, namespace extension không biết được che trong public QName. Cause/stack đầy đủ chỉ nằm trong đối tượng lỗi cục bộ; frame trong log thường được lọc tên hàm.

UI Save hiển thị phase/code. Nút **Copy diagnostics / Sao chép chẩn đoán** sao chép JSON metadata của chính lần thất bại, được chốt khi tạo snackbar; không tự gửi dữ liệu ra ngoài. Có thể dùng khi không tiện chia sẻ tài liệu. Chỉ thao tác người dùng mới ghi clipboard; không copy nội dung tài liệu.

Autosave:

- Lỗi deterministic trên cùng revision tiếp tục được chặn retry như coordinator đã triển khai; UI nay ghi đúng **Automatic retries paused**, giữ phiên mở và nói rõ manual Save có thể gặp cùng lỗi.
- Lỗi tạo candidate tạm thời vẫn có backoff; lỗi ghi đích draft có thông báo riêng. Bỏ câu “you can still save manually” như một bảo đảm thoát lỗi.
- Revision thay đổi hoặc Save thủ công cho phép thử lại; không clear dirty vì có error/copy diagnostics. Save khi thoát thất bại vẫn giữ editor và nội dung chưa lưu.
- Không thêm checkpoint text-only hoặc báo DOCX đã lưu từ model nội bộ. Chưa chứng minh API checkpoint phục hồi đầy đủ format/Review của bản SDK này nên không thêm cơ chế phục hồi mới trong bản sửa hẹp.

## 4. Capability và giới hạn

Tất cả Save, Save As, draft và PDF snapshot đi qua `_captureWordSnapshot` / controller / `runWordSnapshot` chung. Save khi thoát gọi cùng `_saveDocument`; không có nhánh bypass preservation.

| Thao tác | Chính sách hiện tại / bằng chứng |
|---|---|
| Sửa chữ, format, paste | Dùng nội dung exporter mới; normalization chỉ ảnh hưởng so sánh property, không nội dung. Test marker đầu/giữa/cuối và regression editor |
| Thêm/xóa/split/merge paragraph, undo/redo | Dùng exporter và identity/restore hiện có; không bổ sung mapping bằng vị trí/text. Regression identity trùng/thiếu và table split/merge giữ nguyên |
| Ngắt trang | Model/exporter và break revisions hiện có; regression page-break/Review chạy lại |
| Bảng, ảnh | Không đổi graph/media mapping; matrix kiểm số bảng và bytes ảnh, regression media/collision/relationship hiện có |
| TOC | Giữ instruction/tokens theo model import, so sánh simple/complex theo phạm vi nêu trên. Instruction đổi không dùng stale tokens. Lock/dirty/unknown attributes không được bỏ qua |
| Comment, Track Changes | Không tự resolve/Accept/Reject; regression Review và preservation hiện có; fixture content-control mới không đại diện mọi tổ hợp Review |
| Drawing | Pipeline vector/sources/preview hiện có; không xóa để giảm guard; regression drawing/draft hiện có |
| Thuộc tính control qua API chuyên biệt, unknown XML | UI app không cung cấp sửa raw `sdtPr`. Chỉ chấp nhận serialization tương đương trong tập hẹp; unknown/mất dữ liệu/identity không chắc chắn vẫn bị từ chối cụ thể. Không hạ toàn file về read-only |

Chỉ thêm provenance token theo từng TOC, không có thuật toán patch arbitrary subtree tổng quát. Split/move/delete unknown objects hoặc control property phức tạp chưa có fixture chứng minh thì không được coi là đã hỗ trợ an toàn nhờ bản sửa này.

## 5. Kiểm thử

<!-- RESULTS -->
Đang tổng hợp kết quả các lượt cuối.
<!-- /RESULTS -->

Fixture lỗi TOC tối thiểu do `toc-preservation-fixture.py` sinh, không trích nội dung riêng tư: 3 complex + 1 simple TOC, có instruction nhiều token và lặp command. Bản dài 49/50/70/100 trang thêm bảng/ảnh mỗi trang, section/header/footer/PAGE và control. `preservation-fixture.py` giữ ca control độc lập. Chờ renderer SuperDoc thực trả page count; không dùng metadata cache. So sánh nội dung từng paragraph chứa marker và thuộc tính control độc lập bằng Python/lxml; opaque/media byte-for-byte. Source có 10 part, không phải ảnh điện thoại dung lượng lớn. Lượt binary còn chạy Save As/draft recovery và PDF qua LibreOffice trên Linux rồi Save tiếp; pre-cancel không phải hủy giữa render.

Ma trận browser sử dụng bridge test legacy để đưa bytes vào chính worker native, không đo mobile latency. Ma trận binary dùng server Dart/HTTP thật, Chromium làm client; đây vẫn **không phải Android WebView**. Worker ms không phải toàn thời gian Save hay RAM đỉnh. Android đã kết nối (model 2602DPT53G, Android 16, WebView 155.0.8059.43, RAM vật lý khoảng 12 GB), nhưng cả lượt cài acceptance được người dùng cho phép vẫn bị hệ thống trả `INSTALL_FAILED_USER_RESTRICTED`; app test chưa khởi động. Người dùng chọn kiểm tra quyền cài sau. Vì vậy không có phép đo runtime/PSS/frame responsiveness trên điện thoại, không tính việc build/cắm thiết bị thành test đạt. Không suy ra hỗ trợ mọi DOCX 100 trang.

Trong phát triển có các lượt test thất bại được sửa và không tính là đạt: harness thiếu import XML, regex chọn test không khớp tên, fixture tối thiểu 1 trang thực render ra 2 trang nên bỏ lượt đó khỏi ma trận; lỗi nullable khi thêm signature sorting; test `xml:space` phát hiện cần tra prefix XML ngầm định; test clipboard giả lập bị chờ và được sửa bằng mock platform channel. Không dùng những lỗi harness này làm nguyên nhân của lỗi người dùng.

## 6. Các file thay đổi trong đợt preservation

Các thay đổi transport/worker từ đợt trước vẫn được giữ, không reset/stash/commit. Danh sách dưới chỉ phần mới hoặc sửa thêm trong đợt này:

| Nhóm | File |
|---|---|
| SDK/JS | `tools/word_editor/superdoc-toc-preservation.js` (mới), `vite.config.js`, bundle `assets/word_editor/{fonts,index,pdf}.js` khi rebuild |
| So sánh OOXML | `lib/engines/docx/src/docx_export_xml.dart`, `docx_export_compatibility.dart`, `docx_export_preserver.dart` |
| Lỗi có cấu trúc | `lib/engines/docx/src/docx_preservation_failure.dart` (mới), `persistence/word_snapshot_builder.dart`, `web/offline_word_export_diagnostics.dart` |
| ZIP diagnostics | `lib/engines/ooxml/src/ooxml_package.dart` |
| Autosave/UI | `lib/engines/docx/src/persistence/word_save_coordinator.dart`, `lib/src/screens/{word_editor_recovery,word_editor_persistence,document_editor_page}.dart` |
| Ngôn ngữ | `lib/src/l10n/word_localizations.dart`, `lib/l10n/app_{en,vi}.arb` và ba file `app_localizations*.dart` sinh lại |
| Regression | `test/engine_docx/docx_preservation_semantics_test.dart` (mới), `word_save_coordinator_test.dart`, `word_persistence_ui_test.dart`, `word_long_binary_test.dart` |
| Fixture/browser | `tools/word_editor/tests/{preservation-fixture.py,verify-preservation.py,preservation-semantics.spec.js}` (mới) |
| Regression TOC | `tools/word_editor/tests/{toc-preservation-fixture.py,verify-toc.py,toc-preservation.spec.js}` (mới) |
| Chẩn đoán opt-in | `tools/word_editor/tests/{private-binary-client.mjs,private_preservation_test.dart,private_preservation_diagnostic_test.dart}`; không kèm tài liệu thật |
| Android cô lập | `integration_test/{word_preservation_android_test.dart,preservation_driver.dart}`, `tools/word_editor/tests/run-android-preservation-acceptance.sh` |
| Bàn giao | Báo cáo này và `benchmarks/docx-preservation-results.json` |

Đã sửa build plugin TOC và rebuild JavaScript assets bằng Vite; `fonts.js` chứa patch mới. APK app chính được build lại với Dart/JS mới, fingerprint trong artifact. Không lấy APK của đợt trước hoặc bản acceptance cũ làm bằng chứng cho bản sửa cuối. App chính trên thiết bị vẫn chưa cài bản sửa để giữ phiên đang mở.

## 7. Chạy lại và xác nhận file thật

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --reporter expanded test/engine_docx test/engine_ooxml test/core/atomic_file_writer_test.dart test/word_pdf test/widgets/word_review_flow_test.dart test/widgets/word_page_break_test.dart test/widgets/word_editor_ui_test.dart
flutter test --no-pub --concurrency=1 --reporter expanded --dart-define=RUN_LONG_BINARY=true test/engine_docx/word_long_binary_test.dart --name 'pages toc'
cd tools/word_editor
npm run build
npm test -- tests/toc-preservation.spec.js tests/preservation-semantics.spec.js --workers=1
cd ../..
flutter build apk --profile --no-pub
```

Binary matrix opt-in cần Node/Chromium, Python/lxml; PDF cần LibreOffice. Suite thường skip các case đó; không tính skip thành pass.

Trên thiết bị cần kiểm quyền cài qua USB trước. APK acceptance dùng package **`com.example.document_app.pdfacceptance`**, script kiểm ID trước `flutter drive`; không cài đè app chính. Có chế độ `--build-only`. Để chạy khi thiết bị sẵn sàng:

```sh
bash tools/word_editor/tests/run-android-preservation-acceptance.sh DEVICE_ID
```

Chưa chạy thành công Android vì bị chặn ở installation, không phải test fail ở preservation. Bộ đo PSS không thu được sample vì process acceptance không khởi động; không tạo số đo giả. Bản app chính mới chỉ được build, không tự thay phiên đang mở chứa dữ liệu chưa lưu. Hai DOCX nguồn trên thiết bị được đối chiếu checksum sau kiểm thử, không đổi.

Kiểm tiếp trên thiết bị: cùng file 49 trang và thao tác thực, autosave/Save khi thoát, IME Việt, undo/redo, Review/drawing và Save trước/sau PDF; ghi phase elapsed và process PSS/renderer PSS bằng adb/Perfetto trên profile/release. APK acceptance dùng fixture công khai, không nhúng tài liệu thật. Nếu gặp lỗi khác, nút Copy diagnostics của bản app mới cung cấp code/operation/part/QName/counts và IDs mà không chứa text/XML. Không kết luận mọi DOCX 100 trang được hỗ trợ từ các fixture này.

Nguồn đối chiếu: [cấu trúc WordprocessingML của Microsoft](https://learn.microsoft.com/en-us/office/open-xml/word/structure-of-a-wordprocessingml-document), [SdtProperties](https://learn.microsoft.com/en-us/dotnet/api/documentformat.openxml.wordprocessing.sdtproperties?view=openxml-3.0.1). Trang [SuperDoc export](https://docs.superdoc.dev/editor/export-options/) hiện là v2; không dùng API v2 cho repo v1. Đã kiểm implementation cài tại `SuperConverter-C6j7syaw.es.js`, hàm `generateSdtPrTagForStructuredContent` (~63824), và parser XML của bundle; không tự đoán API.
