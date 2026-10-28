# Task 05.8 — Issue register

Audit ngày 2026-10-28, revision 73d99477e1cbe44b9b3fa162506db69192b55809 cộng dirty snapshot được hash trước khi chạy. Audit không sửa source/tests/config. Evidence mới nằm trong [task_05_8](artifacts/task_05_8/).

## Trạng thái FA-01 đến FA-15

Old status là kết quả Task 04, không phải kết quả thực thi hiện tại. Chi tiết reproduction/severity gốc giữ trong [register Task 04](documentapp_full_application_issues.md). FIXED VERIFIED chỉ áp dụng phạm vi scenario nêu trong evidence; không chứng nhận mọi thiết bị hoặc toàn bộ threat model.

| ID | Old status | Current status | Evidence hiện tại | Remaining risk | Owner |
|---|---|---|---|---|---|
| FA-01 | Confirmed sandbox escape, P1 | **REGRESSED**, biến thể mới RA-01 | Historical traversal PASS; file_safety host; exploratory RA01 FAIL | Rename cùng tên trả metadata ngoài sandbox; không có proof read/write ngoài sandbox ở biến thể mới. External actor TOCTOU vẫn là limitation | Storage |
| FA-02 | Confirmed concurrent rename data loss, P1 | **FIXED PARTIALLY VERIFIED** | file_safety host; semantic FA02: một winner, hai binary đúng bytes | Cooperative protocol; không crash-atomic xuyên filesystem/DB; external writer không tuân lock chưa được ngăn | Storage |
| FA-03 | Wrong-type settings throws, P2 | **FIXED VERIFIED** | settings_repository và settings accessibility/startup tests trong host_cases.csv | Startup upgrade trên iOS chưa chạy; storage failure ngoài malformed JSON không bị coi là đã phủ | Settings |
| FA-04 | Signature stretch, P2 | **FIXED PARTIALLY VERIFIED** | PDF engine/placement/print host; semantic FA04 dùng addSignatureImage | Chữ ký cũ không có marker không được khôi phục tỷ lệ; CropBox/zoom pixel matrix chưa đủ mọi viewer | PDF |
| FA-05 | Image stamp disappears in print, P1 | **FIXED PARTIALLY VERIFIED** | Historical print probe PASS: source/output 16,281 red pixels; host print settings | Chưa pixel-test đủ mọi annotation subtype, CropBox, N-up/booklet/copies combination | PDF/Print |
| FA-06 | Saved output uses stale draft, P1 | **FIXED PARTIALLY VERIFIED** | Historical widget probe PASS usesCurrent=true; report_ui_regressions và resolver tests | Editor stub trong output-sync test; multi-part + Save As + native Share chain chưa đủ | Output workflow |
| FA-07 | Partial batch retry duplicates/orphans, P2 | **FIXED PARTIALLY VERIFIED** | tool_output_store host; semantic FA07: 2 binary/2 rows, repeated IDs ổn định | Cross-target idempotency RA-03; không có durable crash journal | Output/storage |
| FA-08 | Release debug signing, P1 | **DELEGATED RELEASE GATE** | android/app/build.gradle.kts:40 vẫn debug signing | Chưa có publisher-approved signed AAB/identity/upgrade evidence | Release team, Task 05.7 |
| FA-09 | Font distribution entitlement unverified, P1 | **DELEGATED RELEASE GATE** | SF Pro vẫn khai báo trong pubspec.yaml:107–127; chưa có hồ sơ duyệt mới | Không suy ra vi phạm pháp lý từ thiếu tài liệu trong repo | Release/legal |
| FA-10 | SuperDoc/Syncfusion entitlement unverified, P1 | **DELEGATED RELEASE GATE** | Resolved/bundled libraries và checklist hiện hữu; không có sign-off mới | Test/build pass không đóng distribution/compliance gate | Release/legal |
| FA-11 | Small View all/Close targets, P2 | **FIXED VERIFIED** | Home/accessibility tests: 68×48 và 48×48, small viewport, large text, semantics | TalkBack/VoiceOver và toàn app contrast chưa thực thi | UI/accessibility |
| FA-12 | Cloud/signature hardcoded English, P2 | **FIXED VERIFIED** | EN/VI localized labels, runtime widget locale switch, startup restore tests | Live OAuth và full manual localization toàn app chưa chạy | Localization |
| FA-13 | Shell golden lacks pixel checks, P2 | **KNOWN LIMITATION** | shell_golden_test.dart:56–60: comparison paused, chỉ 8 smoke cases; Word chrome vẫn có pixel match | Chưa có automated shell pixel release gate | QA/UI owner |
| FA-14 | Thumbnail full-resolution decode risk, P2 | **FIXED PARTIALLY VERIFIED** | Thumbnail host tests; target-size codec/budgets source; current Android evidence trong báo cáo chính | RSS sampling không chứng minh không leak; physical low-RAM, 48 MP và frame jank chưa xác minh | Preview/performance |
| FA-15 | License matrix drift, P3 | **DELEGATED RELEASE GATE** | docs/package-license-matrix.md còn pending/baseline cũ | Cần exact release dependency/notice matrix và approval | Release team, Task 05.7 |

