# DocumentApp — Complete application audit

Ngày: **2026-10-27, Asia/Bangkok**. Revision: `73d99477e1cbe44b9b3fa162506db69192b55809`.

**AUDIT ONLY. Không sửa production source, test trong repository, UI, dependency, lockfile hoặc cấu hình. Không commit/push.** Báo cáo mô tả snapshot hiện tại; các hướng xử lý chỉ là đề xuất.

## 1. Executive Summary

**Release decision: NOT READY.** Các lỗi tái hiện được có thể làm mất file khi rename đồng thời, vượt biên sandbox, bỏ chữ ký khi chuẩn bị in và in phiên bản cũ. Android release còn dùng debug signing; entitlement phân phối một số thư viện/font chưa có bằng chứng. Bộ test có sẵn pass không phủ được các đường đi này.

Đã lập inventory **173 capability/entry-point records thuộc 15 nhóm**, từ source thật, và đọc **13 registered routes**. Một capability engine có thể xuất hiện lại dưới entry point Tools; 173 không có nghĩa 173 engine độc lập hoặc tất cả đã được kiểm thử đầu-cuối.

| Nhóm chạy thực tế | Case | PASS | FAIL | SKIPPED | BLOCKED |
|---|---:|---:|---:|---:|---:|
| Toàn bộ unit/widget suite có sẵn, 151 suites | 736 | 712 | 0 | 24 | 0 |
| Android Profile integration, case duy nhất | 7 | 7 | 0 | 0 | 0 |
| Adversarial/cross-feature probes ngoài repository | 7 | 0 | 7 | 0 | 0 |
| **Tổng case records duy nhất theo nhóm thực thi** | **750** | **719** | **7** | **24** | **0** |

Không cộng runner setup/teardown, retry của harness, iteration benchmark hoặc repeated assertion thành test mới. Một số assertion host và Android kiểm tra cùng capability; tổng trên không phải số chức năng khác nhau. Hai nhóm xác minh môi trường **BLOCKED** là iOS runtime và physical-device testing; chúng không được cộng vào 750 automated cases. Các kiểm thử manual/live-service còn lại là NOT TESTED.

Register có **15 findings: P0=0, P1=7, P2=7, P3=1**; gồm 10 findings đã xác minh bằng runtime/static source, 3 rủi ro/gates chưa xác minh và 2 technical debts. Trong 7 P1 có 5 confirmed findings và 2 license/distribution gates. Không gọi toàn bộ 15 là runtime bugs.

Bằng chứng chính:

- [Issue register đầy đủ](documentapp_full_application_issues.md): từng issue có bước tái hiện, source/line, ảnh hưởng và regression đề xuất.
- [Inventory 173 records](artifacts/full_application_audit/feature_inventory.json), [coverage matrix](artifacts/full_application_audit/coverage_matrix.md).
- [750-case summary](artifacts/full_application_audit/audit_final_summary.json), [736 host cases](artifacts/full_application_audit/test_cases.csv), [suite results](artifacts/full_application_audit/suite_results.csv).
- [Android Profile metrics](artifacts/full_application_audit/android_profile_metrics.json).

## 2. Application Architecture

App dùng Flutter **3.47.8**, Dart **3.13.7**, project constraint `^3.11.0`; không nâng SDK. Riverpod quản lý preferences/router/services; `LocalDocumentLibrary` và notifying repository phát thông báo thay đổi. Metadata dùng Drift schema 2, có migration và soft-delete. Binary dùng sandbox file service và atomic writer; metadata và binary không phải một transaction filesystem/database duy nhất.

Navigation dùng `MaterialApp.router`, go_router và `StatefulShellRoute.indexedStack`. Bốn nhánh Home/Files/Tools/Templates giữ state. Route editor nhận document arguments; workflow tạo mới có bước nhập tên trước khi tạo. Các routes đăng ký:

`/pick-file`, `/home`, `/files`, `/tools`, `/templates`, `/templates/category/:category`, `/settings`, `/editor`, `/result`, `/tool-input`, `/scan-review`, `/ocr-review`, `/tool-preview`.

Cloud Files được push bằng Material route từ storage-provider workflow, không phải route đăng ký riêng. Source không có app Login/Register hoặc onboarding flow được phát hiện. Google Drive/Dropbox OAuth là provider authorization, không phải tài khoản DocumentApp.

| Layer | Thành phần thực tế | Ranh giới cần chú ý |
|---|---|---|
| Presentation | Screens, shared design system, motion, notifications, global background, glass shell | UI test không đo được độ mượt GPU |
| DOCX | OOXML engine, SuperDoc WebView, loopback assets, native PDF channel | Dart/Kotlin/JavaScript có readiness và lifecycle riêng |
| XLSX/PPTX | Local model/parser/editor và PDF exporter | Chỉ hỗ trợ tập con Office; không có Excel/PowerPoint parity |
| PDF | pdfrx/PDFium render, pdf_document mutation, Syncfusion tại các bước xử lý/in | Page-content template và annotations là hai đường dữ liệu khác nhau |
| Scan/OCR | Cunning scanner, Tesseract eng/vie, Android hOCR boxes | iOS plugin plain-text fallback, camera native chưa đo thật |
| Storage | Drift, atomic file writer, sandbox, draft/recovery, thumbnail cache | Rename concurrency và boundary validation còn lỗi |
| Integrations | Method channels, Printing, share/file picker, Drive/Dropbox HTTPS | Mock callback không chứng minh OS print/receiver readiness |

