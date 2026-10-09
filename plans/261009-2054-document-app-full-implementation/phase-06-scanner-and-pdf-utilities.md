# Phase 06 — Scanner, Image/PDF Utilities, Printing, and Sharing

## Context links

- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (TOOL-07/10/12/13, SCAN)
- `D:/Flutter/document_app/requirement/files/04-giao-dien.md` (sections 3.3 and 3.6)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-05-pdf-engine-and-tools.md`

## Overview

- Priority: P0, then P1.
- Calendar: weeks 9–12.
- Goal: complete offline document capture and PDF utility flows.

## Requirements

- Cross-platform scanner permission and capture flow.
- Multi-page scan, crop/filter/rotate/delete/reorder, export PDF/image.
- Image-to-PDF P0; PDF-to-image P1.
- System print and share sheets.
- Clear offline behavior and cancellation.

## Architecture

`engine_scan` owns `ScannerService`, `ScanPage`, image transforms, and export. Use `cunning_document_scanner` behind an adapter after the Phase 01 spike. Do not couple the UI to the native scanner's exact appearance. `ImageProcessor` runs in isolates and returns bounded-size outputs.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/engine_scan/lib/engine_scan.dart`
- `D:/Flutter/document_app/packages/engine_scan/lib/src/`
- `D:/Flutter/document_app/packages/engine_scan/test/`
- `D:/Flutter/document_app/packages/core/lib/src/services/print_service.dart`
- `D:/Flutter/document_app/packages/core/lib/src/services/share_service.dart`
- `D:/Flutter/document_app/test/integration/scanner_flow_test.dart`

### Modify

- `D:/Flutter/document_app/ios/Runner/Info.plist`
- `D:/Flutter/document_app/android/app/src/main/AndroidManifest.xml`
- `D:/Flutter/document_app/packages/feature_tools/lib/`
- `D:/Flutter/document_app/pubspec.yaml`

## Implementation steps

1. Add camera permission rationale and denied/permanently-denied flows.
2. Implement scanner adapter with cancel/retry and page limit behavior.
3. Normalize image orientation, crop, rotate, filters, and output quality.
4. Build multi-page review/reorder/delete UI.
5. Generate PDF from images with a licensed bundled font strategy for Vietnamese text where text layers are later added.
6. Add PDF-to-image rendering with bounded resolution and export naming.
7. Integrate `printing` and `share_plus` behind services; anchor iPad share popovers correctly.
8. Add real-device tests for camera interruption, app backgrounding, low storage, and permission denial.

## Todo

- [ ] SCAN-01/02/03/05 complete.
- [ ] TOOL-07 image→PDF P0 complete.
- [ ] TOOL-12/13 complete.
- [ ] PDF→image P1 complete or explicitly deferred.
- [ ] No camera or photo permission requested at app startup.

## Success criteria

- UF-5 works offline on Android and iOS.
- A multi-page scan produces a valid PDF in app storage without losing page order.
- Print/share failures return recoverable user messages.
- Image processing does not block the UI or exceed documented memory limits.

## Risks and mitigation

- Native scanner UI cannot match reference screenshots exactly: preserve behavior and design the surrounding flow independently.
- Large photos cause memory pressure: downsample before processing, stream where possible, and cap page count/bytes.

## Security considerations

- Store scan outputs in app-private storage until the user exports/shares them.
- Do not run OCR or upload scans without explicit user action.

## Next steps

Phase 11 adds OCR as P2 only after scanner stability and accuracy testing.
