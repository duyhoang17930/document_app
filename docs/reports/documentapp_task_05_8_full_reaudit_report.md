# Task 05.8 — Final full application re-audit

Ngày 2026-10-28, Asia/Bangkok. **STRICT AUDIT ONLY.** Không sửa production source, repository tests, goldens, configuration, dependency/lockfile hoặc release settings.

## 1. Executive summary

**Functional readiness: NOT READY. Overall store readiness: NOT READY.** Re-audit tìm thấy một lỗi mất binary khi tên file nhập riêng trùng staging .bak/.tmp (RA-02). Đồng thời có regression validation ở rename cùng tên, một API idempotency bị lẫn storage target, hai host-test contract failures, và một native OCR lifecycle risk cần đo thêm.

Kết quả current run là **785 PASS, 10 FAIL, 25 SKIPPED, 1 BLOCKED**, tổng 821 case records theo quy tắc bên dưới. Mười FAIL gồm năm assertion của probe mới, hai host assertions về coordination lock, và ba historical assertions còn giữ giả định cũ. Chúng không tương đương mười product bugs. Các failure nguyên bản vẫn được lưu và tính; supplemental semantic checks không được dùng để sửa expected assertions hoặc làm xanh tổng.

Trong FA-01…FA-15 có **3 FIXED VERIFIED, 6 FIXED PARTIALLY VERIFIED, 1 REGRESSED, 1 KNOWN LIMITATION, 4 DELEGATED RELEASE GATE**. Có 6 RA records mới: bốn behavior/default-policy defects, một test-contract regression, một lifecycle risk. RA-01 và FA-01 cùng family, không cộng hai lần vào severity.

Tài liệu đi kèm: [issue register](documentapp_task_05_8_issue_register.md), [release checklist](documentapp_task_05_8_release_checklist.md), [machine summary](artifacts/task_05_8/audit_final_summary.json).

## 2. Source revision và môi trường

- HEAD: 73d99477e1cbe44b9b3fa162506db69192b55809. Worktree đã dirty bởi Tasks 05.1–05.6; vì HEAD chưa đổi, HEAD riêng lẻ không nhận diện đủ source được audit.
- Đã hash **1.245 files** ngoài vùng report được phép. SHA-256 của manifest trước chạy: c5c5857159d9bf8842f1473ad757022a5596a4461714e7cc71cf2c11f246e0f5. [Integrity verification](artifacts/task_05_8/source_integrity_verification.json) kiểm tra lại contents và file mới ngoài reports.
- Flutter 3.47.8 stable, Dart 3.13.7; Windows host. Không upgrade SDK/dependency.
- Host scratch: C:/Users/dangh/AppData/Local/Temp/documentapp-reaudit-05_8-20261028. Android scratch: D:/FAU_App/DocumentApp/audit_scratch/task_05_8_app, ngoài production Git repository.
- AVD Audit058 có userdata mới trên D, cùng Pixel 7 configuration, Android 17/API 37.1, x86_64, 1080×2400, khoảng 1.92 GiB RAM. Chỉ thao tác emulator-5556; emulator-5554 của người dùng được giữ nguyên. Initial read-only second-instance attempt và C-disk-space blocker có log; fresh AVD trên D chạy thành công.
- Android Profile runtime chạy khi airplane mode bật. Không dùng live cloud account, tài liệu riêng tư hoặc máy in thật. Synthetic JPEG fixture assets chỉ thêm trong scratch để đo thumbnail.

## 3. Feature inventory so với Task 04

[Current inventory](artifacts/task_05_8/feature_inventory_current.json) đối chiếu 173 capability/entry-point records cũ thuộc 15 modules với source hiện tại; source paths đều còn tồn tại. Router và Tools catalog được parse lại: **13 routes, 17 tools**. Source diff của 05.x chủ yếu bổ sung safety behavior trong capability hiện có: locking, transactional batch, signature fitting, preference decoding và bounded thumbnails.

173 là số records phân nhóm để trace, có overlap engine/tool entry; không phải 173 engine độc lập hoặc 173 runtime PASS. Presence của source path cũng không được coi là executed coverage. Route mới/tool mới không được tìm thấy trong lần reconcile này. Cloud Files được push từ provider workflow; app không có Login/Register riêng. OAuth là authorization với provider.

## 4. Historical baseline comparison

