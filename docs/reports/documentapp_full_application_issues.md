# DocumentApp — Full application issue register

Ngày: **2026-10-27 (Asia/Bangkok)**. Source: `73d99477e1cbe44b9b3fa162506db69192b55809`.

**AUDIT ONLY — chưa sửa lỗi.** Bảng gồm defect, release gate, risk và technical debt; không gọi tất cả là product bug. Severity/priority là đánh giá của audit. Không có P0 được chứng minh; các core-storage primitive có phạm vi caller/UI chưa xác minh được giữ P1, không suy diễn remote exploit.

| ID | Mức độ | Phân loại | Nội dung |
|---|---|---|---|
| FA-01 | P1 | Confirmed defect | Đường dẫn parent-segment vượt sandbox |
| FA-02 | P1 | Confirmed defect | Rename đồng thời ghi đè một tài liệu |
| FA-03 | P2 | Confirmed defect | Settings sai kiểu không fallback |
| FA-04 | P2 | Confirmed defect | Chữ ký méo theo selected placement |
| FA-05 | P1 | Confirmed defect | Bước chuẩn bị Print bỏ chữ ký annotation |
| FA-06 | P1 | Confirmed defect | Print từ output screen dùng bản cũ sau edit/save |
| FA-07 | P2 | Confirmed defect | Batch Save thất bại một phần rồi retry tạo duplicates |
| FA-08 | P1 | Confirmed release configuration defect | Release Android vẫn ký bằng debug key |
| FA-09 | P1 | Unverified license/distribution risk | SF Pro fonts được bundle, quyền phân phối chưa xác minh |
| FA-10 | P1 | Unverified license/distribution gate | Entitlement SuperDoc/Syncfusion chưa có bằng chứng release |
| FA-11 | P2 | Confirmed static usability/accessibility finding | Một số vùng chạm nhỏ |
| FA-12 | P2 | Confirmed static localization defect | Cloud và capture signature còn hardcoded English trong locale vi |
| FA-13 | P2 | Technical debt / test evidence gap | Shell golden suite không còn kiểm tra pixel |
| FA-14 | P2 | Unverified memory/resource risk | Thumbnail ảnh decode full-resolution trước khi thu nhỏ |
| FA-15 | P3 | Technical debt / documentation drift | Dependency/license matrix còn baseline cũ |

Tổng: **P0=0, P1=7, P2=7, P3=1**. Trong P1: 5 findings đã xác minh bằng test/static config và 2 license gates chưa có entitlement evidence. Không tính environment blockers/iOS chưa test như product defects.

Bằng chứng máy đọc: [issues.json](artifacts/full_application_audit/issues.json). Kết quả full suite và adversarial probes được tách riêng trong [báo cáo chính](documentapp_full_application_audit_report.md).

## FA-01 — Đường dẫn parent-segment vượt sandbox

- **Module/category:** lib/core/src/files/file_service.dart; Confirmed defect. **Severity:** P1. **Priority:** Trước release. **Verification:** Confirmed defect.
- **Platform/affected users:** Windows runtime; Android/iOS chưa tái hiện trực tiếp.
- **File/function/line:** `lib/core/src/files/file_service.dart:127`. **Evidence:** adversarial_windows_events.jsonl.
- **Tái hiện:** Tạo root/inside và sentinel ngoài root; tạo SandboxLocation bằng separator Windows với inside\..\sentinel.pdf; gọi read/write/delete.
- **Expected:** Cả ba thao tác từ chối bằng PermissionFailure. **Actual:** Đọc [1,2,3], ghi [9], xóa sentinel thành công.
- **Impact:** Core storage boundary bị vượt nếu caller cung cấp location chứa parent segments. Chưa chứng minh remote exploit hoặc đường UI nhận path tùy ý. **Data/security/privacy:** Có thể đọc/ghi/xóa file ngoài root; thử nghiệm chỉ dùng fixture. P1 vì phạm vi caller/UI chưa được chứng minh, không suy diễn exposure toàn thiết bị.
- **Frequency:** Tái hiện với separator Windows chuẩn; biến thể '/' ban đầu bị chặn.
- **Root cause/hypothesis:** _fileFor chỉ dùng absolute.path và startsWith(rootPrefix), không canonicalize/cấm parent segments.
- **Chỉ đề xuất:** Chuẩn hóa/canonicalize root và target, kiểm soát symlink theo platform; kiểm tra containment trước mọi thao tác.
- **Regression cần có:** Parent segments, mixed separators, sibling-prefix, symlink parent, case aliases; bảo đảm outside sentinel nguyên vẹn.
- **Phạm vi ước tính:** Vừa; core file boundary và caller location, cần platform regressions.

