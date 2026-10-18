# Word images and tables

The Insert toolbar supports picking a local PNG/JPEG/WebP/BMP, inserting a
table, and editing the selected image or table cell. Camera uses the existing
native document scanner on Android/iOS; desktop camera is disabled.

## Images

- Image decoding, EXIF orientation and PNG normalization run in a worker
  isolate. Input and normalized output are limited to 20 MB, decoded input to
  16 megapixels, and stored raster dimensions to 4096 pixels per side.
- New images fit within a 480 pixel box. Select an image and use Replace image
  or Image size. Resizing from the dialog preserves aspect ratio.
- Native Word inserts at the selected paragraph/caret. Each replacement uses
  a new media part and relationship, preserving other references to the
  previous image. Unknown package parts are retained.
- The desktop fallback displays embedded raster images below their paragraph;
  it does not reproduce Word's inline wrapping or floating-object pagination.
  Image placement in source XML is preserved when resizing/replacing.

## Tables

- Create tables with 1–20 rows and 1–10 columns.
- Place the caret in a cell, open Edit table, and add/delete rows or columns,
  merge with the right cell, split a merged cell, or delete the table.
- Native horizontal merge preserves both cells' paragraphs and images.
  Splitting leaves the original content in the first cell and creates empty
  cells for the remaining grid columns.
- The native fallback refuses structural changes to imported tables with
  vertical merges, gridBefore/gridAfter or inconsistent row widths. Content
  editing and deleting the whole table remain available. SuperDoc handles its
  supported merged tables on mobile.
- Web structural transactions assign unique block IDs to copied cells and
  paragraphs. This avoids SuperDoc 1.47.2 resolving a selection to a copied row.

## Persistence and verification

Native image/table history snapshots include package parts, relationships and
content types, not just document.xml. Undo removes newly inserted resources;
redo restores them. Failed structural operations roll back the package.
Opaque snapshots share unchanged binary parts safely; resizing a large image
does not duplicate its bitmap bytes in every history entry.
The mobile bridge preserves node/cell selection while native dialogs are open,
acknowledges whether commands succeed, and uses the existing validated export
and atomic-save boundary.

Tests cover native resource collisions, image preparation, table grids and
merges, invalid files, full-package undo/redo and UI save/reopen. Browser tests
insert/replace/resize images and mutate tables, run exports through the real
native preservation bridge, and reopen the resulting DOCX. Real Android/iOS
camera permissions, keyboards and platform file pickers still require device
validation before release.