| Chỉ số | Task 04 lịch sử | Current run |
|---|---:|---:|
| Host suites / case records | 151 / 736 | 155 / 792 |
| Host PASS / FAIL / SKIP | 712 / 0 / 24 | 765 / 2 / 25 |
| Android Profile cases | 7 PASS | 15 PASS |
| Historical adversarial raw | 0 PASS / 7 FAIL | 4 PASS / 3 FAIL |
| New adversarial assertions | Chưa có | 5 FAIL thuộc 4 behavior/default-policy findings |
| Measured Dart coverage | 72.08% | 72.53% |

Có 734 historical host identities khớp theo suite/name, hai identity được thay tên/tách phạm vi ở settings và signature. Hai matched identities đổi PASS→FAIL chính là rollback/cancel directory-empty assertions. 58 current identities mới bao gồm replacement cases; không gọi toàn bộ 58 là capability mới. [Comparison JSON](artifacts/task_05_8/historical_host_comparison.json) lưu từng identity, tránh suy luận chỉ từ tổng count.

Để phân loại regression mới, chạy cùng exploratory probes trên retained Task 04 scratch source: same-name outside rename và cross-target store từng PASS, nay FAIL. Sidecar collision .bak/.tmp FAIL cả trước lẫn sau, nên là phát hiện mới của lỗi đã có sẵn.

## 5. Test totals và coverage

| Nhóm current execution | Records | PASS | FAIL | SKIP | BLOCKED |
|---|---:|---:|---:|---:|---:|
| Full host unit/widget suite | 792 | 765 | 2 | 25 | 0 |
| Additional actual Settings route host probe | 1 | 1 | 0 | 0 | 0 |
| Android Profile integration | 15 | 15 | 0 | 0 | 0 |
| Seven historical probes, nguyên assertions | 7 | 4 | 3 | 0 | 0 |
| New behavior/default-policy probes | 5 | 0 | 5 | 0 | 0 |
| Legacy/full thumbnail A/B workload bị dừng vì memory pressure | 1 | 0 | 0 | 0 | 1 |
| **Tổng** | **821** | **785** | **10** | **25** | **1** |

Không cộng hidden setup/teardown, benchmark iterations, observer retries, manual screenshots, ba semantic supplemental checks, năm-case isolated retry của storage-test file, bốn diagnostic probes trên historical source, initial compile wiring của default-settings probe hoặc các asset/offscreen/timing attempts của picker harness. Hai environment-blocked groups khác là iOS và physical-device verification, không được giả thành automated cases rồi cộng vào 821. Những workflow chưa chạy được ghi NOT TESTED.

Full host exit code 1 được giữ. Hai failures tái hiện khi chạy riêng, không sửa test. Analyzer current run **No issues found**. Không chạy format làm thay source trong audit.

[LCOV](artifacts/task_05_8/coverage.lcov) đo 275 Dart files: **22.917 hit / 31.595 measured executable lines = 72.53%**, loại generated g.dart/AppLocalizations như baseline. Denominator thay đổi theo source; đây là measured-file host coverage, không gồm native, JavaScript, Android/iOS runtime hoặc toàn bộ app không được instrument. [Host cases](artifacts/task_05_8/host_cases.csv) giữ skip reasons và errors.

## 6. FA-01 đến FA-15 status matrix

| ID | Old status | Current status | Evidence | Remaining risk | Owner |
|---|---|---|---|---|---|
| FA-01 | Confirmed escape | **REGRESSED** | historical traversal PASS; new RA01 FAIL | Same-name no-op skips validation; external TOCTOU residual | Storage |
| FA-02 | Rename data loss | **FIXED PARTIALLY VERIFIED** | host file safety, semantic recheck, Android storage | Cooperative locking; crash/external-writer limits | Storage |
| FA-03 | Settings throws | **FIXED VERIFIED** | repository/startup settings host tests | Apple startup/upgrade gap | Settings |
| FA-04 | Signature stretch | **FIXED PARTIALLY VERIFIED** | host API/geometry; Android 4 rotations | Legacy signature markers, full CropBox/viewer matrix | PDF |
| FA-05 | Print drops stamp | **FIXED PARTIALLY VERIFIED** | raw print probe and Android pixel evidence | Every subtype/layout combination chưa phủ | Print |
| FA-06 | Stale saved output | **FIXED PARTIALLY VERIFIED** | actual output bytes parsed in widget/resolver tests | Real editor multi-part/Save As/native Share chain | Output |
| FA-07 | Batch retry duplicates | **FIXED PARTIALLY VERIFIED** | batch/rollback/cancel host, semantic recheck | Cross-target RA03; no durable crash journal | Output/storage |
| FA-08 | Debug release signing | **DELEGATED RELEASE GATE** | build.gradle.kts:40 | Approved release artifact evidence missing | Release team |
| FA-09 | Font entitlement unverified | **DELEGATED RELEASE GATE** | SF Pro still bundled | Publisher sign-off missing | Release/legal |
| FA-10 | Library entitlement unverified | **DELEGATED RELEASE GATE** | Existing exact packages/bundles | Compliance approval missing | Release/legal |
| FA-11 | Small tap targets | **FIXED VERIFIED** | 68×48, 48×48, semantics/large-text host | Device screen reader not tested | UI/QA |
| FA-12 | Hardcoded localized labels | **FIXED VERIFIED** | EN/VI render/switch/persistence tests | Full manual localization/live provider gap | Localization |
| FA-13 | Shell pixels disabled | **KNOWN LIMITATION** | Test source and 8 smoke results | No automated shell pixel gate | QA/UI |
| FA-14 | Full-resolution thumbnail risk | **FIXED PARTIALLY VERIFIED** | Production-only Android probe PASS | Legacy A/B BLOCKED; no retained-heap/low-end certification | Performance |
| FA-15 | License matrix drift | **DELEGATED RELEASE GATE** | Matrix still has historical/pending entries | Exact release matrix/handoff missing | Release team |

