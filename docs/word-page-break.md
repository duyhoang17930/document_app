# DOCX page break

**Shift + Enter** is the product's custom page-break shortcut. **Ctrl + Enter**
(and the existing macOS modifier equivalent) also inserts a page break.
**Insert → Page break / Chèn → Ngắt trang** invokes the same operation for touch
keyboards. Ordinary Enter and soft-keyboard paragraph input keep their existing
behavior. This is not the standard Word meaning of Shift + Enter.

## Data and commands

WebView uses the installed **SuperDoc 1.47.2** public
`active.commands.insertPageBreak()` command, verified in its type declarations
and bundled HardBreak implementation. It inserts a `hardBreak` atom through
`insertContent`, replacing a text selection in the same engine transaction.
The command maps anchors, updates dirty/autosave state and uses engine history.
The resulting OOXML is an inline `<w:br w:type="page"/>`; content is not moved
by inserting blank paragraphs, spacing or fixed-height placeholders.

The native desktop fallback inserts that same Word break at the exact selection
range, preserves run properties and non-text content, and uses the existing
full-package command history. Tracking records the break as `w:ins`; selected
text becomes `w:del` unless cancelling the author's own insertion. Its history
entry preserves the caret offset across undo/redo. Explicit native page
navigation now includes break offsets within a paragraph, including trailing
and repeated page breaks, instead of assuming a break only affects the next
paragraph.

Save, autosave drafts and Save As capture the live package through the existing
snapshot/atomic-save path. The PDF renderer receives the same actual break.

## Export compatibility fix

SuperDoc 1.47.2 tracks inserted break atoms in memory, but its break exporter
omits their tracking marks. This was reproduced by checking the saved XML:
the deletion survived while the inserted page break lost its `w:ins`.

`tools/word_editor/superdoc-break-revisions.js` is a Vite transform scoped to
that exact version/source shape. The break translator delegates existing
`trackInsert`/`trackDelete` marks to SuperDoc's existing revision translators,
just as its neighboring inline-atom translator does. This retains the editor's
own revision IDs, author/date, export ID mapping and final/review behavior.
It does not maintain a separate revision store or patch live editor state.
Both insertion and deletion of break atoms use this path. The same guarded
patch includes break atoms in the importer's supported tracking-mark targets,
so reopening retains their revision marks and Accept/Reject semantics.

The production build fails if the dependency version or expected translator
shape changes, or if the patch was not applied. Review/remove the patch when
upgrading SuperDoc; do not remove its regression test merely to allow a build.
`node_modules` is not modified.

## Scope, input and scrolling

- Keyboard handling is scoped to the document editor's focused input. Comments,
  dialogs and other input fields retain their own behavior.
- Composition events, `isComposing`, ProseMirror's composing flag and key code
  229 are respected. Native Flutter checks its active composing range.
- A physical key is consumed once at keydown; its matching beforeinput is
  suppressed. Repeated keydown does not add extra breaks while held.
  WebView shortcuts are not also handled by Flutter's native paragraph fields.
- The toolbar awaits its request/result through the existing media bridge.
  Refused commands do not report success or fall through to a normal newline.
- Table cells, selections crossing tables, header/footer/note editors and
  non-text selections are refused before mutation. Inline breaks in tables
  need not create a page in Word; the app does not pretend otherwise.
- WebView reuses the existing painted-caret/layout-settling viewport logic. It
  reveals only the new caret as needed after layout rather than repeatedly
  calling next-page navigation or blurring/refocusing the document.
- Desktop's fallback remains a **continuous editing view**, not a complete
  paginated Word renderer. Its file contains real page breaks and its explicit
  page counter honors them; full visual page layout is provided by WebView and
  PDF. No artificial blank-space page simulation was added to the fallback.

## Validation

- `test/engine_docx/docx_page_break_test.dart`: start/middle/end offsets,
  exact replacement of repeated newlines, snapshot restore, tracking
  accept/reject, comment preservation, table refusal, Save As, reopen and
  actual LibreOffice PDF pagination. The PDF test checks that BEFORE and AFTER
  appear on separate pages.
- `test/widgets/word_page_break_test.dart`: simulated physical shortcut,
  native caret/page counter, Insert button, dirty state, undo/redo,
  composing guard and automatic draft capture without overwriting the source.
- `tools/word_editor/tests/page-break.spec.js`: actual Chromium key events,
  document boundaries, selected-text replacement, Vietnamese/emoji, native
  export bridge, reopen, tracking markup in ZIP/XML, accept/reject after reopen,
  duplicate beforeinput, other inputs, table refusal and a twelve-page viewport
  scenario with simulated keyboard resizing.

Run `npm run build` in `tools/word_editor`, then restart the app; hot reload does
not replace the JavaScript already running inside a WebView.

Real Android/iOS IMEs, Bluetooth/USB keyboards on devices, and Microsoft Word/WPS
have not been exercised here. Simulated browser and Flutter events do not
establish real-device keyboard correctness. LibreOffice tests establish only
that renderer's behavior for the tested DOCX fixtures.

## Changed integration files

- Web input/command: `tools/word_editor/src/mobile-input.js`,
  `tools/word_editor/src/page-break.js`, `tools/word_editor/src/main.js`.
- Version-scoped import/export fix: `tools/word_editor/superdoc-break-revisions.js`
  and `tools/word_editor/vite.config.js`; generated `assets/word_editor/index.js`
  and `assets/word_editor/fonts.js` are rebuilt.
- Native model: `lib/engines/docx/src/docx_page_break.dart`,
  `docx_document.dart`, `docx_review_text.dart`, `docx_review.dart`.
- Focus, keys and page offsets: `lib/engines/docx/src/docx_engine.dart`.
- Bridge/UI/history: `offline_word_controller.dart`, `document_editor_page.dart`,
  `word_editor_ui.dart`, `word_review_panel.dart`, plus English/Vietnamese ARBs
  and generated localization classes.
- New tests: the three test files listed above.
