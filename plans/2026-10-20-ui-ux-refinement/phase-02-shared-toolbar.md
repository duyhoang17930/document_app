# Phase 2 — Shared Word-style toolbar

Status: implemented; native continuity validation pending. Priority: P1. Estimate: 16–24h. Depends on: phase 1.
Requirements: UX-01, UX-03, UX-05, UX-06, UX-07, UX-08.

## Architecture and files

Shared view data: stable action ID, label, icon, group, enabled reason,
selected/mixed state, displayed value and callback. Keep Word callbacks and
typed non-Word action adapters; do not merge engines or dispatch by labels.

Modify under `D:/Flutter/document_app/`:
- `lib/src/screens/word_editor_ui.dart`, `document_editor_page.dart`,
  `non_word_document_editor_page.dart`, `document_editor_menu.dart`
- `lib/src/editing/editor_shell.dart`, `editor_action.dart`,
  `editor_command_dispatcher.dart`
- `test/editor_shell_test.dart`, `test/widgets/word_editor_ui_test.dart`

Create focused files under
`D:/Flutter/document_app/lib/design_system/src/widgets/editor/`:
`editor_header.dart`, `editor_mode_picker.dart`, `editor_action_button.dart`,
`editor_action_group.dart`, `editor_ribbon.dart`, `editor_menu_row.dart`,
`editor_color_picker.dart`.
Create `D:/Flutter/document_app/test/widgets/editor_toolbar_parity_test.dart`.
Delete: none; retire duplicate private helpers only after adapters migrate.

## Steps

1. Record Word action order/states, including Edit's compact two-row controls.
2. Extract shared presentation widgets and migrate Word without changing
   WebView, selection, history or save ownership.
3. Adapt non-Word header/ribbon to Done/Back, Undo, Redo, mode, Fit/View, More.
   Save/Save As remain available in More; Done keeps the dirty-exit guard.
4. At narrow widths move Fit/View to More; allow common expanded layout
   if localized text plus 48dp targets cannot fit. Keep filename/status visible.
5. Group formatting controls; use labeled strips for other modes. Grow for
   text scale and scroll action strips independently of document canvases.
6. Unify menu placement, selection indicators, disabled reasons and validated
   color/value pickers. Match dark mode and keyboard insets.
7. Replace broad `_supports` results with real capability/selection checks.
   Return meaningful applied/canceled/unsupported/failed outcomes from dispatch;
   cancellation must not mark dirty or add history.
8. Test busy/disabled/undo boundaries and engine/controller survival on mode changes.

## Acceptance

- [x] Four editors share presentation primitives and common action positions.
- [x] No unsupported or canceled operation reports applied.
- [x] Mode changes preserve selection, scroll and history.
- [x] Word/non-Word action tests, parity layouts and analyzer pass.

## Risks, safety and next step

Correct Word's small hitboxes/hidden title rather than copy them.
Keep save/recovery and engine lifecycle outside widgets. Verify Save As and
source preservation after adapters change. Next: phases 4–7 refine interaction.

## Implementation evidence

Shared header/mode/action/group/ribbon/menu/color primitives are in the design
system. Word header and formatting/insert/review actions consume them; typed
non-Word adapters preserve engine ownership. Filename/status is visible, mode
controls expand at large text, and all common buttons have 48dp targets. Word
View is reachable from More and opens real page navigation (replacing the old
success-only toast). Save/Save As remain in More.

Dispatch is serialized; applied requires history/byte change or an explicit
non-mutating operation. Canceled spreadsheet prompts do not commit drafts;
signature-name cancellation no longer inserts an image. Unmerge uses overlap.
Full selected/mixed/value adapters are completed by phases 5?7.

Validation: analyzer clean; 29 targeted shell/parity/non-Word/Word UI, selection
and persistence tests passed. The original locale test failures used Vietnamese
finders in English hosts; tests now match the host and stable Done key. Full
suite integration and native viewer continuity remain phase 9 gates.