Chi tiết source/line, severity, reproduction và owner cho mọi open/new finding nằm trong [issue register](documentapp_task_05_8_issue_register.md). Fixed-partial không được chuyển thành fully verified chỉ vì emulator pass.

## 7. Seven historical adversarial probes

| Scenario | Task 04 | Raw current | Supplemental observation |
|---|---|---|---|
| Sandbox parent-segment read/write/delete | FAIL | PASS | PermissionFailure; sentinel không bị thay |
| Concurrent rename cùng destination | FAIL | FAIL | Raw đếm cả coordination lock; semantic check có đúng 2 documents, một winner, payloads {1,2} |
| Wrong-type settings JSON | FAIL | PASS | Load hoàn tất; broader malformed/enum/startup tests pass |
| Signature aspect in selected square | FAIL | FAIL | Raw gọi generic addImage; current signature workflow gọi addSignatureImage: 4:1, generic vẫn 1:1 theo bounds |
| Image-stamp appearance khi Print | FAIL | PASS | Source/output 16,281 red pixels; source annotation 1, prepared annotation 0 |
| Save→Edit→Back→Print latest output | FAIL | PASS | usesCurrent=true, usesOriginal=false |
| Partial batch failure→retry | FAIL | FAIL | Raw total directory count có lock; supplemental check đúng 2 binary/2 rows và same IDs khi retry sau success |

Các original expected assertions không được đổi hoặc xóa. [Raw events](artifacts/task_05_8/historical_probes_events.jsonl), [supplemental events](artifacts/task_05_8/exploratory_events.jsonl) và bản source probe đều có trong evidence. Không cộng supplemental checks lần nữa vào totals; không gọi raw suite green.

## 8. Task 05.1–05.6 regression

- **05.1:** host kiểm tra separators/absolute/sibling-prefix/root rejection, source preservation, cooperative concurrency nhiều instances/isolate, rollback và rename-vs-other-operations. Android kiểm tra traversal và symlink sentinel, concurrent rename. RA-01 là nhánh mới chưa được guard; RA-02 cho thấy namespace staging chưa an toàn với unrelated file. Advisory lock không ngăn actor filesystem chủ động và không tạo transaction ACID filesystem/DB.
- **05.2:** current host xác minh print flags, annotations, page/layout counts, saved-version resolver, edit/rename/back/preview/print/share bytes. Android pixel tests xác minh stamp thường/xoay và signature aspect 0/90/180/270. Chưa có pixel oracle đủ mọi subtype/CropBox/N-up/booklet combination.
- **05.3:** current store tests kiểm tra repository/filesystem/validation failures, retry, cancellation, concurrent batches, exact rows/binaries/source bytes. Same draft/target dedupe pass; RA-03 phát hiện thiếu scope giữa targets. Recoverable exception pass không chứng minh OS kill/disk-full/power-loss atomicity.
- **05.4:** fitted signature bounds, repeated resize, CropBox/coordinate tests, Save/Reopen và generic image behavior pass; Android pixel proof bốn rotations được tạo mới. Không biến image signature thành cryptographic signature.
- **05.5:** invalid enum/wrong-type/null/missing/malformed settings, valid fields preserved, startup restore; View all/Close size/semantics; EN/VI cloud/signature strings và locale changes pass ở host. Không coi đó là TalkBack/VoiceOver/live OAuth pass.
- **05.6:** production-only Android probe pass toàn bộ correctness assertions, thêm bốn large-image assertions; 12/24 MP JPEG, alpha/EXIF, corrupt fallback, first-page PDF, Office fallback, dedupe, cache eviction và save/rename/delete. Original legacy A/B bị dừng an toàn, không chỉnh production để chạy benchmark.

