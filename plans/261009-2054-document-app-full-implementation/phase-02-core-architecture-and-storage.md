# Phase 02 — Core Architecture, Storage, File Access, Undo, and Autosave

## Context links

- `D:/Flutter/document_app/requirement/files/CLAUDE.md`
- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (EDT, FILE)
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md`
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-01-baseline-and-feasibility.md`

## Overview

- Priority: P0.
- Calendar: weeks 2–4.
- Goal: establish shared contracts so features do not own file I/O, persistence, or editing state.

## Current implementation checkpoint

The core package currently provides domain contracts, immutable file models,
typed failures, command history, draft journaling, secure-value abstraction,
an in-memory metadata repository, sandbox file service, filename
sanitization, atomic writes, and recovery tests. The Drift-backed repository is
not marked complete until its generator/toolchain constraint is resolved and
its migration test is added.

## Requirements

- `DocumentEngine<M>` with open/view/perform/save/export.
- `EditCommand` with apply/undo and redo history.
- File metadata for recent/favorite/search/filter/tool usage.
- Import into app sandbox and edit-in-place through platform grants/bookmarks.
- Atomic save, draft journal, crash recovery, unknown-file handling.
- Secure storage for signatures and OAuth tokens only.

## Architecture

Keep the root app at `D:/Flutter/document_app/`. Add packages:

```text
packages/
  core/
  design_system/
  engine_pdf/
  engine_docx/
  engine_xlsx/
  engine_pptx/
  engine_scan/
  feature_home/
  feature_files/
  feature_tools/
  feature_templates/
  feature_settings/
```

`core` owns domain models, repository interfaces, database, file service, edit commands, error taxonomy, and service abstractions. Feature packages depend on core and design system; engines depend on core; no feature imports engine internals directly.

Model file origin explicitly:

- `sandbox(path)` — app-owned copy.
- `external(uri, persistedGrant)` — edit in place.
- `missing(originalLocation)` — user action required.

## Related code/files

### Create

- `D:/Flutter/document_app/melos.yaml`
- `D:/Flutter/document_app/packages/core/pubspec.yaml`
- `D:/Flutter/document_app/packages/core/lib/core.dart`
- `D:/Flutter/document_app/packages/core/lib/src/models/`
- `D:/Flutter/document_app/packages/core/lib/src/editing/`
- `D:/Flutter/document_app/packages/core/lib/src/files/`
- `D:/Flutter/document_app/packages/core/lib/src/database/`
- `D:/Flutter/document_app/packages/core/lib/src/services/`
- `D:/Flutter/document_app/packages/core/test/`
- `D:/Flutter/document_app/packages/*/pubspec.yaml` for the package shells
- `D:/Flutter/document_app/lib/src/app.dart`

### Modify

- `D:/Flutter/document_app/pubspec.yaml`
- `D:/Flutter/document_app/lib/main.dart`
- `D:/Flutter/document_app/android/app/src/main/AndroidManifest.xml`
- `D:/Flutter/document_app/ios/Runner/Info.plist`

## Implementation steps

1. Add workspace/package configuration while keeping Android/iOS folders at the root.
2. Define immutable models: `FileItem`, `Folder`, `TemplateMeta`, `ToolUsage`, `Signature`, `EditSession`, `DocumentLocation`.
3. Define typed failures: canceled, permission denied, not found, unsupported, corrupt, password required, too large, storage full, network consent required.
4. Implement Drift tables, migrations, indexes for filename/type/last-opened/favorite.
5. Implement `FileService` with import, external-open, copy, rename, move, delete, share, metadata, and persisted-grant recovery.
6. Implement atomic writes using temp file + flush/close + rename; retain backup/draft until commit verification.
7. Implement command history and draft journal independent of editor widgets.
8. Add isolated worker entry points for ZIP/XML/image/formula work.
9. Add unit tests for path traversal, missing grants, duplicate names, interrupted writes, undo/redo, and recovery.

## Todo

- [ ] Workspace and package shells compile.
- [ ] Database migration 1 exists and is tested.
- [ ] Import/edit-in-place behavior is represented by a platform-neutral contract.
- [ ] Atomic save and draft recovery tests pass.
- [ ] Secure storage wrapper is tested with fake implementation.

## Success criteria

- Core package has no Flutter screen dependencies except interfaces where unavoidable.
- A synthetic document can be imported, listed, favorited, renamed, moved, shared, and recovered after a simulated crash.
- An edit command can apply, undo, redo, journal, and restore.
- Unsupported or corrupt files produce typed user-facing errors, not crashes.

## Risks and mitigation

- SAF/bookmark semantics differ by OS. Keep platform code behind `FileLocationAdapter` and test each OS.
- Drift migrations can strand user metadata. Add migration tests before changing schema.
- Autosave can duplicate large files. Journal commands first; materialize a draft snapshot only at controlled checkpoints.

## Security considerations

- Never log document bytes, passwords, signatures, OAuth secrets, or external URIs with credentials.
- Sanitize imported filenames and prevent writes outside the app directory.
- Do not persist PDF passwords.

## Next steps

Phase 03 may build UI against stable core repositories and fake engines.
