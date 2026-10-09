---
title: "DocumentApp full implementation plan"
description: "Multi-phase roadmap for implementing the complete Flutter document application requirements from the current scaffold."
status: in-progress
priority: P1
effort: "26 calendar weeks with 3–4 engineers; 50+ weeks for one developer"
branch: main
tags: [feature, frontend, backend, mobile, architecture, testing, security]
created: 2026-10-09
---

# DocumentApp Full Implementation Plan

## Overview

Build the Android/iOS Flutter document application described in `requirement/`, starting from the current one-screen scaffold. The roadmap covers P0, P1, and P2 requirements, but enforces a P0-first delivery order and feasibility gates for PDF and Office editing.

This is not a small feature. The requirements combine a file manager, PDF editor, scanner, conversion service, and three OOXML editors. The 26-week target is realistic only with parallel work by a 3–4 person team. A single developer should expect 50+ weeks.

## Current baseline

- Flutter 3.35.1 / Dart 3.9.0.
- Root app is the default Flutter scaffold.
- No application dependencies, tests, feature packages, or project `docs/` directory.
- `flutter analyze` passes; `flutter test` has no tests.
- iOS build/test requires a Mac or macOS CI runner.

See [codebase audit](./reports/codebase-audit.md), [research findings](./reports/research-findings.md), and [requirements traceability](./reports/requirements-traceability.md).

## Architecture decisions

- Keep the root Flutter project as the app; add `packages/` instead of moving Android/iOS folders.
- Use Riverpod for state, go_router for navigation, drift for metadata, and secure storage for secrets.
- Use internal interfaces: `DocumentEngine`, `FileService`, `PdfRenderer`, `PdfMutationAdapter`, `OcrService`, `ConversionService`, `EntitlementService`.
- Use command-based editing with undo/redo and autosave journals.
- Patch existing OOXML parts; preserve unknown parts as opaque data.
- Use pdfrx for PDF viewing/rendering; prove annotation/page/password capabilities before selecting native adapters or flattening.
- Use a scanner adapter; prefer cross-platform native scanner behavior over an Android-only implementation.
- Keep network conversion opt-in, HTTPS-only, rate-limited, size-limited, and auto-deleting.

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
| 11 | Conversion backend, cloud, OCR, settings, optional additions | P1/P2 | Weeks 16–22 | In progress | [phase 11](./phase-11-backend-cloud-settings-and-p2.md) |
| 12 | Hardening, accessibility, performance, release, handover | P0–P2 | Weeks 21–26 | Pending | [phase 12](./phase-12-quality-and-release.md) |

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
- Phase 11: conversion consent and HTTPS client contracts, template checksum
  validation, cloud provider interfaces, persisted settings boundaries, privacy
  documentation, and a non-root self-hosted LibreOffice conversion service
  skeleton are implemented; OAuth, OCR accuracy validation, and native secure
  storage/biometric adapters remain gated.

## Unresolved decisions

- Final product name, application ID, bundle ID, and app icon.
- Upgrade Flutter/Dart baseline versus pin compatible dependency versions.
- PDF mutation implementation after the annotation/lock/merge spike.
- Whether the conversion service will run on a team VPS, Cloud Run, or another self-hosted target.
- iOS device/CI availability and the final minimum iOS version.
- Which P2 items are required for the first public release after P0/P1 acceptance.