Data flow tiêu biểu: chọn/tạo file → repository/library → editor hoặc tool service → output bytes/parts → preview → Save/register → library notification. Khi đã Save rồi sửa file, output screen vẫn giữ parts gốc; đây là nguyên nhân FA-06.

## 3. Complete Feature Inventory

Danh sách từng capability, ID và source nằm trong [feature_inventory.json](artifacts/full_application_audit/feature_inventory.json). Inventory là kết quả discovery, không phải danh sách PASS.

| Nhóm | Records | Capability chính |
|---|---:|---|
| Startup/lifecycle | 6 | Bootstrap, restore settings, warmup, temp cleanup, lifecycle/resources |
| Navigation/FAB | 9 | 4 tab, creation sheet, direct tool routes, handoff/back/scroll |
| Home | 11 | Recent docs/tools, search, favorites, view/filter/select, thumbnails, refresh |
| Files/storage | 10 | Provider picker/import, file I/O, naming, rename/delete, repository/recovery |
| Templates | 8 | Categories/search, preview, named creation DOCX/XLSX/PPTX, cancellation |
| DOCX | 20 | Text/paragraph/table/media, image resize, review/comments, undo, save/export/recovery |
| XLSX | 17 | Sheets, cells/styles/formulas, row/column, charts/images, save/PDF |
| PPTX | 12 | Slides/text/shapes/images/order, save/PDF, unsupported-feature boundaries |
| PDF | 19 | Viewer/search/annotations/sign, page operations, protection, attachment/redaction/flatten |
| Scanner | 6 | Native capture, review/crop/rotate/grayscale/reorder, export/temp ownership |
| OCR | 10 | English/Vietnamese, text probes, raster/geometry, cancel/retry, TXT/searchable PDF |
| Tools | 17 | Toàn bộ 17 tool entry points; bảng kết quả ở mục 6 |
| Cloud | 8 | OAuth/list/pagination/download/upload/open, errors/offline boundaries |
| Settings | 10 | Theme/language, previews/extensions, preferences, links/license/editor options |
| Output/print | 10 | Result, Save/Open/Share/Print, range/paper/layout/copies/booklet and cleanup |
| **Tổng** | **173** | Chi tiết nằm trong inventory và coverage matrix |

Tính năng ngoài danh sách khởi đầu được phát hiện gồm tracked changes/review decisions, private drafts/conflict recovery, page rail/fullscreen, structural PDF operations, attachments/redaction/flatten, print n-up/booklet/flip/border, mail composer, soft-delete/migrations và conditional store/public URL flags.

Không tự tạo test cho capability chưa có: biometric lock chỉ còn model field, không có workflow UI đã xác nhận; một số enum file actions có handler nhưng không xuất hiện trong menu hiện tại. Đây là dormant/unreachable code, không phải chức năng người dùng đã dùng được.

## 4. Functional Testing Results

**Quy ước:** PASS chỉ cho assertion/scenario có evidence; FAIL là expected behavior bị vi phạm; SKIPPED là runner skip; BLOCKED là thiếu môi trường; NOT TESTED là chưa thực thi; N/A là capability không có trong source. Static review được ghi riêng, không giả lập runtime PASS.

| Nhóm / scenario đã chạy | Kết quả cụ thể | Evidence | Khoảng trống |
|---|---|---|---|
| Storage atomic writes, recovery, migration, validation | PASS assertions hiện có; FAIL sandbox và concurrent rename | Host cases; adversarial Windows log | Process kill trên mọi filesystem, real low-storage chưa chạy |
| Home quick creation/naming/cancel và routing | PASS host widget/navigation assertions | test_cases.csv; suite_results.csv | Không coi là physical keyboard/back-gesture test |
| Home recent/refresh/settings preview | PASS host; PASS Android refresh integration | android_profile_suite.log | Tất cả thumbnail định dạng/cỡ lớn chưa profile |
| Files/import/provider error handling | PASS host/mocked contracts trong suite | Host cases | Files là provider launcher; live permission revocation NOT TESTED |
| Templates named creation và supported models | PASS host assertions; editor formats có Android journey | Host cases; android_journeys_readonly_avd.log | Mỗi template asset không được mở manual từng cái |
| DOCX open/edit/save/reopen | PASS host + Android journey; 5 lần editor-ready | Android journey/profile logs | Không chứng minh tất cả OOXML elements hoặc gesture/IME |
| DOCX media resize/review/save/current snapshot | PASS các host assertion tương ứng | Host case names/source | Drag handle cảm ứng, cross-viewer fidelity chưa đo mới |
| XLSX formulas/edit/save/reopen/PDF | PASS host + Android edit/save journey | Host/office benchmark; Android journey | Large workbook UX, Excel visual parity chưa chứng minh |
| PPTX text/shapes/save/reopen/PDF | PASS host + Android edit/save journey | Host/office benchmark; Android journey | Advanced charts/SmartArt/animation không được suy ra hỗ trợ |
| PDF open/view/dispose, annotation save | PASS Android viewer lifecycle/journey và host engines | Android logs; host cases | Signature placement/Print có FAIL riêng |
| Settings supported serialization/default/persistence | PASS existing host assertions; FAIL wrong-type JSON | adversarial_windows_events.jsonl | OS app-upgrade migration preferences chưa E2E |
| Output Save/Open/Print | FAIL stale print và retry partial-save | output_stale_verified_events.jsonl; output_workflow_retry_events.jsonl | Native share receiver, external edits race chưa E2E |
| Drive/Dropbox | PASS mock/service assertions; static OAuth review | Host cases/source | Live accounts/expired consent/upload/download NOT TESTED |
| App authentication/onboarding | N/A trong source đã khám phá | Router/source inventory | Không tạo giả Login/Register cases |

