# Codebase Summary

## Baseline

- Root project: Flutter application at `D:/Flutter/document_app`.
- Installed validation baseline: Flutter 3.35.1, Dart 3.9.0.
- Current app entry point: `lib/main.dart`.
- Current dependencies: Flutter SDK and `flutter_lints` only.
- Current status: scaffold only; feature packages and tests are being added by
  the phased implementation plan.

## Target structure

```text
lib/                       # root Flutter app, routing, localization
packages/core/             # models, storage, file service, edit commands
packages/design_system/    # tokens and shared widgets
packages/engine_pdf/       # PDF rendering/mutation adapter
packages/engine_docx/      # DOCX parser/editor/patcher
packages/engine_xlsx/      # XLSX parser/grid/formula engine
packages/engine_pptx/      # PPTX parser/renderer/patcher
packages/engine_scan/      # scanner/image/OCR adapter
packages/feature_home/     # Home and recent/favorite files
packages/feature_files/    # file sources and operations
packages/feature_tools/    # tool catalog and results
packages/feature_templates/# template browser and creation
packages/feature_settings/ # settings, licenses, help
services/conversion/       # optional self-hosted Office converter
test/                      # cross-package integration/security fixtures
docs/                      # architecture, rules, test, license records
```

The root remains the Flutter application package so Android and iOS platform
folders do not need to be moved.
