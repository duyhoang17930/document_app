# Package and License Matrix

This file is a gate, not a promise that every listed package will be used.
Update it with the exact resolved version, platform support, license, and
transitive notices before adding a dependency to `pubspec.yaml`.

| Package/API | Planned use | Version | Platforms | License | Status |
|---|---|---|---|---|---|
| Flutter/Dart SDK | App runtime/UI | pending | Android/iOS | BSD-style | Verify baseline |
| document_app_core | Internal domain/storage contracts | path 0.1.0 | Flutter | Internal | Added |
| document_app_design_system | Shared theme and widgets | path 0.1.0 | Flutter | Internal | Added |
| flutter_riverpod | App state providers | 2.6.1 | Android/iOS | MIT | Pinned for Dart 3.9 |
| go_router | Typed navigation shell | 16.3.0 | Android/iOS | BSD-3-Clause | Pinned for Dart 3.9 |
| file_picker | Native document import | 11.0.3 | Android/iOS | MIT | Pinned for Dart 3.9 |
| path_provider | App sandbox directory | 2.1.5 | Android/iOS | BSD-3-Clause | Added |
| pdfrx | PDF viewing/rendering | 2.2.24 | Android/iOS | MIT | Dart 3.9 gate; mutation unproven |
| pdf | PDF generation | 3.12.0 | Android/iOS | Apache-2.0 | Added through PDF engine |
| printing | Native print surface | 5.14.3 | Android/iOS | Apache-2.0 | Added through PDF engine |
| cunning_document_scanner | Native scan and crop adapter | 3.0.3 | Android/iOS | MIT | Android min SDK 24; device gate |
| archive | OOXML ZIP package access | 4.0.9 | Flutter | MIT | Bounded decode and path checks |
| xml | OOXML XML patching | 6.6.1 | Flutter | MIT | Patch-only infrastructure |
| document_app_engine_docx | DOCX text projection/editor | path 0.1.0 | Flutter | Internal | Rich-content mapping remains gated |
| document_app_engine_xlsx | XLSX worksheet/grid foundation | path 0.1.0 | Flutter | Internal | Formula engine and large-grid virtualization remain gated |
| document_app_engine_pptx | PPTX slide projection/editor | path 0.1.0 | Flutter | Internal | Layout and rich shape mapping remain gated |
| document_app_feature_settings | Preferences and privacy controls | path 0.1.0 | Flutter | Internal | Native biometric adapter remains gated |
| flutter_riverpod | State | pending | Android/iOS | MIT | Candidate |
| go_router | Navigation | pending | Android/iOS | BSD-3-Clause | Candidate |
| drift / drift_flutter | Metadata database | pending | Android/iOS | MIT | Candidate |
| flutter_secure_storage | Signatures/tokens | pending | Android/iOS | BSD-3-Clause | Candidate |
| file_picker | System/cloud file picking | pending | Android/iOS | MIT | SDK gate |
| share_plus | OS share sheet | pending | Android/iOS | BSD-3-Clause | SDK gate |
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