Bảy probe FAIL là phát hiện của audit trên source hiện tại, không phải regression do audit sửa code. Các lỗi harness ban đầu (tap timing, route animation, fake-async, separator khác Windows) không được tính là product failures.

## 5. Non-Functional Testing Results

| Thuộc tính | Thực thi / kết quả | Giới hạn |
|---|---|---|
| Static correctness | `flutter analyze --no-pub`: PASS, No issues found | Không suy ra correctness dữ liệu từ analyzer |
| Performance | Profile Android DOCX/PDF/Images/OCR/preview; số đo mục 11 | Không có cold-process startup, frame p95, typing latency SLO |
| Memory/resource | OCR sampled RSS và temp cleanup, viewer lifecycle, host cache/disposal assertions PASS | Không có heap dominators/soak low-end; chưa xác nhận memory leak |
| Reliability | Existing cancel/retry/recovery tests PASS; concurrent rename và retry batch FAIL | Chưa kill OS giữa every conversion; không stress dữ liệu thật |
| Security | Synthetic sandbox traversal FAIL; malformed/ZIP/path contracts có host coverage | Không có pentest đầy đủ, CVE feed/SBOM scan mới hoặc device sandbox escape |
| Privacy | Static local-first flow, secure provider credentials; dữ liệu test tổng hợp | Chưa packet-capture SDK transitives hoặc live provider traffic |
| Accessibility/usability | Static touch-target defects FA-11 | TalkBack/VoiceOver/manual navigation NOT TESTED |
| Compatibility | Android17 x86_64 Profile PASS scenarios | iOS/physical devices BLOCKED; OEM/system print chưa xác minh |
| I18n | Unicode/eng/vie fixture assertions PASS; hardcoded English FA-12 | Không test RTL/CJK/localized OS toàn diện |
| Maintainability | Analyzer PASS; LCOV đo thực; shell pixel comparisons disabled FA-13 | Không coi 8 shell smoke tests là golden visual approval |
| Release config | Android debug signing trong release FAIL FA-08 | Chưa build/sign/upload store release; entitlement gates chưa đóng |

## 6. Full 17 Tools Status

Mọi tool có entry-point/service discovery; không có nghĩa đã bấm toàn bộ UI trên Android. `Host` trong bảng trỏ [cases](artifacts/full_application_audit/test_cases.csv)/[suites](artifacts/full_application_audit/suite_results.csv); `Android` trỏ hai runtime logs và metrics ở mục 11. Error/cancel chỉ PASS theo case thực có trong CSV, không blanket-claim tất cả lỗi native.

