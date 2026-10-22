# Package and License Matrix

This file is a gate, not a promise that every listed package will be used.
Update it with the exact resolved version, platform support, license, and
transitive notices before adding a dependency to `pubspec.yaml`.

| Package/API | Planned use | Version | Platforms | License | Status |
|---|---|---|---|---|---|
| intl | Generated Vietnamese/English Word labels and ICU color selection | 0.20.3 | Dart/Flutter platforms | BSD-3-Clause | Existing resolved transitive dependency declared directly; no version upgrade |
| crypto | SHA-256 document identity and source fingerprint for private Word drafts | 3.0.7 | Dart/Flutter platforms | BSD-3-Clause | Existing resolved transitive dependency declared directly; no version upgrade |
| Flutter/Dart SDK | App runtime/UI | pending | Android/iOS | BSD-style | Verify baseline |
| Native Word output adapter | Android ACTION_SEND/FileProvider, iOS UIActivityViewController | local; existing platform/AndroidX APIs | Android/iOS | AndroidX Apache-2.0; platform SDK terms | No new Dart dependency; Android build verified, iOS pending |
| core | Internal domain/storage contracts | local | Flutter | Internal | Added |
| design_system | Shared theme and widgets | local | Flutter | Internal | Added |
| flutter_riverpod | App state providers | 2.6.1 | Android/iOS | MIT | Pinned for Dart 3.9 |
| go_router | Typed navigation shell | 16.3.0 | Android/iOS | BSD-3-Clause | Pinned for Dart 3.9 |
| file_picker | Native document import and DOCX download | 11.0.3 | Android/iOS | MIT | Pinned for Dart 3.9 |
| path_provider | App sandbox directory | 2.1.5 | Android/iOS | BSD-3-Clause | Added |
| pdfrx | PDF viewing/rendering | 2.6.5 | Android/iOS | MIT | Restored previously working Word dependency; requires Dart 3.13 / Flutter 3.47 |
| pdf_document | Offline PDF parsing and binary mutation adapter | 3.8.0 resolved | Android/iOS/web/VM | Apache-2.0 | Phase 2; annotations, image stamps, attachments, redaction, flattening, incremental save |
| pdf_cos | Typed password failure handling for protected PDF editor open | 3.8.0 resolved | Dart VM/web | Apache-2.0 | Promoted existing transitive dependency to direct; LICENSE verified from resolved package |
| syncfusion_flutter_pdf | Offline AES-256 PDF encryption/decryption and permissions | 33.2.13 resolved | Android/iOS/web | Syncfusion Community or commercial license | Phase 3; required because the existing open-source PDF packages do not expose PDF encryption creation |
| pdf | PDF generation | 3.12.0 | Android/iOS | Apache-2.0 | Added through PDF engine |
| printing | Native print surface | 5.14.3 | Android/iOS | Apache-2.0 | Added through PDF engine |
| cunning_document_scanner | Native scan and crop adapter | 3.0.3 | Android/iOS | MIT | Android min SDK 24; device gate |
| flutter_tesseract_ocr | Bundled offline OCR bridge | 0.4.31 | Android/iOS (web adapter not enabled) | BSD-3-Clause | English + Vietnamese traineddata bundled locally |
| Tesseract traineddata | OCR language models | tessdata_fast | Android/iOS assets | Apache-2.0 | `eng` and `vie` bundled; no runtime download |
| Noto Sans | Unicode searchable PDF text layer font | current bundled asset | Flutter | SIL OFL 1.1 | Bundled for Vietnamese text extraction |
| archive | OOXML ZIP package access | 4.0.9 | Flutter | MIT | Bounded decode and path checks |
| xml | OOXML XML patching | 6.6.1 | Flutter | MIT | Patch-only infrastructure |
| engine_docx | DOCX text projection/editor | local | Flutter | Internal | Rich-content mapping remains gated |
| engine_xlsx | XLSX worksheet/grid foundation | local | Flutter | Internal | Formula engine and large-grid virtualization remain gated |
| engine_pptx | PPTX slide projection/editor | local | Flutter | Internal | Layout and rich shape mapping remain gated |
| feature_settings | Preferences and privacy controls | local | Flutter | Internal | Native biometric adapter remains gated |
| flutter_riverpod | State | pending | Android/iOS | MIT | Candidate |
| go_router | Navigation | pending | Android/iOS | BSD-3-Clause | Candidate |
| drift | SQLite metadata database | 2.31.0 resolved | Android/iOS | MIT | Phase 1 |
| drift_flutter | Flutter database setup | 0.2.8 resolved | Android/iOS | MIT | Phase 1 |
| drift_dev | Drift code generation | 2.31.0 resolved | Development | MIT | Phase 1 |
| build_runner | Drift code generation runner | 2.15.1 resolved | Development | Apache-2.0 | Phase 1 |
| sqlite3 | Raw SQLite fixture setup for migration tests | 2.9.4 | Development | MIT | Phase 1 |
| flutter_secure_storage | Dropbox refresh token storage | 9.2.4 | Android/iOS | BSD-3-Clause | Resolved LICENSE verified; native device gate |
| file_picker | System/cloud file picking | pending | Android/iOS | MIT | SDK gate |
| share_plus | Original-file OS share sheet | 11.1.0 | Android/iOS | BSD-3-Clause | Resolved LICENSE verified |
| google_sign_in | Drive OAuth | 6.3.0 | Android/iOS | BSD-3-Clause | Resolved LICENSE verified; provider registration required |
| flutter_web_auth_2 | Dropbox PKCE browser callback | 4.1.0 | Android/iOS | MIT | Resolved LICENSE verified |
| crypto | PKCE SHA-256 challenge | 3.0.7 | Dart | BSD-3-Clause | Resolved LICENSE verified |
| pdfrx | PDF viewing/rendering | pending | Android/iOS | MIT | Mutation spike |
| pdf / printing | PDF creation/printing | pending | Android/iOS | Apache-2.0 | Verify exact versions |
| archive | OOXML ZIP access | pending | Android/iOS | MIT | Candidate |
| xml | OOXML parsing/patching | pending | Android/iOS | Verify | Candidate |
| two_dimensional_scrollables | Excel virtual grid | pending | Android/iOS | BSD-3-Clause | Candidate |
| flutter_quill or super_editor | Word editing surface | pending | Android/iOS | Verify | Editor spike |
| cunning_document_scanner | Scanner adapter | pending | Android/iOS | Verify | Scanner spike |

## Rules

- Do not rely on the package name to infer a license.
- Check pub.dev, the package repository license, platform minimums, and
  transitive notices at the time of addition.
- Record rejected packages and the reason when a spike changes direction.

## DOCX → PDF offline renderer (2026-10-18)

- SuperDoc 1.47.2, existing dependency/license: reuse paginated DOM with virtualization disabled; its export implementation only produces DOCX/ZIP, not PDF.
- Android WebView PrintDocumentAdapter / iOS WKWebView UIPrintPageRenderer: local platform adapters, no added network service or third-party runtime package.
- pdf_document 3.8.0, existing dependency: validate page trees and deep-copy page resources while assembling native one-page PDFs.
- Optional desktop LibreOffice 24.2.7.2: system executable, MPL-2.0 (`/usr/share/doc/libreoffice-common/copyright`); a private disposable profile is used. Nothing is downloaded or installed by the app.
- integration_test: Flutter SDK 3.47.7 (SDK-pinned test dependency, BSD-3-Clause), Android/iOS integration tests only.