## FA-02 — Rename đồng thời ghi đè một tài liệu

- **Module/category:** lib/core/src/files/file_service.dart; Confirmed defect. **Severity:** P1. **Priority:** Trước release. **Verification:** Confirmed defect.
- **Platform/affected users:** Windows runtime; UI concurrency chưa tái hiện.
- **File/function/line:** `lib/core/src/files/file_service.dart:41`. **Evidence:** adversarial_windows_events.jsonl.
- **Tái hiện:** Import one.pdf=[1], two.pdf=[2]; Future.wait hai rename sang cùng target.pdf.
- **Expected:** Một rename thành công, một báo collision; còn đủ hai binary. **Actual:** Cả hai trả FileItem thành công; thư mục chỉ còn một binary. Tái hiện hai lần.
- **Impact:** Contract rename không ghi đè bị phá khi concurrent. Chưa chứng minh thao tác UI hiện tại phát được race này. **Data/security/privacy:** Data-loss primitive trong service; security không xác minh.
- **Frequency:** Hai probe runs đều tái hiện.
- **Root cause/hypothesis:** Check exists và source.rename là hai bước bất đồng bộ không cùng khóa/atomic reservation.
- **Chỉ đề xuất:** Serialize rename/collision reservation theo destination và phối hợp import/write; dùng no-replace primitive nếu platform có.
- **Regression cần có:** Rename cùng đích từ nhiều instance, rename-vs-import, rollback repository failure, source bytes.
- **Phạm vi ước tính:** Vừa; storage operation coordination.

## FA-03 — Settings sai kiểu không fallback

- **Module/category:** lib/features/settings/src/settings_repository.dart; Confirmed defect. **Severity:** P2. **Priority:** Wave 3 hoặc trước release nếu migration liên quan. **Verification:** Confirmed defect.
- **Platform/affected users:** Dart host; app startup static review.
- **File/function/line:** `lib/features/settings/src/settings_repository.dart:63`. **Evidence:** adversarial_windows_events.jsonl.
- **Tái hiện:** Persist JSON {"showThumbnails":"yes"}; gọi SecureSettingsRepository.load.
- **Expected:** Fallback defaults hoặc validate từng field. **Actual:** TypeError từ cast bool?; _restoreSettings ở lib/src/app.dart:85 không bắt lỗi này.
- **Impact:** Preferences hỏng/sai schema gây unhandled async error lúc restore; không kết luận app luôn crash. **Data/security/privacy:** Không mất document; có thể mất/không áp dụng preferences.
- **Frequency:** Deterministic với fixture sai kiểu.
- **Root cause/hypothesis:** Chỉ catch FormatException/ArgumentError; cast sai kiểu ném TypeError.
- **Chỉ đề xuất:** Validate field types và values trước khi tạo snapshot; có startup fallback có kiểm soát.
- **Regression cần có:** Mọi field sai kiểu, null, list JSON, invalid enum, persisted migration.
- **Phạm vi ước tính:** Nhỏ; serialization và startup error boundary.

## FA-04 — Chữ ký méo theo selected placement