| Tool | Functional/output correctness thực đo | Error/cancel, performance và platform | Hạn chế |
|---|---|---|---|
| Word → PDF | PASS native 3/13 trang; fixture text/table/media/header/footer, cache settings assertions | Host + Android Profile; distinct-snapshot misses và hit; cancellation contract | Không Office pixel parity; native first-process cold chưa đo |
| Excel → PDF | PASS 9 host benchmark fixtures, text coverage 1.0, source unchanged | Host contracts và malformed input; perf host only | Print areas/margins/page breaks và Excel parity còn giới hạn |
| Slides → PDF | PASS 7 host fixtures, text/page count/source assertions | Host contracts; Android journey chỉ editor persistence | Advanced shapes/charts/fonts không suy ra full fidelity |
| PDF → Word | PASS host reconstruction/OOXML assertions trong suite | Browser/host OCR opt-in SKIPPED; không chạy Android converter mới | Báo cáo Task 03 trước là historical; math/layout fidelity không được chứng nhận lại |
| PDF → Image | PASS host export/cleanup/cancel contracts | Không có batch native Profile mới trong audit này | DPI/quality previous A/B không biến thành current benchmark |
| Images → PDF | PASS host + Android JPEG direct embedding, alpha, EXIF, order/count/source | Android 1/10/30/50 images; limits/cancel host | Chưa ICC/CMYK/camera-size stress low-end |
| Scan Document | PASS host ownership/review/transforms; Android synthetic scan/OCR pipeline | Cancellation/temp contracts; physical capture BLOCKED | Corner accuracy, perspective và dewarp không đo camera thật |
| Annotate PDF | PASS host mutation + Android save/library journey | Engine malformed/protected paths theo cases | Không đo mọi annotation subtype → Print |
| Sign PDF | Save/reopen có coverage; **FAIL selected aspect và signature→Print** | Probe render PDFium trước/sau; source unchanged | Chỉ image-stamp print-loss được đo trực tiếp |
| Merge PDF | PASS host page/order/source assertions | Validation/cancel contracts trong host suite | Long encrypted/mixed-production corpus chưa runtime mới |
| Split PDF | PASS host inclusive ranges/page validity | Host validation/protection cases | Không manual mọi result route/large-file pressure |
| Lock PDF | PASS host encryption/protection assertions | Invalid input/password contracts theo suite | Không độc lập cryptographic certification |
| Unlock PDF | PASS host correct/wrong-password/source cases | Host contracts | Không mọi PDF encryption revision/viewer |
| Print | Shared sheet/service assertions PASS; **FAIL mất stamp và stale output** | Native callback injected trong Profile; median app preparation ở mục 11 | Android system dialog/preview/physical printer NOT TESTED |
| Share | PASS host intent/service/source contracts ở boundary | Mock/channel boundary; không native receiver E2E | Stale output share path là static risk liên quan FA-06 |
| Compress Files (ZIP) | PASS host archive/order/naming/content assertions | Error/input contracts; không PDF recompression | Chưa rất lớn/disk-full native stress |
| Recognize Text/OCR | PASS Android real Tesseract eng/vie, geometry/PDF extraction và host contracts | Profile batches/cancel/temp; numbers mục 11 | Formula-heavy/two-column reading order; iOS geometry fallback |

Host Office benchmark mới lưu [office_pdf_benchmark_host.json](artifacts/full_application_audit/office_pdf_benchmark_host.json). Chỉ semantic/structural checks: không dùng chính exporter làm independent visual oracle. Các báo cáo Task 03 có so sánh Office trước đây là evidence lịch sử, không phải current-run pass.

## 7. Cross-Feature Testing

| Workflow | Execution status / phạm vi | Evidence / gap |
|---|---|---|
| Home → đặt tên Word/Excel/PPTX → editor; Cancel/invalid/duplicate/double-submit | PASS host assertions, không full native từng format từ Home | Host cases; editor journey Android được chạy riêng |
| DOCX copy → edit → Save → reopen, source giữ nguyên | PASS Android | document_journeys integration |
| XLSX formula → Save → reopen | PASS Android | document_journeys integration |
| PPTX shape → Save → reopen | PASS Android | document_journeys integration |
| PDF annotation → Save → library | PASS Android | document_journeys integration |
| Save → Home recent auto-refresh | PASS Android | home_refresh integration |
| DOCX → PDF 3/13 pages → app print preparation/preview | PASS giới hạn app boundary | word_pdf integration; system UI NOT TESTED |
| PDF → Word → real browser editor → save/reopen | SKIPPED current host opt-in test | Historical Task 03 evidence tách riêng |
| Word image resize → Save → reopen | PASS host | Real touchscreen resize/OS reopen NOT TESTED |
| XLSX/PPTX → PDF → native Share/Print | Export host PASS; full workflow NOT TESTED | Không nâng export-only thành E2E PASS |
| Synthetic scan → OCR → searchable PDF → save/reopen | PASS Android fixture | Không gồm physical camera |
| Images → PDF EXIF/alpha → page validation | PASS Android | Annotate→Sign tiếp nối chuỗi này NOT TESTED |
| Merge→Split; Lock→Unlock | PASS host engine chains theo cases | Full Android UI chain NOT TESTED |
| Tool usage → recent; preview setting → icon/thumbnail | PASS host assertions | All formats/dark/large text manual NOT TESTED |
| Signature → print transform → raster output | **FAIL** mất image stamp | Before/after PNG + print_annotation_events |
| Tool Save → edit saved file → back → Print | **FAIL** nhận bytes gốc | Output widget thực, dummy editor writes fixture; native print không chạy |
| Partial batch Save → retry cùng batch | **FAIL** duplicate/orphan | Real temp filesystem + Drift; failure injected lần thứ hai |
| Hai source → concurrent rename cùng tên | **FAIL** 2 success nhưng còn 1 binary | Windows synthetic storage probe |
| Offline → restored cloud network, revoked permission | NOT TESTED live | Mocks không chứng minh OS/provider state |
| OS kill/background giữa conversion/save; reboot/upgrade | NOT TESTED E2E | Recovery/atomic host tests chỉ phủ component |

