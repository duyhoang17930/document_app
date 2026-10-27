# DocumentApp final 17 tools end-to-end QA report

**Date:** 2026-10-27 (Asia/Saigon)  
**Decision:** **NOT READY** for Google Play or App Store submission.  
**Scope:** Final review of the 17 registered tools and evidence from Tasks 03.1–03.11, the current source tree, widget/engine tests, Android Profile integrations, output artifacts, dependency/license records, and this final full-suite run.

## 1. Executive summary

The registry contains the 17 requested tools, with the expected dispatch actions. Evidence from the earlier task reports and current-tree checks verifies several core outputs, including Word-to-PDF and PDF-to-Word journeys, PDF/image conversions, scanner/OCR output, and the PDF utility engine operations. Semantic export checks covered all nine XLSX and seven PPTX fixtures. These checks establish output validity and selected content correctness; they do not establish Office visual parity or complete end-to-end coverage for every tool.

The current tree exposed and fixed three verified regressions during this audit: the splash layout overflowed on a short, narrow, large-text Vietnamese viewport; autosave widget tests looked for a visible message where the implementation exposes a semantic status; and a compact PowerPoint editor button overflowed its layout. A PPTX parser bug that rendered unsupported stacked/combo chart data as an ordinary chart was fixed with a regression test. The XLSX export path uses its own chart parser/painter, preserves sparse cache indices, and renders stacked and percent-stacked bar/column series with their grouping semantics.

The final Flutter suite is green after repairing the 59 failing cases from the initial run. The work corrected real small-screen layout defects and updated stale test selectors, plugin mocks, asynchronous waits, and goldens to match verified current behavior. The final run passed 712 tests, skipped 24, and reported no failures; see section 14.

Release remains blocked pending Syncfusion and SuperDoc licensing evidence, physical Android and iOS verification, and independent Office rendering checks. The release checklist records the remaining actions.

## 2. 17 tools status matrix

Registry names/actions below were checked in `lib/src/screens/tools_page.dart`; exact input contracts and routing were checked in the tool contract and dispatch code.

| # | Tool and registry action | Status | Current evidence and limit |
|---:|---|---|---|
| 1 | Word → PDF (`wordToPdf`) | **Verified, scoped** | Android Profile journey checks PDF content/page count, Unicode, tables/images, progress and unchanged source. No independent Office print comparison. |
| 2 | Excel → PDF (`excelToPdf`) | **Partial** | Nine XLSX fixtures exported with semantic text coverage and source immutability. Print areas, page breaks, paper size, scaling and full Excel fidelity are unsupported/unverified. |
| 3 | Slides/PowerPoint → PDF (`pptToPdf`) | **Partial** | Seven PPTX fixtures exported with semantic text coverage. Regression suite now rejects unsupported/mixed chart semantics. Independent visual fidelity and full chart styling remain unverified. |
| 4 | PDF → Word (`pdfToWord`) | **Verified, scoped** | Android PDFium/OCR → DOCX → WebView edit/save/reopen journey passed; tested text, Unicode, table/image content and source immutability. Complex equations and multi-column/header semantics remain limited. |
| 5 | PDF → Image (`pdfToImage`) | **Verified, scoped** | Android Profile quality/safety checks covered page order, orientation, corrupt/password/cancel/retry paths, cleanup, and 1/10/50 pages at 150/200/300 DPI. |
| 6 | Images → PDF (`imageToPdf`) | **Verified, scoped** | Android Profile checks covered JPEG/PNG, alpha/orientation fixtures, source immutability, output reopen and 1/10/30/50 images. |
| 7 | Scan Document (`scan`) | **Partial** | Scanner review, crop/rotate/grayscale, save/cancel and OCR paths have automated coverage. Physical camera capture, real sensor behavior and permission flow were not tested on hardware. |
| 8 | Annotate PDF (`annotate`) | **Partial** | PDF editor/annotation engine and document journey persistence have coverage. Complete Tools-button-to-native-output journey across platforms was not run. |
| 9 | Sign PDF (`sign`) | **Partial** | Image stamp placement/save/reopen semantics have coverage. It is an image signature, not a PKI digital signature; full native UI/device chain remains unverified. |
| 10 | Merge PDF (`merge`) | **Verified at engine level** | Engine tests validate input order, page count/orientation and malformed/protected-input handling. Full UI chain and device share/print are not established. |
| 11 | Split PDF (`split`) | **Verified at engine level** | Engine tests validate inclusive ranges, per-page outputs, naming and invalid/corrupt input handling. Full UI chain is not established. |
| 12 | Lock PDF (`lock`) | **Verified at engine level** | AES-256 output reopens with its password and rejects a wrong password. Syncfusion distribution entitlement is unresolved. |
| 13 | Unlock PDF (`unlock`) | **Verified at engine level** | Correct/wrong password behavior and valid output are covered; source remains protected. Syncfusion distribution entitlement is unresolved. |
| 14 | Print (`print`) | **Partial** | Print service/output byte paths have tests. Native Android/iOS print dialogs from Tools, viewer and conversion result were not all exercised. |
| 15 | Share (`share`) | **Partial** | Source inspection confirms file bytes and filename override are passed to `share_plus`; package behavior infers Android MIME from the filename extension. Native sheet, receiver access, and iOS delivery were not device-tested. |
| 16 | Compress Files / ZIP (`compress`) | **Partial** | ZIP path and selected-file packaging are covered in core tests. It creates a ZIP archive; it does not reduce PDF size. Exhaustive nested/Unicode extraction and duplicate-name behavior are not established. |
| 17 | Recognize Text / OCR (`ocr`) | **Verified, scoped** | Android Profile corpus covered English, Vietnamese, two-column reading order, searchable-PDF geometry/accuracy, save/reopen and large batches. OCR remains fallible; iOS geometry/searchable overlay is unavailable and hardware camera images were not used. |