- **Module/category:** lib/engines/pdf/src/pdf_mutation.dart; Confirmed defect. **Severity:** P2. **Priority:** Wave 3. **Verification:** Confirmed defect.
- **Platform/affected users:** PDF engine host.
- **File/function/line:** `lib/engines/pdf/src/pdf_mutation.dart:335`. **Evidence:** adversarial_windows_events.jsonl.
- **Tái hiện:** Chọn placement 100×100; thêm image signature 200×50.
- **Expected:** Giữ aspect 4:1 trong selected bounds theo yêu cầu signature fidelity. **Actual:** Annotation lưu aspect 1:1. Default placement đã giữ tỉ lệ nhưng placement do user chọn chưa giữ.
- **Impact:** Chữ ký viết tay bị stretch trước Save/Reopen. **Data/security/privacy:** Sai appearance; không thay bytes ảnh nguồn.
- **Frequency:** Deterministic khi selected box khác aspect ảnh.
- **Root cause/hypothesis:** addImage dùng rect/placement trực tiếp; addImageStamp stretch vào rect.
- **Chỉ đề xuất:** Fit signature theo aspect trong bounds hoặc có policy unlock ratio rõ ràng.
- **Regression cần có:** Default/selected/resize rect, crop origin, 0/90/180/270, portrait/landscape.
- **Phạm vi ước tính:** Nhỏ–vừa; phân biệt signature và image annotation tổng quát.

## FA-05 — Bước chuẩn bị Print bỏ chữ ký annotation

- **Module/category:** lib/src/services/word_print_settings.dart; Confirmed defect. **Severity:** P1. **Priority:** Trước release. **Verification:** Confirmed defect.
- **Platform/affected users:** Windows PDFium render + shared Dart print pipeline.
- **File/function/line:** `lib/src/services/word_print_settings.dart:100`. **Evidence:** print_annotation_events.jsonl; signed_pdf_before_print.png; signed_pdf_after_print.png.
- **Tái hiện:** Tạo PDF có image stamp đỏ; Save/Reopen bytes; buildWordPrintPdf với settings mặc định; render hai PDF.
- **Expected:** Bản in giữ appearance chữ ký đã nhìn thấy trong PDF. **Actual:** Source 16.281 pixel đỏ/1 annotation; output 0 pixel đỏ/0 annotation. Text còn, stamp biến mất.
- **Impact:** Mọi UI Print dùng pipeline này có thể thiếu image-based signature. Không kết luận tất cả annotation subtype đều đã thử. **Data/security/privacy:** Incorrect printed content; source không bị sửa.
- **Frequency:** Deterministic trên fixture.
- **Root cause/hypothesis:** createTemplate sao chép page content/resources, không nhập annotation appearance; pipeline không flatten annotation trước template.
- **Chỉ đề xuất:** Preserve/flatten appearance trên bản sao dành cho print, tôn trọng annotation visibility/print flags; không sửa source.
- **Regression cần có:** Image signature, ink, highlight, free text, forms; range/copies/n-up; PDFium visual comparison.
- **Phạm vi ước tính:** Vừa; PDF print correctness và render regression.

## FA-06 — Print từ output screen dùng bản cũ sau edit/save

- **Module/category:** lib/src/screens/tool_output_preview_page.dart; Confirmed defect. **Severity:** P1. **Priority:** Trước release. **Verification:** Confirmed defect.
- **Platform/affected users:** Flutter host widget + real file I/O; editor-route fixture.
- **File/function/line:** `lib/src/screens/tool_output_preview_page.dart:80`. **Evidence:** output_stale_verified_events.jsonl.
- **Tái hiện:** Save tool output → Open → editor-route fixture ghi bytes đã đổi vào file saved → Back → callback Print.
- **Expected:** WordPrintSheet nhận phiên bản file vừa chỉnh sửa/lưu. **Actual:** usesCurrent=false, usesOriginal=true. Share dùng cùng _selected.readBytes nhưng chưa chạy share-sheet riêng.
- **Impact:** User có thể in bản chưa ký/chưa chỉnh sửa sau khi vừa lưu editor. **Data/security/privacy:** Sai phiên bản xuất đi; không mất file sửa đã lưu.
- **Frequency:** Deterministic trong final widget wiring probe; không phải real editor/native Print E2E.
- **Root cause/hypothesis:** _savedItems giữ path mới nhưng _print/_share/_preview vẫn dùng immutable draft parts ban đầu.
- **Chỉ đề xuất:** Sau return editor, refresh saved output source/version; đọc snapshot authoritative nhất quán cho preview/share/print.
- **Regression cần có:** Save→Annotate/Sign→Save→Back→Print/Share; multi-output; unsaved-edit policy.
- **Phạm vi ước tính:** Vừa; output ownership/versioning, không cần đổi engine.

