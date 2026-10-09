# Research Findings and Decision Gates

## Package and platform findings

Research was checked against pub.dev pages on 2026-10-09. Versions are intentionally not frozen in this plan; resolve and commit exact versions during Phase 01.

| Area | Finding | Planning decision |
|---|---|---|
| PDF viewing | `pdfrx` provides Flutter PDF viewing, text selection/search, rendering, and a low-level engine. It requires explicit initialization when using the document API directly. | Use behind an internal `PdfRenderer` interface. Add a PDF manipulation spike before promising real annotations. |
| PDF printing | `printing` supports Android and iOS system printing and uses the `pdf` package for generated documents. | Use for system print and image-to-PDF generation; isolate it behind `PrintService`/`PdfWriter`. |
| PDF editing | A viewer package is not automatically a safe annotation/redaction engine. Native PDFKit/PdfBox or a validated pdfrx engine path may be needed. | Keep `PdfMutationAdapter` abstract. Implement native adapters only after a proof that annotations survive reopen in external viewers. Use raster flattening only as an explicitly labeled fallback. |
| File access | `file_picker` supports mobile pickers and cloud providers, but recent releases introduced breaking API changes and raised SDK requirements. | Wrap it in `FilePickerService`; do not leak `PlatformFile` through domain code. Resolve a version compatible with the chosen Flutter baseline. |
| Sharing | `share_plus` supports Android/iOS share UI, but the current release requires a newer Flutter/Dart/Gradle baseline than this scaffold. | Upgrade and pin the toolchain, or pin a compatible package release during Phase 01. Pass an iPad share origin. |
| Scanner | `cunning_document_scanner` supports Android API 24 and iOS 13+, with ML Kit on Android and Vision on iOS. | Use an adapter and make it the first scanner candidate. Do not use Android-only ML Kit Document Scanner as the cross-platform implementation. |
| Spreadsheet grid | `two_dimensional_scrollables` `TableView` lazily renders visible cells and supports merged cells. | Use it for XLS-01 and design the model so only visible cells build. |
| Word surface | `flutter_quill` has an active Flutter editor path and localization requirements; its document model is not DOCX. | Use a Quill-backed editing surface behind `RichTextEditorSurface`; preserve DOCX XML through an explicit mapping/patch layer. Keep a swap path to `super_editor`. |
| OOXML | `archive` supports ZIP streams and is MIT; `xml` parses/transforms XML. | Use streaming/bounded ZIP access, reject zip-slip/symlink/ZIP bomb inputs, and patch only changed parts. |
| State/routing/storage | Riverpod, go_router, drift, and flutter_secure_storage match the requirement and have active package pages. | Adopt them behind small internal interfaces; secure storage is only for signatures/tokens, never document contents or PDF passwords. |

## Toolchain compatibility gate

The installed toolchain is Flutter 3.35.1 / Dart 3.9.0. Current `file_picker` and `share_plus` releases advertise higher minimums, including Flutter 3.38.x / Dart 3.10 for some releases. Phase 01 must choose one of:

- upgrade to a pinned stable Flutter/Dart version that satisfies the selected packages; or
- stay on the installed toolchain and pin older compatible package versions.

Recommendation: upgrade to a pinned stable release before dependency work, then commit the version in the repository. Do not use an unconstrained `latest` strategy.

## Architecture choices

- Root Flutter project remains the application package.
- `packages/` contains core, design system, document engines, and feature packages.
- All edits flow through `EditCommand` with `apply`/`undo`.
- Heavy parsing, formula evaluation, image processing, and ZIP work run off the UI isolate.
- Office save is patch-based. Unknown OOXML parts remain opaque and round-trip unchanged.
- Offline features work without network. Office conversion is an explicit-consent server flow.
- No account, payment, ad, tracking, or paywall implementation.

## Sources

- https://pub.dev/packages/pdfrx
- https://pub.dev/packages/printing
- https://pub.dev/packages/file_picker
- https://pub.dev/packages/share_plus
- https://pub.dev/packages/cunning_document_scanner
- https://pub.dev/packages/two_dimensional_scrollables
- https://pub.dev/packages/flutter_quill
- https://pub.dev/packages/archive
- https://pub.dev/packages/drift
- https://pub.dev/packages/flutter_riverpod
- https://pub.dev/packages/go_router
- https://pub.dev/packages/flutter_secure_storage