## 9. All 17 Tools — current functional results

PASS trong bảng chỉ cho level/fixture đã chạy. Không có blanket PASS cho Input→Save→Open→Reopen→Share/Print của cả 17 tool.

| Tool | Current assertion/output evidence | End-to-end / remaining gap |
|---|---|---|
| Word→PDF | Android native 3/13 pages, text/table/image/ink/header/footer, changed snapshots/settings misses, cache hit, cancel; source unchanged | Native print preview thực có case riêng; arbitrary Office visual parity chưa có |
| Excel→PDF | Host 9 XLSX fixtures: readable PDF/text coverage/source preservation; chart cases trong suite | Print area/page breaks/paper/margins/Excel layout parity chưa được chứng nhận; full native tool chain chưa chạy |
| Slides→PDF | Host 7 PPTX fixtures, missing-text and chart semantics regressions pass | Advanced fonts/shape/chart styling và Office pixels chưa independent oracle |
| PDF→Word | Host reconstruction/OOXML and Android OCR→WebView edit/save/reopen pass | Unicode math editable khi supported; không OMML; complex scan giữ image fallback; browser opt-in không biến skip thành pass |
| PDF→Image | Android six-page orientation/annotation/dimensions corpus; 1/10/50-page 150/200/300 DPI; corrupt/password/cancel/cleanup | Không chứng nhận color management/ICC/overprint hoặc native Share toàn bộ batch |
| Images→PDF | Host/Android direct JPEG, EXIF, alpha, order/count and source; 1/10/30/50 images | Camera-size/CMYK/ICC/full native save/share chain không toàn diện |
| Scan Document | Host permission/review/crop/rotate/grayscale/cancel/ownership, synthetic Android scan/OCR | Physical capture/corner accuracy/dewarping NOT TESTED |
| Annotate PDF | Host mutation/Save/Reopen; Android document journey | Mọi UI subtype và external-PDF form appearance chưa toàn diện |
| Sign PDF | New API aspect/resize/Save/Reopen; Android PDFium after print four rotations | Image-based signature; legacy aspect repair/cryptographic signing không được hứa hỗ trợ |
| Merge PDF | Host order/page count/validation/source assertions | Full Android Tools→result→native receiver NOT TESTED |
| Split PDF | Host inclusive ranges/output validity/name/password validation | Full UI multi-output edits/Print/Share NOT TESTED |
| Lock PDF | Host encrypted output reopens đúng password, wrong password rejected | Không cryptographic certification; licensing gate riêng |
| Unlock PDF | Host valid/wrong password/output/source assertions | Không bao phủ mọi encryption revision/viewer |
| Print | Host layout/flags/current-output data; Android prepared pixels; native Android PrintActivity hai visits với rendered 3-page preview | Không physical printer, iOS, mọi entry point/settings combination |
| Share | Host transport/bytes/name/resolver assertions | Native receiver access/delivery NOT TESTED; Compress/Share any-file import liên quan RA-02 |
| Compress Files (ZIP) | Host archive content/name/order/source assertions | Đây là ZIP, không PDF compression. Any-file import naming hazard RA-02 vẫn còn |
| Recognize Text/OCR | Real Android eng/vie corpus, searchable PDF geometry/extraction/save/reopen, cancel/cleanup/batches | Formula OCR fallible; iOS geometry fallback; native lifecycle risk RA-05 |

Office host outputs có [metrics mới](artifacts/task_05_8/office_pdf_host_metrics.json), Images→PDF có [host metrics mới](artifacts/task_05_8/images_to_pdf_host_metrics.json). Semantic validity không đồng nghĩa visual fidelity.

## 10. Full-app functional testing

Full host suite phủ startup/settings restore, Home recent/search/favorites/filter/select, Quick Actions naming/cancel/validation/double submit, Files/provider/import contracts, Templates, DOCX/XLSX/PPTX/PDF editors, navigation/scroll/motion, output/recovery và cloud mocks. Android chạy current document journeys, reactive Home refresh, native viewer lifecycle, actual WebView open/save/reopen và conversion services.

Không có Login/Register trong router/source inventory; không tạo auth cases giả. Drive/Dropbox là provider authorization; không có live account execution. Hidden/unreachable handlers không được tính là public UI feature đã pass.

