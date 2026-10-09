# DocumentApp Development Rules

These rules combine the product requirements in `requirement/` with the local
agent workflow rules in `.agents/workflows/development-rules.md`.

## Non-negotiable product rules

- Use Flutter/Dart for the shared app and keep native Kotlin/Swift adapters small.
- Use free/open-source libraries or self-hosted services only. Record package
  versions, platforms, and licenses in `docs/package-license-matrix.md` before
  adding a dependency.
- Do not add payments, subscriptions, ads, tracking, store-account flows, or
  paywalls. Keep only the `EntitlementService` extension point.
- Do not copy the reference app's name, icon, screenshots, templates, fonts, or
  content. Learn information architecture only.
- Never overwrite a source file before a validated atomic-save path succeeds.
- DOCX/XLSX/PPTX saves must patch the original OOXML parts and preserve
  unsupported parts.
- Never call a black overlay redaction unless the original content is removed
  and recovery tests prove it.

## Engineering rules

- P0 before P1 before P2.
- Every editor mutation is an `EditCommand` with undo/redo coverage.
- Heavy ZIP/XML/formula/image work runs off the UI isolate.
- UI strings use Vietnamese and English ARB files; no hardcoded user-facing
  strings and no mixed-language screens.
- Keep code files under 200 lines where practical; split by responsibility.
- Use kebab-case for new Markdown/documentation filenames and descriptive Dart
  filenames.
- Every phase must leave `flutter analyze` clean and add relevant tests.
- User files, passwords, signatures, and tokens must not appear in logs.

## Required validation

- Unit tests for domain and engine behavior.
- Integration tests for UF-1 through UF-6.
- Golden tests for phone/tablet, light/dark, and Vietnamese/English layouts.
- Malformed-file, path-traversal, ZIP-bomb, permission, and interrupted-save tests.
- Android real-device validation and iOS validation on macOS/CI before release.