## 3. Per-tool test results and common input/output matrix

The registry has exactly 17 entries. The input contract enforces compatible file types and cardinality: single-document tools reject multi-selection, while Merge requires at least two compatible PDFs. Tool routing was source-checked. The test evidence is not uniform: core/engine tests cover many validation paths, while real Android end-to-end tests cover selected high-value conversions and journeys. The table below avoids treating unrun scenarios as passes.

| Tool group | Invalid/unsupported/corrupt/empty and password cases | Size, progress, cancel, retry, source and temp behavior | Output, preview, save, reopen, share and print |
|---|---|---|---|
| Word/Excel/Slides → PDF | Conversion tests reject invalid or unreadable inputs where covered; not every empty/corrupt/unsupported case was exercised in the full UI. | Word Android journey checks progress and source bytes; exhaustive large Office files and cancellation responsiveness are not verified. | Word output content and page count were checked. XLSX/PPTX fixture output is semantically checked, not visually Office-matched. Native print/share boundaries remain partial. |
| PDF → Word | Engine/Android paths check text-bearing, scanned and malformed cases in their task suites; password-protected handling is limited to covered fixtures. | Android OCR conversion and save/reopen passed. Large synthetic host benchmark is not a physical-device performance distribution. | DOCX is valid and editable for tested text/table/image cases; browser and Android editor round trips passed in prior evidence. Complex equation structure is not generated. |
| PDF → Image / Images → PDF | Current Android Profile suites include corrupt/password/cancel/retry cases for PDF render and format/orientation fixtures for images. | 1/10/50 PDF pages and 1/10/30/50 images were profiled; temporary staging cleanup and source immutability are covered. | Page order, dimensions, image format, PDF validity and output size were checked. Native share/print and post-process restart were not comprehensively tested. |
| Scan / OCR | Permission/review/cancel logic is covered by scanner tests; physical camera permissions and sensor input are not. OCR confidence/geometry gates reject unreliable searchable layers in tested paths. | Cancellation and temporary cleanup were checked on emulator; 10/30/50-page synthetic batches were profiled. Real native hang/low-memory phone not tested. | Searchable PDF was written, read and reopened; OCR TXT fallback and source image/PDF preservation are covered in task evidence. iOS searchable text geometry is unavailable. |
| Annotate / Sign | PDF engine tests cover supported marks and input validity; complete invalid-input UI matrix not run. Password cases depend on source PDF capability. | Save and reopen are checked for selected operations. Physical memory/cancel responsiveness is not measured. | Annotation coordinates/rotation and image-stamp output have targeted coverage. Image stamp is not cryptographic signing. Cross-platform native share/print remain unverified. |
| Merge / Split / Lock / Unlock | Focused PDF engine tests cover cardinality/range/password and corrupt-input cases. | Cancellation, large-file stress and restart persistence are not established for every UI path. Source preservation is checked in relevant service tests. | Output page ordering/count, encryption/password reopen and split validity are checked. Preview/native print/share and exact-once UI result behavior remain partial. |
| Print / Share / ZIP | Selection and service-level failures are covered where applicable. ZIP empty/duplicate/nested edge cases are not fully validated. | No broad large archive benchmark or recipient permission test. Temporary lifecycle is covered by relevant service behavior, but native consumer timing is not device-verified. | Print service and share arguments are source/test checked; OS sheets and receiving applications were not. ZIP validity is not equivalent to DOCX editability or PDF compression. |