Các source modules đã trace được nối với case names trong host_cases.csv/android_cases.json. Các lỗi filesystem mới không bị phủ nhận bởi việc các editor/save test thông thường pass.

## 11. Non-functional testing

| Lĩnh vực | Current evidence | Giới hạn |
|---|---|---|
| Static correctness | Analyzer sạch | Không chứng minh output semantics |
| Performance | Profile service/editor/preview/native-print metrics mới | Fresh AVD, hai emulator cùng host, software graphics/cache/lifecycle khác baseline; không có controlled physical-device p95 |
| Memory | Production thumbnails có target-size frame/budgets; RSS samples; OCR batches cleanup | Legacy A/B gây severe pressure bị dừng; không chứng minh retained leak hoặc không leak |
| Reliability | Failure/cancel/retry/concurrency assertions, exact file/row checks | Sidecar data-loss FAIL; OS kill/disk-full/power-loss/soak chưa chạy |
| Security/privacy | Containment, ZIP/OOXML contracts, loopback/CSP/OAuth static review | Same-name boundary regression; no full pentest/packet capture/live cloud |
| Accessibility/localization | Small/large viewport, text scale, semantic actions, EN/VI host tests | Device screen reader/contrast/full manual localization chưa chạy |
| Maintainability/testability | Coverage đo thực; failures reproducible; source fingerprint | Hai host contract failures và disabled shell pixels vẫn còn |

## 12. Cross-feature workflows

| Workflow | Current status / level |
|---|---|
| 1 Word→Name→Edit→Save→Home | PARTIAL: named creation/routing host, edit/save/reopen Android journey, refresh Android; không một thao tác native UI liên tục |
| 2 Excel→Edit→Save→Reopen | PASS scoped host + Android model persistence |
| 3 PPTX→Edit→Save→Reopen | PASS scoped host + Android model persistence |
| 4 Word→PDF→Open→Print | PASS scoped native conversion and separate real Android print-preview case; không physical printer |
| 5 PDF→Word→Edit→Save→Reopen | PASS Android real OCR/WebView fixture |
| 6 Word image resize→Save→Reopen | PASS host persistence assertions; touchscreen handles NOT TESTED |
| 7 XLSX/PPTX→PDF→Preview | PASS host output structure/text; independent Office visual and full native UI PARTIAL |
| 8 Scan→OCR→Save | PASS synthetic scan/OCR/save/reopen; physical camera BLOCKED |
| 9 Images→PDF→Annotate→Sign→Print | Components PASS; cả chuỗi liên tục với cùng output chưa thực thi |
| 10 Merge→Split | Host engine assertions PASS; full native UI NOT TESTED |
| 11 Lock→Unlock | Host protection/source assertions PASS |
| 12 Batch→Partial failure→Retry | PASS default-target scenario; cross-target RA-03 FAIL |
| 13 Save→Rename→Preview/Print/Share | PASS output resolver/widget semantic bytes; native receiver NOT TESTED |
| 14 Save→Edit→Back→Print latest | PASS historical widget probe + current regression; actual editor integration chưa nối riêng output route này |
| 15 Delete→no stale cache/output | PASS resolver/thumbnail assertions; not all external races |
| 16 Recent Documents refresh | PASS host + Android Home refresh |
| 17 Recent Tools refresh | PASS host assertions; native rapid multi-tool stress NOT TESTED |
| 18 Preview setting→Home update | PASS host preferences/reactive thumbnail UI assertions |
| 19 Rapid tab switching during async operations | PARTIAL widget/navigation coverage; sustained native conversion/tab stress NOT TESTED |
| 20 Background/resume during conversion | NOT TESTED as a controlled live conversion scenario; native PrintActivity pause/resume được quan sát ở case khác |

## 13. Android results

12 aggregate Profile cases pass: document journeys, storage safety, two signature/print raster tests, Home refresh, PDF viewer lifecycle, five DOCX opens, Word→PDF, Images→PDF, PDF→Image, OCR và PDF→Word round trip. Production-only thumbnail, actual system print và actual-entrypoint settings thêm ba pass, tổng **15**. Không cộng tearDownAll thành test mới.

[Android case identities](artifacts/task_05_8/android_cases_all.json), [aggregate log](artifacts/task_05_8/android_profile.log), [metrics](artifacts/task_05_8/android_metrics_summary.json), [rendered outputs](artifacts/task_05_8/android_output_index.json) là evidence mới. Prepared signature images cho bốn rotation được xuất lại, không dùng historical ảnh làm current proof.

