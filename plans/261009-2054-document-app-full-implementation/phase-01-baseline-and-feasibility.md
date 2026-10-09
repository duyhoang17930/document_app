# Phase 01 — Baseline, Compatibility, and Feasibility Spikes

## Context links

- `D:/Flutter/document_app/requirement/files/CLAUDE.md`
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md`
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/reports/codebase-audit.md`
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/reports/research-findings.md`

## Overview

- Priority: P0, blocking.
- Calendar: weeks 1–2.
- Goal: remove toolchain and engine uncertainty before feature implementation.

## Key insights

- The current app is Flutter 3.35.1/Dart 3.9.0 with no feature code.
- Recent `file_picker` and `share_plus` releases advertise higher Flutter/Dart requirements than the current baseline.
- PDF viewing, annotation persistence, password operations, and OOXML round-trip are separate technical problems; none should be assumed from a package name.
- iOS cannot be validated on the current Windows-only development environment.

## Requirements

- Pin Flutter, Dart, Java, Android Gradle Plugin, Gradle, Android compile/target SDK, and iOS deployment target.
- Verify every dependency's current version, platform support, license, transitive license, and maintenance status.
- Produce evidence for PDF annotation/merge/split/lock/unlock, scanner parity, and OOXML patching.
- Keep the app free of ads, tracking, payment SDKs, and copied reference assets.

## Architecture

Create a capability matrix with columns: requirement code, package/native API, platform, offline status, license, known limitation, test evidence, fallback. A feature is not marked supported until the matrix has a passing test.

Spikes:

1. `pdf_spike`: open a PDF, render pages, add one text/ink/highlight annotation, save, reopen in pdfrx and an external viewer, merge/split, lock/unlock.
2. `ooxml_spike`: open a DOCX/XLSX/PPTX ZIP, edit one known XML node, preserve unknown ZIP parts, reopen with a ZIP validator, and compare untouched part hashes.
3. `scanner_spike`: scan one page on Android and iOS, return normalized image paths, cancel safely, and export a PDF.
4. `dependency_spike`: resolve packages on the selected Flutter baseline and generate the license matrix.

## Related code/files

### Create

- `D:/Flutter/document_app/docs/development-rules.md`
- `D:/Flutter/document_app/docs/codebase-summary.md`
- `D:/Flutter/document_app/docs/code-standards.md`
- `D:/Flutter/document_app/docs/design-guidelines.md`
- `D:/Flutter/document_app/docs/architecture-decisions.md`
- `D:/Flutter/document_app/docs/package-license-matrix.md`
- `D:/Flutter/document_app/tool/verify-package-matrix.dart`
- `D:/Flutter/document_app/test/spikes/pdf_engine_spike_test.dart`
- `D:/Flutter/document_app/test/spikes/ooxml_round_trip_spike_test.dart`
- `D:/Flutter/document_app/test/spikes/scanner_contract_test.dart`
- `D:/Flutter/document_app/test/fixtures/`

### Modify

- `D:/Flutter/document_app/pubspec.yaml`
- `D:/Flutter/document_app/pubspec.lock`
- `D:/Flutter/document_app/analysis_options.yaml`
- `D:/Flutter/document_app/android/app/build.gradle.kts`
- `D:/Flutter/document_app/ios/Podfile`
- `D:/Flutter/document_app/ios/Runner/Info.plist`

## Implementation steps

1. Decide whether to upgrade Flutter/Dart to a pinned stable baseline satisfying selected packages. Prefer upgrade; otherwise document every pinned older package.
2. Replace placeholder Android identity and set the required minimum SDK after checking package constraints.
3. Set iOS deployment target and camera/file-sharing permission placeholders without enabling permissions prematurely.
4. Add only the smallest dependency set needed for spikes; run `flutter pub outdated` and record resolved versions.
5. Build the PDF and OOXML spikes before creating production engine APIs.
6. Run the scanner spike on Android and on a Mac/iOS runner; record platform gaps.
7. Record decisions and rejected approaches in `docs/architecture-decisions.md`.
8. Stop and escalate if no free implementation can satisfy a P0 requirement without data loss.

## Todo

- [ ] Pin toolchain and package versions.
- [ ] Verify licenses and platforms.
- [ ] Complete PDF mutation evidence.
- [ ] Complete OOXML round-trip evidence.
- [ ] Complete Android/iOS scanner evidence.
- [ ] Record fallback behavior and unsupported capability labels.

## Success criteria

- A clean sample app builds for Android and, on Mac/CI, iOS.
- Spikes have repeatable automated tests and written evidence.
- No dependency is added without a matrix entry.
- The team can state exactly which PDF operations are real annotations versus flattened output.

## Risks and mitigation

- Risk: latest packages require a newer SDK. Mitigation: upgrade once and pin, or pin compatible versions; do not mix arbitrary versions.
- Risk: PDF package cannot write required annotations. Mitigation: native adapter or explicitly scoped flattening fallback; never label an overlay as redaction.
- Risk: iOS cannot be tested locally. Mitigation: reserve Mac/CI capacity before Phase 03.

## Security considerations

- Spikes must include malicious ZIP paths, oversized decompression, symlink entries, invalid XML, and password-protected PDFs.
- Do not upload user documents during research.
- Keep test fixtures synthetic and free of personal data.

## Next steps

Phase 02 starts only after the toolchain and PDF/OOXML/scanner gates are accepted.