`NOT APPLICABLE` examples: password entry is not relevant to ordinary image input; camera capture is not relevant to ZIP creation; print is not a meaningful feature for a generated ZIP. A scenario omitted from the matrix is **not tested**, rather than implicitly passed.

## 4. Output content correctness

- **Word → PDF:** Android Profile integration inspected extracted content, page count/order, Vietnamese text, tables and images. A cached-output path was checked against the updated document snapshot in the tool journey. This is not an Office/Word visual comparison.
- **Excel → PDF:** Task 03.9 and the final benchmark exported nine fixtures with 100% source-token coverage and unchanged source bytes. Sparse cache indices remain gaps, area fills do not bridge missing points, and clustered, stacked and percent-stacked bar/column series retain their grouping in the chart painter. Defined print areas, page setup/scale, paper size, margins and manual page breaks are not applied. Charts use cached values and a simplified renderer; pixel/style parity, formula recalculation and advanced chart features are not established.
- **Slides → PDF:** Task 03.9 exported seven fixtures with matching slide counts and 100% source-token coverage. Previous clipping, alpha and line-break defects were fixed. Theme fonts, advanced shape geometry, charts, transforms and exact Office layout are not guaranteed.
- **PDF → Word:** Tested text stays editable; one grid becomes a Word table, images remain valid DOCX parts, Unicode/math glyph order is covered, and the saved output reopens. Two-column content reflows into one body flow; headers/footers are not semantic Word parts; no OMML equations are created. Scanned pages may be preserved as a whole-page image.
- **PDF → Image:** Profile metrics confirm expected A4 pixel dimensions for 150/200/300 DPI, orientation and page sequence. 50 pages completed at each density in one emulator run; output is valid and bounded by the implementation's limits.
- **Images → PDF:** JPEG and PNG alpha handling, orientation fixtures, page fitting, source immutability and output page counts are covered. One image makes one PDF page in the tested batches.
- **Scanner/OCR:** Task 03.11 profile corpus reports English 17-page CER 3.017% / WER 14.394% after two-column handling, and exact text on two Vietnamese fixtures. The generated searchable PDF had 0% CER on the tested page and aligned text boxes. Formula-heavy OCR remains unreliable and is excluded from the searchable layer when confidence gates fail.
- **PDF tools:** Merge ordering/page dimensions, split ranges, AES-256 lock/unlock/password rejection, and selected annotation/sign persistence have engine/service evidence. No encryption operation is represented as corruption recovery. Signature is an image.

## 5. Cross-tool workflow matrix

| Required chain | Result | Evidence and remaining boundary |
|---|---|---|
| 1. Word save → Word-to-PDF → open PDF → print | **Partial** | Word-to-PDF Android output was inspected and opened; native print dialog/physical printer not verified. |
| 2. PDF-to-Word → open DOCX → edit/save/reopen → print | **Partial** | Browser and Android save/reopen plus prior Word open/export passed; native print not verified as part of this chain. |
| 3. Excel-to-PDF → preview/share | **Partial** | Fixture export and semantic content checked; actual native share sheet/recipient not tested. |
| 4. PPTX-to-PDF → preview | **Partial** | Fixture output and slide counts checked; valid independent Office visual reference unavailable. |
| 5. Scan → PDF → OCR → save | **Partial** | Synthetic scan/OCR PDF, text extraction, save/reopen and cleanup passed. Real camera capture and physical-device permissions not tested. |
| 6. Images-to-PDF → annotate → sign → save | **Partial** | Individual conversion, annotation and image-stamp semantics have coverage; combined full UI chain not run on a device. |
| 7. Merge PDF → Split PDF | **Partial** | Both engine operations have focused coverage; combined Tools UI navigation and reopen chain not run. |
| 8. Lock PDF → Unlock PDF | **Pass at engine level** | Password-protected output reopens with the correct password, rejects an incorrect one, and unlock output is valid. Not an end-to-end native UI chain. |
| 9. Word image resize → save → reopen → Word-to-PDF | **Partial** | Prior task verifies image resize persistence and task journey verifies Word-to-PDF; the full combined sequence was not rerun in this final pass. |
| 10. Tool output → Home Recent Documents refresh | **Pass, Android test scope** | `home_refresh_android_test.dart` passed for a successful local save. Not every tool result type was exercised. |
| 11. Tool usage → Home Recent Tools refresh | **Partial** | Prior home/recent-tools tests and source evidence exist; no final full-app Android coverage across all tools. |
| 12. Save As → output exactly once | **Partial** | Output-store/service behavior and Word Save As source/copy behavior pass; exact-once behavior across every tool/result workflow was not verified end-to-end. |
| 13. Print from Tools vs open-file Print | **Not verified end-to-end** | Print service bytes are covered; native dialogs and current-target parity were not run on Android/iOS. |
| 14. Share output → correct file and MIME | **Partial** | Source and `share_plus` arguments were checked; extension is supplied in filename override for MIME resolution. Native sheet delivery and receiver read access not verified. |