Native print case mở com.android.printspooler.ui.PrintActivity hai lần. [Screenshot 1](artifacts/task_05_8/android_print_1.png), [screenshot 2](artifacts/task_05_8/android_print_2.png), XML và observer record có Page 1 of 3/Page 2 of 3. Đã xem screenshot: Vietnamese, table, image, ink, header/footer hiện diện. Cả hai đóng bằng Back, completed=false có chủ đích; không physical print. Observer ban đầu dùng dumpsys subcommand không trả focus trên API này, đã sửa wiring sang full dumpsys; native test vẫn pass, không đổi assertion.

Initial Kotlin incremental-cache different-roots warning trong scratch đã fallback và build thành công; không sửa production build configuration. Các Gradle/AGP/Kotlin deprecation warnings hiện hữu được giữ trong logs.

Main app được build/run riêng để chụp Home, Files, Tools, Templates và Add/New-document naming dialog. Cancel trở lại Home với cùng bốn welcome documents. app_navigation_smoke.mp4 là clip thao tác, không FPS benchmark. Android Files row mang nhãn iCloud gọi device file picker, không phải bằng chứng một dedicated iCloud OAuth integration. Các manual settings tap chưa xác nhận được selection không được dùng để kết luận persistence lỗi; case native programmatic bên dưới chốt behavior.

## 14. iOS và physical-device gaps

iOS build/runtime BLOCKED vì Windows không có Xcode/macOS/iOS device. Physical Android/iPhone/iPad/printer/camera/low-RAM hardware không có. Không coi emulator pass là iOS pass, synthetic image là camera capture, hay screenshot system preview là print delivery.

Platform failures chưa được tái hiện không được gộp vào confirmed product defects. Live cloud, native Share receiver, real sensor/permission revocation, store install/upgrade và screen-reader acceptance còn NOT TESTED.

## 15. Security/privacy

Source review và current host probes xác minh các ranh giới có scope: FileService validate strict children, symlink rejection trong Android fixture, lock dành cho cooperating callers; OOXML có entry-name/symlink/size budgets; ZIP tool đóng gói bytes thay vì filesystem extract tùy ý. Safe parser/ZIP tests không phải fuzzing toàn bộ PDF/Office corpus.

Word server bind loopbackIPv4 trên port ngẫu nhiên; session token Random.secure 24 bytes; session data no-store, static bundled assets immutable, CSP hạn chế origin/frames/objects. WebView navigation chỉ cho session origin/path; console errors không log nguyên document console text. Đây là static/source plus host/runtime local-flow evidence, không phải pentest độc lập mọi native bridge.

Dropbox dùng PKCE/state check và refresh token secure storage; Google authorization dùng platform provider SDK. Mocks/static review không thay live OAuth. Airplane-mode Android scenarios chứng minh các flow được chạy hoạt động không cần mạng ngoài; không có packet capture để tuyên bố mọi transitive SDK không bao giờ thử kết nối.

RA-01 làm containment contract chưa kín ở no-op rename. RA-02 làm staging ownership có thể xóa unrelated imported file. External actor TOCTOU/advisory-lock và cross-filesystem/DB crash atomicity vẫn là giới hạn được ghi rõ, không được tuyên bố đã loại bỏ.

## 16. Performance/memory metrics

