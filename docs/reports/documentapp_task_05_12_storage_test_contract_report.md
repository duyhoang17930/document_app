# TASK 05.12 — Storage Test Contract Regression

## Verdict

**PASS.** Both RA-04 failures now pass with a narrow storage assertion. The persistent coordination lock is accepted only at its exact sandbox-root path as a zero-byte regular file. Output files, staging/recovery artifacts, unexpected directories, and repository rows remain part of the assertion.

This task changed tests and evidence only. No production storage code, repository code, lock implementation, UI, or document engine was changed.

## 1. Baseline reproduction

Ran the original test source from `HEAD` as a temporary test copy before validating the fix:

| Test | Result before fix | Failure |
|---|---|---|
| `corrupt staging and metadata failure publish no result, then retry succeeds` | Fail | Line 144 expected an empty directory; actual listing contained only `.documentapp-operation.lock`. The empty-repository assertion immediately before it passed. The later metadata-failure and retry steps were therefore not reached. |
| `cancel during metadata commit removes the new file and registration` | Fail | Line 189 expected an empty directory; actual listing contained only `.documentapp-operation.lock`. The empty-repository assertion immediately before it passed. |

Both entries were reported by the test runner as regular files. No output or staging file appeared in either listing. The old assertion did not record the lock's length/hash; the updated contract explicitly verifies length `0`.

Full reproduction output: [`ra04_baseline_windows.log`](artifacts/task_05_12/ra04_baseline_windows.log).

## 2. Root cause and storage contract

`AtomicFileWriter.withDirectoryLock()` opens `.documentapp-operation.lock` in append mode, locks its file handle, then unlocks and closes the handle. It deliberately leaves the file in place so cooperating instances/processes continue to lock the same filesystem object. Removing it after an operation could let another process create and lock a different object while an existing handle still refers to the old one.

The RA-04 tests used `directory.list().isEmpty`, which treated this valid coordination file as equivalent to an orphaned document or failed transaction.

## 3. Assertion changes

The new test-only helper checks the filesystem and repository together:

- The expected entry map is exact. Rollback/cancel expect only `.documentapp-operation.lock` with length `0`.
- Each entry must have the exact expected name and be a regular file; a directory or symlink at the lock path fails.
- Every unlisted root entry fails, including arbitrary hidden files and `.documentapp-storage-v1`.
- An unlisted directory fails at the root, so any nested transaction/staging content remains visible to the assertion.
- Repository row IDs and counts must exactly match the expected set; a stale row fails.
- Successful retry uses an expanded exact map for the lock and final PDF, checks the saved PDF bytes, and checks the one expected repository ID.
- Input PDF bytes are compared with an immutable snapshot after failure/cancel paths.

No lock is deleted before assertion. No suffix-wide or hidden-file allowlist was introduced.

## 4. Negative controls

The cleanup assertion was deliberately exercised against eight isolated synthetic sandboxes. Each was rejected:

1. Orphan output PDF.
2. Unowned `.tmp` file.
3. Unowned `.bak` file.
4. Unowned `.recovery` file.
5. Unfinished `.documentapp-storage-v1/operations/...` transaction directory.
6. Orphan repository row.
7. Arbitrary unexpected file.
8. A directory at the coordination-lock path instead of the expected regular file.

These fixtures are created under a unique system temporary directory and removed by test teardown; they do not touch user documents.

## 5. Rollback, cancellation, and retry

- Corrupt staged PDF: no repository row or output remains; only the zero-byte coordination lock is allowed.
- Metadata persistence failure: rollback leaves no row/output/transaction artifact; the same exact cleanup assertion passes.
- Retry after failure: succeeds, saves bytes equal to the input snapshot, and registers exactly the returned file ID.
- Cancellation during metadata commit: repository and output are removed; only the correctly typed zero-byte lock remains.
- Source bytes remain unchanged after failure and cancellation.

## 6. Verification

| Check | Result |
|---|---|
| Baseline original test file | 3 passed, 2 RA-04 failures reproduced |
| Updated `word_pdf_storage_test.dart` | **6 passed, 0 failed**; includes all eight negative controls |
| Focused Task 05.1–05.11 storage regressions | **70 passed, 3 skipped, 0 failed** across seven suites |
| Full host suite | **787 passed, 26 skipped, 0 failed** |
| `flutter analyze --no-pub` | **No issues found** |
| `dart format --output=none --set-exit-if-changed` | Pass; 0 files changed |
| `git diff --check` | Pass; Git emitted only existing LF/CRLF notices for prior dirty files |

Compared with the Task 05.11 full-host baseline (**784 passed, 26 skipped, 2 failed**), the final run turns both RA-04 failures into passes and adds the negative-control test: **787 passed, 26 skipped, 0 failed**.

The focused Windows storage suites had 3 skipped cases; the same-name-rename symlink case explicitly reports that creating symlinks requires Administrator privileges. The full host suite passed. No Android or iOS run was needed for this test-only contract correction; platform storage implementation was unchanged.

Full host output: [`full_host_test.log`](artifacts/task_05_12/full_host_test.log). Updated focused output: [`ra04_after_focused_windows.log`](artifacts/task_05_12/ra04_after_focused_windows.log).

## 7. Full-suite artifact preservation

The full suite rewrote two benchmark JSON files that were clean before the run. Their original bytes were snapshotted before execution and copied back after the run; SHA-256 matched the snapshots:

- `docs/reports/artifacts/images_to_pdf_benchmark/after_metrics.json` — `A4D5A7ED5251747D881F5BBEB629F936DBC787C241960740A9C05E4A285399CD`.
- `docs/reports/artifacts/office_pdf_benchmark/after_metrics.json` — `F3FB1A07F9DA895F7604BA6ACA50F9B9BE18103F6A21EB06552086EE71EFB369`.

The full-suite log and Task 05.12 evidence are retained. Pre-run snapshots were removed after the byte-for-byte restore was verified.

## 8. Files changed for Task 05.12

- `test/word_pdf/word_pdf_storage_test.dart` — exact lock/file/repository contract, source-byte and retry checks, plus eight negative controls.
- `docs/reports/documentapp_task_05_12_storage_test_contract_report.md` — this report.
- `docs/reports/artifacts/task_05_12/ra04_baseline_windows.log` — original failures.
- `docs/reports/artifacts/task_05_12/ra04_after_focused_windows.log` — updated focused run.
- `docs/reports/artifacts/task_05_12/full_host_test.log` — full host run.

Pre-existing dirty changes from Tasks 05.9–05.11 were preserved. No reset, clean, checkout, commit, or push was performed.

## 9. Limits

- Baseline test output did not capture the lock's byte count or hash; the original assertion failed before reporting file metadata. The final test directly verifies the allowed lock is exactly zero bytes.
- Windows symlink coverage in the same-name rename suite requires Administrator privileges and was skipped; that suite's other checks passed.
- No production implementation changed, so this task adds no new claim about cross-process locking beyond the existing file contract.
