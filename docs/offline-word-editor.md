# Offline Word editor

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

Restart the Flutter application after rebuilding assets; hot reload does not
reload an already open WebView document.

`src/mobile-input.js` preserves the viewport when the paginated editor focuses
its hidden input after a tap. Dragging and scrolling cancel that restoration.
It routes native `beforeinput` paragraph/line-break actions through the editor's
Enter keymap, while leaving composing input to the IME.

The browser regression suite covers lower-page touch, mobile Enter, physical
Enter, images, tables, explicit page breaks and DOCX export. Flutter tests cover
XML preservation, the export bridge, and save/discard/cancel exit flows. Browser
mobile emulation does not replace testing real Android/iOS keyboards.

DOCX layout compatibility depends on the engine and available fonts. Bundled
Carlito, Caladea and Liberation fonts substitute common Microsoft fonts. Complex
Word features and exact pagination need representative document/device testing;
this integration does not guarantee identical rendering of every Word file.
