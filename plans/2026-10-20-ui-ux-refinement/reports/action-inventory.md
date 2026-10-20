# Visible action inventory — phase 1

Source audit, not a claim that all workflows passed. IDs below use existing
`EditorAction.name`, Word callback names, `_FileAction.name`, or documented
UI IDs for controls without a typed enum. Never dispatch translated labels.
Rows grouping IDs share the stated prerequisites and ownership.

## Shared editor

| IDs | Prerequisite / handler | State and value | Undo / persistence / outcome | Phase |
|---|---|---|---|---|
| done, back | `_leave` / Word exit guard | Saving blocks exit; dirty prompts Save/Discard/Cancel | Save failure must keep open; cancel changes nothing | 2, 8 |
| undo, redo | History availability / engine callbacks | History bounds; spreadsheet draft can undo | Typed history/PDF adapter/Word session owns state | 2, 4–7 |
| mode | Allowed mode / mode setter | Current mode; blocked while saving | Presentation only, no new history; preserve canvas/controller | 2, 4 |
| fit, view | Loaded viewer / Word fit callback | Current viewport | Presentation only; non-Word parity needs adapter | 2 |
| more | Not saving / editor menu | Disabled during save | Opens actions, no mutation | 2 |
| save, saveAs | Loaded writable document / `_saveDocument`, `_saveAs`, Word persistence | Dirty/saving/saved; filename input | Atomic source save or new app-owned copy; error retains edits | 2, 8 |
| convert | Supported Office type / `_convertToPdf` | Export options; busy | Validated new PDF; cancel should not claim output | 5, 8 |
| page, print, share, info | Type-specific / menu handler | PDF page range; native availability | Navigation/handoff/info, no history; native errors must recover | 2, 7, 8 |
| delete | Confirmation / `_deleteDocument` | Disabled while saving | Deletes library item; cancel unchanged, no editor undo promise | 8 |

## Word

Owner: `document_editor_page.dart` with `word_editor_ui.dart` presentation and
Word session/WebView bridge. Mutations and save/recovery stay with that owner.

| Stable callback/action IDs | Selection / state / value | Result, history and errors | Phase |
|---|---|---|---|
| onCut, onCopy, onPaste, onDelete | Caret/range and clipboard; bridge selection | Copy is not dirty; editing uses Word history; preserve selection when opening chrome | 2 |
| onFontFamilyTap, onFontSizeChanged | Current font/size; size stepper bounds | Validated style command; cancel picker unchanged | 2 |
| onToggleBold, onToggleItalic, onToggleUnderline, onToggleStrikethrough | Current selection formatting, selected flags | Toggle via bridge; mixed selection presentation needs audit | 2 |
| onFontColorTap, onHighlightColorTap | Current selection color | Picker cancel unchanged; applied color persists in DOCX | 2 |
| onAlignmentChanged | left/center/right/both | Current paragraph alignment through history | 2 |
| onBulletList, onNumberedList, onIndentDecrease, onIndentIncrease | Current paragraph/list | Preserve numbering and OOXML parts | 2 |
| onInsertImage, onInsertCamera, onInsertTable, onInsertPageBreak | Caret; enabled/ready; native camera availability | Existing bridge commands; canceled media unchanged | 2, 8 |
| onReplaceImage, onResizeImage | hasSelectedImage and enabled/ready | Preserve selected image, validated size/media, history | 2 |
| onTableAction, onTableMenuCancelled | isInTable; typed table action | Selected table history; cancel clears preserved selection without editing | 2 |
| onToggleDraw, onColorTap, onThicknessTap | isDrawingEnabled, drawColor, strokeWidth | Tool settings; actual strokes use vector history | 2, 4 |
| onInsert, onDelete, onClear | Pending strokes / selected drawing / all drawing | Finish inserts editable objects, delete/clear drawing history; save/reopen | 2, 4 |
| onToggleTrackChanges, onToggleShowChanges, onMarkupMode | trackChanges/showChanges/markupMode, bridge readiness | Review settings; preserve document revision semantics | 2 |
| onAccept, onReject, onAcceptAll, onRejectAll | hasSelection / hasChanges | Review mutation history, preserve unsupported parts | 2, 8 |
| onPreviousChange, onNextChange | hasChanges, active revision | Navigate without adding document history | 2, 4 |
| onComment, onPrevious, onNext, onAuthor | Caret/range for comment; hasComments for navigation; current author input | Comment/author behavior stays in review owner; cancel unchanged | 2, 8 |

