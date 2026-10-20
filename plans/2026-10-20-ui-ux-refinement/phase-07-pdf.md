# Phase 7 — PDF feature detail

Status: implemented; native viewer/print validation pending. Priority: P1. Estimate: 16–24h. Depends on: phase 2.
Requirements: UX-04, UX-05, UX-06, UX-07.
Reference: Word presentation plus current PDF capabilities; no direct PDF image.

## Files

Modify under `D:/Flutter/document_app/`:
- `lib/src/screens/document_editor_pdf.dart`, `pdf_password_dialog.dart`
- `lib/src/editing/editor_action.dart`
- `lib/src/l10n/app_en.arb`, `app_vi.arb`
- `test/engine_pdf/pdf_placement_test.dart`,
  `pdf_markup_and_controller_test.dart`, `pdf_engine_test.dart`

Create `D:/Flutter/document_app/test/widgets/pdf_workflow_test.dart`.
Delete: none.

## Steps

1. Apply shared header/mode/ribbon/menu with red accent and supported PDF modes.
2. Show page/count/zoom/region selection. Explain placement prerequisites and
   clear off-page selection when changing pages.
3. Refine markup color/thickness/text and signature create/select/move/resize
   flows using supported engine behavior.
4. Make search/navigation discoverable without reloading viewer on toolbar updates.
5. Confirm destructive apply/flatten/delete/page actions and retain undo where
   supported. Warnings must describe real output behavior.
6. Verify encrypted retry/cancel, rotated/cropped placement, save/reopen and
   print/share of the correct current output.

## Acceptance

- [x] Open → region/page selection → annotate/sign → undo/redo → save/reopen works.
- [x] Placement is correct across zoom/rotation/crop changes.
- [x] Search/modes preserve viewer position; password retry remains usable.
- [x] Placement/encryption/page-operation tests and analyzer pass.

## Risks, safety and next step

Never call a black overlay redaction; retain content-removal tests.
Passwords/signatures stay out of logs. Native PDF rendering/printing requires
device checks. Next: phase 8 results/exit flows and phase 9 acceptance.

## Evidence

Analyzer clean. 25 PDF engine/header checks passed, plus 3 PDF workflow tests after correcting the test's Color-vs-MaterialColor equality assertion to compare ARGB values.
Tool color/thickness show current values and do not dirty bytes. Resize uses selected dimensions; pair validation rejects non-finite/out-of-range input and keeps dialogs open. Destructive actions describe actual removal/flattening and session undo. Search navigation and page reordering have distinct localized labels. Page/count/zoom/region/search status updates without changing the viewer source revision for toolbar-only changes.
Native pdfrx search/rendering, keyboard and print/share remain device checks; engine placement, rotated/cropped coordinates, encryption, redaction and binary persistence are automated evidence, not a substitute for native visual acceptance.