## FA-07 — Batch Save thất bại một phần rồi retry tạo duplicates

- **Module/category:** lib/src/services/tool_output_store.dart; Confirmed defect. **Severity:** P2. **Priority:** Wave 2. **Verification:** Confirmed defect.
- **Platform/affected users:** Host real temp filesystem + Drift + injected repository failure.
- **File/function/line:** `lib/src/services/tool_output_store.dart:88`. **Evidence:** output_workflow_retry_events.jsonl (batch case).
- **Tái hiện:** Hai output parts; repository.save thất bại ở lần thứ hai; retry store.save cùng batch.
- **Expected:** Rollback hoặc retry idempotent có kết quả hai output nhất quán. **Actual:** Có 4 binary và 3 records thay vì 2; output thứ hai lần đầu là orphan.
- **Impact:** Save báo lỗi nhưng đã publish một phần; retry sinh bản sao và tốn storage. **Data/security/privacy:** Không overwrite source; partial publication/orphan data.
- **Frequency:** Hai batch probe runs tái hiện với injected failure.
- **Root cause/hypothesis:** Import binary và register từng part không có rollback/journal/idempotency; UI chỉ ghi _savedItems sau cả batch.
- **Chỉ đề xuất:** Thiết kế transaction/operation journal hoặc rollback đúng ownership; giữ state phần đã commit để retry an toàn.
- **Regression cần có:** Fail ở part đầu/giữa/cuối, persist failure, retry/restart, staged cleanup và source preservation.
- **Phạm vi ước tính:** Vừa; output persistence boundary.

## FA-08 — Release Android vẫn ký bằng debug key

- **Module/category:** android/app/build.gradle.kts; Confirmed release configuration defect. **Severity:** P1. **Priority:** Release gate. **Verification:** Confirmed release configuration defect.
- **Platform/affected users:** Android release configuration.
- **File/function/line:** `android/app/build.gradle.kts:40`. **Evidence:** Static source inspection; Android Profile build logs.
- **Tái hiện:** Đọc buildTypes.release.signingConfig và applicationId mặc định.
- **Expected:** Release candidate có application identity/signing được publisher phê duyệt. **Actual:** release dùng signingConfigs.debug; mặc định com.example.document_app. Chưa tạo AAB release hoặc signing key.
- **Impact:** Build Profile pass không chứng minh store-ready release artifact. **Data/security/privacy:** Distribution identity/signing gate; không chứng minh private signing key đã lộ.
- **Frequency:** Mọi release dùng config hiện tại.
- **Root cause/hypothesis:** Scaffold release TODO chưa hoàn thành.
- **Chỉ đề xuất:** Publisher cấu hình signing/application ID và kiểm tra release artifact; chỉ làm ở task fix riêng.
- **Regression cần có:** Signed AAB certificate/manifest inspection, clean install/upgrade smoke.
- **Phạm vi ước tính:** Nhỏ ở config, cần quyền/chứng thư và xác nhận publisher.

## FA-09 — SF Pro fonts được bundle, quyền phân phối chưa xác minh

