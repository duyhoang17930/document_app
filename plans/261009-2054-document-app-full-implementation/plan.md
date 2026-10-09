---
title: "DocumentApp full implementation plan"
description: "Multi-phase roadmap for implementing the complete Flutter document application requirements from the current scaffold."
status: in-progress
priority: P1
effort: "26 calendar weeks with 3–4 engineers; 50+ weeks for one developer"
branch: main
tags: [feature, frontend, mobile, architecture, testing, security]
created: 2026-10-09
---

# DocumentApp Full Implementation Plan

## Overview

Build the Android/iOS Flutter document application described in `requirement/`, starting from the current one-screen scaffold. The roadmap covers P0, P1, and P2 requirements, but enforces a P0-first delivery order and feasibility gates for PDF and Office editing.

This is not a small feature. The requirements combine a file manager, PDF editor, scanner, and three OOXML editors. Optional network conversion, cloud, and OCR services are intentionally excluded from this product build.

## Current baseline

- Flutter 3.35.1 / Dart 3.9.0.
- Root app is the default Flutter scaffold.
- No application dependencies, tests, feature packages, or project `docs/` directory.
- `flutter analyze` passes; `flutter test` has no tests.
- iOS build/test requires a Mac or macOS CI runner.

See [codebase audit](./reports/codebase-audit.md), [research findings](./reports/research-findings.md), and [requirements traceability](./reports/requirements-traceability.md).

## Architecture decisions

- Keep all Flutter source in the root `lib/` tree; use folders for boundaries instead of local path packages.
- Use Riverpod for state, go_router for navigation, drift for metadata, and secure storage for secrets.
- Use internal interfaces: `DocumentEngine`, `FileService`, `PdfRenderer`, and `PdfMutationAdapter`.
- Use command-based editing with undo/redo and autosave journals.
- Patch existing OOXML parts; preserve unknown parts as opaque data.
- Use pdfrx for PDF viewing/rendering; prove annotation/page/password capabilities before selecting native adapters or flattening.
- Use a scanner adapter; prefer cross-platform native scanner behavior over an Android-only implementation.
- Keep the app offline-only; do not add server, account, tracking, or commerce dependencies.

## Phases

| # | Phase | Priority | Calendar target | Status | Link |
|---|---|---:|---:|---|---|
| 01 | Baseline, compatibility, and feasibility spikes | P0 | Weeks 1–2 | In progress | [phase 01](./phase-01-baseline-and-feasibility.md) |
| 02 | Core architecture, storage, file access, undo/autosave | P0 | Weeks 2–4 | Pending | [phase 02](./phase-02-core-architecture-and-storage.md) |
| 03 | Design system, navigation, localization, responsive shell | P0 | Weeks 3–5 | Pending | [phase 03](./phase-03-design-system-and-navigation.md) |
| 04 | Home, Files, Tool Hub, Templates | P0/P1 | Weeks 5–8 | Pending | [phase 04](./phase-04-home-files-tools-templates.md) |
| 05 | PDF engine and PDF tools | P0/P1 | Weeks 6–11 | Pending | [phase 05](./phase-05-pdf-engine-and-tools.md) |
| 06 | Scanner, image/PDF utilities, print/share | P0/P1 | Weeks 9–12 | Pending | [phase 06](./phase-06-scanner-and-pdf-utilities.md) |
| 07 | Shared OOXML infrastructure and round-trip safety | P0 | Weeks 6–10 | Pending | [phase 07](./phase-07-ooxml-infrastructure.md) |
| 08 | Word/DOCX editor | P0/P1 | Weeks 10–16 | Pending | [phase 08](./phase-08-word-editor.md) |
| 09 | Excel/XLSX editor and formula engine | P0/P1/P2 | Weeks 11–18 | Pending | [phase 09](./phase-09-excel-editor.md) |
| 10 | PowerPoint/PPTX editor | P0/P1/P2 | Weeks 14–20 | Implemented foundation | [phase 10](./phase-10-powerpoint-editor.md) |
| 11 | Optional network features and settings | P1/P2 | Weeks 16–22 | Deferred by product decision | [phase 11](./phase-11-backend-cloud-settings-and-p2.md) |
| 12 | Hardening, accessibility, performance, release, handover | P0–P2 | Weeks 21–26 | Pending | [phase 12](./phase-12-quality-and-release.md) |
| 13 | Reference gap remediation and complete local UI flows | P0/P1 | Follow-on | Planned | [phase 13](./phase-13-reference-gap-remediation.md) |

The phases overlap only after their listed dependency gates pass. No phase may silently downgrade P0 data-integrity behavior to meet schedule.

## Global definition of done

- `flutter analyze` is clean.
- Unit, integration, golden, round-trip, fuzz, and platform tests relevant to the phase pass.
- Android real-device validation is complete; iOS validation is complete on Mac/CI before release.
- No user file is overwritten before an atomic-save decision succeeds.
- Unsupported document content is preserved or clearly reported.
- UI strings are localized in Vietnamese and English; no mixed-language screen.
- New packages have verified version/platform/license entries in `docs/package-license-matrix.md`.

## Live implementation status

- Phase 01: baseline checkpoint committed; PDF, OOXML, and scanner feasibility
  gates remain explicit before those capabilities are advertised.
- Phase 02: core contracts and safe sandbox persistence are in progress; the
  Drift migration adapter remains a toolchain-gated item.
- Phase 03: adaptive navigation shell and localization foundation are
  implemented; feature screens remain intentionally placeholder until Phase 04.
- Phase 04: searchable Files UI, favorites filter, sandbox import flow, and
  richer Tools/Templates entry points are implemented; persistent metadata and
  document-specific tools remain in later phases.
- Phase 05: PDF engine package, blank PDF export, print contract, and an empty
  mutation-capability gate are implemented; annotation/password/page-operation
  support remains blocked on round-trip proof.
- Phase 06: cross-platform scanner adapter, normalized scan pages, and image to
  PDF conversion are implemented; camera parity still requires Android/iOS
  device validation.
- Phase 07: bounded OOXML ZIP/XML package loading, patch-only saves, untouched
  part preservation, and traversal/symlink rejection are implemented.
- Phase 08: DOCX text projection, editable Flutter surface, and patch-based
  DOCX round-trip are implemented; rich formatting/table/header/comment mapping
  remains capability-gated.
- Phase 09: XLSX cell projection, patch-based text editing, and a starter grid
  surface are implemented; formulas, merged cells, charts, and virtualization
  remain capability-gated.
- Phase 10: PPTX slide text projection, patch-based text editing, and a basic
  slide canvas surface are implemented; full shape/layout/media mapping remains
  capability-gated.
- Phase 11: optional backend, cloud, OCR, and remote-template work was removed
  by product decision. The app remains offline-only; local settings and privacy
  controls remain in the root `lib/` tree.
- Phase 13 audit: all 13 reference image files were rechecked. The current
  build is a functional foundation, not feature-complete; see the [reference
  image gap audit](./reports/reference-image-gap-audit.md).

## Unresolved decisions

- Final product name, application ID, bundle ID, and app icon.
- Upgrade Flutter/Dart baseline versus pin compatible dependency versions.
- PDF mutation implementation after the annotation/lock/merge spike.
- Whether optional network features should ever be reintroduced in a separate product decision.
- iOS device/CI availability and the final minimum iOS version.
- Which P2 items are required for the first public release after P0/P1 acceptance.