Word Edit baseline order: first row Cut, Paste, font family, font size,
alignment; second row Copy, Delete, Bold/Italic/Underline/Strike, font color,
highlight, bullets, numbering, decrease/increase indent. Reference has small
visual glyphs; shared extraction must provide 48dp hit regions and grow rows.

## Spreadsheet

All IDs below are `EditorAction` members routed through `_dispatch` →
`_handleSpreadsheetAction`; `_applySpreadsheetMutation` owns history.
Current `_supports` accepts every action once loaded, and the handler commits
the current draft before even opening a cancelable prompt. Phase 2/5 must make
selection/cancellation truthful. Format selected/mixed/value state is not yet
exposed by the generic ribbon.

| IDs | Required selection / input | Result / persistence / errors | Phase |
|---|---|---|---|
| cut, copy, paste | Cell/range, TSV clipboard | Copy no history; cut/paste history and XLSX save | 2, 5 |
| bold, italic, underline, strike | Current range, mixed style | Range style through history; synchronize after undo | 5 |
| fontSize, textColor, fillColor | Positive bounded size or six-digit hex | Prompt validates but uses generic errors; cancel must not commit draft | 5 |
| alignLeft, alignCenter, alignRight, alignMiddle | Current range | Supported cell alignment through history | 5 |
| width, height | Active row/column, finite positive size | Current prompt lacks value; saved dimensions | 5 |
| merge, unmerge | Valid merge range / existing merged region | Explain prerequisites, avoid no-op history | 2, 5 |
| number, currency, percent, wrap, border | Current range and current style | Existing fixed-format mutations; add meaningful current state | 5 |
| insertRow, deleteRow, insertColumn, deleteColumn | Active row/column | Structural history; retain valid selection after undo | 5 |
| freezeRow, freezeColumn | Active row/column | Metadata persistence only; no full frozen rendering claim | 5 |
| information, logical, lookup, math, criteria, text, statistics, dateTime | Formula group then formula input, active cell | Formula dialog; invalid input recoverable; cancel no mutation | 5 |
| findReplace | Query and replacement, sheet scope | Dialog cancel/search not dirty; replacement history | 5 |
| fillDown, fillRight | Multi-cell range with source edge | Fill values/formulas, history and save | 2, 5 |
| sortAscending, sortDescending, filter | Valid selected data range | Sort/filter metadata with history; explain insufficient range | 2, 5 |
| cell.commit, cell.cancel, sheet.add/rename/delete/select | Editing session and valid sheet | Draft versus committed value; retain valid active cell | 5 |

## Presentation

Owner: `_handlePresentationAction` and `_applyPresentationMutation`.
Only layer controls currently require selectedObjectId in `_supports`; other
actions may be enabled while the handler rejects an image or empty slide.
Selected/mixed styles are not published by the generic ribbon.

| IDs | Required selection / input | Result / persistence / errors | Phase |
|---|---|---|---|
| cut, copy, paste | Text box/slide, clipboard | Current handler uses slide text; must keep selection scope honest | 2, 6 |
| bold, italic, underline, strike | Editable text object | Style via presentation history; reflect current value | 6 |
| duplicate | Current slide, duplication capability | Notes-bearing duplication may be unsupported; explain before dispatch | 2, 6 |
| text, shape | Current slide, supported shape picker | Insert object via history; canceled picker unchanged | 6 |
| image, camera | Current slide, selected image/native permission | Import supported media; cancel/errors preserve source | 6, 8 |
| background | Current slide, valid color | Currently free text; replace with shared picker | 6 |
| border | Selected editable object | Border state/value must be explicit | 2, 6 |
| bringForward, sendBackward, top, bottom | Selected object, layer bounds | Reorder history; disable at boundaries | 2, 6 |
| slide.add/delete/reorder/select, object.select/text | Valid slide/object; deletion confirmation | Lifecycle history and controller resynchronization | 6 |

## PDF

Owner: `_handlePdfAction`, `PdfEditingMutationAdapter`, persistent `PdfSource`
viewer. Placement coordinates are engine-owned; chrome must not replace viewer.