- **Module/category:** pubspec.yaml; Unverified license/distribution risk. **Severity:** P1. **Priority:** Release gate. **Verification:** Unverified license/distribution risk.
- **Platform/affected users:** Mọi build có bundled fonts, đặc biệt Android.
- **File/function/line:** `pubspec.yaml:106`. **Evidence:** Bundled assets/fonts/sf_pro; https://developer.apple.com/fonts/.
- **Tái hiện:** Đối chiếu font assets/pubspec với điều khoản nguồn và entitlement publisher.
- **Expected:** Có quyền embedding/distribution cho đúng font binary và platforms. **Actual:** SF Pro OTF được bundle; không tìm thấy bằng chứng quyền riêng trong repository. Trang Apple đặt hạn chế embedding/non-Apple; chưa có hồ sơ font gốc để kết luận pháp lý cuối.
- **Impact:** Commercial distribution cần publisher xác nhận quyền. **Data/security/privacy:** License/store risk; không tự tuyên bố vi phạm đã được pháp lý xác nhận.
- **Frequency:** Build assets khai báo font hiện tại.
- **Root cause/hypothesis:** Bằng chứng redistribution permission chưa được lưu.
- **Chỉ đề xuất:** Legal/publisher review đúng font license; cung cấp entitlement hoặc chọn font có quyền phù hợp ở task được duyệt.
- **Regression cần có:** Notice/assets audit cho từng platform và typography regression nếu thay font.
- **Phạm vi ước tính:** Phụ thuộc publisher/legal, không ước lượng thời gian.

## FA-10 — Entitlement SuperDoc/Syncfusion chưa có bằng chứng release

- **Module/category:** tools/word_editor/package.json; Unverified license/distribution gate. **Severity:** P1. **Priority:** Release gate. **Verification:** Unverified license/distribution gate.
- **Platform/affected users:** Commercial distribution Android/iOS.
- **File/function/line:** `tools/word_editor/package.json:12; pubspec.yaml:28`. **Evidence:** assets/word_editor/SUPERDOC-LICENSE.txt; resolved Syncfusion LICENSE; docs/reports/documentapp_final_release_checklist.md; https://www.syncfusion.com/products/communitylicense.
- **Tái hiện:** Đối chiếu resolved versions với hồ sơ AGPL/commercial SuperDoc và Syncfusion Community/commercial.
- **Expected:** Publisher chứng minh lựa chọn license và hoàn tất nghĩa vụ distribution. **Actual:** SuperDoc 1.47.2 bundle AGPLv3; Syncfusion 33.2.13 có điều kiện license; checklist hiện vẫn chưa tick gate. Repo không chứng minh entitlement của tổ chức.
- **Impact:** Không thể clear legal release gate từ test/build pass. **Data/security/privacy:** Chưa kết luận tổ chức không có license ngoài repo.
- **Frequency:** Áp dụng các bản build ship dependencies hiện tại.
- **Root cause/hypothesis:** Thiếu entitlement/compliance evidence trong release record.
- **Chỉ đề xuất:** Publisher/legal cung cấp approval và notices phù hợp; xác minh toàn bộ điều kiện, không chỉ doanh thu/developer count.
- **Regression cần có:** Resolved SBOM/notices/entitlement manifest audit.
- **Phạm vi ước tính:** Phụ thuộc tài liệu publisher/legal.

## FA-11 — Một số vùng chạm nhỏ

- **Module/category:** lib/src/screens/home_recent_widgets.dart; Confirmed static usability/accessibility finding. **Severity:** P2. **Priority:** Wave 3. **Verification:** Confirmed static usability/accessibility finding.
- **Platform/affected users:** Flutter UI; TalkBack/VoiceOver NOT TESTED.
- **File/function/line:** `lib/src/screens/home_recent_widgets.dart:63; lib/src/screens/tool_success_widgets.dart:74`. **Evidence:** SizedBox View all 68×18; close button constraints 32×32.
- **Tái hiện:** Kiểm tra constraints của View all và Close result; kiểm tra thao tác bằng ngón tay trên phone.
- **Expected:** Tap target đủ lớn theo guideline platform, visual icon có thể nhỏ. **Actual:** Hit region bị giới hạn 18px height/32×32 trong các widget này.
- **Impact:** Người hạn chế vận động dễ bấm hụt; không suy diễn toàn app fail accessibility. **Data/security/privacy:** Không có document-loss/security impact được chứng minh.
- **Frequency:** Luôn có constraints này khi widget render.
- **Root cause/hypothesis:** Visual dimensions được dùng trực tiếp làm interactive constraints.
- **Chỉ đề xuất:** Mở rộng vùng hit-test/semantics mà giữ layout visual; chạy accessibility guidelines.
- **Regression cần có:** Android/iOS target guideline, large text, keyboard focus, screen reader.
- **Phạm vi ước tính:** Nhỏ, UI scoped.