Back navigation, unsaved changes and save coordination have targeted tests. Full restart persistence is not established for every chain above.

## 6. UI and navigation regression

Reproduced and fixed during this audit:

- `app_splash_screen.dart` overflowed vertically by 88 px at 844×390 with Vietnamese and text scale 2.0. The layout now scrolls safely and caps the tagline width. The route test disables repeating splash animations to make settling deterministic. Sixteen route/layout cases passed over four viewport sizes, two locales and two themes.
- DOCX autosave tests searched for visible text that the product does not render; save state is exposed as a live-region semantics label. The test now reads that accessibility status. Four autosave UI tests passed, and save/revision logs showed the draft persisted.
- Compact editor actions overflowed by 4 px with a long PowerPoint action label. The button now uses a one-line ellipsis while retaining the complete tooltip/accessibility label. A new constrained-size regression test passed.

The full run now passes. This repair pass fixed stale app-shell/editor finders, dialog and menu expectations, loading/save waits, missing platform and localization test setup, and the presentation mode selector contract. It also corrected the phone layout for merged spreadsheet rows and responsive home rows, added responsive Word editor chrome, and updated its four goldens. The keyboard tests now assert the `hideAnimated` event used by the current implementation. No broad redesign was made.

## 7. Android verification

The available runtime was Android emulator `emulator-5554`, Pixel 8 AVD, API 37 / Android 17, x86_64, Profile mode. No physical Android handset was available. Earlier in this QA sequence, six Android Profile integrations passed before the final XLSX chart-export routing adjustment:

- `document_journeys_test.dart`
- `word_pdf_android_test.dart`
- `pdf_word_android_test.dart`
- `home_refresh_android_test.dart`
- `pdf_to_image_android_test.dart`
- `images_to_pdf_android_test.dart`

These checks cover selected app journeys and engine outputs; they were not rerun after the final spreadsheet-only chart-export routing adjustment and are not full native-sheet/camera/device certification. Initial startup showed 228 skipped frames in one journey; Word/PDF WebView logs showed Chromium tile-memory warnings, 162 skipped app-start frames and 76 frames around a render. Emulator frame counts and WebView warnings need physical-device profiling before performance conclusions.

Android Profile benchmark outputs were validated and retained in the benchmark artifacts. Earlier Task 03.11 also passed its scanner/OCR Profile integration. Android keyboard-specific automation was not part of the six-test current-tree list. Full Android install/update, camera sensor, external app receiving, print provider and low-memory checks remain outstanding.

## 8. iOS verification

**iOS build/runtime: NOT TESTED.** This Windows environment had no macOS/iOS runtime or physical Apple device. Source inspection shows the current iOS OCR bridge provides plain text rather than hOCR geometry; it does not fabricate searchable text boxes for scanned images. iOS camera permission behavior, file access, share/print sheets, PDFium/native rendering, OCR fallback and editor keyboard behavior must be verified on a Mac and physical devices.

## 9. Performance

All figures below are single Android Profile emulator samples. They are not medians/p95 and do not establish physical low-end performance.

| Workload | Observed time |
|---|---:|
| Images → PDF, 50 images | 357 ms |
| PDF → Image, 50 pages at 150 DPI | 7.383 s |
| PDF → Image, 50 pages at 200 DPI | 12.354 s |
| PDF → Image, 50 pages at 300 DPI | 24.395 s |
| OCR profile, 19-page corpus | 15.190 s (799 ms/page average) |
| Scanner OCR synthetic batch, 50 pages (Task 03.11) | 54.216 s (1.084 s/page average) |

