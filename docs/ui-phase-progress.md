# UI implementation progress

Phase numbering follows the detailed files in the local implementation plan.
Image generation is disabled at the user's request; the existing eight-way
test harness now checks layouts without writing or comparing PNGs.

## Phase 2 — Home, Files and selection

Implemented five-position phone navigation, dedicated compatible-file picker,
date grouping, stale-search response protection, shared file menus, safe rename
with repository rollback, persisted logical folder assignment/filtering, and
confirmed deletion. Native device imports make app-owned copies. Cloud provider
cards are disabled with an import alternative. Print/share require one PDF.
Existing draft filters, favorites, list/grid and starter documents are retained.

Platform limitations: editing external originals, persistent SAF/security-scoped
grants and OS receive-file registration are not implemented. The app does not
claim those capabilities; imported copies are persistent. Multi-file native
print/share is disabled. Logical folders change library metadata, not disk paths.

Validation: rename collision/traversal/content tests, navigation and app smoke,
shared components, route contracts and eight layout combinations. Reviewer
identified sheet-context and dialog-controller lifecycle issues; both fixed.

## Phase 3 — Tools and results

Added shared input/cardinality/output contracts, incompatible-selection gating,
recent-tool persistence and localized hub labels. Result shortcuts retain the
produced file. Print/share use validated printable bytes and show failures;
non-document ZIP outputs cannot be opened in a document editor. Password-dialog
controllers now survive reverse route transitions before disposal.

Existing offline merge/split/encryption/decryption, unique output naming and
conversion implementations are retained. Office-to-PDF/PDF-to-Word are text
conversions, not full-fidelity layout converters. Native printer options remain
owned by the operating system. Scanner/OCR remain platform-dependent.

## Phase 4 — Templates and settings

Template categories now have addressable routes with independent search and
three-column phone/five-column wide layouts. The existing original offline
catalog, preview widgets, unique document creation and recent usage are reused.
Settings use grouped surfaces and a collapsible privacy section; theme/language
and display preferences stay in typed Riverpod providers. Writes are serialized.
Unavailable store/app-link actions are explicitly disabled; help/terms/licenses
have readable destinations. No commercial card or copied assets were added.

## Phase 5 — Shared editor shell

Non-Word editors use typed localized modes/actions, responsive headers and a
scrolling capability-gated ribbon. Saved history checkpoints remain correct
across undo, redo, branching and concurrent saves. Back navigation offers save,
discard or cancel. Ten-second local recovery sidecars preserve originals and
are offered on reopen. This is recovery autosave, not silent original overwrite.
Word toolbar presentation is unchanged. Unsupported Office native share/print
and object-layer operations are disabled rather than redirected to Save.
Office conversion saves current edits first. Dispatcher/history tests and six
phone/tablet editor-shell cases pass; PDF binary persistence tests also pass.

## Phase 6 — Excel

Formula/Format/Insert/Edit use the shared green shell. Added intersection-based
unmerge, reversible B/I/U/strike toggles, independent range style preservation,
and validated size/color input instead of fixed values. Range transforms reuse
styles by source index. Existing virtualized grid, sheet lifecycle, formulas,
dependency/cycle detection, freeze panes and structural edits are retained.
Fixture tests cover save/reopen, unrelated parts, style preservation, unmerge
and style reuse. Freeze metadata is persisted; full frozen-pane rendering and
full Excel layout parity remain limitations of the existing grid.

## Phase 7 — PowerPoint

Slides follow presentation relationship order. Added native duplicate/add,
reorder and confirmed deck removal; removed slides retain package parts to
preserve inbound notes/hyperlinks. Notes-bearing duplication is explicitly
unsupported. Background, selected-shape borders/layer order and text styles
persist in DrawingML. Editing an empty placeholder creates its text run and
does not overwrite another shape. Controllers resynchronize after undo/redo.
The 14-shape catalog inserts native objects, with lightweight code-drawn
geometry and selection previews (no generated images). This remains a limited
presentation preview, not full animation/layout rendering.

## Phase 8 — PDF

PDF selection uses a drag rectangle mapped through page rotation/crop bounds.
Insert/markup/signature actions use the current page and selected region; the
deterministic fallback is retained for model-only callers. Page changes clear
off-screen annotation selection. Compose rotates, inserts, removes and reorders
pages through byte-producing undoable operations. Destructive apply/flatten/
delete require confirmation. Password retry keeps secrets in memory, and the
viewer receives the same password as the mutation adapter. Search/zoom no
longer unnecessarily rebuild the PDF. Coordinate, page-operation, annotation,
redaction and encrypted-edit reopen tests cover these paths. Native viewer,
printer and platform interactions still require device validation.

## Phase 9 — Responsive/accessibility/localization

Added EN/VI translations for tool options, editor dialogs, sheet management and
OCR/scan controls. Large-text layouts grow template cards, wrap narrow headers
and make the landscape navigation rail scrollable. Cells expose address and
selection semantics with minimum 48dp scaled row targets. File selection has
an explicit selected state. Editor controls pass labeled-action and Android
tap-target checks. Twelve actual-route locale/theme/viewport combinations at
1.6x text, three template category sizes at 2x text, and six editor-shell cases
pass. This is a layout/semantics matrix, not a new PNG golden comparison.

## Phase 10 — Regression validation and acceptance status