## 8. Autonomous Discovery Findings

Exploratory probes được thiết kế sau khi đọc source, đặt **ngoài repository trong scratch**, chạy trên fixture không có dữ liệu cá nhân:

1. Kiểm tra thứ tự Save→Edit→Print thay vì chỉ “Print callback trả true”: lộ FA-06.
2. Theo dõi annotation layer qua page-template transform thay vì chỉ file PDF hợp lệ: lộ FA-05.
3. Inject repository failure ở file thứ hai rồi retry: lộ FA-07, 4 binaries/3 records thay vì 2.
4. Hai rename cùng target bằng Future.wait: lộ FA-02, mất một binary dù cả hai trả thành công.
5. Path parent-segments với Windows separator: lộ FA-01; biến thể forward-slash ban đầu bị chặn, không đủ để kết luận sandbox an toàn.
6. Typed preferences corruption thay vì JSON syntax-only: lộ FA-03 TypeError.
7. Signature có selected rectangle khác aspect: lộ FA-04 dù default placement từng được sửa.

Ngoài defects: shell golden pixel comparison bị pause, thumb full decode trước resize, dormant file-action handlers, platform-only OCR geometry, release signing và font/library entitlement. Các risk/limitation này được phân loại riêng.

Không tuyên bố mỗi discovery nằm ngoài mọi category prompt; điểm bổ sung là cơ chế sai và chuỗi tái hiện cụ thể mà checklist/baseline tests chưa bắt được.

## 9. P0/P1/P2/P3 Issues

[Register](documentapp_full_application_issues.md) là nguồn đầy đủ; [issues.json](artifacts/full_application_audit/issues.json) là bản máy đọc.

| Ưu tiên review | ID | Severity / loại | Kết luận |
|---:|---|---|---|
| 1 | FA-05 | P1 confirmed | Image-stamp signature biến mất sau print page transform |
| 2 | FA-06 | P1 confirmed | Output screen in snapshot cũ sau edit/save |
| 3 | FA-02 | P1 confirmed, caller scope chưa rõ | Concurrent rename overwrite một source |
| 4 | FA-01 | P1 confirmed, caller scope chưa rõ | Parent segments vượt sandbox read/write/delete |
| 5 | FA-08 | P1 release configuration | Android release ký debug key |
| 6 | FA-09 | P1 unverified distribution risk | SF Pro bundle cần xác minh entitlement |
| 7 | FA-10 | P1 unresolved license gate | SuperDoc/Syncfusion cần evidence phân phối |
| 8 | FA-07 | P2 confirmed | Partial Save retry tạo duplicate/orphan |
| 9 | FA-03 | P2 confirmed | Wrong-type settings ném TypeError không fallback |
| 10 | FA-04 | P2 confirmed | Selected signature placement làm méo ảnh |
| 11 | FA-11 | P2 static a11y | View all/close target nhỏ |
| 12 | FA-12 | P2 static localization | Cloud/capture strings hardcoded English ở vi |
| 13 | FA-13 | P2 technical debt | Shell smoke không so pixel golden |
| 14 | FA-14 | P2 unverified memory risk | Thumbnail decode full input trước bounded resize |
| 15 | FA-15 | P3 documentation debt | Dependency/license matrix baseline cũ |

Không có P0 được chứng minh theo exposure hiện tại. FA-01/02 là lỗi primitive có hậu quả dữ liệu nghiêm trọng nhưng UI/external-caller exposure chưa chứng minh; cần triage P0 lại nếu reachable rộng rãi. Không giảm sự cần thiết chặn release.

## 10. Security & Privacy Audit

**Đã chứng minh:** FA-01 vượt root bằng location synthetic; read/write/delete chỉ tác động sentinel tạm. FA-02 concurrency làm mất binary synthetic. Không thử xóa file thật, không remote exploitation hoặc đưa tài liệu lên mạng.

Các guard đã đọc và/hoặc có assertion host: bounded OOXML ZIP entries/part sizes, integrity checks, atomic writer staging/backup/recovery, safe temp namespaces/TTL, protected PDF handling. Word loopback bind localhost, random token session paths, static-asset allowlist, CSP/no-store cho session document; asset cache không được xem là cache nội dung người dùng.

Drive/Dropbox source có credential secure storage, PKCE/state hoặc provider OAuth flow, HTTP timeout/limits và error paths. Đây là static review cộng mocks, không provider authorization penetration test. Không thấy app-owned backend/advertising/crash reporting trong first-party paths đã inspect; chưa kiểm toàn bộ network traffic của transitive SDKs.

Native Word PDF diagnostics có thể ghi loopback session URL/token; cần review log redaction trước production. Chưa chứng minh bên thứ ba đọc được log hoặc phiên còn sống, nên không nâng thành confirmed token disclosure issue.

PDF protection có host correctness coverage; không chứng nhận cryptographic security toàn bộ thư viện. Không có mới dependency advisory/CVE scan đầy đủ, dynamic WebView fuzzing hoặc malicious document corpus quy mô lớn. Privacy/Terms links chưa xác minh được nội dung qua công cụ web; không kết luận URL chết.