| Workload current run | Observation | Cách hiểu |
|---|---|---|
| DOCX five opens, aggregate process | 9,766 / 8,921 / 10,011 / 10,182 / 13,271 ms; median 10,011 ms | Warmup 1,899 ms; process trước đó có journeys/native work. Không gọi first entry là cold OS startup |
| Word→PDF three-page changed snapshots | 13,259 / 5,836 / 3,999 / 4,069 / 4,995 ms; median 4,995 ms | Cache misses thực, không phải same-snapshot cache benchmark |
| Word→PDF 13-page fixture | 31,786 ms | Một mẫu; output/page/content assertions pass; không có p95 |
| Same-snapshot PDF cache | 10 ms | Không đại diện cold conversion |
| Standalone print case, cold PDF cache miss | PDF 1,664 ms; tap→app preview 1,812 ms; editor-ready 3,777 ms | Editor/static assets được prewarm theo test; khác context aggregate |
| Standalone repeat print | Cache hit 8 ms; app preview 170 ms | Warm repeat, không gộp vào first conversion |
| Native print button→Android activity | 338 ms lần đầu, 229 ms lặp | Lifecycle observation; không phải timestamp bitmap preview-ready hoặc printer response |
| Production thumbnail 12 MP / 24 MP | Median 89 ms (5 samples) / 152.5 ms (2 samples) | Host-generated exact JPEG fixtures, target codec trên AVD |
| Thumbnail sampled RSS delta | 12 MP khoảng 2.0–11.2 MiB; 24 MP 11.4 MiB ở hai samples | 5-ms process RSS sampling; không true peak hay leak proof |
| Images→PDF Android 1/10/30/50 | 25 / 230 / 651 / 1,126 ms | Synthetic small fixtures; một mẫu mỗi size |
| PDF→Image 50 pages | 150 DPI 7,919 ms; 200 DPI 15,325 ms; 300 DPI 35,730 ms | PNG encode là phần lớn thời gian; dimensions/orientation/order pass |
| English OCR 17 pages | 14,942 ms; CER 3.081%, WER 14.773% | Synthetic corpus, Unicode/punctuation giữ theo normalizer; không accuracy mọi tài liệu |
| Vietnamese OCR 2 pages | 1,728 ms; CER/WER 0% trên hai fixtures | Không suy ra mọi scan Vietnamese đều chính xác |
| OCR 10/30/50-page batches | 11,462 / 27,584 / 38,309 ms; temp entries after = 0 | Sampled RSS peak khoảng 441–443 MiB; không OS high-water profiler |
| Searchable PDF | CER extraction 0%; 17 word elements; box-center containment 100%; save/reopen pass | Một fixture, không viewer-level highlight pixel parity |

Timing khác mạnh giữa aggregate và standalone. Không kết luận performance regression hoặc speedup chỉ bằng so số với Task 04/05 reports ở context khác. Các latency cao vẫn được ghi công khai; readiness performance chưa đủ bằng chứng để xanh.

Original thumbnail A/B chạy cả legacy decode và fixture generation trong guest đã gây MemAvailable=0, swap pressure và meminfo timeout; auditor force-stop synthetic app. Driver service disappeared sau thao tác này, nên ghi BLOCKED, không PASS và không gọi là production crash. [Memory evidence](artifacts/task_05_8/thumbnail_ab_memory_pressure.txt) và disposition được giữ.

Probe thay thế tạo JPEG trên Windows bằng đúng generator/quality cũ: 12 MP 5,212,996 bytes SHA-256 59c2fff458ab463315b160cee6119006091b168908dd483bb6d707433321269a; 24 MP 10,428,158 bytes SHA-256 e3afc96615f3f7c9dfe429703ad8ad0297a2797401d8ecb69dbfabd7b95f7a88. Chỉ encoded asset và production target codec chạy trong guest. [Adaptation diff](artifacts/task_05_8/thumbnail_probe_adaptation.diff) giữ mọi correctness assertion, thêm bốn assertion, loại legacy metric workload. Cache 70→64 và save/rename/delete đều pass. Không thử 48 MP.

RA-05 là warning/lifecycle gap từ native OCR đổi language; không suy ra retained leak từ RSS endpoints hoặc warning một mình. Chưa có heap-dominator/native-allocation/physical soak measurement. Startup/frame p95/typing latency/thermal/battery chưa được đo có kiểm soát.

## 17. Accessibility/localization

Current host checks gồm View all 68×48 và Close 48×48 logical px, semantic labels/actions, 320×568 với text scale lớn, light/dark cases, runtime locale switches và settings persistence. Cloud Files/signature dialog app-owned labels có EN/VI assertions; provider-returned filenames vẫn là dữ liệu người dùng.

Additional host probe đi qua Settings router thật xác nhận locale=vi, localized visible labels và heading sau khi cuộn lại vùng heading. Initial assertion thất bại vì heading nằm ngoài lazy-list viewport, không phải locale không đổi. Android Profile audit_native_settings_test.dart qua file-based lib/main.dart cũng PASS: en→vi, Dark applied, saved-file readback và new app-root restoration. Root reconstruction không được gọi là OS process-kill recovery. [Native settings metrics](artifacts/task_05_8/native_settings_profile.json) ghi rõ scope.

Không có TalkBack/VoiceOver/manual keyboard-focus sweep, contrast audit toàn bộ screens hay complete long-filename localization matrix trên thiết bị. Shell eight-case matrix chỉ smoke; Word chrome bốn actual golden comparisons pass mà không update ảnh.

## 18. New autonomous discoveries

