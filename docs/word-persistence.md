# Word persistence

DOCX sessions now coordinate private autosave drafts with Save and Save As.
See [DOCX autosave and recovery](word-autosave-and-recovery.md) for scheduling,
revision ownership, recovery, lifecycle and responsiveness.

Task 3 uses `DocxFileStore` as the shared persistence boundary for the Flutter
editor and the SuperDoc WebView bridge. It builds on the DOCX preservation
policy rather than replacing that policy.

## Save and validation

- A native save copies the current package parts before awaiting compression.
  Compression and ZIP/XML validation run in worker isolates.
- The WebView bridge preserves the source's protected content and validates
  the returned DOCX. Empty, malformed, CRC-corrupt, or structurally invalid
  results fail instead of being reported as successful exports.
- Validation checks ZIP payload CRC, required manifests, the main Word
  document/body/content type, internal relationship targets, story references,
  and well-formed XML parts. It is not complete OOXML schema validation or a
  guarantee of matching Microsoft Word layout.
- `AtomicFileWriter` flushes a sibling `.tmp`, validates the actual staged
  bytes, creates and flushes `.bak`, then renames the staged file over the
  target. Invalid staged data never replaces the source.
- Only a successful storage commit updates the saved XML/revision. A newer
  edit arriving during that commit remains dirty and prevents Save and exit
  from closing the editor. Save as and export never mark the original saved.
- Save as appends `.docx` when needed and validates the staged import too.
  Imports are serialized per root, use unique names, and reserve names with
  pending `.bak`/`.tmp` artifacts.
- Metadata is updated after a document commits. Metadata persistence uses an
  atomic writer; a metadata error is reported separately from a document-save
  failure. Cancelling or failing Save as releases the UI save lock.

The mobile export comparison treats unprefixed XML attributes as having no
namespace, even when a document declares an unrelated default namespace.
Content-control bodies are checked recursively; their opaque properties remain
protected, with equivalent `docPartUnique` true values normalized. Redundant
`rtl=false` flags may normalize only when neither package has an RTL property
that could supply inherited formatting, including in styles.

Before comparison, stable paragraph IDs identify tables whose omitted
`tblGridChange` history can be restored from the source. The same identities
allow restoration of field-instruction whitespace trimmed by the exporter.
Ambiguous matches and changed field commands still fail preservation checks.
These repairs do not replace edited text with source text.

For an authorized local reproduction, run
`WORD_SAVE_SOURCE=/absolute/path/to/document.docx npm test -- save-document.spec.js`
from `tools/word_editor`. This optional test edits a copy, exports through the
Dart bridge, writes through `DocxFileStore`, reopens, and saves again. Never
commit a user's document as a fixture or log its XML contents.

## Recovery

Before opening a Word file, and while reloading document-library records:

1. If the target is valid, retain it and remove stale sidecars. A crash after
   rename must not roll a successfully saved document back to an older backup.
2. If the target is missing or invalid, restore a validated backup through a
   flushed staging file and rename.
3. If both target and backup are absent, a validated staged first save can be
   promoted to the target.
4. If no valid recovery candidate exists, report an error and retain artifacts.
   Permission/I/O errors are not treated as evidence of corrupt content.

An empty source is no longer silently replaced with a new document. Recovery
does not reconstruct keystrokes that never reached a save snapshot.

Cleanup errors after a successful commit do not mark the document unsaved.
Save/recovery operations on the same normalized path are serialized across
writer instances in the app's storage isolate. Independent processes/isolates
must not write the same document concurrently. This is process-interruption
recovery, not a guarantee against hardware failure or loss of filesystem
directory metadata during power failure.

## Engine integration

`DocxEngine.open` recovers and validates before constructing a model.
`DocxEngine.save` writes a captured snapshot through `DocxFileStore`.
`DocxEngine.export(model, 'docx')` creates a unique temporary directory under
the platform temporary directory and returns its `document.docx` URI. The
caller owns that copy and should remove its temporary directory after use.
Other export formats remain explicitly unsupported.

## Verification

```sh
flutter analyze --no-pub
flutter test --no-pub
cd tools/word_editor
npm test -- tests/preservation.spec.js --workers=1
```

The tests cover rejected/corrupt saves, CRC, backup I/O failure, interrupted
states, committed targets with stale backups, first-save recovery, concurrent
writes/imports, immutable snapshots, failed bridge responses and retries,
Save as/cancel, failed Save and exit, and edits arriving during a save.
The browser test exports through the native bridge and reopens the result.
Real Android/iOS device validation is still a release gate.
