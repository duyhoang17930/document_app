# Phase 8 — Complete usage flows

Status: implemented; native platform journeys pending. Priority: P1. Estimate: 16–24h. Depends on: phases 3–7.
Requirements: UX-04, UX-05, UX-07, UX-08.

## Files

Modify under `D:/Flutter/document_app/lib/src/screens/`:
- `file_picker_page.dart`, `file_actions.dart`, `templates_page.dart`
- `tool_input_page.dart`, `conversion_result_page.dart`, `tool_output_preview_page.dart`
- `scan_ocr_page.dart`, `scan_crop_page.dart`, `scan_review_page.dart`
- `non_word_document_editor_page.dart`, `word_editor_persistence.dart`,
  `word_editor_recovery.dart` only for reproduced flow defects.

Modify `D:/Flutter/document_app/lib/src/l10n/app_en.arb` and `app_vi.arb`.
Create:
- `D:/Flutter/document_app/integration_test/document_journeys_test.dart`
- `D:/Flutter/document_app/plans/2026-10-20-ui-ux-refinement/reports/flow-matrix.md`

Delete: none.

## Steps

1. Trace all seven [required journeys](../../requirement/ui-ux-refinement-2026-10-20.md);
   mark working/missing/platform-dependent/unsupported states.
2. Standardize loading, empty, selection-required, permission, retry/error and
   success feedback. Keep system picker/print/share native.
3. Preserve search/filter/scroll context after opening/canceling/returning.
4. Specify tool input cardinality/types, options, output/name/location and
   cancellation. Block duplicate submission; retain recoverable inputs on failure.
5. If cancellation is unsafe/unsupported, communicate that; never report success
   until output validation finishes.
6. Test dirty exit Save/Discard/Cancel, save failures, Save As source preservation
   and interrupted-session restore/discard.
7. Result actions open/share/print the produced bytes and state conversion limits.
8. Exercise scan permission/cancel/crop/review/output on native devices or mark pending.

## Acceptance

- [x] Every journey has fixtures, expected destinations and recovery cases.
- [x] No dead-end enabled actions or lost recoverable input.
- [x] Save failure leaves editor open with accurate dirty state.
- [x] Outputs exist in library and reopen correctly.
- [x] Integration/widget/service checks and analyzer pass.

## Risks, safety and next step

UI success is not proof of persistence; assert bytes/reopened content.
Keep atomic writes, imported originals and secrets safe. No implicit cloud or
fidelity-engine expansion. Next: phase 9 validates accumulated evidence.

## Evidence

Analyzer clean; 15 connected flow, template navigation, tool conversion/cancellation, output, recovery and contract tests passed. See reports/flow-matrix.md for all seven journeys. Added integration_test/document_journeys_test.dart for synthetic native sandbox/source-copy/edit/reopen/output verification; native execution is recorded in phase 9. System scanner/picker/print acceptance is not claimed from widget checks.