- **RA-01 P2:** same-name rename skips validation; regression, linked FA-01.
- **RA-02 P1:** unrelated imported .bak/.tmp deleted on primary save; pre-existing newly discovered data loss.
- **RA-03 P3:** global parts-identity save cache returns target A result to target B; confirmed API regression, default UI reachability chưa xác minh.
- **RA-04 P2:** hai historical host assertions fail vì coordination lock contract; CI regression, không proof document orphan.
- **RA-05 P2:** native OCR handle replaced without recycling prior language handle; source/log lifecycle risk, chưa retained-leak/OOM proof.
- **RA-06 P3:** model/provider/missing-store thumbnail default vẫn true, trái yêu cầu default off trước đó; isolated missing-store probe FAIL. Đây là requirements drift có sẵn, không quy thành regression mới của 05.x.

Mỗi record có source, expected/actual, reproduction, impact/platform/owner và regression proposal trong register. Không fix finding nào trong audit.

## 19. Remaining confirmed bugs

RA-02 là confirmed P1 data loss. RA-01 là confirmed boundary-contract regression có scope hẹp hơn sandbox read/write escape cũ. RA-03 là confirmed API target-isolation defect với scope hiện tại được nêu rõ. RA-04 là confirmed test regression; FA-13 là confirmed missing pixel gate. RA-06 là confirmed default-policy mismatch so với yêu cầu của người dùng. FA-08 là observed release configuration gate thuộc owner khác; FA-09/10 không được gọi là legal violations.

Unique remaining application/QA/risk families: P0=0, P1=1, P2=4, P3=2. Gồm delegated release gates: **P0=0, P1=4, P2=4, P3=3**. FA-01/RA-01 không cộng đôi. Các residual platform/threat-model gaps của partially verified fixes vẫn nằm trong matrix, không bịa thêm confirmed bugs.

Counter riêng nếu bao gồm cả sáu FA đã sửa nhưng chưa fully verified: **P0=0, P1=7, P2=7, P3=3** ở historical severity tương ứng. Không trộn counter chưa đóng verification với counter defects/risks/gates đang mở.

## 20. Unverified risks và limitations

Chưa đo retained native OCR memory, low-end physical peak, frame/typing p95, long soak hoặc mọi untrusted parser corpus. Chưa chạy controlled OS process-kill/disk-full/upgrade end-to-end. Callback-injected Share/Print tests chỉ có boundary evidence; native print UI có case riêng còn physical delivery không có.

XLSX print layout và PPTX typography/advanced drawings không Office-equivalent. PDF→DOCX giữ Unicode/text hoặc image fallback theo capability, không suy ra OMML, header/footer reconstruction hoặc multi-column Office layout. iOS OCR geometry fallback dựa source, không tự thành iOS runtime pass. Renderer/glass source/API tồn tại không chứng nhận refraction/FPS trên mọi GPU.

## 21. Delegated release gates

FA-08 signing/identity, FA-09 SF Pro rights, FA-10 SuperDoc/Syncfusion entitlement/compliance, FA-15 exact version/license matrix đều **DELEGATED / PENDING EVIDENCE**. Không thấy Task 05.7 approval/signed candidate evidence mới trong workspace. Không đổi applicationId, key, fonts, license agreement hoặc dependency để đóng gate. Thiếu record trong repo không chứng minh publisher không có license bên ngoài.

## 22. Release readiness verdict

| Trục | Verdict | Lý do |
|---|---|---|
| A Functional/technical | **NOT READY** | Confirmed P1 data loss và open regressions |
| B Performance/stability | **INSUFFICIENT EVIDENCE** | Có Profile observations nhưng memory-pressure blocked workload, native lifecycle risk, large latency variation và physical/SLO gaps |
| C Platform verification coverage | **PARTIAL** | Windows + scoped Android; iOS/physical thiếu môi trường |
| D Release/compliance delegated | **PENDING EVIDENCE** | FA-08/09/10/15 thuộc release owner |
| E Overall store release | **NOT READY** | Application blocker và gates chưa có approval |

## 23. Recommended fix roadmap và audit integrity

Sau khi người dùng review, ưu tiên review/fix namespace staging data loss; xử lý no-op containment regression; scope idempotency; làm rõ lock-file test contract; đo native OCR lifecycle và platform/performance gaps; release team cung cấp đúng evidence được giao. Đây là đề xuất trong report, không tự bắt đầu giai đoạn sửa.

[Source integrity verification](artifacts/task_05_8/source_integrity_verification.json) và git status/diff trước–sau là điều kiện handoff. Chỉ ba reports và artifacts/task_05_8 được tạo cho audit. Không source/test/golden/config/dependency changes, không reset/clean/checkout, không commit/push, không dùng tài liệu cá nhân.
