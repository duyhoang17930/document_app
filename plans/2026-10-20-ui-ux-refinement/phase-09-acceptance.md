# Phase 9 — Acceptance and device validation

Status: automated acceptance implemented; physical-device/iOS gates pending. Priority: P1. Estimate: 16–24h. Depends on: phases 1–8.
Requirements: UX-01 through UX-08.

## Files

Modify under `D:/Flutter/document_app/`:
- `docs/ui-phase-progress.md`
- `test/responsive_routes_test.dart`
- `test/goldens/shell_golden_test.dart` only to extend existing layout checks;
  do not automatically regenerate PNG baselines.
- `plans/2026-10-20-ui-ux-refinement/plan.md`

Create `D:/Flutter/document_app/plans/2026-10-20-ui-ux-refinement/reports/acceptance.md`.
Delete: none.

## Matrix

| Dimension | Coverage |
|---|---|
| Width/orientation | 320/390/600/1024dp; portrait/landscape |
| Theme/language | Light/dark × EN/VI |
| Text/input | 1x/1.6x/2x; keyboard open/closed; focus traversal |
| Motion | Normal/reduced; rapid navigation; transition cancellation |
| State | No selection, selected/mixed, dirty, saved, busy, error |
| Files | DOCX/XLSX/PPTX/PDF; malformed/encrypted where applicable |
| Native | Physical Android; iOS device/macOS CI availability |

Use shared-widget cross-product checks and representative pairwise route
coverage instead of redundant full end-to-end combinations.

## Steps

1. Run analyzer, affected checks and full automated suite after integration;
   record date, SDK, commands and failures.
2. Compare actual layouts with reference hierarchy and toolbar contract;
   explain intentional accessibility differences.
3. Check labels, selected/disabled semantics, 48dp targets, contrast and large text.
4. Verify Word editing/drawing/review/save/export; OOXML preservation;
   PDF placement/encryption; recovery and Save As.
5. Exercise device keyboard, back gestures, picker, print/share and scanner
   permission/cancel. Mark unavailable platforms pending.
6. Record profile-mode UI/raster timings for mode switches, scrolling, sheets
   and routes against phase 4 target.
7. Map UX-01…UX-08 and action-inventory rows to evidence; fix in-scope failures
   and rerun affected checks.

## Acceptance

- [x] Every requirement has test/manual evidence and a result.
- [x] Four toolbars follow the common visual/interaction contract.
- [x] Core journeys, source integrity and save/reopen pass.
- [x] No critical clipping, interaction dead end or data-loss regression.
- [x] Device/engine limitations remain explicit in completion status.

## Risks, safety and handoff

Historical tests and desktop checks cannot certify native WebView, permission
or print flows. Do not claim iOS device acceptance from Windows.
No personal files/secrets in recordings. Hand off changes plus acceptance
report; store submission is outside this plan.

## Evidence

See reports/acceptance.md for final commands, results, requirement mapping,
platform limits and the user-requested file split. PNG baselines were not
regenerated. Launcher assets remain unchanged. Physical profile-mode p95,
iOS and native picker/camera/print interaction are explicitly pending;
they cannot be certified by widget tests or an Android emulator storage test.