Added real spreadsheet/slide widget regressions and disk-backed Excel/PPT
edit → undo/redo → save → reopen flows, asserting source bytes are unchanged.
PDF save/reopen, encrypted edits, redaction, page operations and placement are
covered by the existing engine tests. Final review also corrected Save As to
serialize current edits into a separate file without first saving the original;
deletion now cancels recovery writes, blocks competing commands, and exits
without offering to save a deleted document. Numeric PDF dialog controllers
survive reverse transitions. PDF insertion requires a selected page region and
explains that requirement in EN/VI. The busy header has a regression test.

Verification on 2026-10-15: `flutter analyze` is clean and `git diff --check`
passes. The full automated suite passes (122 tests). Package/license inventory
now records the directly used Apache-2.0 `pdf_cos` dependency. No new raster
assets, credentials, or user documents were added.

Acceptance remains partial, rather than claiming every plan exit criterion:

- Android debug build was attempted, stalled in Gradle, and was canceled;
  there is no validated fresh APK from this pass. Android SDK licenses are
  partly unaccepted. No mobile device was connected; available emulators were
  not exercised. iOS hardware/CI is unavailable in this Windows environment.
- System picker, keyboard, printer, share, camera and permission-denied flows
  still require native-device validation. There is no complete integration-test
  harness for all requested end-to-end workflows.
- Save As and dirty-document deletion fixes were reviewed; engine source-byte
  preservation and busy controls are tested, but the complete UI persistence/
  recovery/deletion lifecycle is not covered end-to-end.
- Layout/semantics tests run across locales, themes and sizes. PNG comparison
  and unchanged Word visual snapshots have not been validated in this pass.
- Existing tests cover malformed inputs, traversal, passwords and retained
  atomic-write backup recovery. Comprehensive ZIP-bomb and permission-denied
  injection coverage remains outstanding.
- Earlier phase limitations above (including external-file grants, full frozen
  panes, full presentation rendering and full-fidelity conversions) remain.

The implementation and automated-validation commits are ready for native-device
acceptance; phase 10 is not a claim of completed platform certification.


## October 20 refinement ? phases 1?9

The separate `plans/2026-10-20-ui-ux-refinement` plan is implemented with one commit per phase. This section supersedes earlier automated counts, not the retained platform limitations above.

Shared editor chrome, in-editor rounded icons, adaptive layouts, reduced motion, Excel range/current-value controls, PowerPoint shape/background/selection flows, PDF state/validation/confirmations, and creation/tool flow fixes are delivered. The launcher icon is explicitly unchanged. A separate refactor commit splits oversized handwritten Dart files; every handwritten Dart source/test file is <=1,000 lines (largest source 966), with generated localization and Drift files excluded.

Final verification on Windows with Flutter 3.35.1 / Dart 3.9.0:
- `flutter analyze`: no issues.
- `flutter test`: 473 passed, 22 existing skips, zero failures.
- Android 16 API 36 emulator integration: one synthetic sandbox/import/copy/edit/save/reopen/output journey passed in the isolated acceptance app.
- Final Word Draw/Review accessibility and mode tests: seven passed.
- No PNG baseline regeneration; no Android/iOS launcher changes.

Physical Android profile timings, iOS/macOS, system picker/print/share/camera interaction and native PDF/WebView visual acceptance remain pending. The emulator integration test is storage/engine evidence, not full native UI certification. See `plans/2026-10-20-ui-ux-refinement/reports/acceptance.md` and `reports/flow-matrix.md` for requirement coverage and limitations.

### PDF loading crash follow-up

The PDF status used `ValueListenableBuilder`, which read `PdfViewerController.value` before the native viewer attached, causing a null-check exception. It now uses `ListenableBuilder` and retains the readiness check before reading zoom. A real Android viewer regression reproduced the exception before the fix and passed afterward, covering initial loading, revision reload, page/zoom status, and removal. This adds lifecycle coverage beyond the earlier storage/engine journey.

Verification: `flutter analyze` clean; 21 PDF unit/widget tests passed; `integration_test/pdf_viewer_lifecycle_test.dart` passed on emulator-5554 using the isolated acceptance app. Launcher icons remain unchanged.

### Test-report follow-up (working tree, not committed)

Reviewed all notes and four screenshots in `Test app document (1).docx`.

- Localized the Word selection menu and PDF drawing/signature-history/capability dialogs. The previously inert Format selection-menu button now performs Select all.
- PDF ink preview uses the selected color and thickness. Added direct dragging and tap-to-erase for inserted annotations, with undo and search reconnection after local viewer reloads. Erase item removes an annotation; it does not erase underlying page content.
- PowerPoint visual parsing is cached by package identity, revision, and slide, with a bounded cache. Excel measures row offsets lazily rather than eagerly scanning up to 1,048,576 rows on opening a sparse sheet.
- Device file entry points explain how to cancel the system picker and return.
- All four Settings actions pass a test through the actual app router; links are mocked in that test, including browser-launch failure. Support and licenses also passed Android test assertions. The reported Settings crashes have not been reproduced, so no speculative Settings production changes were made. External browser verification was blocked by automatic approval review.

The startup screenshot contains debugger pauses and a PDFium debug warning, not an app exception trace. Real-device performance and the reported Settings crash remain subject to runtime evidence. No launcher assets changed.

Verification for this follow-up: `flutter analyze` reports no issues; the full `flutter test` suite passes with 478 tests and 22 existing skips. Handwritten Dart files remain at or below 1,000 lines.

The extended Android PDF lifecycle regression also passed: initial loading, direct-edit reload, successful text search afterward, another document reload, and closing the viewer. The isolated PDF acceptance app was removed successfully by test cleanup.