9/15 finding có reproduction đã sửa: 3 FIXED VERIFIED, 6 FIXED PARTIALLY VERIFIED. FA-01 có biến thể regression; FA-13 còn gap kiểm thử; 4 release gates thuộc owner khác. Các giới hạn nền tảng không được đổi thành lỗi sản phẩm đã xác nhận.

## RA-01 — Rename cùng tên bỏ qua sandbox validation

- Module: Storage. Severity **P2**. Classification: confirmed validation regression, liên quan FA-01; hai ID cùng một issue family khi tính tổng severity.
- Source: lib/core/src/files/file_service.dart:76 trả item khi safe == item.name, trước _fileFor ở dòng 78. Source Task 04 gọi _fileFor trước nhánh no-op.
- Evidence: exploratory_events.jsonl, case RA01; new_probes_historical_source_events.jsonl chạy cùng assertion trên snapshot Task 04: PASS trước, FAIL hiện tại.
- Reproduction: tạo root inside và sentinel outside.txt ở ngoài; dựng FileItem trỏ absolute path của sentinel; gọi rename(item, item.name).
- Expected: PermissionFailure trước khi trả hoặc commit metadata. Actual: Future hoàn tất với FileItem ngoài root; không có error. Sentinel giữ bytes [7,8,9].
- Impact/risk: phá hợp đồng containment cho thao tác no-op và callback metadata. Probe này không chứng minh đọc/ghi/xóa sentinel qua nhánh rename cùng tên.
- Platforms: Windows runtime đã xác minh; nhánh return chung Dart cũng có trên Android/iOS nhưng chưa chạy probe này ở hai nền tảng đó.
- Recommended fix: validate location/source trước nhánh return cùng tên, giữ no-overwrite/locking hiện có.
- Regression proposal: same-name outside/traversal/sibling-prefix/missing source phải bị từ chối; same-name hợp lệ vẫn no-op và giữ bytes.
- Owner: Storage. Verification: **STILL FAILING / REGRESSED**, không sửa trong audit.

## RA-02 — Atomic save xóa một file người dùng có tên trùng .bak/.tmp

- Module: Storage/file naming. Severity **P1**. Classification: confirmed data loss; đã có từ snapshot Task 04, được phát hiện mới trong re-audit.
- Source: lib/core/src/files/atomic_file_writer.dart:192–208 coi mọi target.tmp/target.bak là owned staging và xóa nếu target hợp lệ; file_service.dart:_uniqueName không cấm một import trở thành sidecar của primary đã tồn tại.
- Evidence: exploratory_events.jsonl, hai case RA02 .bak/.tmp; cùng hai assertion cũng FAIL trên historical source. Artifact lưu source probe trong probes/audit_new_test.dart.txt.
- Reproduction: import document.txt = [1,2,3]; import riêng document.txt.bak = [9,8,7]; xác nhận đọc được file thứ hai; write document.txt = [4,5,6]. Lặp với .tmp.
- Expected: save primary giữ nguyên file nhập độc lập và bytes của nó. Actual: save thành công nhưng companion không còn tồn tại. Hai suffix đều tái hiện.
- Impact/data risk: mất binary không có confirmation; repository của file companion có thể còn trỏ tới file đã bị xóa.
- Reachability: Tools Compress/Share cho phép unknown input qua ToolContract và FileType.any ở tool_file_picker.dart:46, sau đó import/register tên gốc. Files picker chính giới hạn extensions; không tuyên bố mọi picker đều nhận .bak. Reproduction runtime ở FileService; đường vào any-file được trace từ source.
- Platforms: Windows confirmed. Atomic save logic dùng chung; chưa runtime probe biến thể này trên Android/iOS.
- Recommended fix: namespace staging có ownership riêng hoặc reserve/validate toàn bộ quan hệ primary–sidecar trong import/rename/recovery; không xóa file đăng ký độc lập chỉ vì suffix.
- Regression proposal: import/rename companion .tmp/.bak/.recovery trước và sau primary, save/delete/recover primary, xác nhận mọi unrelated binary/row/hash còn nguyên.
- Owner: Storage. Verification: **STILL FAILING**, không sửa trong audit.

