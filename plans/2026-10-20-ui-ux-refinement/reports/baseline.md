# Phase 1 baseline — 2026-10-20

## Environment

Starting revision: `b728860ab061e03d74d1f0b1b81efef4dcfe8714`, branch `main`,
clean worktree. Windows host, Flutter 3.35.1 stable (20f8274939), Dart 3.9.0.
Discovered targets: Android 16/API 36 x86_64 emulator `emulator-5554`,
Windows, Chrome, Edge. No physical Android or iOS target detected.
Desktop/browser discovery does not establish native plugin compatibility.

## Validation

Pre-change `flutter analyze`: no issues (30.2s).
Full `flutter test`, launched before edits: 415 passed, 22 skipped, 9 failed
(3m29s). The run overlaps additive token edits; existing theme values and
runtime widgets were unchanged. Failures are missing localized Word controls:
autosave save menu (1), drawing Save As (1), persistence Save As/cancel (2),
selection toolbar color (1), Word PDF export menus (4). The failures report
missing Vietnamese text/keys, not byte-preservation assertions. Root-cause
verification belongs to the toolbar/test migration; do not call them flaky.

After token edits: `flutter analyze` clean (57.1s).
`flutter test test/design_system test/goldens/shell_golden_test.dart
test/responsive_routes_test.dart`: 31 passed (57s). This includes contrast,
theme interpolation, state/semantics, and actual main-route widgets at
320×850, 844×390 and 834×1194, EN/VI, light/dark, 1.6x text; shell fixtures
also exercise phone/tablet at normal scale.
No PNG golden baselines are regenerated: the repository explicitly pauses
image generation/comparison in `test/goldens/shell_golden_test.dart`.
`flutter run -d emulator-5554 --no-resident`: Android debug APK built (119.6s),
installed (68.2s), launched and synced (502ms). Native visual inspection has not been
established by those logs. No device performance claim is made from emulator
results. Manual phone/tablet visual comparison remains pending; the existing
pause on screenshot generation/comparison is preserved.

Source-vs-reference hierarchy differences for subsequent phases: Word uses
38×40dp header targets and hides its filename; non-Word uses a taller separate
save/share row, 78dp white ribbon with 10.5sp labels, and lacks selected/mixed
format state. These are code observations, not screenshot-inferred runtime
defects. Main-route widget layout checks above found no exceptions.

## Reference coverage

All 35 variants omitted by the original eight-image audit were directly viewed
locally during phase 1. The original eight retain their prior audit evidence.
Sizes/radii remain estimates, not pixel sampling or measured animation.

| Filename(s) | Observed state / reusable pattern | App destination / phase | Boundary |
|---|---|---|---|
| word_ui2.jpg | Review toggles and disabled decisions | Word Review / 2 | Existing review capability only |
| word_ui3.jpg | Insert strip, muted image/camera | Word Insert / 2 | Device permissions remain native |
| word_ui5.jpg, word_ui6.jpg | Selected text, keyboard, two-row format groups and context menu | Word Edit / 2 | Preserve WebView selection; improve hitboxes |
| excel_ui2.jpg, excel_ui3.jpg | Formula categories, independently scrolled ribbon | Spreadsheet Formula / 5 | Financial/engineering categories not promised |
| excel_ui4.jpg, excel_ui5.jpg | Width/height value controls, merge/number format | Spreadsheet Format / 5 | Values must reflect real selection |
| excel_ui6.jpg, excel_ui7.jpg | Structure groups, freeze toggle | Spreadsheet Insert / 5 | Freeze metadata is not frozen rendering |
| excel_ui8.jpg, excel_ui9.jpg | Two-row clipboard, typography and alignment | Spreadsheet Edit / 2, 5 | Use supported engine styles |
| powerpoint_ui2.jpg | Duplicate/media/shape strip | Presentation Insert / 6 | Notes-bearing duplication needs capability gate |
| powerpoint_ui3.jpg, powerpoint_ui4.jpg | Muted typography with empty selection | Presentation Edit / 6 | Do not enable nonexistent object actions |
| insert_shape.jpg | Rounded bottom sheet of outline shapes | Presentation shape picker / 6 | Original glyphs; supported shapes only |
| menu_excel.jpg, menu_powerpoint.jpg | Rounded aligned menu, disabled save, destructive last | Shared menu / 2 | Save As retains source |
| tools_ui2.jpg | Rounded categories and multiline tile labels | Tools / 3 | No copied glyphs or paywalls |
| template_ui.jpg | Slides tab and grouped preview grid | Templates / 3 | Original templates |
| select_template.jpg, select_template2.jpg | Blank item, grouped collection and category search | Create / Templates / 3, 8 | No copied template documents |
| select_template3.jpg, select_template4.jpg | Docs/Sheets selection in persistent tab row | Templates / 3 | Adaptive columns, not fixed three-column phone grid |
| setting.jpg, setting2.jpg | Grouped settings rows, switches, large/compact heading | Settings / 3 | Exclude purchases/VIP/store features |
| files_ui2.jpg | Provider rows | Files / 3, 8 | Native import copy; no new cloud connections |
| select_file.jpg | Count, select-all, disabled bottom actions | Files selection / 3, 8 | Enable only valid cardinalities |
| search_file.jpg | Focused search with keyboard and retained file rows | Home/Files / 3, 8 | Search/cancel continuity |
| pick_file.jpg | Search, import source, local eligible files | Tool input / 8 | Type/cardinality filtering |
| input_password.jpg | Obscured input, visibility toggle, Cancel/Done | PDF password / 7, 8 | Never log secrets |
| filter.jpg | Rounded type sheet, reset/apply | Home filters / 3 | Non-color selection cues |
| convert_to_pdf.jpg | **PDF editor**, red header, redaction strip, page canvas | PDF / 2, 7 | Corrects original claim of no PDF image; cannot infer redaction semantics |
| choose_printer.jpg | Native iOS print preview/options | Native handoff / 8, 9 | Do not recreate system print UI |
| change_file_succeeded.jpg | Success, output name/preview, open and follow-up actions | Conversion result / 8 | Success requires validated bytes |

## Requirements and implementation boundaries

| Requirement | Implementing phases | Evidence gate |
|---|---|---|
| UX-01 | 1, 2, 3, 9 | Tokens, common chrome, responsive matrix |
| UX-02 | 4, 9 | Reduced motion, controller continuity, physical profile |
| UX-03 | 1, 3 | Radius/icon contract, semantic registry and launcher audit |
| UX-04 | 4–8, 9 | Seven journeys and recoverable errors |
| UX-05 | 1, 2, 5–8 | Action inventory, meaningful inputs and outcomes |
| UX-06 | 2, 5–7 | Shared header/ribbon with typed adapters |
| UX-07 | 2, 4–9 | History, cancellation, atomic save/reopen/preservation |
| UX-08 | 1–4, 8, 9 | EN/VI, contrast, targets, semantics, theme/scale |

The existing palette/header pairs are retained because they already provide
tested contrast. New editor surfaces are semantic light/dark pairs rather than
literal CSS colors. Existing app buttons stay 14dp; new editor actions are 8dp.
The 30sp reference title is approximate; retain the app's 34/28sp hierarchy.
No packages or document engine behavior changes belong to phase 1.