## FA-12 — Cloud và capture signature còn hardcoded English trong locale vi

- **Module/category:** lib/src/screens/cloud_files_page.dart; Confirmed static localization defect. **Severity:** P2. **Priority:** Wave 3. **Verification:** Confirmed static localization defect.
- **Platform/affected users:** EN/VI Flutter UI; live OAuth NOT TESTED.
- **File/function/line:** `lib/src/screens/cloud_files_page.dart:189; lib/src/widgets/signature_capture_dialog.dart:117`. **Evidence:** Const Text Connect/Parent folder/Refresh/Upload file/Load more; Draw signature/Clear/Use signature.
- **Tái hiện:** Chọn Vietnamese, vào Cloud screen hoặc capture signature.
- **Expected:** Các nhãn app-owned có bản dịch tương ứng khi đã hỗ trợ VI. **Actual:** Một số nhãn luôn English. Không thấy bằng chứng lỗi Vietnamese xuất hiện trong English ở các path này.
- **Impact:** Localization chưa hoàn chỉnh; English-first vẫn hoạt động. **Data/security/privacy:** Không có data-loss/security impact.
- **Frequency:** Deterministic từ constant strings.
- **Root cause/hypothesis:** Chưa đưa nhãn vào localization layer.
- **Chỉ đề xuất:** Bổ sung keys dùng hệ thống l10n hiện có trong task fix riêng.
- **Regression cần có:** EN/VI locale, long labels, font scale, all dialog actions.
- **Phạm vi ước tính:** Nhỏ–vừa; strings và UI regression.

## FA-13 — Shell golden suite không còn kiểm tra pixel

- **Module/category:** test/goldens/shell_golden_test.dart; Technical debt / test evidence gap. **Severity:** P2. **Priority:** Trước khi dùng golden làm release gate. **Verification:** Technical debt / test evidence gap.
- **Platform/affected users:** Host tests.
- **File/function/line:** `test/goldens/shell_golden_test.dart:56`. **Evidence:** Test source; eight shell cases pass layout assertions.
- **Tái hiện:** Đọc shell test body: không còn matchesGoldenFile; Word chrome goldens vẫn có.
- **Expected:** Báo cáo phân biệt layout smoke và screenshot comparison. **Actual:** Tên golden dễ khiến người đọc tưởng đã so pixel, nhưng chỉ kiểm tra AppShell/OfficeFixture tồn tại và không exception. Comment nêu việc này từng được user yêu cầu.
- **Impact:** Visual nav/background regression không được shell suite phát hiện. **Data/security/privacy:** Không phải defect renderer đã xác nhận; không tự bật lại image generation trong audit.
- **Frequency:** Mọi shell suite run hiện tại.
- **Root cause/hypothesis:** Pixel comparison đang tạm dừng theo comment.
- **Chỉ đề xuất:** Publisher quyết định gate visual và phê duyệt coverage phù hợp; đặt tên/report đúng tính chất.
- **Regression cần có:** Runtime backdrop/list-under-nav và light/dark/locale/screensize screenshot baseline khi được duyệt.
- **Phạm vi ước tính:** Nhỏ về test contract; cần decision về visual gate.

## FA-14 — Thumbnail ảnh decode full-resolution trước khi thu nhỏ

