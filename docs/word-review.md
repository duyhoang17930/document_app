# Word Review

Review commands mutate the editor/document, then use the existing immutable
snapshot, validation and atomic save pipeline. Review data is stored in DOCX,
not in the local author preference file.

## UI and supported behavior

- Track Changes enables recording new edits. Disabling it retains pending
  revisions. Recording, markup display and the selected revision are separate.
- Select a revision, or use Previous/Next Change, then Accept/Reject. Disabled
  buttons cannot decide an absent revision. The list shows author, date, type
  and affected text. Desktop selects inserted text; deletions use a caret at
  the deleted position and their original text remains in the review list.
- Accept All/Reject All requests every story on SuperDoc, and checks the
  resulting all-story catalog before reporting completion. The desktop fallback
  preflights every XML part and refuses the entire operation if it finds any
  revision it cannot resolve. Unsupported imported revisions are retained;
  desktop shows a visible capability notice.
- Show changes changes only the view. WebView additionally exposes All Markup,
  No Markup and Original using the engine's supported projections. Simple Markup
  is not exposed because the pinned engine does not provide that mode.
  Desktop text fields edit final text and show deleted text in the review list.
- Select text and choose Comment. The modal composer preserves editor selection;
  dismissing the composer does not create a comment. Comments work with tracking
  off. Desktop also permits caret comments. Previous/Next Comment selects and
  reveals the XML/model anchor. The list displays its current quoted text.
- The comment menu edits its text or deletes it. Plain text up to 20,000
  characters is supported, including literal HTML-like characters and newlines.
  Existing author and creation date survive editing. There is no account/ACL
  system in this offline editor: editable local comments have the document's
  editing permission.
- Author configures a local identity for new revisions/comments. It persists
  across editor instances in the app support directory. Existing imported
  authors are retained. Names contain 1–120 characters. No profile service exists
  in this app; the local identity is its offline fallback. The synthetic email
  `local@document.invalid` never contacts a service.

## UI → editor → DOCX

- `word_editor_review.dart`: actions, dialogs, selection, navigation and history.
  The native review projection is cached by package revision and view state;
  typing does not repeatedly parse it for each toolbar button.
- `word_editor_ui.dart` / `word_review_panel.dart`: toolbar and review list.
- `word_review.dart`: serializable discovery state; its IDs are editor/XML
  revision IDs, separate from dirty-state counters.
- `offline_word_review.dart`: request IDs, awaited success/failure, timeout,
  disposal and safe JSON encoding on the Flutter–JavaScript boundary.
- `tools/word_editor/src/review-actions.js`: pinned SuperDoc **1.47.2** public
  `doc.trackChanges.list/get/decide`, `doc.comments.patch/delete`, editor comment
  commands, `navigateTo`, document mode and markup preferences. Mutations use
  engine transactions/history; no parallel revision database is maintained.
- `docx_review.dart`, `docx_review_text.dart`, `docx_comments.dart`: desktop XML
  model, revision/property snapshots and comment parts/relationships/anchors.
  Text wrappers are distinguished from row/paragraph structural markers even
  though Word uses the same `ins` / `del` element names.
- `docx_run_utils.dart`: live properties remain before their `*PrChange`
  previous-properties snapshot in XML.
- `word_editor_persistence.dart` and the existing save coordinator: capture
  content, revisions, comments, settings and drawings together. A newer edit
  remains dirty when an older save completes. Save As uses that same snapshot.
- `docx_export_preserver.dart` / export XML policies: preserve opaque source
  parts and allow finite, recognized review extension records. Preservation
  validation has not been disabled. If the exporter omits all comment parts
  after deleting the last comment, the preserver retains declared **empty**
  parts only after verifying there are no remaining anchors/comments and the
  normal XML guard permits removing their supported records. Unknown payload
  still refuses the export; deleted comments are never resurrected.
- `word_review_identity.dart`: stores only the configurable offline author.

Desktop creates `w:ins`, `w:del`/`w:delText`, `w:rPrChange`, `w:pPrChange` and
`w:trackRevisions`. Comments use a comments part, content type, owner relationship,
`commentRangeStart`, `commentRangeEnd` and `commentReference`. Editing changes the
existing comment body; deletion removes its XML anchors/references across parts.

Native text, formatting and review mutations use full-package undo snapshots.
WebView uses SuperDoc transactions. Decisions can be undone; a saved file retains
its current review data but does not persist the editor's undo history.

## Anchors and imported data

Anchors are XML/model positions, not page coordinates. Text edits retain markers
and the WebView maps them through editor transactions. When a desktop decision
removes a revision containing comment markers, those markers are retained at the
removed content's original position as a collapsed anchor. Unrelated comments are
not deleted by a decision. A fully removed anchor in SuperDoc follows its own
comment decision effects; it is not reattached to guessed nearby text.

Native replacements currently produce independently decidable insertion and
deletion entries. WebView uses SuperDoc's logical grouping (including paired
replacements), with its model determining the decision target.

## Limits

- Desktop supports body text and run/paragraph formatting, including text in
  table cells. Its existing selection model spans one paragraph. Structural
  image/table/drawing edits do not synthesize tracked revisions.
- Desktop does not decide moves, paragraph/row structural markers, other
  property-change families or revisions in headers/footnotes. Bulk decisions
  fail before mutation when these occur. Existing XML stays in the package.
