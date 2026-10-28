# TASK 05.9 — Atomic Sidecar Data Loss Fix

## Verdict

**PARTIAL — RA-02 is fixed for the tested import/save/rename/recovery flows on Windows and Android.** No tested app-owned cleanup path now claims a sibling file solely because its name ends in `.tmp`, `.bak`, or `.recovery`. Legacy sibling recovery files remain untouched, but are not automatically adopted as drafts because their ownership cannot be proven.

## 1. Executive summary

The old atomic writer staged data beside user documents using fixed `target.tmp` and `target.bak` names. That allowed a legitimate imported document with one of those names to be mistaken for app staging and deleted during save/recovery. Import naming also treated those suffixes as reservations and could rename a valid primary document.

Atomic writes now use an app-owned, same-filesystem namespace and a unique operation directory with an ownership manifest. Sandbox recovery artifacts use their own owner manifest and are located through `FileService`. Unknown and legacy sidecars are preserved. Windows adversarial tests and Android emulator integration pass for the scoped collisions.

## 2. Baseline reproduction

Before the fix, the isolated Windows probe reproduced both destructive cases:

- Import `document.txt` and an independent `document.txt.bak` or `document.txt.tmp`, then save `document.txt`: the companion disappeared.
- Import the companion first, then import `document.txt`: suffix-based name reservation could select `document (1).txt` for the primary.

The test fixtures use synthetic bytes. Post-fix tests assert primary bytes, companion bytes, exact primary name, and repository records.

## 3. Confirmed root cause

`AtomicFileWriter` inferred ownership from fixed sibling filenames. Recovery and cleanup could therefore delete a user file that happened to occupy the same path. `SandboxFileService._uniqueName` compounded this by checking the primary name plus `.tmp` and `.bak`, although those paths could be independent imported documents.

The former persistent `.recovery` handling had the same weakness: opening or deleting a recovery artifact by suffix alone could adopt or remove an unrelated file.

## 4. Staging ownership architecture

`AtomicFileWriter` now stages in a private namespace located under the target's parent, preserving same-filesystem rename behavior:

```text
<target parent>/.documentapp-storage-v1/operations/<random operation id>/
  transaction.json
  payload
  backup
  restore
```

The namespace marker binds it to its canonical parent and directory. Each transaction manifest binds its random operation ID to the canonical target path. Recovery only considers a transaction after validating both ownership records. Cleanup checks the contents and file types, does not follow symlinks, and refuses to remove unknown entries.

The persistent sandbox artifact store records canonical sandbox root, `FileItem.id`, and logical suffix in an owner manifest. Operations continue to use the sandbox root coordination lock; per-artifact permanent lock files are not added.

## 5. Alternatives evaluated

| Approach | Decision | Reason |
|---|---|---|
| Keep sibling suffixes and reserve/check names | Rejected | Ownership still depends on naming and can conflict with valid imports. |
| Use a global temporary directory | Rejected | It may be on another volume, weakening atomic rename guarantees. |
| Private namespace plus per-operation manifest | Chosen | Separates user files while keeping staging on the target filesystem and associates recovery with one target. |
| Adopt old `.tmp` / `.bak` / `.recovery` by suffix | Rejected | Cannot distinguish app data from an imported user file. |

## 6. Before/after behavior

| Operation | Before | After |
|---|---|---|
| Save a document beside an independent `.bak` / `.tmp` file | Companion could be consumed by recovery/cleanup | Companion bytes and identity remain unchanged. |
| Import a primary when its `.bak` / `.tmp` companion exists | Primary could be renamed unnecessarily | Only the exact destination path reserves a name. |
| Recover a write | Any fixed sibling could be treated as staging | Only a valid manifest mapped to that target is considered. |
| Remove a persistent recovery draft | Suffix match could target a user file | Only owner-manifest records for that item and suffix are removed. |

## 7. Import, Save, Rename, Delete, and recovery compatibility

- **Import:** collision selection checks only the exact candidate filename. Valid extensions and bytes are preserved.
- **Save:** writes a unique owned payload, validates it before publication, and retains a verified backup in the same owned operation when replacing an existing file.
- **Rename:** continues to use the shared sandbox coordination lock and rejects an occupied exact destination. Artifact ownership follows the stable file ID, not the document's name.
- **Delete:** the editor asks `FileService` to remove only manifest-validated artifacts belonging to the selected item. Independent `.recovery` siblings are not touched.
- **Recovery:** a valid owned backup can restore a missing/corrupt target; a valid first-save payload can be promoted when its target is absent. A valid committed target takes precedence and permits cleanup of its own transaction.
- **Save/repository ordering:** existing repository registration and coordination behavior remains; no filesystem-plus-Drift ACID transaction is claimed.

## 8. Legacy artifact handling

Unowned sibling `.tmp`, `.bak`, `.recovery`, `.recovery.tmp`, and `.recovery.bak` files are treated as unknown user data. They are never deleted, overwritten, or adopted based on suffix alone.

This is intentionally conservative. A genuine draft created by the previous suffix-based implementation may remain on disk without being offered automatically by the new editor. Its bytes are preserved for manual recovery, but automatic legacy-draft migration is **not verified or implemented** because safely distinguishing it from an independent imported file is impossible with the available metadata.

## 9. Concurrency

The existing directory-scoped advisory coordination lock is reused for import, save, rename, and sandbox artifact operations. The lock file is persistent by design; deleting it could make cooperating processes lock different file objects. In-process path locks continue to serialize same-target operations. Tests cover concurrent writer/service behavior and companion collisions around import/save/rename/delete.

