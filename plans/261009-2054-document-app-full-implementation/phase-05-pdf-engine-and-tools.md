# Phase 05 — PDF Engine and PDF Tools

## Context links

- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (PDF, TOOL-08/09/11)
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md` (PDF Engine)
- `D:/Flutter/document_app/requirement/files/04-giao-dien.md` (section 3.5)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-01-baseline-and-feasibility.md`
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-02-core-architecture-and-storage.md`

## Overview

- Priority: P0, then P1/P2.
- Calendar: weeks 6–11.
- Goal: deliver the first genuinely useful document editor and validate the highest-risk engine.

## Requirements

- PDF viewing, zoom, thumbnails, page navigation, text search.
- Highlight, underline, squiggle, strikeout, ink drawing, text box, signatures.
- Annotation persistence, undo/redo, autosave, optional flattening.
- Merge, split, rotate/delete/reorder pages, password lock/unlock.
- Redaction only when source content is actually removed; otherwise label as overlay/markup.
- AcroForm and OCR are P2 unless the spike proves low risk.

## Architecture

`engine_pdf` exposes `PdfDocumentModel`, `PdfAnnotation`, `PdfPageOperation`, `PdfRenderer`, and `PdfMutationAdapter`. UI overlays use page/document coordinate transforms and never write bytes directly. Mutation adapters return a new artifact or an atomic replacement candidate.

Preferred path: pdfrx for viewing/rendering plus the smallest validated native/Dart mutation path. Fallback: flatten only for explicit export, preserving the original editable artifact.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/engine_pdf/lib/engine_pdf.dart`
- `D:/Flutter/document_app/packages/engine_pdf/lib/src/renderer/`
- `D:/Flutter/document_app/packages/engine_pdf/lib/src/annotations/`
- `D:/Flutter/document_app/packages/engine_pdf/lib/src/mutation/`
- `D:/Flutter/document_app/packages/engine_pdf/lib/src/pdf_engine.dart`
- `D:/Flutter/document_app/packages/engine_pdf/test/`
- `D:/Flutter/document_app/packages/core/lib/src/models/pdf_models.dart`
- `D:/Flutter/document_app/android/app/src/main/kotlin/com/example/document_app/pdf/`
- `D:/Flutter/document_app/ios/Runner/Pdf/`
- `D:/Flutter/document_app/pigeons/pdf_api.dart`

### Modify

- `D:/Flutter/document_app/packages/feature_tools/lib/`
- `D:/Flutter/document_app/lib/src/navigation/app_router.dart`
- `D:/Flutter/document_app/pubspec.yaml`

## Implementation steps

1. Implement safe PDF open/password-provider/error states.
2. Integrate pdfrx viewer, thumbnails, search, page navigation, and coordinate conversion.
3. Implement annotation models and overlay interaction with command-based edits.
4. Implement signature creation/history using secure storage for signature data and page placement as document data.
5. Implement text insertion and ink drawing.
6. Implement annotation save/reopen tests; choose native adapter versus pdfrx mutation based on Phase 01 evidence.
7. Implement merge/split/rotate/delete/reorder with output-as-new-artifact default.
8. Implement password lock/unlock without persisting passwords.
9. Implement flatten export and explicit user messaging.
10. Gate redaction, attachments, forms, and OCR behind capability status until verified.

## Todo

- [ ] PDF-01 through PDF-05 P0 behavior complete.
- [ ] PDF-07 save/flatten complete.
- [ ] TOOL-08/09/11 complete.
- [ ] External viewer reopen tests pass.
- [ ] Redaction terminology is correct everywhere.
- [ ] P1 page management and true redaction decision recorded.

## Success criteria

- UF-2 and UF-4 pass on Android and iOS.
- An annotation survives save/reopen and does not corrupt the source.
- A locked PDF can be unlocked only with the supplied password.
- Flattening is opt-in and leaves the editable source untouched.
- Large/empty/corrupt/password PDFs fail gracefully.

## Risks and mitigation

- PDF annotation coordinate drift: build page-coordinate golden tests at multiple zooms/rotations.
- Native PDF API divergence: keep Pigeon payloads small and use fixture-driven contract tests.
- Flattening destroys text/search: never make it the default save path.

## Security considerations

- Do not log page content or passwords.
- Reject suspicious PDFs and enforce size limits from NFR-C4.
- Never claim cryptographic redaction unless content extraction tests prove removed text cannot be recovered.

## Next steps

Phase 06 reuses PDF writing and page models for scanner/image workflows.
