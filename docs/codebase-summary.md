# Codebase Summary

## Baseline

- Root project: Flutter application at `D:/Flutter/document_app`.
- Installed validation baseline: Flutter 3.35.1, Dart 3.9.0.
- Current app entry point: `lib/main.dart`.
- Current dependencies: Flutter SDK, Flutter packages, and document engines
  compiled directly into the root app.
- Current status: the root shell, core contracts, and document-engine
  foundations are implemented; rich editing and device gates remain explicit.

The core package owns document types, file locations, typed failures, edit
commands, command history, draft journaling, metadata repository contracts,
sandbox file access, atomic writes, and secure-value abstractions. It does not
yet contain production PDF or OOXML engines.

## Target structure

```text
lib/                       # complete Flutter application source
lib/core/                  # models, storage, file service, edit commands
lib/design_system/         # tokens and shared widgets
lib/engines/pdf/           # PDF rendering/mutation adapter
lib/engines/docx/          # DOCX parser/editor/patcher
lib/engines/xlsx/          # XLSX parser/grid/formula engine
lib/engines/pptx/          # PPTX parser/renderer/patcher
lib/engines/scan/          # scanner/image adapter
lib/features/settings/     # settings, licenses, privacy controls
test/                      # app, engine, security, and contract fixtures
docs/                      # architecture, rules, test, license records
```

All Flutter modules are part of the root application package. There is no
backend or network conversion service; unsupported network features remain
deferred rather than adding server infrastructure.
