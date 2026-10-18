# DOCX autosave and recovery

DOCX sessions use one save coordinator for manual Save, Save As and private
drafts. The source is still saved through `DocxFileStore` and
`AtomicFileWriter`; their validation, staging, flush, backup and atomic rename
contract remains in place. There is no backend, cloud storage or editor upgrade.

## Scheduling and revisions

`WordAutosaveConfig` centralizes the defaults: 2 seconds of inactivity,
15 seconds maximum wait during continuous changes, and 3 seconds before retry.
The maximum wait is a scheduling deadline, not a guarantee that a slow export
or filesystem commit finishes in 15 seconds. No export runs per character.
Text/document changes and committed ink changes schedule drafts; selection,
scroll, zoom and toolbar visibility do not. Drawing JSON is cached rather than
serialized again for every text or selection notification.

Only one pipeline runs for a document key, including across coordinator
instances in this process. Changes during a save collapse into one pending
draft request. A manual request runs after the current operation, before the
pending draft, and takes a fresh snapshot. Repeated pending source saves are
coalesced. Atomic commits already in flight are allowed to finish.

A snapshot includes immutable DOCX bytes, the native XML or web text revision,
ink JSON, copied drawing-resource sources and a conservative session revision.
Native package parts are copied before awaiting compression. SuperDoc 1.47.2
prepares document JSON before calling its asynchronous serializer. The browser
test deliberately pauses that serializer, types more text, then reopens both
exports through the real Dart preservation/validation bridge.

Source, draft and current revisions are separate. Draft success does not clean
the source. A source commit marks only its captured XML/web revision and ink as
saved. Later edits remain dirty. Save As captures through the same coordinator,
creates a separate file and keeps the original session and its dirty state.
Metadata is updated after a successful source commit; its failure is reported
separately. Failed export, validation or storage never reports source success.

## Draft storage and recovery

Drafts live under `getApplicationSupportDirectory()/word-drafts`, outside the
document library. Their filenames are SHA-256 hashes of the stable FileItem ID,
not document names. `crypto` 3.0.7 was already resolved transitively and is now
declared directly without changing its version.

Each draft is a complete validated DOCX with its recovery manifest embedded in
`word/document-app-draft.xml`. Manifest and payload are one atomic write, so a
crash cannot pair one revision's manifest with another revision's bytes. The
manifest records document ID, source fingerprint, payload fingerprint, session,
revision and whether the snapshot has source changes. Images, tables, ink,
supported review data and opaque OOXML parts follow the existing complete DOCX
pipeline. Invalid exports cannot replace the last good draft.

Opening first recovers and validates the source, then checks the private draft:

- A valid draft with unsaved changes offers Restore or Discard. Restore opens
  the draft in a dirty editing session and leaves the source unchanged.
- A damaged draft opens the valid source with a status message.
- A changed source fingerprint offers discarding the draft or opening the
  source while retaining the conflicting draft. The latter pauses autosave for
  that session to avoid replacing the retained draft. It never merges the draft
  onto a different source version. Source Save also checks the source fingerprint
  again before writing; Save As remains available.

Source snapshots remove the recovery manifest and include covered session
revisions in `word/document-app-save.xml`. Coverage is retained across subsequent
sessions. This handles a crash after source commit but before draft cleanup.
Cleanup checks both session identity and revision, so an old save cannot delete
a newer draft. A clean snapshot after undo also supersedes the older dirty
draft without resurrecting undone edits on reopen.

Explicit Discard and exit waits for the current draft write, cancels pending
requests, then deletes the draft. The closing state ends before route animation.
Discard failures keep the editor open and are reported instead of silently
claiming that the draft was removed.

## Responsiveness and lifecycle

Autosave has no editor overlay and does not disable input, undo or zoom. Source
Save also permits editing during compression, validation and disk I/O. Media
mutations are blocked during snapshot capture because they change package
resources; closing a session blocks conflicting actions.

Web export no longer blurs the document, disables pointer events or waits for an
animation frame. It waits for IME composition using task timers, preserving
focus and Vietnamese input. Native capture similarly waits for document IME,
not a Save As filename field. Existing transport timeouts remain in place.

ZIP/XML preservation, validation, SHA-256 and draft manifests run in Dart worker
isolates. Flutter ink preview painting still uses Flutter canvas/raster APIs.
SuperDoc serialization remains JavaScript on the WebView thread: Dart isolates
do not move that work. Synchronous JS serialization can still cause a noticeable
frame delay for large documents even though no UI lock is installed.

Inactive/paused lifecycle events request a best-effort draft flush. Debounced
autosave is the primary protection, not a shutdown callback. Background timers
can be throttled or suspended; killing the process may lose the last pending
keystrokes or an unfinished drawing gesture.

## Validation and measurements

New tests cover fake-time scheduling, selection filtering, coalescing, shared
pipelines, manual priority, stale revisions, retries, rich DOCX draft recovery,
corrupt/conflicting drafts, discard, source-commit crash coverage, IME, lifecycle,
typing during a draft write and reopening/saving twice. Existing save, media,
drawing, preservation, atomic-writer and application tests remain regression
coverage. Widget tests inject private temporary draft roots.

Commands:

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=1
cd tools/word_editor
npm run build
npm test -- --reporter=line
```

`OfflineWordController.lastExportMetrics` records JS export wall time separately
from Dart work; it contains only request/revision numbers, timings and byte count.
The coordinator records capture and commit wall times and its current phase.
Browser metrics are saved as `export-metrics.json` in ignored test output.
These are fixture/host measurements, not Android/iOS performance guarantees.
Verified on 2026-10-18: analysis clean, all 164 Flutter tests passed (2m12s,
concurrency 1), and 36 browser tests passed (1.5m). The optional external-document
reproduction test was skipped because `WORD_SAVE_SOURCE` was not set. The Vite
bundle rebuilt successfully; its existing large-chunk warning remains.

The browser fixture exported 6,082 bytes with 177.7 ms JS export wall time.
Its 583.5 ms total includes deliberate simulated IME waiting. In the native
widget document, two source saves measured 300/302 ms capture and 2,314/4,150 ms
commit, including source fingerprint checks, validation, storage and cleanup.
These timings do not assert identical UI-thread CPU time or representative
large-file performance. Input during a pending draft write and during JS
serialization was verified separately by controlled concurrency tests.

Real Android/iOS, large documents, large ink payloads, OS process termination and
background execution under device-specific power management remain device
validation work. The conservative export guard can still reject unsupported
documents; its protection has not been bypassed for autosave.

## Changed files

- `lib/engines/docx/src/persistence/`: coordinator/config and draft store/codec.
- `document_editor_page.dart`, `word_editor_persistence.dart`,
  `word_editor_recovery.dart`, `word_editor_ui.dart`: session integration,
  recovery, status and independent input/save state.
- `offline_word_controller.dart`: content-only notifications, restored dirty
  state and export timing data.
- `tools/word_editor/src/main.js`, `style.css`, rebuilt `assets/word_editor/`:
  focus-preserving export, IME waiting and timings.
- Vietnamese/English ARB files and `app_localizations.dart`: draft/recovery states.
- `pubspec.yaml`, `pubspec.lock`, package-license matrix: direct existing crypto.
- `word_save_coordinator_test.dart`, `word_draft_store_test.dart`,
  `word_autosave_ui_test.dart`, `tools/word_editor/tests/autosave.spec.js`: new tests.
- Existing Word save/drawing/media/toolbar/widget tests: isolated draft roots.