## RA-03 — Idempotency cache không phân biệt storage target

- Module: Tool output persistence. Severity **P3** do hiện chỉ chứng minh ở API với hai store được cấu hình riêng; chưa thấy luồng UI mặc định đổi target theo cách này. Classification: confirmed service API regression.
- Source: lib/src/services/tool_output_store.dart:9 và :160–163. Expando toàn cục chỉ khóa theo identity của parts, không có repository/fileService target.
- Evidence: exploratory_events.jsonl RA03: cùng ID trả hai lần, destinationRows=0; cùng probe trên Task 04 PASS với destinationRows=1 và hai IDs khác nhau.
- Reproduction: tạo hai sandbox/repository độc lập; một ToolOutputDraft; store A.save(draft.parts), rồi store B.save(draft.parts).
- Expected: B có binary/row riêng và result thuộc B. Actual: B nhận lại FileItem ở A, không tạo row tại B.
- Impact/risk: sai target/result khi tái sử dụng draft với store khác; không chứng minh default UI single-library hiện làm mất dữ liệu.
- Platforms: Windows service runtime; cùng logic Dart trên các nền tảng khác chưa runtime probe.
- Recommended fix: scope operation state theo draft và identity của target, hoặc ràng buộc ownership target rõ trong API.
- Regression proposal: same target/draft dedupe; different target/draft tạo independent outputs; concurrent hai target; delete/retry semantics được quy định rõ.
- Owner: Output workflow. Verification: **REGRESSED**, không sửa trong audit.

## RA-04 — Hai test rollback/cancel còn kỳ vọng sandbox hoàn toàn rỗng

- Module: QA/storage integration. Severity **P2**. Classification: confirmed test-contract regression, không phải bằng chứng còn output binary sau rollback.
- Source: test/word_pdf/word_pdf_storage_test.dart:144 và :189 dùng directory isEmpty; storage coordination nay giữ .documentapp-operation.lock theo thiết kế.
- Evidence: host_events.jsonl có đúng hai case FAIL; storage_test_retry_events.jsonl tái hiện hai FAIL khi chạy riêng; hai test cùng ID/tên PASS ở Task 04.
- Reproduction: chạy nguyên file test trên source hiện tại.
- Expected: regression suite phải phân biệt output/staging mồ côi với coordination file được giữ có chủ đích. Actual: assert rỗng fail vì đúng một file lock; repository-empty assertion trước đó pass.
- Impact: full CI không xanh; che lẫn lỗi cleanup thực với thay đổi protocol.
- Risk: không có proof tài liệu nguồn bị mất ở hai failure này. Windows host confirmed.
- Recommended fix: trong task sửa được duyệt, cập nhật contract assertion kiểm tra không có document/.tmp/.bak/orphan và chỉ cho phép coordination file đúng namespace/size; không xóa lock đang dùng để làm test pass.
- Regression proposal: same unchanged failure/cancel scenarios, exact artifact whitelist, binary hashes và repository rows.
- Owner: QA/Storage. Verification: **REGRESSED**, tests không được sửa trong audit.

## RA-05 — OCR đổi ngôn ngữ thay native handle mà không recycle handle cũ

