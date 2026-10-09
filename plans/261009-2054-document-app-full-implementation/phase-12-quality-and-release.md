# Phase 12 — Quality, Security, Accessibility, Performance, Release, and Handover

## Context links

- `D:/Flutter/document_app/requirement/files/CLAUDE.md` (definition of done)
- `D:/Flutter/document_app/requirement/DocumentApp_Flutter_DacTa_va_KeHoach.md` (NFR and handover appendices)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/reports/requirements-traceability.md`
- All phase files 01–11.

## Overview

- Priority: release gate for P0–P2 delivered features.
- Calendar: weeks 21–26.
- Goal: prove the app is safe, usable, performant, and handover-ready on real devices.

## Requirements

- UF-1 through UF-6 pass on Android and iOS.
- `flutter analyze` clean; unit/integration/golden tests pass.
- Round-trip target, crash-free target, memory/performance budgets, and malformed-file behavior are measured.
- TalkBack/VoiceOver, large text, dark mode, small/large phone, tablet, portrait/landscape.
- Privacy, license, build, deployment, and known-limitation documentation complete.

## Architecture

Use a test pyramid:

- Unit: models, commands, XML patchers, formula evaluator, filename/path/security rules.
- Engine fixtures: PDF, DOCX, XLSX, PPTX, scanner/image, conversion contracts.
- Integration: full user flows and recovery.
- Golden: shared shell, editors, states, locales, themes, form factors.
- Device: Android mid-range/current and iPhone small/current/tablet where available.
- Fuzz/security: malformed ZIP/XML/PDF, path traversal, ZIP bomb, oversized files, permission failures.

## Related code/files

### Create

- `D:/Flutter/document_app/test/integration/uf_1_create_word_test.dart`
- `D:/Flutter/document_app/test/integration/uf_2_sign_pdf_test.dart`
- `D:/Flutter/document_app/test/integration/uf_3_convert_word_test.dart`
- `D:/Flutter/document_app/test/integration/uf_4_lock_pdf_test.dart`
- `D:/Flutter/document_app/test/integration/uf_5_scan_test.dart`
- `D:/Flutter/document_app/test/integration/uf_6_receive_file_test.dart`
- `D:/Flutter/document_app/test/security/`
- `D:/Flutter/document_app/test/performance/`
- `D:/Flutter/document_app/.github/workflows/ci.yml`
- `D:/Flutter/document_app/docs/test-matrix.md`
- `D:/Flutter/document_app/docs/known-limitations.md`
- `D:/Flutter/document_app/docs/build-and-release.md`
- `D:/Flutter/document_app/docs/open-source-notices.md`
- `D:/Flutter/document_app/docs/handover-checklist.md`

### Modify

- `D:/Flutter/document_app/analysis_options.yaml`
- `D:/Flutter/document_app/pubspec.yaml`
- `D:/Flutter/document_app/android/`
- `D:/Flutter/document_app/ios/`
- `D:/Flutter/document_app/README.md`

## Implementation steps

1. Assemble at least 100 licensed/synthetic DOCX/XLSX/PPTX/PDF fixtures, including Vietnamese, tables, images, large, empty, password, and malformed files.
2. Run no-op and edited round-trip tests; record external-viewer results and untouched-part hashes.
3. Run the six user-flow integration suites and test interruption/background/recovery behavior.
4. Profile launch, PDF open/scroll, Office open, grid scroll, memory, image processing, and conversion P90.
5. Run accessibility audits and localized golden tests.
6. Run security tests and dependency/license audit; verify no secrets or document bytes in logs.
7. Configure CI for analyze, unit, integration where runners allow, Android build, and iOS build on macOS.
8. Produce Android internal build and iOS TestFlight/internal build; test real devices.
9. Complete known limitations and handover checklist before claiming done.

## Todo

- [ ] NFR-P1–P9 measured.
- [ ] NFR-R1–R5 measured.
- [ ] NFR-S1–S8 reviewed.
- [ ] NFR-C1–C4, NFR-L1–L4, NFR-A1–A3 tested.
- [ ] Coverage targets are reported, not guessed.
- [ ] CI and release scripts are documented.
- [ ] Handover list from the requirement appendix is complete.

## Success criteria

- No blocker defects remain.
- P0 user flows work on both mobile platforms.
- Round-trip and crash/data-integrity targets meet the agreed threshold.
- All unsupported features are visible in `known-limitations.md` and in the relevant UI.
- A new developer can build, test, deploy, and understand license/privacy obligations from the repository.

## Risks and mitigation

- Full Office compatibility target may not be achievable with free libraries. Report measured compatibility; do not hide failures or overwrite originals.
- iOS build/test availability may delay release. Reserve Mac/CI early and maintain Android progress independently.
- Scope creep from P2 features can jeopardize P0. Freeze P0/P1 release scope before P2 hardening.

## Security considerations

- Perform final dependency audit, secret scan, archive-fuzz run, storage permission review, and backend deletion verification.
- Ensure release builds do not use debug signing, verbose document logs, test endpoints, or permissive network settings.

## Next steps

After acceptance, create focused implementation tasks from one phase at a time. Do not implement the entire plan in one change set.