## 11. Performance & Memory Benchmarks

### Điều kiện và cách đo

Android emulator `emulator-5556`, AVD Pixel_7 read-only, **Android17/API37 x86_64, 1080×2400, 420dpi, MemTotal 2,013,368 kB**. Flutter Profile, cùng source snapshot. AVD chạy với `-read-only -no-snapshot-save`: thay đổi virtual disk không được persist vào AVD gốc.

Chạy trong scratch copy để benchmark cũ không bị overwrite. Yêu cầu acceptance package property không có hiệu lực; package thực là `com.example.document_app` trên disposable read-only AVD. Không tuyên bố package-isolated trên một AVD thông thường. Initial target emulator-5554 unavailable đã được giải quyết bằng AVD này; initial missing-device log không phải app defect.

Sáu integration groups chạy chung process theo thứ tự. Do đó “first conversion” bên dưới là lần đầu của fixture trong process đã warmed, **không phải cold process**. Không có A/B implementation trong audit-only, không tuyên bố cải thiện/regression so với Task trước khi điều kiện khác nhau.

| Measurement | Samples | Kết quả hiện tại | Diễn giải đúng |
|---|---:|---|---|
| DOCX to editor-ready | 5 | 3319, 1343, 1084, 2045, 1720 ms; median **1720 ms** | OfflineWordController ready; không typing latency |
| WebView prewarm | 1 | 999 ms | Không cold-start app toàn phần |
| 3-page DOCX→PDF, distinct snapshot cache misses | 5 | 1681, 2117, 2090, 1209, 1437 ms; median **1681 ms** | Content/key khác mỗi lần; native engine/process warmed |
| Same-snapshot cache hit | 1 | 0 ms theo timer | Dưới độ phân giải ms, không thời gian vật lý bằng 0 |
| Different 13-page fixture | 1 | **5013 ms** | Single observation, không median/p95 |
| WordPrintService preparation | 5 | 49, 23, 26, 41, 27 ms; median **27 ms** | Injected layout callback; KHÔNG E2E Android Print UI |
| App WordPrintSheet readiness | 5 | 250, 115, 182, 146, 125 ms; median **146 ms** | UI key ready, không bảo đảm mọi thumbnail raster xong |
| Images→PDF 1/10/30/50 | 1 mỗi mốc | 76 / 719 / 1650 / 2112 ms | Nhỏ/generated fixtures; không camera originals |
| OCR English 17 pages | 1 batch | 20,684 ms; CER **3.08%**, WER **14.77%** | Giữ punctuation/Unicode; corpus cụ thể |
| OCR Vietnamese 2 pages | 1 batch | 2242 ms; CER/WER **0%/0%** | Chọn vie; không mọi Vietnamese document |
| Scan PDF raster+OCR 3 pages | 1 | 7006 ms; CER **0.331%**, order [0,1,2] | Synthetic scans |
| OCR batch 10/30/50 | 1 mỗi mốc | 9200 / 24594 / 42135 ms | Không background throughput guarantee |

Nguồn: [android_profile_metrics.json](artifacts/full_application_audit/android_profile_metrics.json), [android_profile_suite.log](artifacts/full_application_audit/android_profile_suite.log), [journeys runtime log](artifacts/full_application_audit/android_journeys_readonly_avd.log).

OCR 10/30/50 sampled peak RSS: **428,523,520 / 426,033,152 / 428,539,904 bytes** (~406–409 MiB); tương ứng sampled delta ~71.0/26.9/27.5 MiB. Harness sample định kỳ, không OS high-water hoặc Dart retained heap. Temp entries sau batch/cancel bằng 0 trong phạm vi operation. Không kết luận leak từ RSS tăng, cũng không kết luận không leak.

Host Images→PDF 1/10/30/50: 8/69/194/377 ms. Host và Android fixtures/process khác nhau, không so hai bảng thành speedup. [Host metrics](artifacts/full_application_audit/images_to_pdf_benchmark_host.json).

Searchable PDF fixture: 1 page, 56,633 bytes, ảnh/text có mặt, save/reopen true, extracted CER0, 17 text elements, bbox-center containment1.0. Đây không phải pixel-diff highlight nhiều viewer. OCR formula-heavy CER33.33%/WER77.78%; scientific two-column CER9.09%/WER38.89%: limitation accuracy thực, không phải math-aware OCR claim.

Không đủ mẫu để công bố p95; chưa đo frame timings/thermal/battery/typing/scroll lag hoặc Android print system preview. Đề xuất SLO sau khi chọn corpus/device: theo dõi median/p95 riêng cold/cache-miss/cache-hit và user-tap→OS-ready; không áp ngưỡng tùy ý làm acceptance pass.

## 12. Android/iOS Compatibility

