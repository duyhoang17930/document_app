# Phase 04 — Home, Files, Tool Hub, Results, and Templates

## Context links

- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (HOME, FILE, TOOL, TPL)
- `D:/Flutter/document_app/requirement/files/04-giao-dien.md` (sections 3.1–3.4)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-02-core-architecture-and-storage.md`
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-03-design-system-and-navigation.md`

## Overview

- Priority: P0 first, then P1.
- Calendar: weeks 5–8.
- Goal: make the app useful before the editors are complete.

## Requirements

- Home search, recent/favorite tabs, type filter, list/grid modes, multi-select, file menu, FAB, empty state, welcome files, thumbnails.
- Files tab with app storage and system picker; import versus open-in-place.
- Tool Hub grouped by conversion/PDF/other tools, type-filtered file picker, result screen, safe output naming.
- Templates chips, categories, blank document, packaged starter templates, cacheable remote manifest.

## Architecture

Feature providers query repositories, never the filesystem directly. A `ToolCatalog` declares input types, output type, offline requirement, capability status, and entry route. A `ResultArtifact` is a normal `FileItem` plus provenance and suggested next actions.

Use fake repositories in widget tests and the real Drift/FileService implementation in integration tests.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/feature_home/lib/`
- `D:/Flutter/document_app/packages/feature_files/lib/`
- `D:/Flutter/document_app/packages/feature_tools/lib/`
- `D:/Flutter/document_app/packages/feature_templates/lib/`
- `D:/Flutter/document_app/assets/templates/`
- `D:/Flutter/document_app/assets/welcome/`
- `D:/Flutter/document_app/test/features/home/`
- `D:/Flutter/document_app/test/features/files/`
- `D:/Flutter/document_app/test/features/tools/`
- `D:/Flutter/document_app/test/features/templates/`

### Modify

- `D:/Flutter/document_app/lib/src/navigation/app_router.dart`
- `D:/Flutter/document_app/pubspec.yaml`
- `D:/Flutter/document_app/packages/core/lib/src/database/`

## Implementation steps

1. Build Home queries and grouped sections for recent/favorite files.
2. Add instant local filename search with type filters and no whole-device scan.
3. Add list/grid view, multi-select actions, file menu actions, and confirmation dialogs.
4. Implement FAB flows: open, import, create Word/Excel/PPT, scan, image-to-PDF, tool hub.
5. Implement file picker adapter and import/open-in-place fallback behavior.
6. Add output naming and collision handling; never overwrite source by default.
7. Implement Tool Hub catalog and generic file-selection/result flow.
8. Add 4 synthetic Welcome files and a small original template bundle.
9. Add template manifest/cache model; remote download remains disabled until Phase 11 consent/error tests pass.
10. Add thumbnail cache with size limits and a setting to disable it.

## Todo

- [ ] HOME-01 through HOME-09 P0/P1 behavior covered.
- [ ] FILE-01/04/05/06/07 covered on Android and iOS test plans.
- [ ] TOOL-01 through TOOL-04 screens complete.
- [ ] TPL-01/04 and packaged templates complete.
- [ ] Empty/offline/unsupported/loading states are real, not placeholders.

## Success criteria

- UF-1 can start from FAB and reach a blank editor route.
- A picked file appears in app storage and in Recent.
- Search/filter/favorite/rename/share/delete work without touching unrelated files.
- Tool catalog can launch an engine or explain why a capability is unavailable.

## Risks and mitigation

- Native picker returns temporary access: copy immediately or persist a grant and verify it on resume.
- Thumbnail generation blocks UI: isolate/render asynchronously and cap cache.
- Remote template host unavailable: packaged templates and blank creation remain usable.

## Security considerations

- Validate extensions and magic bytes before engine dispatch.
- Treat remote manifests/files as untrusted; use HTTPS, bounded downloads, checksum/version validation, and safe paths.

## Next steps

Phase 05 integrates PDF routes and Phase 06 integrates scanner/tool implementations.
