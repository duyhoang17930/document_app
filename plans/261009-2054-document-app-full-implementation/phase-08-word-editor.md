# Phase 08 — Word/DOCX Editor

## Context links

- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (WORD, EDT, TPL)
- `D:/Flutter/document_app/requirement/files/04-giao-dien.md` (section 3.5 and UF-1)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-07-ooxml-infrastructure.md`

## Overview

- Priority: WORD-01/02/03/06/07 P0; remaining Word features P1/P2.
- Calendar: weeks 10–16.
- Goal: support safe, useful text editing without pretending to be full Microsoft Word layout.

## Requirements

- Display paragraphs, runs, lists, basic tables/images, headers/footers, page breaks.
- Cut/copy/paste/delete, formatting, alignment, lists, indentation, image insertion.
- Context selection menu and template creation.
- Find/replace, word count, headings/spell check P1/P2.
- Drawings and tracked changes/comments P1 after core round-trip is stable.

## Architecture

`engine_docx` maps supported DOCX constructs to a neutral document model and a `flutter_quill`-backed surface behind `RichTextEditorSurface`. Every user operation becomes an `EditCommand` containing an OOXML patch plan. Unsupported constructs remain opaque and trigger a warning banner.

Do not make the rich-text delta the source of truth for the whole DOCX. It is an editing surface projection only.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/engine_docx/lib/engine_docx.dart`
- `D:/Flutter/document_app/packages/engine_docx/lib/src/model/`
- `D:/Flutter/document_app/packages/engine_docx/lib/src/mapping/`
- `D:/Flutter/document_app/packages/engine_docx/lib/src/patches/`
- `D:/Flutter/document_app/packages/engine_docx/lib/src/editor/`
- `D:/Flutter/document_app/packages/engine_docx/test/`
- `D:/Flutter/document_app/packages/feature_home/lib/src/create_document/`

### Modify

- `D:/Flutter/document_app/packages/core/lib/src/editing/`
- `D:/Flutter/document_app/packages/design_system/lib/src/widgets/editor_toolbar/`
- `D:/Flutter/document_app/lib/l10n/app_en.arb`
- `D:/Flutter/document_app/lib/l10n/app_vi.arb`

## Implementation steps

1. Parse paragraphs/runs/styles/lists/tables/images/sections into a safe supported model.
2. Define loss-aware mapping rules for bold/italic/underline/color/highlight/alignment/indent/list styles.
3. Implement editor projection and selection-to-model mapping.
4. Add insert-image flow with media relationship creation and cleanup on undo.
5. Implement context actions and toolbar state based on selection.
6. Generate minimal patch plans for text/style/media edits.
7. Add draft recovery and save-as flows through core services.
8. Add template creation and blank document generation.
9. Add find/replace/word count and headings.
10. Add drawing objects, comments, and track changes only after round-trip gates; use `w:ins`, `w:del`, and comments parts where supported.

## Todo

- [ ] WORD-01, WORD-02, WORD-03 image path, WORD-06, WORD-07 complete.
- [ ] Basic tables edit cell text without destroying table structure.
- [ ] Unsupported content warning is visible and localized.
- [ ] WORD-05 review features have an explicit support matrix.
- [ ] UF-1 passes including autosave/recovery.

## Success criteria

- A DOCX with supported text edits reopens in an external viewer.
- Unsupported media/relationships survive a save.
- Undo/redo and crash recovery work for editor commands.
- The UI clearly distinguishes editing surface limitations from source-file preservation.

## Risks and mitigation

- Quill is not a paginated Word layout engine. Scope P0 to supported flowing content and offer PDF export for faithful layout.
- Tables, floating images, headers, and fields can be complex. Keep them opaque unless the mapper has a fixture test.

## Security considerations

- Do not execute macros, embedded objects, external links, or document scripts.
- Sanitize image MIME/type and size before decoding.

## Next steps

Phase 09 and 10 reuse the OOXML patch infrastructure but do not depend on Word UI code.
