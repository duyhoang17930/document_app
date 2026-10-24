# Offline Word editor

Track Changes, comment navigation and review persistence are documented in
[Word Review](word-review.md).

Image and table editing, supported operations and validation are documented in
[Word images and tables](word-images-and-tables.md).

Save, Save as, export validation, and interrupted-save recovery are documented
in [Word persistence](word-persistence.md).

Android and iOS use the bundled SuperDoc 1.47.2 editor in a WebView. The assets,
fonts and document are served through a token-protected, loopback-only HTTP
server. No external document service is required. Desktop uses the Flutter
structured editor fallback.

SuperDoc 1.47.2 is pinned because its editor engine is open source under AGPL-3.0.
Its license and the bundled font licenses are in `tools/word_editor/public` and
are copied into `assets/word_editor`. Distribution must comply with these
licenses, including the applicable source disclosure requirements. Later engine
versions must be reviewed separately before upgrading.

Rebuild the bundled assets after changing JavaScript or CSS:

```sh
cd tools/word_editor
npm ci
npm run build
npx playwright install chromium
npm test
```

`npm run build` also creates precompressed `.gz` copies of bundled JavaScript
and CSS. The local loopback server serves those copies when WebView advertises
gzip support; it falls back to the original asset otherwise. Keep both the
source assets and generated compressed copies in the Flutter asset bundle.

Restart the Flutter application after rebuilding assets; hot reload does not
reload an already open WebView document.

`src/mobile-viewport.js` coordinates one focus-scroll correction for the hidden
input with keyboard viewport resizing. Dragging, scrolling and typing cancel
stale tap recovery. Window/visualViewport changes and Flutter's Android metrics
notification share one settling job. After resizing, it uses painted caret
geometry to reveal the caret only when the keyboard first opens or the user
inserts/deletes text while the caret is outside the visible area. Android
reports whether its keyboard is visible; browser tests infer this from viewport
shrinkage. Moving the caret by tapping or navigation keys preserves the current
viewport, including when the caret moves offscreen. Typing in a visible line
also preserves the viewport. Intentional scrolling cancels pending correction;
subsequent text input reveals the latest caret with minimal movement. There is
no continuous centering or extra padding at document ends. Keyboard insets are
not subtracted twice, and continuous typing does not restart the settling delay.

Caret scrolling also waits for `PresentationEditor.onLayoutUpdated` after a
document change. `src/caret-layout.js` tracks the active editing story and the
document represented by the most recent completed layout. Before scrolling,
the coordinator checks stable viewport geometry, the current selection head,
and agreement between layout coordinates and the mounted selection overlay.
While waiting, it holds the captured scroll position against incidental engine
scrolling. It waits up to 1.5 seconds for usable geometry; a timeout skips reveal
instead of scrolling to a stale position. A new tap, drag or wheel cancels the
previous job. Tap hit testing remains owned by SuperDoc, which accounts for
document zoom and host offsets; the app does not apply a second conversion.

Debug Flutter builds enable a local ring buffer of 120 geometry events. It
records tap coordinates, hit-tested positions, logical selection offsets,
painted caret bounds, nested scroll offsets, zoom, CSS viewport measurements
and Flutter WebView bounds/insets. It does not capture document text. In a
WebView debug console, read `window.wordEditor.viewportDiagnostics.read()`;
use `.enable(false)` to disable and clear it. Geometry timeouts also print a
`[WordViewport]` record to the Flutter console. Release builds leave this
diagnostic buffer disabled unless explicitly enabled through the debug API.

`src/mobile-input.js` routes native `beforeinput` paragraph/line-break actions
through the editor's Enter keymap, while leaving composing input to the IME.

The browser regression suite covers lower-page touch, mobile Enter, physical
Enter, images, tables, explicit page breaks and DOCX export. Viewport tests
also exercise focus recovery cancellation, nested scroll positions, animated
viewport resizing, visualViewport-only keyboard changes, typing during resize,
delayed/mismatched caret geometry, zoom and an offset editor host. Flutter tests cover
XML preservation, the export bridge, and save/discard/cancel exit flows. Browser
mobile emulation does not replace testing real Android/iOS keyboards.

The native font and color palettes preserve the editor selection while their
sheet is open. Text highlighting uses the text command directly so it does not
shade an entire table cell. Clipboard text goes through Flutter's clipboard;
paste inserts literal text, including strings containing HTML-like markup.
Regression tests check color/highlight XML in an exported DOCX as well as
selection, highlight removal, and undo/redo.

The desktop fallback tracks a text range inside the active paragraph or table
cell. Formatting splits runs at selection boundaries, and caret formatting is
applied to subsequently inserted text. Its separate text fields do not support
one continuous selection across multiple paragraphs. Bullet and decimal lists
use Word numbering parts, relationships, and content types rather than text
prefixes.

DOCX layout compatibility depends on the engine and available fonts. Bundled
Carlito, Caladea and Liberation fonts substitute common Microsoft fonts. Complex
Word features and exact pagination need representative document/device testing;
this integration does not guarantee identical rendering of every Word file.

## DOCX preservation on edit and export

The desktop text patcher retains untouched break/tab elements, including page,
column, clear and extension attributes. XML matching uses namespace URIs rather
than the spelling of the prefix. Default-namespace Word attributes receive an
explicit binding, and UTF-16 XML is decoded before patching; changed XML is
serialized with a matching UTF-8 declaration. Opaque subtrees are excluded from
the text projection. Formatting preserves extension attributes and children on
properties it updates.

Both mobile Save and Save as use `OfflineWordController` with the original
document bytes. Before returning an export, an isolate restores opaque package
parts byte-for-byte, reconciles their relationships/content types and checks
internal targets and story relationship references. Existing media, embeddings,
custom XML, font resources and metadata outside the editable part set remain
source-owned. Editable stories and definitions are discovered through Word
relationships, including nonstandard part names.

Protected XML includes extension namespaces, fields/content controls, and Word
elements outside the explicit export policy. If the exporter drops or changes
a protected subtree, or remaps a retained relationship ID incompatibly, export
fails before file storage receives bytes. This conservative policy may refuse
some complex documents; it does not attempt to guess where lost XML belongs.
Changes to supported text/formatting are allowed, including intentional deletion
of a page or column break. Original bytes are retained for the lifetime of the
editor session, so repeated saves do not erode opaque source resources.

The preservation Playwright test exercises edit → SuperDoc export → the actual
Flutter bridge → package inspection → browser reopen → second export. It
requires `flutter` on PATH in addition to Chromium, Node and Python. It compares
opaque bytes and image bytes, table cells, header/footer text, page breaks and
relationship targets. Export artifacts are written under ignored `test-results`.

The custom **Shift + Enter** page-break command, mobile Insert button,
tracking compatibility patch and verification are described in
[word-page-break.md](word-page-break.md).
