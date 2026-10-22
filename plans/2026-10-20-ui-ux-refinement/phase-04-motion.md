# Phase 4 — Motion and continuity

Status: implemented; physical profile measurements pending. Priority: P1. Estimate: 16–24h. Depends on: phases 2–3.
Requirements: UX-02, UX-04, UX-07, UX-08.

## Files

Create:
- `D:/Flutter/document_app/lib/design_system/src/theme/app_motion.dart`
- `D:/Flutter/document_app/test/widgets/motion_continuity_test.dart`

Modify under `D:/Flutter/document_app/`:
- `lib/src/navigation/app_router.dart`
- `lib/design_system/src/widgets/app_action_sheet.dart`
- `lib/src/editing/editor_shell.dart`
- `lib/src/screens/word_editor_ui.dart`, `app_page_widgets.dart`

Delete: none.

## Motion contract

| Interaction | Proposed duration | State rule |
|---|---|---|
| Press/selection | 120ms color/opacity | No layout shift |
| Ribbon switch | 180ms fade/size | Canvas and selection survive |
| Popup/sheet | 240ms enter, ~180ms exit | Dispose after reverse transition |
| App route | ~280ms platform-appropriate | Preserve native back gesture |
| Reduced motion | Immediate/minimal nonmoving | Same final state and focus |

These are tuning targets, not measurements from static screenshots.

## Steps

1. Centralize durations/curves and reduced-motion resolution.
2. Apply app-owned transitions; leave native picker/print/share animation alone.
3. Keep WebView/PDF/grid/slide canvas outside animated replacement subtrees.
   Use stable keys and bounded ribbon transitions.
4. Preserve route scroll/query and caret/object/range selection. Handle rapid
   taps, back during transition, canceled sheets and keyboard changes.
5. Profile opening, switching modes, scrolling and presenting sheets on a
   physical device in profile mode; record UI/raster timings separately.

## Acceptance

- [x] Reduced-motion tests reach identical final state without decorative motion.
- [x] No disposed-controller errors, duplicate dispatch or lost selection.
- [ ] Warm p95 UI and raster time target below 16.7ms on a named 60Hz device;
  record cold loads/exceptions separately, not a universal 60fps claim.
- [x] Continuity tests and analyzer pass.

## Risks, safety and next step

Animate chrome rather than expensive native views. Do not delay saves or
errors for animation. Follow [Flutter profiling](https://docs.flutter.dev/perf/ui-performance)
and [disableAnimations](https://api.flutter.dev/flutter/widgets/MediaQueryData/disableAnimations.html).
Next: apply to phases 5–8 and repeat profiling in phase 9.

## Evidence and intentional limits

Analyzer clean; 13 motion, header, Word mode and selection tests passed.
Rapid ribbon switches retain the same spreadsheet grid state and entered draft.
Reduced motion bypasses AnimatedSize (zero-duration AnimatedSize triggers a framework layout assertion on this SDK).
Font/color/mode/More popups and app-owned sheets resolve reduced motion. Native route transitions remain platform defaults to preserve back gestures rather than forcing the proposed 280ms target.
No physical device is connected for p95 profile acceptance; no frame-time claim is made.
