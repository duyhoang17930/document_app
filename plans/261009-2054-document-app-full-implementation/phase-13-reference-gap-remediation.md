# Phase 13 — Reference Gap Remediation

## Context

- [Reference image gap audit](./reports/reference-image-gap-audit.md)
- [Requirements](../../requirement/files/02-tinh-nang.md)
- [Design guidelines](../../docs/design-guidelines.md)
- [Development rules](../../docs/development-rules.md)

## Overview

- Priority: P0 first, then P1.
- Status: Planned.
- Goal: replace simplified demo screens with the information architecture and
  functional local flows shown in all reference image groups.
- Constraint: remain offline-only; do not add backend/cloud/payment work.

## Implementation phases

### 13A — Library and Home/File parity

Implement HOME-01..10 and FILE-04..06: persistent metadata, search, tabs,
filter sheet, list/grid, thumbnails, empty state, multi-select, overflow file
actions, time grouping, app-folder summary, sorting, rename/duplicate/delete/
info/share, last-opened tracking, and atomic writes.

### 13B — Tool Hub and local result flows

Implement TOOL-01..04 and local portions of TOOL-07..14: grouped catalog and
chips, supported-type file selection, image/PDF conversion, merge, split,
lock/unlock capability adapters, progress/result screen, stable output names,
print/share routing, and explicit unsupported states.

### 13C — Template catalog parity

Implement TPL-01..04 and offline TPL-05..07: Docs/Sheets/Slides chips,
Business/Education/Event sections, original bundled templates with thumbnails,
More/search screens, and FAB Select Template with Most Used/Blank Document.

### 13D — Shared editor chrome and persistence safety

Implement EDT-01..08: real mode dropdown, editor menu, export/share routing,
page navigation, preview/edit state, command history adapters, debounced draft
journal, recovery prompt, capability-driven toolbars, and atomic save.

### 13E — PDF and scanner workflows

Implement PDF-01..08, TOOL-08/09/11, and SCAN-01/02/03/05 only after capability
spikes and round-trip tests: annotation/sign/draw/insert modes, thumbnails and
page management, password prompt, scanner review, and permission states.

### 13F — Rich Office editors

Implement WORD-01..08, XLS-01..08, and PPT-01..05 in separate checkpoints.
Every mutation requires fixture, reopen, unsupported-part preservation, and
undo/redo tests.

### 13G — Settings, accessibility, and release validation

Implement SET-01..06, grouped settings/support screens, localization
completeness, phone/tablet layouts, golden tests, and Android/iOS validation.

## Success criteria

- Every visible reference interaction is functional locally or clearly disabled
  with a capability explanation.
- No enabled `onTap`/`onPressed` placeholder remains.
- P0 acceptance tests for HOME, FILE, TOOL, TPL, EDT, PDF, XLS, WORD, PPT, SCAN,
  and SET pass.
- `flutter analyze`, unit, integration, golden, round-trip, and platform tests
  pass at the appropriate checkpoint.
- No backend/cloud/payment dependency is introduced.

## Risks

- Current free PDF libraries may not support safe mutation/password/page
  round-tripping; do not advertise unsupported actions.
- Rich OOXML editing is much larger than the current projections; preserve
  unknown parts and ship capability increments.
- Scanner/share/print behavior needs real Android and iOS testing.
- Persistent metadata must be added without breaking existing sandbox files.