The coordination is advisory: an external process that does not participate in the lock can still race filesystem operations.

## 10. Failure-injection coverage

The focused tests cover validator failure, invalid or incomplete owned transaction data, recovery from valid owned backup/payload, committed-target precedence, retry, legacy collision preservation, namespace-name collision, symlink refusal, and concurrent operations. Sandbox tests check repository rows and exact file bytes. Android integration checks the import/save/rename/delete journey and app-owned versus independent recovery artifacts.

Filesystem-level failures such as persistent device I/O failure at every individual create/rename/delete syscall are not all injectable through the current writer abstraction. The implementation leaves verified recovery material in place when cleanup cannot complete; exhaustive power-loss testing was not available.

## 11. Source and data integrity

The tests assert exact synthetic payload bytes and repository registration, rather than only asserting that operations do not throw. The independent companion is checked after save and after primary rename/delete. Source files used by the tests remain unchanged where the operation is expected to be non-mutating.

No document engine, PDF renderer, OCR engine, or file-format implementation was changed.

## 12. Windows verification

The pre-fix adversarial probe reproduced the collision. After the fix, the focused host suite passed on Windows, including both import orderings for `.bak` and `.tmp`, exact primary naming, byte preservation, repository rows, repeated suffixes, sidecar ownership, and atomic writer recovery. Windows replacement behavior was exercised by the host tests.

## 13. Android verification

`integration_test/storage_safety_android_test.dart` passed **2/2** on the available Android emulator. The added journey imports `.bak` / `.tmp`, saves the primary, renames and deletes it, and checks companion bytes plus repository rows. It also verifies that deleting an app-owned `.recovery` does not remove an independent companion.

This is emulator coverage, not physical-device coverage.

## 14. iOS/macOS status

**NOT TESTED / BLOCKED by environment.** No macOS/iOS runtime was available. Windows and Android results are not treated as iOS/macOS validation.

## 15. Files changed

Production:

- `lib/core/src/files/app_storage_namespace.dart` — ownership marker and safe namespace lifecycle.
- `lib/core/src/files/atomic_file_writer.dart` — operation-scoped staging, manifest validation, recovery and cleanup.
- `lib/core/src/files/file_service.dart` — exact-path name reservation and owned persistent sandbox artifacts.
- `lib/src/screens/document_editor_loading.dart` — loads the recovery file resolved by `FileService`.
- `lib/src/services/local_document_library.dart` — template-use metadata now uses `AtomicFileWriter` instead of a fixed sibling `.tmp`.

Tests:

- `test/services/atomic_sidecar_ownership_test.dart` (new).
- `test/core/atomic_file_writer_test.dart`.
- `test/core/file_safety_test.dart`.
- `test/core/storage_contract_test.dart`.
- `test/engine_docx/docx_file_store_test.dart`.
- `test/engine_docx/word_draft_store_test.dart`.
- `test/services/library_recovery_test.dart`.
- `integration_test/storage_safety_android_test.dart`.

Full host output: `docs/reports/artifacts/task_05_9/host_test.log`.

## 16. PASS / FAIL / SKIPPED / BLOCKED

- **PASS:** `dart format` on changed Dart files.
- **PASS:** focused Windows host suite — **80 passed, 2 skipped, 0 failed**.
- **PASS:** Android emulator storage-safety integration — **2/2**.
- **PASS:** `flutter analyze --no-pub` — no issues found, exit code 0 (101.9 seconds).
- **PASS:** `git diff --check`.
- **SKIPPED:** 2 cases declared skipped in the focused host suite; they did not fail.
- **BLOCKED / NOT TESTED:** iOS/macOS and physical devices.

## 17. Full host suite

The complete host run finished with **774 passed, 25 skipped, 2 failed** (801 case results). Both failures are the explicitly identified **RA-04 lock-file assertions** in `test/word_pdf/word_pdf_storage_test.dart`: they expect temporary directories to be completely empty, but the directory correctly retains `.documentapp-operation.lock`.

The lock is required by the storage coordination protocol and must not be deleted to satisfy those assertions. Per task scope, RA-04 tests and print/storage behavior were not changed. The two failures are recorded in `docs/reports/artifacts/task_05_9/host_test.log` and are not RA-02 sidecar failures.

## 18. Performance impact

The new path writes and validates small ownership manifests and uses isolated operation directories. This adds filesystem metadata work compared with fixed sibling staging. No controlled before/after latency benchmark was run, so no speed improvement or quantified regression is claimed. The full host suite rewrote two unrelated benchmark timing artifacts; those artifacts were restored to their tracked contents and are not part of this task's changes.

## 19. Residual crash and TOCTOU risks

- A process crash between publishing a document and committing its Drift repository record is not a single ACID transaction; a valid file can be left without matching registration. This task did not add a cross-store journal.
- An uncooperative external filesystem writer can race after ownership/path validation; the app lock coordinates cooperating DocumentApp operations only.
- A crash during the old suffix-based format may leave ambiguous legacy artifacts. They remain preserved but are not automatically migrated.
- No forced power-loss, disk-full, physical low-memory, or multi-process OS-kill test was run.

## 20. Remaining issues and scope boundary

RA-02's tested `.bak` / `.tmp` deletion and import-name-collision paths are fixed. The remaining compatibility issue is automatic recovery of legacy suffix-only drafts; migration needs additional trustworthy ownership metadata and must not infer ownership from a filename. The two full-suite RA-04 test failures remain unchanged by design.

No RA-01 or Task 05.10 work was started. No dependencies or SDK versions changed, and no commit or push was made.
