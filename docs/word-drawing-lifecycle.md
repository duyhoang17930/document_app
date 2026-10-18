# Word drawing lifecycle

## Independent objects

Each pen-down/up creates an independent `WordDrawingStroke` with a stable ID,
paragraph identity, UTF-16 character offset, local points, ARGB color and width.
Crossing a page edge/gap ends the segment; entering another page starts a new
object. No implicit document/paragraph grouping exists.

The previous implementation computed one bounding box over all strokes and
translated every stroke when dragging. Finishing also flattened the entire
sketch onto the first paragraph as one PNG. Those paths now preserve independent
vectors. **Insert into Word** finishes pen input and enables selection in Draw;
it does not flatten the vectors or clear their edit history. Existing toolbars
remain, with separate localized Delete selected and Clear all actions.

Selection uses `selectedId`, excluded from serialization and dirty state.
Hit testing measures distance to segments (including dots), with eight viewport
pixels of tolerance plus half the scaled width. Reverse paint order wins.
Only the selected object's bounds and four corner handles appear. A blank touch
clears selection and passes through for scrolling. A corner drag uniformly
scales points and width around the opposite corner; scale is bounded to
0.05–20 and width to 100 document pixels. A normal drag translates only that ID.
Drawing Delete/Backspace and its toolbar button never dispatch text deletion.

Completed draw, move, resize, delete and clear each create one command; taps
and pointer samples do not. Pointer cancellation reverts a transform, discards
an unfinished segment and creates no command. Mode/layout changes, app lifecycle
and focus loss reset gesture state. Temporary ink repaints the drawing layer;
point samples do not rebuild the document. Transforms use a separate visual
notifier, and only commits update the cached persistence snapshot.

## Coordinates and pagination

SuperDoc's mounted `[data-page-number]` rectangles and `data-pm-start/end`
position ranges define real page/paragraph fragments. `coordsAtPos` resolves
character origins in viewport CSS pixels. The bridge includes scale, page bounds,
fragment hit bounds and character ranges. The Flutter overlay shares the
WebView's content origin; app bars/toolbars are outside that region. There are
no fixed pixel offsets. Stored points are unscaled offsets from a character
anchor, never Flutter screen positions or page indices.

New input first requires a page under the pointer, then selects a paragraph
fragment using its actual two-dimensional bounds. Saved character positions
are resolved again after scroll, zoom, keyboard viewport resize or reflow.
Finished SVG ink lives inside its owning page's DOM transform tree and clips
at page edges. It therefore moves with the paper before the bridge responds.

The native Flutter fallback is a continuous, unpaginated document. It reports
its real caret/content geometry and resolves saved character offsets, without
inventing page numbers. Paginated acceptance tests run against SuperDoc.

## Persistence and compatibility

The `word/document-app-ink.xml` envelope and JSON remain version 1, with additive
`id` and `position` fields. Older vectors missing those fields migrate to
`legacy-<array index>` and offset zero. IDs are deterministic, duplicates are
rejected transactionally, and no old strokes are merged or removed by migration.
Previously finalized raster picture objects remain picture objects; their
original source metadata is retained. They are not silently reinterpreted using
layout assumptions that could alter their placement.

Save, Save As and private autosave use the same committed vector snapshot and
validated atomic persistence pipeline. Each vector gets its own transparent
PNG preview, paragraph/character relationship and DrawingML anchor. Fragment
previews insert at the stored UTF-16 character offset, splitting formatted runs
without dropping text/properties; vertical positioning uses that line. Paragraph
start previews retain the original paragraph positioning convention.

Only this app's preview drawings are stripped on reopen; vectors and IDs remain
editable. Repeated saves replace previews, not selection handles or temporary
ink. Unsupported OOXML and foreign media are preserved. Failed saves keep the
source and live edits, and Save As leaves the source dirty. See
[word-persistence.md](word-persistence.md) and
[word-autosave-and-recovery.md](word-autosave-and-recovery.md).

Download/Share also use the current snapshot, never the old source file. See
[word-docx-output-and-scroll-fix.md](word-docx-output-and-scroll-fix.md) for
standalone DOCX acceptance and the Android touch-scroll fix.

## Validation and remaining limits

Model/widget tests cover independent identities, segment hit tests, topmost hits,
blank selection, page gaps, dots, drag/resize isolation, cancel, undo/redo,
migration, independent PNGs, character-anchor insertion, save/reopen/edit/save,
failed save, Save As, and pen-off scrolling. Browser tests exercise the real
SuperDoc bridge with a synthetic document containing at least three pages and a
paragraph split across pages, SVG isolation, zoom, scrolling and reduced viewport
height. The shipped web bundle is built from `tools/word_editor/src`.

Browser viewport resizing simulates reduced keyboard space; it is not an actual
Android/iOS IME test. Real Android/iOS touch, rotation and native WebView zoom,
and visual comparison of generated DOCX in Microsoft Word/LibreOffice still
require device/application validation. Character offsets follow reflow; edits
inserted before an existing offset within the same paragraph do not yet use
ProseMirror transaction mapping to track that character's semantic identity.
Moving/resizing previews in another editor does not update the embedded vectors.
