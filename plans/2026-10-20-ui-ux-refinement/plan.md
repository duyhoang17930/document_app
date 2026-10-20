---
title: "UI polish, Word-style toolbars, and complete usage flows"
description: "Apply anh Trường's feedback through visual tokens, smooth motion, consistent toolbars and verified feature workflows."
status: implemented
priority: P1
effort: 136-204h
branch: main
tags: [refactor, frontend, mobile, accessibility, testing]
created: 2026-10-20
---

# UI/UX refinement implementation plan

## Scope and baseline

Implement the [updated requirements](../../requirement/ui-ux-refinement-2026-10-20.md).
This continues the October 14 work; it does not rebuild the app.
The older plan and `docs/ui-phase-progress.md` remain historical records.
Their test counts are not fresh validation.

Phases 1?9 implementation is delivered, with a separate commit per phase.
The additional requested split keeps every handwritten Dart file under 1,000 lines.
Generated localization/Drift outputs remain generator-owned.
Launcher icons are unchanged: icon work targets controls inside the editors.
See [acceptance evidence](reports/acceptance.md) for final automated/native results
and the remaining physical-device profiling, OS integration and iOS checks.

## Design and evidence

- [Reference analysis and Flutter mapping](./research/reference-analysis.md).
- [CSS design specification](../../requirement/ui-reference-tokens.css).
- All editors share a 56dp action row plus a scalable filename/status row.
  Large text gets a separate mode row. Ribbons have a 72dp minimum and grow
  to retain 48dp controls instead of clipping or shrinking labels.
- Extract common presentation primitives from Word and adapt existing typed
  non-Word actions. Preserve engine, session and persistence ownership.
- Correct small hitboxes, hidden filename and hardcoded colors in common
  presentation rather than duplicating those Word implementation details.

## Phases

| # | Phase | Depends on | Estimate | Exit gate |
|---|---|---|---|---|
| 1 | [Baseline and design tokens](./phase-01-baseline-and-tokens.md) | — | 8–12h | Baseline, reference/action inventory, token contract |
| 2 | [Shared Word-style toolbar](./phase-02-shared-toolbar.md) | 1 | 16–24h | Four-editor parity and command contracts |
| 3 | [Layouts and rounded icons](./phase-03-layouts-and-icons.md) | 1 | 20–28h | Main screens and icons consistent |
| 4 | [Motion and continuity](./phase-04-motion.md) | 2, 3 | 16–24h | Reduced motion and preserved state |
| 5 | [Excel feature detail](./phase-05-excel.md) | 2 | 12–20h | Formula/format/sheet save/reopen |
| 6 | [PowerPoint feature detail](./phase-06-powerpoint.md) | 2 | 16–24h | Slide/object save/reopen |
| 7 | [PDF feature detail](./phase-07-pdf.md) | 2 | 16–24h | Placement/signature/page flows |
| 8 | [Complete usage flows](./phase-08-usage-flows.md) | 3–7 | 16–24h | Import/create/edit/tool/recovery journeys |
| 9 | [Acceptance and devices](./phase-09-acceptance.md) | 1–8 | 16–24h | Automated and native evidence |

Total: 136–204 engineering hours (~17–26 eight-hour days for one engineer).
Includes implementation and relevant tests; excludes major engine rewrites,
cloud integrations, store submission and device/CI wait. Re-estimate after
phase 1 if capability completion requires new engine support.
Suggested order: 1 → 2 → 3 → 4 → 5 → 6 → 7 → 8 → 9.

## Delivery rules

Each phase is a reviewable change with `flutter analyze`, relevant behavior
tests and progress evidence. Track UX-01…UX-08 to exit gates.
Preserve typed history, atomic writes, OOXML parts, Word WebView selection,
PDF coordinates, EN/VI, dark mode, safe areas and accessibility.
No generated raster art is required. Preserve the existing screenshot-test
policy; use layout/semantics checks and manual visual comparison without
automatically overwriting PNG baselines.

## Assumptions and open choices

- Current Word is the toolbar anchor; screenshots refine hierarchy.
- PDF canvas, dark mode and motion extend limited PDF editor reference evidence.
- Palette/radii are initial targets, not exact pixel sampling.
- Launcher icon is explicitly excluded. Icon refinement targets in-editor controls.
- Device availability and iOS CI access affect final acceptance.

## Delivery commits

| Phase | Commit | Result |
|---|---|---|
| 1 | 813a4a4 | Baseline, tokens and action/reference audit |
| 2 | 0d46e50 | Shared toolbar, dispatch and cancellation contracts |
| 3 | 5f37d0f | Adaptive layouts and rounded editor icons; launcher excluded |
| 4 | b2c1c47 | Reduced motion and canvas continuity |
| 5 | 117454f | Excel range state and validated current-value controls |
| 6 | c168418 | PowerPoint picker, background and selection/history |
| 7 | e82f135 | PDF status, validation and destructive-action guidance |
| 8 | b0c132d | Named creation, retained tool selection and journey tests |
| Additional request | 37b1796 | Split handwritten files exceeding 1,000 lines |
| 9 | This acceptance commit | Final accessibility fixes, verification and evidence |

Physical device timing and unavailable platform checks are pending acceptance
work, not claimed as passed. Existing engine/rendering limits remain explicit.