Profile conversion and OCR produced valid output at these sizes. Cold startup, warm navigation, cancellation latency, concurrent-operation behavior, cache eviction, and repeatable percentile measurements were not comprehensively benchmarked. WebView skipped frames indicate startup/rendering work should be measured on representative hardware.

## 10. Memory

Point-sampled RSS deltas from the single Profile run:

| Workload | Sampled RSS delta |
|---|---:|
| Images → PDF, 50 images | ~3.2 MB |
| PDF → Image, 50 pages at 150 DPI | ~11.3 MB |
| PDF → Image, 50 pages at 200 DPI | ~17.1 MB |
| PDF → Image, 50 pages at 300 DPI | ~37.7 MB |
| Scanner OCR, 50 pages (Task 03.11 sampled peak increase) | ~91.4 MiB |

PDF/image RSS deltas are point samples around pipeline phases, not profiler high-water marks. OCR's sampler checked every 50 ms and may miss short-lived peaks. No low-memory physical-device pass is claimed.

## 11. Security and privacy

- Source scan found explicit Google Drive/Dropbox HTTP requests only in the user-initiated cloud document flow; providers not configured show a local-files path. The Word editor's local server is loopback. No other app-source runtime HTTP path was found in the audited `lib`, `android`, and `ios` trees.
- Documents default to local/offline processing. Cloud connections require the explicit provider flow. No private test document was uploaded for this audit.
- PDF lock/unlock tests exercise AES-256 output, password reopen, wrong-password rejection, and source preservation. This is functional verification, not a security penetration test.
- Temporary cleanup and source immutability are verified in selected conversion/OCR tests. They are not proven for every process crash or operating-system kill scenario.
- Store disclosures and platform permission declarations must be reviewed against the final release binary before submission.

## 12. License and dependency review

The lockfile resolves `syncfusion_flutter_pdf` 33.2.13, `pdfrx` 2.4.8, `archive` 4.0.9, `pdf_document` 3.8.0, OCR bridge 0.4.31, `share_plus` 11.1.0, and `printing` 5.14.3. The dependency matrix is stale: it lists pdfrx 2.2.24 and a Flutter 3.35 / Dart 3.9 baseline, while this run used Flutter 3.47.8 / Dart 3.13.7. It also contains unresolved/pending licensing entries.

**Release blockers:**

- Syncfusion's current Community License eligibility includes less than USD $1 million annual gross revenue, no more than five developers and ten employees; the current page also describes a capital eligibility caveat. No organization eligibility evidence or commercial entitlement was available in this workspace. Obtain and record the license that covers the publisher and distribution. See [Syncfusion Community License](https://www.syncfusion.com/products/communitylicense).
- SuperDoc 1.47.2 is dual-licensed under AGPLv3 or a commercial license. The bundled `tools/word_editor/public/SUPERDOC-LICENSE.txt` contains the AGPLv3 license, but the app's distribution/compliance decision is undocumented. Obtain legal approval for AGPL compliance or evidence of a commercial license. See [SuperDoc licensing](https://docs.superdoc.dev/resources/license/).
- Refresh the full package, font, OCR model, web asset and attribution inventory before store submission. A successful build does not prove entitlement or notice compliance.

Gradle emitted maintenance warnings that the current Gradle 8.14, AGP 8.11.1 and Kotlin 2.2.20 versions will lose Flutter support in a future SDK. This is not a current build failure; plan a separately validated compatibility update.

## 13. Files changed or produced by this QA pass

Source and regression changes:

- `lib/src/widgets/app_splash_screen.dart` — short/narrow viewport safe layout.
- `lib/design_system/src/widgets/editor/editor_action_button.dart` — compact one-line label overflow behavior.
- `lib/engines/pptx/src/presentation_visuals.dart` — reject unsupported/mixed chart families and unsupported grouping/direction semantics.
- `lib/engines/xlsx/src/spreadsheet_document.dart`, `lib/engines/xlsx/src/spreadsheet_drawings.dart`, `lib/engines/xlsx/src/spreadsheet_types.dart`, `lib/engines/xlsx/src/spreadsheet_grid_painters.dart`, `lib/engines/xlsx/src/xlsx_engine.dart`, and `lib/src/services/office_pdf_exporter.dart` — render cached spreadsheet charts using the spreadsheet chart parser/painter; preserve sparse indices and bar/column grouping.
- `test/responsive_routes_test.dart` — deterministic route layout test with repeating animation disabled.
- `test/engine_docx/word_autosave_ui_test.dart` — assert the semantic draft-saved status exposed by the implementation.
- `test/design_system/editor_action_button_test.dart` — compact long-label regression.
- `test/engine_xlsx/spreadsheet_chart_cache_test.dart` — sparse chart cache/area gaps and stacked/percent-stacked column regressions.
- `test/cloud_and_chart_regressions_test.dart` — unsupported chart regressions.
- `lib/src/screens/word_app_bar.dart`, `lib/src/screens/word_more_menu.dart`, and `lib/src/screens/document_editor_page.dart` — responsive Word chrome and page-rail layout.
- `lib/design_system/src/widgets/editor/editor_color_picker.dart`, `lib/src/screens/home_document_widgets.dart`, `lib/engines/xlsx/src/xlsx_engine.dart`, and `lib/src/screens/non_word_document_editor_page.dart` — color dialog lifecycle, small-screen layouts, and deferred editor loading.
- `test/engine_docx/word_drawing_ui_test.dart`, `test/report_ui_regressions_test.dart`, `test/widgets/settings_actions_test.dart`, and related editor/widget tests — verified current interactions and async test setup.
- `test/word_ui/goldens/` — four responsive Word chrome goldens updated after visual verification.
- `docs/reports/documentapp_final_17_tools_qa_report.md` and `docs/reports/documentapp_final_release_checklist.md` — this report and release gates.
- `zPromtVjpProNo1Final.md` — recorded the final suite result and remaining release gates.

The test run also updated benchmark metrics and rewrote the PDF quality fixture without changing its byte length. Golden failure images/logs under `test/word_ui/failures/` were generated by the test runner and retained for investigation. These generated artifacts are not product-source changes.

The final test-repair pass additionally changed Word editor chrome/page-rail layout, color-picker lifecycle, responsive home document rows, merged XLSX row geometry, and deferred invalid non-Word document loading until after the first frame. It updated corresponding widget tests and the four Word chrome goldens. The earlier `test/word_ui/failures/` artifacts are from the pre-update run; the final golden suite passes.

## 14. Test results: pass, fail, skipped, blocked, not tested

Final-tree focused results after fixes:

- `flutter analyze --no-pub`: passed with no issues.
- Core tool contracts, offline services, PDF/scan/XLSX/PPTX engine suites: 88 passed (focused run before the final chart parser guard).
- `test/engine_xlsx`, `test/cloud_and_chart_regressions_test.dart`, and `test/office_pdf_fidelity_benchmark_test.dart`: 30 passed after the final XLSX chart renderer changes. All 9 XLSX and 7 PPTX fixtures exported without errors; XLSX source bytes remained unchanged and text coverage was 100% for each fixture. Chart cache regressions cover sparse gaps, area fill gaps, and stacked/percent-stacked column grouping.
- `test/cloud_and_chart_regressions_test.dart`: 4 passed after the final PPTX chart parser guard.
- `test/responsive_routes_test.dart`: 16 passed.
- `test/engine_docx/word_autosave_ui_test.dart`: 4 passed.
- `test/design_system/editor_action_button_test.dart`: 1 passed.
- `test/widgets/presentation_workflow_test.dart`: 6 passed after aligning the finder with the current `EditorModePicker`.
- `test/engine_docx/word_persistence_ui_test.dart`: 5 passed, including preservation-failure and save-as cases.
- `test/engine_docx/word_drawing_ui_test.dart`: 6 passed, including save/reopen and source-preservation flows.
- `test/word_ui/word_workspace_test.dart`: 12 passed, including preview page-rail sizing.
- `test/report_ui_regressions_test.dart`, `test/widgets/settings_actions_test.dart`, `test/template_navigation_test.dart`, and `test/navigation_smoke_test.dart`: all passed in focused reruns.
- Android Profile integrations listed in section 7: all six passed earlier in this QA sequence; Task 03.11 scanner/OCR Profile integration also passed earlier. They were not rerun after the XLSX-only chart-export routing change.
- `git diff --check`: passed. `dart format --output=none --set-exit-if-changed` passed for the 30 changed Dart files without edits. The repository-wide formatter gate still reports 20 pre-existing/unrelated files that would be reformatted.