| IDs | Required selection / input | Result / persistence / errors | Phase |
|---|---|---|---|
| text, image, link, stamp, attachment, note | Page region and validated text/file | Adapter annotation history; canceled prompt/picker unchanged | 2, 7 |
| pen | Region plus captured strokes | Ink annotation/history; canceled capture unchanged | 7 |
| color, thickness | Current tool; color/finite width 1–24 | Tool settings are not document changes; expose current value | 7 |
| erase, delete | Selected annotation | Adapter history; distinguish selected markup from redaction | 7 |
| highlight, underline, strikeout | Region and valid page | Annotation history; save/reopen and rotated/crop placement | 7 |
| redact, apply | Region / pending redactions and confirmation | Actual content removal only; cancel not applied | 2, 7 |
| newSignature, history | Region plus capture/saved signature | Signature insertion history; no secret logging | 7 |
| moveSignature, resizeSignature | Appropriate selected annotation and valid geometry | Validate input; cancel must not show selection error | 2, 7 |
| search, zoomIn, zoomOut, previous, next | Loaded PDF; page/zoom boundaries | Viewer-only state; no dirty/history; preserve position on mode change | 2, 4, 7 |
| flatten, rotatePage, insertPage, deletePage | Valid page/count, destructive confirmation where applicable | Adapter history/save; must not delete last page | 7 |
| password.retry/cancel | Encrypted document | Incorrect password retry; cancel exits loading safely | 7, 8 |

## Library, tools and settings

| IDs | Handler / prerequisites and state | Persistence / recovery | Phase |
|---|---|---|---|
| nav.home/files/tools/templates/settings | Router, current destination | Retain route context; no document history | 3, 4 |
| library.import/create | Native picker / template + name | Import app-owned copy; cancel no file; permission retry | 3, 8 |
| library.search/filter/sort/view/favorite/select | Page query/filter/selection and repository | Non-color selection, count, keep query/scroll on return | 3, 8 |
| file.open/rename/duplicate/move/info/share/export/print/delete | `_FileAction` in `file_actions.dart`; valid item, PDF-only print, delete confirmation | File service and metadata persistence; errors recover; no editor undo claim | 8 |
| tools.category/tool | Tool contract, selected category | Route to compatible input; original glyph identities | 3, 8 |
| tool.select/import/options/execute/cancel | `ToolContract`, `_execute`; cardinality/types, not busy | `_busy` blocks duplicate runs; validated output; failed inputs retained | 8 |
| result.open/share/print | Produced item and supported handoff | Actual produced bytes, native cancellation | 8 |
| template.search/type/category/create | Template catalog and valid name | Original template creates new library item; cancel unchanged | 3, 8 |
| settings.theme/language/display | Settings provider values | Persistent preferences; EN/VI + light/dark | 3 |
| scan.capture/crop/review/ocr/save/cancel | Camera permission, captured pages | Native paths require device checks; no success before output validation | 8, 9 |

## Cross-cutting gaps to close

`_dispatch` currently unconditionally reports applied after void handlers.
There is no reliable canceled/no-op distinction; changing only the result enum
would not fix this. Typed adapters must return actual outcomes, gate duplicate
dispatch, and avoid implicit draft commits on canceled prompts. Test through UI
and reopened bytes, not only isolated dispatcher callbacks.

This inventory records source-visible behavior. Runtime journey validation is
still required in phases 5–9; external/native actions are not established by
the existence of a callback.

## Delivery reconciliation

The rows above record the pre-implementation audit. Phases 2?9 now provide:
- Shared header/ribbon/menu/action primitives; disabled/selected/mixed states and serialized dispatch with canceled outcomes.
- Word font/color/selection preservation and 48dp Draw/Review controls. Accept/reject and comment navigation have distinct icons/IDs.
- Excel range prerequisites, current numeric/color values, selected/mixed range styles, uniform toggles and selection-aware undo.
- PowerPoint selected-object styling/layer boundaries, localized adaptive shape selection, current background and valid selection after lifecycle undo.
- PDF explicit placement, current tool settings, finite geometry validation, destructive explanations, distinct page-order/search commands, and source revision separation.
- Shared Done/Undo/Redo/Mode/More order. Word's page/view command remains Word-specific; PDF zoom/search remain in its ribbon rather than advertising unsupported commands in other editors.
- Tool inputs survive filtering, imports auto-select, creation names validate before writing, outputs persist separately, and recovery/source integrity retain existing owners.

Automated and native evidence is mapped in reports/acceptance.md and reports/flow-matrix.md. System handoffs, WebView/keyboard gestures and physical performance remain device-level checks.
