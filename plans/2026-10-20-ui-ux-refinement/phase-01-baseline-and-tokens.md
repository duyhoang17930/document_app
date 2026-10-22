# Phase 1 — Baseline and design tokens

Status: implemented; manual visual comparison pending. Priority: P1. Estimate: 8–12h. Dependencies: none.
Requirements: UX-01, UX-03, UX-05, UX-08.
Context: [reference audit](./research/reference-analysis.md), [plan](./plan.md).

## Files

Modify under `D:/Flutter/document_app/`:
- `lib/design_system/src/theme/app_theme.dart`
- `lib/design_system/src/theme/office_app_colors.dart`
- `lib/design_system/src/theme/document_colors.dart`
- `docs/design-guidelines.md`

Create under `D:/Flutter/document_app/plans/2026-10-20-ui-ux-refinement/reports/`:
- `baseline.md`
- `action-inventory.md`

Delete: none.

## Steps

1. Record SDK, worktree, runnable targets, analyzer and current test results.
   Separate baseline failures from introduced failures.
2. Review remaining image variants. Map filename → state → reusable pattern →
   app screen → unsupported/deferred behavior.
3. Inventory visible actions: stable ID, prerequisite/selection, handler,
   enabled/selected/mixed/value states, undo, persistence, result and error.
4. Inspect actual phone/tablet screens and record differences from reference
   hierarchy; do not infer runtime defects solely from screenshots.
5. Reconcile CSS targets with existing theme. Add missing spacing/radius,
   editor typography, semantic surfaces and icon roles.
6. Document contrast, touch targets and responsive growth. Reuse packages.

## Acceptance

- [x] UX requirements and visible actions mapped to concrete phases.
- [x] One token contract distinguishes rounded app cards from compact editor UI.
- [x] Baseline and reference coverage recorded honestly.
- [x] Design-system tests and analyzer run with recorded outcomes.

Evidence: [baseline](reports/baseline.md), [action inventory](reports/action-inventory.md).
31 relevant tests pass; analyzer clean. Nine initial full-suite Word UI failures
are recorded separately. Native phone/tablet visual comparison remains pending;
APK build/install and widget layout checks do not substitute for that evidence.

## Risks, safety and next step

Image measurements are approximate; label them accordingly.
No personal documents or secrets in fixtures/logs. No engine changes for theme
work. Re-estimate genuine capability gaps before enlarging feature scope.
Next: phase 2 toolbar and phase 3 layouts consume this contract.
