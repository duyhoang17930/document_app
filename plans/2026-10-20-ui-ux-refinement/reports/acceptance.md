# UI/UX refinement acceptance ? 2026-10-20

Implementation for phases 1?9 is delivered in separate commits. Automated gates are recorded below; physical-device and unavailable platform acceptance remains pending. The additional handwritten-file split is a separate commit, 37b1796.

## Environment and scope

- Windows 11; Flutter 3.35.1 / Dart 3.9.0.
- Android emulator: sdk gphone64 x86_64, Android 16 / API 36, emulator-5554.
- Native journey rerun uses the isolated `com.example.document_app.pdfacceptance` app (`ORG_GRADLE_PROJECT_wordPdfAcceptance=true`).
- Icon scope is Word/Excel/PDF/PowerPoint controls. Android/iOS launcher assets match the pre-phase-1 commit. No new icon package or generated bitmap art.
- Existing PNG policy preserved: responsive/semantics checks run without regenerating screenshot baselines.

## Commands and results

- `flutter analyze`: no issues (final run).
- `flutter test`: 473 passed, 22 existing platform/opt-in skips, 0 failures (2m44s).
- `flutter test test/widgets/word_editor_chrome_test.dart test/widgets/word_editor_ui_test.dart`: 7 passed, covering 48dp Draw/Review controls, distinct action IDs/icons, EN/VI, dark theme, 1x/2x text and mode/keyboard continuity.
- `flutter test integration_test/document_journeys_test.dart -d emulator-5554 --verbose` with the isolated acceptance property: 1 passed; APK build/install succeeded. Exercises app-owned DOCX import/copy/edit/save/reopen with original-byte protection, XLSX formula save/reopen, PPTX shape save/reopen, and PDF output registration/reopen.
- `git diff --check`: clean.
- Dart length scan: all handwritten files in lib/test/integration_test are <=1,000 lines; largest source is tool_input_page.dart at 966. Generated localization and Drift outputs are excluded and remain generator-owned.
- Launcher diff against `813a4a4^`: empty for Android resources and iOS AppIcon assets.

The full suite retains existing platform/opt-in skips: Linux LibreOffice interoperability checks, long-binary opt-in checks, and a Windows-inapplicable filesystem test. Skipped tests are not counted as passes.

## Requirement mapping

| Requirement | Implementation and evidence | Result / limit |
|---|---|---|
| UX-01 layout | Responsive route matrix; shared spacing/radii; clipped outer card surfaces; scalable grids/filters | Automated pass; manual reference comparison on physical devices pending |
| UX-02 motion | AppMotion; reduced-motion chrome; rapid mode changes retain spreadsheet grid/draft; Word selection tests | Automated pass; physical warm p95 UI/raster measurements unavailable |
| UX-03 icons | Rounded editor glyphs, semantic action-specific icons, shared badges, distinct Review accept/reject/navigation IDs | Automated/source review pass; launcher explicitly unchanged |
| UX-04 journeys | document_flows_test, report_ui_regressions, template_navigation, tool/recovery tests and Android document_journeys | Tested fixture flows pass; seven-journey matrix in flow-matrix.md |
| UX-05 feature detail | Excel mixed/current styles + numeric/color validation; PPT selected shape/background/layer state; PDF placement/current tools/confirmations | Automated engine/widget pass; unsupported rendering remains explicit |
| UX-06 toolbar parity | Shared Done/Undo/Redo/Mode/More, grouped ribbons, menus, scalable filename/status, four-editor header tests | Automated pass; format-specific actions remain gated |
| UX-07 integrity | OOXML preservation, atomic writes, dirty exit/save/recovery, PDF encryption/redaction/flatten/placement, native copy/output reopen | Tested fixtures pass; no blanket full-fidelity claim |
| UX-08 accessibility/locales | EN/VI, themes, selected/mixed semantics, 48dp controls, 320/390/600/1024dp header cases at 1x/1.6x/2x; portrait/landscape route checks | Automated pass; physical screen-reader/keyboard review pending |

## Fixes found during acceptance

- Files filter/import controls wrapped at large text; card clipping moved outside padding.
- Mixed Excel range toggles now make the range uniform, and Wrap is reversible. Current column widths use stored units, not clamped preview widths.
- PowerPoint undo normalizes a removed current slide before evaluating action availability.
- Reduced motion bypasses AnimatedSize instead of using a zero duration that triggers a Flutter layout assertion.
- Word Draw/Review controls now share themed, accessible primitives. Previous/next comment controls have unique stable IDs; Accept and Reject have different glyphs.
- Older assertions targeting legacy labels/icons were updated to stable control IDs or localized dialog content. Native library counts account for the four seeded starter files.

## Pending native acceptance and retained limits

No physical Android device or iOS/macOS runner is available. Physical profile-mode timing, native keyboard/back gestures, system picker/provider permission/cancel, printer/share targets, camera permission/crop quality, and native PDF/WebView visual behavior remain pending. The Android integration test verifies storage/engine journeys; it does not certify those interactive OS flows.

Native routes retain platform transitions/back gestures. Reduced-motion application chrome is verified separately. No 60fps or p95 target is claimed without measurements.

Existing limits remain: imported copies rather than persistent external-file grants, incomplete frozen-pane rendering, partial PPT/Office fidelity, supported PDF annotation flattening only, and platform-dependent scan/print behavior. No personal documents or secrets are used in evidence.
