# Phase 5 — Excel feature detail

Status: implemented; native keyboard checks pending. Priority: P1. Estimate: 12–20h. Depends on: phase 2.
Requirements: UX-04, UX-05, UX-06, UX-07.
References: `excel_ui.jpg`–`excel_ui9.jpg`, `menu_excel.jpg`.

## Files

Modify under `D:/Flutter/document_app/`:
- `lib/src/screens/document_editor_spreadsheet.dart`,
  `spreadsheet_formula_dialog.dart`, `spreadsheet_pdf_options.dart`
- `lib/src/editing/editor_action.dart`
- `lib/src/l10n/app_en.arb`, `app_vi.arb`
- `test/nonword_ui_regressions_test.dart`
- `test/engine_xlsx/spreadsheet_editing_session_test.dart`,
  `spreadsheet_feature_test.dart`

Create `D:/Flutter/document_app/test/widgets/excel_workflow_test.dart`.
Delete: none. Engine changes need a demonstrated functional gap.

## Steps

1. Inspect remaining references and map Formula/Format/Insert/Edit to supported
   commands; reuse common Word-style widgets.
2. Show current cell/range and formula/value, preserving caret. Add explicit
   commit/cancel, formula validation and useful errors.
3. Show selected/mixed formatting and current field values. Use validated
   font-size/color/number controls instead of fixed one-shot changes.
4. Explain prerequisites for merge/unmerge, structure, sort and formulas.
   Ensure action availability follows current selection/capability.
5. Refine sheet lifecycle and context after structure edits/undo/keyboard exit.
   Evaluate Edit versus current Formula default using first-edit journey;
   preserve explicit user mode choice during a session.
6. Verify formula/format/sheet edits through save/reopen; export options must
   affect actual output and preserve unrelated package parts.

## Acceptance

- [x] Cell → formula → range format → undo/redo → save/reopen works.
- [x] Cancel leaves cell/history unchanged; invalid input stays recoverable.
- [x] Selected formatting follows range and undo; sheets retain valid selection.
- [x] Preservation/widget tests and analyzer pass.

## Risks, safety and next step

Frozen-pane metadata is not full frozen-pane rendering; keep limitation clear.
Preserve grid virtualization and existing formula semantics. No cell content in
logs. Next: phase 8 journeys and phase 9 device validation.

## Evidence

Analyzer clean. 28 spreadsheet/motion/regression tests passed, plus 3 Excel workflow tests after adding the connected editor range/mixed/apply/undo/cancel regression.
Current values and recoverable validation replace fixed numeric/color prompts. Range styles include unstored cells without expanding large ranges and are cached by package/revision/sheet/selection. Mixed bold/italic/underline/strike and wrap apply uniformly; wrap can be removed.
Edit is the default first-use mode; explicit initial/session modes remain honored. Existing formula session, sheet lifecycle and export tests retain preservation coverage. Raw column character units are used in dialogs rather than clamped canvas widths. Large-file physical-device timing remains unmeasured.
