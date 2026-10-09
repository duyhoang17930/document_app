# DocumentApp

Flutter application for reading, editing, signing, scanning, and converting
DOCX, XLSX, PPTX, and PDF files on Android and iOS.

## Current status

Implementation is following the phased roadmap in
`plans/261009-2054-document-app-full-implementation/plan.md`.

The app is offline-only: files are processed on-device and no backend,
account, cloud connector, or network conversion service is required. Rich
Office editing and native device integrations remain explicitly listed in the
phase plan as capability gates.

## Development commands

```bash
flutter analyze
flutter test
flutter pub outdated
```

The project currently targets Android and iOS. iOS builds and device tests
require macOS/Xcode or a macOS CI runner.
