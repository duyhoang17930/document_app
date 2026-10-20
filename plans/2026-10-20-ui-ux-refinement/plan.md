---
title: "UI polish, Word-style toolbars, and complete usage flows"
description: "Apply anh Trường's feedback through visual tokens, smooth motion, consistent toolbars and verified feature workflows."
status: in-progress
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

Phase 1 tokens, baseline and action/reference inventories are implemented.
See [baseline evidence](reports/baseline.md) for tests and remaining manual
visual validation. Phases 2–9 remain pending.

## Design and evidence

- [Reference analysis and Flutter mapping](./research/reference-analysis.md).
- [CSS design specification](../../requirement/ui-reference-tokens.css).
- Word uses a 56dp header and 72dp Insert/Draw/Review strips; non-Word
  uses a 112dp compact header and 78dp generic ribbon.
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
- PDF design, dark mode and motion are extrapolated, not directly observed.
- Palette/radii are initial targets, not exact pixel sampling.
- Launcher icon is explicitly excluded. Icon refinement targets in-editor controls.
- Device availability and iOS CI access affect final acceptance.
