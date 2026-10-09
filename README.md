# DocumentApp

Flutter application for reading, editing, signing, scanning, and converting
DOCX, XLSX, PPTX, and PDF files on Android and iOS.

## Current status

Implementation is following the phased roadmap in
`plans/261009-2054-document-app-full-implementation/plan.md`.

Phase 01 is establishing the toolchain, package compatibility matrix, and
document-engine feasibility gates. Runtime dependencies are added only after
their platform support, license, and round-trip behavior are verified.

## Development commands

```bash
flutter analyze
flutter test
flutter pub outdated
```

The project currently targets Android and iOS. iOS builds and device tests
require macOS/Xcode or a macOS CI runner.
