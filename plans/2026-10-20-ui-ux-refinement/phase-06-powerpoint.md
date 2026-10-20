# Phase 6 — PowerPoint feature detail

Status: implemented; native keyboard/camera validation pending. Priority: P1. Estimate: 16–24h. Depends on: phase 2.
Requirements: UX-04, UX-05, UX-06, UX-07.
References: `powerpoint_ui.jpg`–`powerpoint_ui4.jpg`, `menu_powerpoint.jpg`,
`insert_shape.jpg`.

## Files

Modify under `D:/Flutter/document_app/`:
- `lib/src/screens/document_editor_presentation.dart`
- `lib/src/editing/editor_action.dart`
- `lib/src/l10n/app_en.arb`, `app_vi.arb`
- `test/nonword_ui_regressions_test.dart`
- `test/engine_pptx/presentation_lifecycle_test.dart`, `presentation_document_test.dart`

Create `D:/Flutter/document_app/test/widgets/presentation_workflow_test.dart`.
Delete: none.

## Steps

1. Map Edit/Insert/Format into shared header, grouped ribbon and menu.
2. Make current slide/count/object clear and preserve selection across modes.
3. Refine text/shape controls with current values, validation and empty-selection
   guidance; make keyboard-visible editing usable.
4. Replace background text prompt with shared color picker; expose supported
   border/layer/style state and explain unavailable media/object actions.
5. Refine add/duplicate/reorder/delete slides with correct selection/history;
   explain unsupported notes-bearing duplication.
6. Verify text/shape/layer/slide operations with undo/redo and save/reopen,
   preserving unrelated package parts and notes relationships.

## Acceptance

- [x] Add slide → add/edit shape/text → style/layer → reorder → save/reopen works.
- [x] Undo/redo resynchronizes selection and text controllers.
- [x] Canceled duplicate/delete does not alter document/history.
- [x] Lifecycle/preservation/widget tests and analyzer pass.

## Risks, safety and next step

Do not imply full PPT rendering/animations from toolbar polish. Mutations stay
in typed commands and original parts remain preserved. Next: phase 8 creation,
templates/export flows and phase 9 devices.

## Evidence and corrections

Analyzer clean; 14 PPT/non-Word tests passed, followed by 11 PPT tests including a connected duplicate -> Format/Edit -> undo/redo regression after review caught stale parent slide selection.
The shared shape picker is localized, scrollable and tested at 320dp/2x EN/VI; both insertion entry points use the selected slide. Background uses the validated shared color picker with current color. Selected styles and model-based layer boundaries are exposed; inherited read-only objects cannot be edited.
Existing engine duplicates notes and relationships; the plan's presumed notes limitation was outdated, so no artificial restriction was added. Existing lifecycle/preservation tests cover slide/text/shape/layer/background reopen.