| Platform | Static/config | Runtime hiện tại | Trạng thái chưa phủ |
|---|---|---|---|
| Android emulator API37 x86_64 | Manifest/channels/Gradle đã review; release signing FAIL | **7 integration cases PASS**, Profile build/install chạy được | OEM, ARM64/low-end, OS Print UI, camera thật |
| Android physical | Source guards có | **BLOCKED: không có thiết bị thật** | RAM/thermal/permissions/scanner/print toàn phần |
| iOS | Pod target13, VisionKit/OCR/plain-text fallback và channels có source | **BLOCKED: không có macOS/iOS runtime** | Build/sign/entitlements/ATS/camera/keyboard/back gesture/VoiceOver |
| Windows host | Analyzer + full host suite + synthetic filesystem probes | 712PASS/24SKIP baseline, 7FAIL probes | Không full Windows GUI/editor/print/native conversion |
| Web/macOS/Linux | Platform conditional source được phát hiện | NOT TESTED | Không suy ra desktop/web support từ host Dart tests |

Liquid Glass dependency/prerelease và FlutterGPU/Impeller fallback được giữ nguyên. Runtime app journeys không phải bằng chứng refraction/fps tốt trên mọi GPU. Không redesign hoặc sửa navigation trong audit.

## 13. Accessibility & Internationalization

FA-11: Home “View all” có constraint 68×18, result close32×32; vùng tap cần xác minh/điều chỉnh theo platform accessibility. Đây là static constraint finding; chưa chạy screen-reader focus map. Existing responsive/semantics/reduce-motion assertions pass trong phạm vi suite, không thay manual TalkBack/VoiceOver.

FA-12: Cloud và capture-signature còn English hardcoded khi locale vi. English UI không bị kết luận có Vietnamese leak chỉ từ finding này. Unicode DOCX/PDF/OCR và Vietnamese model fixtures pass các assertion chạy thật.

Chưa kiểm toàn bộ 200% text scaling, RTL, CJK fallback, dynamic type, contrast meter, color-blindness, landscape keyboard/small device GUI. UI golden coverage phân biệt rõ: Word chrome pixel tests chạy; shell8 tests chỉ smoke/layout vì pixel comparison đã pause trước task này.

## 14. Dependency & License Risks

Không cài package, cập nhật lockfile hoặc nâng toolchain. Dependency source/locked licenses và bundled assets đã đọc; đây không phải legal opinion hoặc full vulnerability certification.

