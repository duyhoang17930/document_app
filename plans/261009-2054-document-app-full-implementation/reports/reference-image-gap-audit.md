# Reference Image Gap Audit

Date: 2026-10-09

Baseline: `0e6c2fb feat: wire document flows and reference-inspired ui`

Sources: all 13 files in `requirement/images/`, all requirement Markdown files,
and the current root `lib/` implementation.

## Executive finding

The current app has the visual shell and a small functional foundation, but it
does not yet implement the reference application's information architecture or
the P0 editing/tool flows. The biggest mismatch is functional, not cosmetic:
Home, Tools, Templates, and Editor are simplified demos.

## Gaps by reference screen

### Home and file workspace — images 10–13

Missing: search-first Home; Recent Tools with View All; Recent/Favorites tabs;
time grouping; thumbnails; file size and last-opened time; filter bottom sheet
for Doc/Sheet/Slide/PDF; list/grid switch; multi-select with Select all, Done,
Delete, Print, Share; per-file overflow menu (open, rename, duplicate, move,
share, info, delete); four bundled Welcome files; useful empty-state actions;
app-folder count/sorting/folder actions; extension and thumbnail policy.

The current app only provides a search field, Favorites chip, import button,
and basic list. Drive/Dropbox cards are intentionally excluded after the
backend/cloud removal decision.

### Tool Hub — images 4 and 11

Missing: Conversion (6), PDF Tools (7), and Other Tools groups; All Tools/
Conversion/PDF/Other chips; Word/Excel/PPT/PDF conversion entry points;
PDF image conversion, merge, split, lock, unlock, annotate, sign, print, and
share; supported-type file selection with search/sort; conversion progress and
success result screen with output thumbnail/name/Open and suggested tools;
non-overwriting output names.

The current app has only Scan, PDF, Print, and Share cards, with blank-PDF
actions instead of source-file workflows.

### Templates — images 9 and 10

Missing: Docs/Sheets/Slides chips; Business/Education/Event groups; thumbnail
cards and type labels; search; More category screens; Most Used and Blank
Document; FAB Select Template flow; the reference category breadth for letters,
proposals, meetings, reports, assignments, essays, research, inventory,
invoices, profit/loss, grade tracking, schedules, lectures, school, and events.

The current app has four plain icon cards only.

### Shared editor chrome — images 5–9

Missing: completion/check action; working undo/redo; mode dropdown; export/
share; contextual Edit/Insert/Draw/Review/Formula/Format toolbars; autosave and
crash recovery; Save As, Save to App, Convert to PDF, Go to Page, Print, Share,
Info, and Delete menu actions; zoom/page navigation; preview-versus-edit mode.

The current toolbar is generic, undo/redo are disabled, and More only shows
minimal metadata.

### PDF — images 1, 2, 8, 9

Missing: Edit/Sign/Insert/Draw/Annotate/Review modes; highlight, underline,
strikeout and color; ink drawing; signature creation/history/placement; text
boxes, links, stamps, notes, author; annotation-preserving save and flatten
export; page thumbnails/navigation/rotate/delete/insert/reorder; password
lock/unlock; conversion result screen. Current PDF support is viewer-only.

### Word — images 5–9

Missing: rich text selection/formatting; font/size/B/I/U/S/colors; paragraph
alignment, bullets, numbering and indentation; image/camera/table/link/page
break/page number insertion; draw objects; review/comments/track changes;
find/replace and word count; layout projection beyond plain text. Current DOCX
editing is one plain multiline field.

### Excel — images 5–7

Missing: virtual grid with fixed headers; formula bar; multiple sheets and
sheet operations; formula mode and required functions; cell dimensions, merge,
number/currency/percent/date formats; row/column/freeze actions; clipboard and
text formatting; recalculation and formula errors. Current XLSX editing shows
four cells only.

### PowerPoint — images 4–7

Missing: editable text/object selection; duplicate/image/camera/shape insertion;
14-shape chooser; background/outline/layer formatting; slide thumbnails and
add/delete/duplicate/reorder; presentation mode. Current PPTX is read-only
slide text cards.

### Scanner — images 11 and 12

Missing: Flutter-owned camera/review states with flash, auto mode, edge frame,
capture, retake, crop, color filter, rotate, delete, reorder, OCR, and
permission guidance. Current code immediately converts native scanner output to
PDF; device validation is still required.

### Settings — images 12 and 13

Missing: extension visibility; app icon, rating, app sharing, help, privacy,
terms, licenses, version/about; reference-style grouped cards. VIP/payment/
restore-purchase flows remain intentionally absent.

## Corrective priority

1. Home/file workspace state and file actions.
2. Tool Hub categories, input selection, result screen, and local PDF/image
   utilities.
3. Template type/category/search/create flow.
4. Shared editor chrome, command history, autosave/recovery, and file menu.
5. PDF capability spike and proven annotation/sign/draw/insert/page/password
   workflows.
6. Rich Word, Excel, and PowerPoint editor surfaces.
7. Scanner review and settings/support screens.

## Explicit exclusions

Drive/Dropbox OAuth, server-side PDF-to-Word or Office-to-PDF, remote template
hosting, payments, ads, tracking, and store-account flows remain excluded.
Offline utilities should still be implemented where free libraries can prove
correct round-tripping.