- Module: Android OCR dependency lifecycle. Severity **P2**. Classification: source-confirmed lifecycle gap; memory impact là **UNVERIFIED RISK**, không gọi là retained memory leak.
- Source: flutter_tesseract_ocr 0.4.31, FlutterTesseractOcrPlugin.java:58–61 gán baseApi mới khi language thay đổi; chỉ handle hiện tại được recycle ở detach dòng 40.
- Evidence: android_profile.log in TessBaseAPI was not terminated using recycle() khi benchmark đổi language; bản source resolved được lưu tại ocr_plugin_lifecycle_source.java.txt.
- Reproduction: OCR ngôn ngữ eng rồi vie/eng; source branch thay object mà không recycle object trước. Current Profile corpus thực sự đi qua đổi language.
- Expected: native handle cũ được release có kiểm soát khi không còn job dùng nó. Actual: việc dọn handle cũ phụ thuộc finalization; runtime in cảnh báo.
- Impact/risk: có thể tăng transient native memory khi đổi language nhiều lần. Chưa đo retained heap, chưa tái hiện OOM/crash và không quy endpoint RSS cho leak.
- Platforms: Android plugin source/log only; không suy ra iOS bị cùng lỗi.
- Recommended fix: upstream/native lifecycle review dưới serialized OCR queue, release old handle sau job hoàn tất trước thay language; benchmark retained/peak memory trước khi thay implementation.
- Regression proposal: nhiều vòng eng↔vie, native handle counts/disposal, exception/cancel, measured retained heap sau GC; không chỉ RSS endpoints.
- Owner: OCR/native integration và upstream dependency. Verification: **UNVERIFIED RISK về tác động**, không sửa dependency trong audit.

## RA-06 — Thumbnail mặc định bật, trái yêu cầu mặc định tắt trước đó

- Module: Settings/Home preview. Severity **P3**. Classification: confirmed requirements/default-policy mismatch; không phải regression mới của Tasks 05.x vì default này đã có trên historical source.
- Requirement: người dùng đã yêu cầu app mặc định tắt Show thumbnails trong lịch sử task; chưa có chỉ thị hủy yêu cầu đó.
- Source: lib/features/settings/src/settings_repository.dart:11 model default true và :71 fallback true; lib/src/app.dart:22 provider default true.
- Evidence: default_preferences_events.jsonl: modelDefault=true, missingStoreDefault=true; new isolated probe expected false FAIL. app_home.png cho thấy preview đang bật, nhưng screenshot không được dùng thay cho missing-store assertion vì AVD đã chạy các integration khác.
- Reproduction: tạo SettingsSnapshot mặc định và load SecureSettingsRepository với empty InMemorySecureValueStore.
- Expected: khi chưa có lựa chọn đã lưu, Show thumbnails false; preference true do người dùng bật vẫn được tôn trọng. Actual: hai đường default đều true.
- Impact: fresh/default preference không đúng yêu cầu; decode/preview tự bật trước khi người dùng opt in. Không chứng minh hỏng file hoặc leak.
- Platforms: runtime repository probe trên Windows; defaults là Dart chung Android/iOS, chưa làm fresh-iOS UI test.
- Recommended fix: trong task sửa được duyệt, đồng nhất model/provider/missing-invalid fallback theo default off; không reset giá trị explicit người dùng đã lưu.
- Regression proposal: empty store, malformed/missing field, startup provider, persisted true/false, runtime toggle và restart.
- Owner: Settings/preview. Verification: **STILL FAILING**; không sửa trong audit. Initial harness gọi nhầm tên model được giữ như wiring attempt, không tính là product test case.

## Triage và cách đếm

- 6 RA records mới: 4 product/service behavior defects, 1 test-contract regression, 1 native lifecycle risk. RA-01 liên kết FA-01, không đếm hai lần cùng family.
- 3 regression families được đối chiếu: RA-01 và RA-03 có cùng probe PASS trên historical source nhưng FAIL hiện tại; RA-04 gồm hai historical host cases PASS→FAIL. RA-02 có sẵn trên historical source. RA-05 không được gọi là regression.
- Open application/QA/risk families: **P0=0, P1=1, P2=4, P3=2**, gồm RA-01…RA-06 và FA-13.
- Delegated release gates: **P1=3** (FA-08/09/10), **P3=1** (FA-15). Thiếu entitlement evidence không được gọi là license violation.
- Tổng unique remaining families gồm gates: **P0=0, P1=4, P2=4, P3=3**. Những validation/platform gaps của finding đã sửa một phần vẫn được giữ ở matrix, không tự cộng thành bug mới.
- Nếu đếm mọi finding **chưa đóng đầy đủ về verification**, cộng sáu FA đã sửa một phần theo severity lịch sử: **P0=0, P1=7, P2=7, P3=3**. Đây là counter khác với reproduced bugs/risks/gates đang mở ở dòng trên; không gọi các verification gaps là sáu bug mới.

Không có fix, refactor, UI/engine/dependency change, ký release hoặc commit/push trong Task 05.8.
