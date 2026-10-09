# Phase 07 — Shared OOXML Infrastructure and Round-Trip Safety

## Context links

- `D:/Flutter/document_app/requirement/files/CLAUDE.md`
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md` (DOCX/XLSX/PPTX core)
- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (WORD-01, XLS-01/02/03, PPT-01)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-01-baseline-and-feasibility.md`
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-02-core-architecture-and-storage.md`

## Overview

- Priority: P0.
- Calendar: weeks 6–10, parallel with PDF work.
- Goal: provide safe ZIP/XML foundations before editor UI.

## Requirements

- Read DOCX/XLSX/PPTX as OOXML ZIP packages.
- Preserve unsupported XML/relationships/media and unknown ZIP parts.
- Patch only changed parts on save.
- Protect against zip-slip, ZIP bombs, symlinks, macro execution, and invalid XML.
- Provide fixture-based round-trip evidence.

## Architecture

Create a shared `OoxmlPackage` with bounded entry access, relationship resolution, original-byte snapshots, and patch plans. Each engine owns its schema model; shared code owns ZIP safety, XML namespaces, part addressing, and atomic rewrite. Unknown parts are copied byte-for-byte unless a relationship change requires controlled update.

Use isolate workers for parse/render preparation. Never deserialize arbitrary embedded content into executable code.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/core/lib/src/ooxml/`
- `D:/Flutter/document_app/packages/core/test/ooxml/`
- `D:/Flutter/document_app/packages/engine_docx/lib/src/ooxml_docx/`
- `D:/Flutter/document_app/packages/engine_xlsx/lib/src/ooxml_xlsx/`
- `D:/Flutter/document_app/packages/engine_pptx/lib/src/ooxml_pptx/`
- `D:/Flutter/document_app/test/fixtures/ooxml/`
- `D:/Flutter/document_app/test/round_trip/`

### Modify

- `D:/Flutter/document_app/packages/engine_docx/pubspec.yaml`
- `D:/Flutter/document_app/packages/engine_xlsx/pubspec.yaml`
- `D:/Flutter/document_app/packages/engine_pptx/pubspec.yaml`
- `D:/Flutter/document_app/docs/architecture-decisions.md`

## Implementation steps

1. Define ZIP safety limits and a rejection taxonomy.
2. Implement entry index and bounded stream access using `archive` APIs validated in Phase 01.
3. Implement namespace-aware XML selection and patch operations that retain formatting where possible.
4. Track original part hashes and changed-part set.
5. Implement package rewrite that copies untouched entries and updates only planned entries.
6. Add relationship/media helper APIs for images and hyperlinks.
7. Build minimal readers for DOCX paragraphs/runs/tables, XLSX sheets/styles/shared strings, and PPTX slides/layout/theme.
8. Add round-trip tests against synthetic and real licensed fixtures.
9. Add external validation with Office-compatible open checks where available; record limitations.

## Todo

- [ ] Safe package open rejects malicious archive cases.
- [ ] Untouched part hashes remain equal after a no-op save.
- [ ] Image/media parts survive a text edit.
- [ ] XML namespaces and relationships are tested.
- [ ] Engine packages depend on shared OOXML code, not each other.

## Success criteria

- ≥95% of the initial fixture set reopens after no-op save in available Office-compatible viewers.
- No engine rewrites the entire document from a simplified model.
- Memory and parse tests meet the file limits defined in the requirements.

## Risks and mitigation

- OOXML is broad and underspecified by the UI screenshots. Maintain a support matrix and show warnings for unsupported parts.
- XML serializers can reorder or normalize content. Preserve original bytes for untouched parts and use minimal patch scopes.

## Security considerations

- Enforce decompressed-size and entry-count limits.
- Reject absolute paths, `..` traversal, symlink entries, macros, and external entity behavior.
- Do not expose embedded document contents in errors or logs.

## Next steps

Phase 08, 09, and 10 can build editors against stable engine models and patch APIs.