Final full-suite command: `flutter test --reporter=expanded` — **712 passed, 24 skipped, 0 failed** (736 test cases; exit code 0). The log is `%TEMP%\documentapp_fixed_full_suite_final.log`.

The baseline JSON report counted 939 `testDone` events, including 203 hidden runner/lifecycle results. Excluding those hidden results, the baseline was 653 passed, 24 skipped, and 59 failed (57 errors and 2 assertion failures) across 736 actual cases. All 59 failures are resolved in the final run.

The resolved failures covered stale shell/editor selectors, dialog and palette expectations, invalid `pumpAndSettle` waits, missing test platform/localization setup, outdated keyboard event ordering, responsive home layout, merged-cell row sizing, page-rail surface width, and four Word chrome goldens. The final full run also passed the chart regressions and Office fixture benchmark.

## 15. Outstanding bugs and limitations

1. **P1: Licensing and distribution entitlement unresolved.** Syncfusion and SuperDoc decisions/evidence are required before distribution.
2. **P1 candidate: Office output fidelity is not established.** Semantic text checks pass, but XLSX page setup and Office-equivalent PPTX charts/fonts/layout remain unsupported or unverified. Independent comparison is required before promising fidelity.
3. **P2: Android startup/WebView performance needs hardware profiling.** Emulator showed skipped frames and Chromium tile-memory warnings; no physical low-end data exists.
4. **P2: iOS is unverified.** Build, runtime, OCR, file operations, native share/print, scanner and keyboard behavior remain untested.
5. **P2: Native print/share recipient flows and all 14 combined chains are incomplete.** Service or source-level evidence is not equivalent to device delivery and reopen.
6. **P3: Repository formatting gate is not clean.** Twenty files outside this scoped change set would be reformatted. They were not bulk-formatted during final QA.
7. **P3: Package support warnings need a planned maintenance update.** Current build works; future Flutter compatibility is not established.

No confirmed P0 crash, data loss or privacy leak was found in the reviewed paths. The automated suite is green; external release gates still need completion before the release decision can change.

## 16. Severity summary

| Priority | Current items |
|---|---|
| **P0** | None confirmed in this QA. |
| **P1** | Syncfusion entitlement and SuperDoc licensing decision/evidence are release blockers. Office visual fidelity is not established for outputs where consumers expect Office-equivalent layout; scope the product claims or resolve the gaps. |
| **P2** | Physical Android/iOS coverage absent; Office visual comparison unavailable; native print/share flows incomplete; emulator startup/WebView performance warnings. |
| **P3** | Twenty-file formatter debt and future Gradle/AGP/Kotlin compatibility maintenance. |

Severity describes release impact. The previously failing automated cases were isolated and the final suite passed; platform and output-fidelity gaps remain open.

## 17. Release readiness decision

**NOT READY.** This decision follows unresolved license obligations, unverified iOS and physical-device behavior, and missing independent Office visual comparison. A green automated suite does not clear those release gates.

Evidence labels:

- **Code verified:** tool registry/dispatch, contracts, audited network paths, and the four targeted source changes.
- **Automated tests verified:** full Flutter suite passed with 712 passed, 24 skipped, and 0 failed; focused results are listed in section 14.
- **Android runtime verified:** six Profile integrations plus the scanner/OCR Profile integration passed earlier in this QA sequence on an emulator; not rerun after the final XLSX chart-export routing adjustment.
- **iOS runtime verified:** no.
- **Real-device verified:** no physical Android or iOS device was available.
- **External editor/Office fidelity verified:** Word opened/exported the Task 03.10 DOCX evidence; independent Excel/PowerPoint visual parity was not established.

## 18. Recommended next actions

1. Resolve and document Syncfusion and SuperDoc licenses, then update `docs/package-license-matrix.md` and the shipped notices.
2. Run Office export fixtures through a valid independent Microsoft Office or LibreOffice renderer and compare pagination, charts, fonts, shapes and clipping.
3. Build/run the release candidate on physical Android and iOS devices; test camera, storage, OCR, keyboard, native share/print, restart and low-memory workloads.
4. Complete and record the 14 cross-tool chains with output reopen checks, then run final full-suite, analyzer, formatter, platform and signed-build smoke checks on the exact release candidate.

See [the release checklist](documentapp_final_release_checklist.md) for submission gates and concrete evidence to attach.