- **Module/category:** lib/src/services/document_thumbnail_service.dart; Unverified memory/resource risk. **Severity:** P2. **Priority:** Wave 3, benchmark trước khi sửa. **Verification:** Unverified memory/resource risk.
- **Platform/affected users:** All thumbnail image paths; low-RAM physical NOT TESTED.
- **File/function/line:** `lib/src/services/document_thumbnail_service.dart:103`. **Evidence:** decodeImage trước copyResize; _render đọc toàn bộ bytes.
- **Tái hiện:** Dùng ảnh camera có rất nhiều pixels qua library preview trên máy ít RAM; đo peak RSS.
- **Expected:** Có budget/metadata guard và bounded decode phù hợp. **Actual:** Cache có giới hạn 64 và queue serialize nhưng mỗi ảnh decode full-size trước resize 288px; chưa chủ động gây OOM.
- **Impact:** Có nguy cơ spike memory với ảnh lớn; chưa phải memory leak hoặc OOM đã tái hiện. **Data/security/privacy:** Resource exhaustion; document corruption chưa thấy.
- **Frequency:** Phụ thuộc input; static risk.
- **Root cause/hypothesis:** Resize output không giới hạn allocation của decoder đầu vào.
- **Chỉ đề xuất:** Đo trên fixture/thiết bị thật rồi thêm pixel/byte budgets hoặc decoder thumbnail phù hợp.
- **Regression cần có:** Large-resolution image, malformed headers, repeated gallery scroll, sampled peak và cleanup.
- **Phạm vi ước tính:** Vừa; performance verification bắt buộc.

## FA-15 — Dependency/license matrix còn baseline cũ

- **Module/category:** docs/package-license-matrix.md; Technical debt / documentation drift. **Severity:** P3. **Priority:** Wave 4 hoặc cùng release compliance. **Verification:** Technical debt / documentation drift.
- **Platform/affected users:** Release documentation.
- **File/function/line:** `docs/package-license-matrix.md:19`. **Evidence:** Matrix ghi pdfrx 2.2.24/Flutter3.35/Dart3.9; lock hiện 2.4.8 và runtime 3.47.8/3.13.7.
- **Tái hiện:** Đối chiếu matrix với pubspec.lock và flutter --version.
- **Expected:** Release evidence đúng resolved versions và không có candidate trùng lặp gây hiểu nhầm. **Actual:** Một số rows pending/trùng và baseline cũ.
- **Impact:** Có thể review sai nghĩa vụ/platform compatibility nếu chỉ dựa vào matrix. **Data/security/privacy:** Không chứng minh runtime bug.
- **Frequency:** Static deterministic.
- **Root cause/hypothesis:** Tài liệu lịch sử chưa reconcile toàn bộ.
- **Chỉ đề xuất:** Regenerate/review versioned matrix/SBOM/notice list sau approval.
- **Regression cần có:** So version/license records với exact release lockfile.
- **Phạm vi ước tính:** Nhỏ về documentation; entitlement vẫn là gate riêng FA-10.

## Environment blockers và limitations không tính vào tổng bug

- iOS build/runtime, physical Android/iPhone/iPad, real camera/stylus, TalkBack/VoiceOver, physical printer: NOT TESTED/BLOCKED bởi môi trường Windows và thiếu thiết bị.
- Live provider OAuth/cloud transfer: NOT TESTED, chỉ mocks được chạy. Không dùng tài khoản hoặc tài liệu riêng tư.
- Office/LibreOffice visual reference: chưa xác lập renderer tin cậy trong audit hiện tại; semantic coverage không đồng nghĩa visual parity.
- Shell renderer package còn prerelease; chỉ ghi limitation/platform risk, không kết luận true refraction hoạt động trên mọi GPU.
- OCR công thức/two-column phức tạp và iOS không có hOCR geometry là feature limitations có báo cáo riêng; không cộng thêm bug từ những capability app chưa hứa hỗ trợ.
- Các attempt harness treo/nhấn trước route settle nằm trong log thô, không được dùng làm bằng chứng defect. Chỉ final probes có observation đúng mục tiêu được dùng.