- Mobile text/paste/formatting use the editor's tracking machinery. Table row,
  cell, image insertion/deletion and image property tracking remain dependent
  on SuperDoc's supported transaction types; these are not a claim that every
  media operation is tracked. Existing ordinary media/drawing persistence remains
  covered by its own regression tests.
- Desktop does not delete comments in a document with modern comment extension
  relationships: repairing a thread graph is not supported there. It refuses
  before mutation. Replies, Resolve/Reopen, collaboration and thread editing
  are not added to the app's Review UI. Existing extension parts remain protected.
- Web bulk requests cover all engine-indexed revision-capable stories. A failed
  engine receipt or remaining indexed revision is an error, including partial
  completion. Unknown source constructs remain subject to export preservation
  checks; they are not treated as accepted merely because a list is empty.
- Actual mobile IME/composition, Android/iOS keyboards and Microsoft Word/WPS
  interoperability have not been tested in this environment. Browser Unicode
  tests do not establish real-device IME correctness.

## PDF policy

PDF shows final text without revision markup or comment balloons. Mobile uses
SuperDoc's final projection. Desktop hides review annotations in a **private
render snapshot** through `revisionView`, then invokes LibreOffice. It does not
accept/reject revisions, modify the live editor view or save those display
settings back to the source DOCX. The conversion dialog states this policy.
The separate save/conversion locks, cancellation and retry paths remain intact.

## Verification and fixtures

- `test/engine_docx/docx_review_test.dart`: XML decisions, formatting snapshots,
  structural guards, literal comment text, anchor edits, emoji and package reopen.
- `test/engine_docx/docx_review_pages_test.dart`: generated 1, 2, 5 and 12 page
  fixtures with Vietnamese, images, tables where present, headers/footers and
  drawing data; verifies resource bytes, review data, reopen and rejection.
- `test/engine_docx/word_review_identity_test.dart`: durable local identity.
- `test/engine_docx/offline_word_review_test.dart`: bridge and tracking persistence.
- `test/widgets/word_review_flow_test.dart`: toolbar → model → Save-and-exit/reopen.
- `tools/word_editor/tests/review.spec.js`: actual bundled engine decisions,
  projections, comment edit/delete, preserved selection, undo/redo, anchors,
  native export bridge and repeat reopen.
- `test/word_pdf/word_review_interop_test.dart`: actual local LibreOffice opens
  and rewrites the app-generated DOCX, which is imported back and rejected;
  verifies authors/comments plus final PDF and unchanged source bytes.
  This is **LibreOffice interoperability**, not a Word-generated fixture or a
  Microsoft Word compatibility certificate.

To keep the interoperability artifacts for manual opening:

```sh
flutter test --no-pub --dart-define=REVIEW_ARTIFACT_DIR=/tmp/document-app-review-acceptance test/word_pdf/word_review_interop_test.dart
```

Expected artifacts: `review.docx` contains pending OLD→NEW and a comment by
Reviewer B; `libreoffice-roundtrip.docx` retains those items after LibreOffice;
`final.pdf` shows NEW REVIEW TEXT without OLD or comment balloons.

Restart the app after rebuilding `tools/word_editor` with `npm run build`.
Hot reload does not replace the running WebView's JavaScript.

## Official references

- [Microsoft: Track changes](https://support.microsoft.com/en-us/word/training/track-changes-in-word)
- [Microsoft: Revision element semantics](https://learn.microsoft.com/en-us/office/open-xml/word/how-to-accept-all-revisions-in-a-word-processing-document)
- [Microsoft: Comment parts and anchors](https://learn.microsoft.com/en-us/office/open-xml/word/how-to-insert-a-comment-into-a-word-processing-document)
- [Microsoft: Revision view](https://learn.microsoft.com/en-us/dotnet/api/documentformat.openxml.wordprocessing.revisionview)
- [SuperDoc: Tracked changes](https://docs.superdoc.dev/document-api/tracked-changes/)
- [SuperDoc: Comments](https://docs.superdoc.dev/document-api/comments/)

Current SuperDoc web documentation describes its latest API. The installed
1.47.2 declarations and bundled implementation were checked as the authority for
this integration, including all-story scope and receipt handling.

## Results from this implementation session

- `flutter analyze --no-pub`: clean.
- Word/OOXML/UI/PDF regression: **195 passed** in one run. The later last-comment
  preservation fix was verified with **36 affected tests**, the actual native
  bridge and browser export/reopen. The expanded Review widget flow also passed.
- Browser: **12 distinct scenarios passed** across the regression run and the
  additional Unicode/formatting case; the extended last-comment native
  preservation scenario passed after its fix.
- JavaScript production bundle: rebuilt successfully.
- LibreOffice round-trip and final-PDF checks: passed. Both original and
  LibreOffice-returned sample packages contain one insertion, one deletion and
  one comment, retaining Reviewer B. Rejecting the returned revisions restores
  OLD REVIEW TEXT; PDF contains NEW REVIEW TEXT and no OLD/comment balloon.
- Linux application build was attempted but could not generate build files:
  this environment has no `clang++` selected by Flutter's CMake toolchain.
  This is not a successful native application build.
- Microsoft Word/WPS and real Android/iOS devices: **not tested**.