- **FA-09, SF Pro:** font Apple có trong asset bundle; repo chưa chứng minh quyền phân phối cho sản phẩm/platform này. Cần xác minh exact font provenance/license/entitlement trước release; không tự kết luận vi phạm pháp luật. [Apple fonts và license](https://developer.apple.com/fonts/).
- **FA-10, SuperDoc:** local bundled license là AGPLv3; commercial distribution cần evidence về tuân thủ hoặc commercial entitlement phù hợp. Không giả định công ty chưa mua license chỉ vì không nằm trong repo.
- **FA-10, Syncfusion:** Community License có điều kiện doanh thu/quy mô/funding; không thể xác minh eligibility của tổ chức từ source. Cần bằng chứng entitlement hiện hành hoặc commercial license. [Điều kiện chính thức](https://www.syncfusion.com/products/communitylicense).
- Liquid glass renderer pinned prerelease; lifecycle/GPU fallback là compatibility risk cần physical tests, không tự thay package.
- OCR engine/models và các codec/PDF/ZIP dependencies cần notice/provenance matrix khớp lockfile. FA-15: tài liệu dependency/license còn baseline cũ; chưa thực hiện license compliance scan tự động đầy đủ.

Các entitlement gates là **UNVERIFIED**, không phải confirmed infringement. Chưa build release store artifact để xác nhận notice/license inclusion hoặc distribution metadata cuối.

## 15. Test Coverage & Blind Spots

Host command: `flutter test --no-pub --machine --coverage`, chạy **241,218 ms**, 151 suites, 736 non-hidden cases. Đã loại 211 hidden runner events. [Raw log](artifacts/full_application_audit/unit_widget_events.jsonl), [summary](artifacts/full_application_audit/test_execution_summary.json).

LCOV sau loại generated `*.g.dart` và `app_localizations*.dart`: **22,264/30,888 measured executable lines =72.08%, 275 measured Dart files**. Mẫu số chỉ những file có trong LCOV; không phải 72.08% toàn bộ app/platform/native/JavaScript. [LCOV](artifacts/full_application_audit/coverage.lcov), [per-file CSV](artifacts/full_application_audit/dart_line_coverage.csv).

Một số paths có 0 host hits hoặc không được suite instrument đầy đủ: PDF editor UI, file-actions, scan review/OCR UI, PDF→Word tool orchestration, result/handoff và offline Word surface. Android integration bổ sung một số workflow nhưng không được gộp giả vào Dart coverage %.

24 SKIPPED gồm Windows symlink case, opt-in long-document Chromium/pagination, real browser PDF→Word, host Tesseract, desktop PDF renderer và LibreOffice interop. [Danh sách exact case](artifacts/full_application_audit/skipped_tests.json). Không chạy lại như PASS hoặc đổi skip/golden để đạt xanh.

Full suite hiện tại không tái hiện baseline failures được ghi trong các report cũ. Không có raw log 66 failures gốc để map từng case; chỉ kết luận revision hiện tại có 0 failures trong existing suite chạy lần này, không tuyên bố đã tự fix 66 lỗi.

Blind spots cần manual/additional environment: actual iOS, physical low-end Android, full native Print UI/printer, live cloud authorization, interrupted process/disk-full E2E, malicious corpus/fuzzing, long-run memory, independent Office visual references mới, complete templates catalog, accessibility/RTL and UI performance. Coverage matrix liên kết feature→scenario→type→platform→evidence→gap, không biến static discovery thành PASS.

### Isolation và self-review

Test có fixed paths/benchmark writes được chạy trong scratch riêng; report artifacts cũ trong repository giữ nguyên. New probe sources chỉ ở scratch, không thêm vào `test/` hoặc `integration_test/` của project. Chỉ synthetic fixtures, không DB/tài liệu người dùng.

Probe evidence hợp lệ:

- `adversarial_windows_events.jsonl`: 4FAIL (sandbox/rename/preferences/signature aspect).
- `print_annotation_events.jsonl`: 1FAIL, before16281 red pixels/1annotation → after0/0. [Trước Print](artifacts/full_application_audit/signed_pdf_before_print.png), [sau Print](artifacts/full_application_audit/signed_pdf_after_print.png).
- `output_workflow_retry_events.jsonl`: chỉ case partial batch-save dùng làm finding; case stale-output ở attempt này là harness failure.
- `output_stale_verified_events.jsonl`: final corrected probe1FAIL, usesCurrent=false, usesOriginal=true. Dummy editor chỉ ghi fixture; actual output widget/print-sheet callback được thực thi.
- Các log initial/retry/wiring được giữ để trace nhưng không cộng vào verdict/test totals.

Đã kiểm duplicate IDs/counts, relative report links/source locations, reconciled logs và Git diff khi handoff. Production/test/config tracked files vẫn khớp revision đầu audit. `git diff --check` pass. Kết luận chưa đủ evidence được giữ UNVERIFIED/NOT TESTED, không “pass theo source”.

## 16. Release Readiness

**NOT READY** cho phát hành chính thức từ snapshot này.

| Release gate | Đánh giá |
|---|---|
| Data safety/security primitives | FAIL FA-01/02; UI exposure cần triage thêm |
| Output/print fidelity và snapshot correctness | FAIL FA-05/06 |
| Save retry consistency | FAIL FA-07 |
| Existing automated regressions | PASS712, SKIP24; không phủ các FAIL probes |
| Android release signing/config | FAIL FA-08 |
| Commercial distribution entitlements/notices | UNVERIFIED FA-09/10/15 |
| Native/platform coverage | Thiếu iOS/physical/native print evidence |
| Performance readiness | Có số đo scoped, chưa đủ cold/p95/low-end SLO |

Không chọn INSUFFICIENT EVIDENCE đơn thuần vì đã có confirmed release-blocking defects. Thiếu platform evidence làm giảm confidence thêm, không che các lỗi đã biết. Không có thay đổi code để “làm xanh” release gate.

## 17. Recommended Fix Roadmap — chỉ đề xuất

| Wave | Thứ tự / dependencies | Regression scope bắt buộc |
|---|---|---|
| 1 — Data safety/security | Triage UI exposure FA-01/02; chốt normalized/canonical path policy, serialized/reserved rename destination; xử lý FA-07 transaction/retry ownership sau đó | Sentinel outside root trên Windows/Android/iOS; symlink/case/separator; concurrent rename/collision; injected partial DB/FS failure; source immutability |
| 2 — Core output/release P1 | FA-05 annotation-preserving print; FA-06 current saved-file authoritative bytes; FA-08 release signing; entitlement FA-09/10 có thể xác minh song song Wave1 | Sign→save→print raster/reference; every output print entry sau edit; range/n-up/booklet; signed release artifact; documented license entitlement/notice |
| 3 — P2 correctness/UX/performance | FA-03 prefs fallback, FA-04 aspect policy, FA-11 targets, FA-12 i18n, FA-14 bounded decoding investigation; FA-13 chỉ bật visual baseline theo quyết định sản phẩm | Wrong-type/migration/corruption; selected/default signatures; accessibility/locale; camera-size memory; physical profile/cold runs; không tự rewrite golden |
| 4 — P3/docs và release validation | FA-15 dependency matrix theo lockfile; rerun all focused/full/Android, iOS/device, actual print/cloud as authorized | Same corpus/source hashes; independent visual reference; soak/p95; store config/privacy; fresh issue-register closure evidence |

Wave1/2 phải đóng findings hoặc có quyết định risk acceptance chính thức trước khi xét release lại. Wave3/4 không được dùng để trì hoãn data/output blockers. **Không implement wave nào trong Task04. Chờ người dùng review kế hoạch sửa riêng.**

