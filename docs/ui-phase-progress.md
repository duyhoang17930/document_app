# UI implementation progress

Phase numbering follows the detailed files in the local implementation plan.
Image generation is disabled at the user's request; the existing eight-way
test harness now checks layouts without writing or comparing PNGs.

## Phase 2 — Home, Files and selection

Implemented five-position phone navigation, dedicated compatible-file picker,
date grouping, stale-search response protection, shared file menus, safe rename
with repository rollback, persisted logical folder assignment/filtering, and
confirmed deletion. Native device imports make app-owned copies. Cloud provider
cards are disabled with an import alternative. Print/share require one PDF.
Existing draft filters, favorites, list/grid and starter documents are retained.

Platform limitations: editing external originals, persistent SAF/security-scoped
grants and OS receive-file registration are not implemented. The app does not
claim those capabilities; imported copies are persistent. Multi-file native
print/share is disabled. Logical folders change library metadata, not disk paths.

Validation: rename collision/traversal/content tests, navigation and app smoke,
shared components, route contracts and eight layout combinations. Reviewer
identified sheet-context and dialog-controller lifecycle issues; both fixed.

## Phase 3 — Tools and results

Added shared input/cardinality/output contracts, incompatible-selection gating,
recent-tool persistence and localized hub labels. Result shortcuts retain the
produced file. Print/share use validated printable bytes and show failures;
non-document ZIP outputs cannot be opened in a document editor. Password-dialog
controllers now survive reverse route transitions before disposal.

Existing offline merge/split/encryption/decryption, unique output naming and
conversion implementations are retained. Office-to-PDF/PDF-to-Word are text
conversions, not full-fidelity layout converters. Native printer options remain
owned by the operating system. Scanner/OCR remain platform-dependent.

## Phase 4 — Templates and settings

Template categories now have addressable routes with independent search and
three-column phone/five-column wide layouts. The existing original offline
catalog, preview widgets, unique document creation and recent usage are reused.
Settings use grouped surfaces and a collapsible privacy section; theme/language
and display preferences stay in typed Riverpod providers. Writes are serialized.
Unavailable store/app-link actions are explicitly disabled; help/terms/licenses
have readable destinations. No commercial card or copied assets were added.

## Phase 5 — Shared editor shell

Non-Word editors use typed localized modes/actions, responsive headers and a
scrolling capability-gated ribbon. Saved history checkpoints remain correct
across undo, redo, branching and concurrent saves. Back navigation offers save,
discard or cancel. Ten-second local recovery sidecars preserve originals and
are offered on reopen. This is recovery autosave, not silent original overwrite.
Word toolbar presentation is unchanged. Unsupported Office native share/print
and object-layer operations are disabled rather than redirected to Save.
Office conversion saves current edits first. Dispatcher/history tests and six
phone/tablet editor-shell cases pass; PDF binary persistence tests also pass.

## Phase 6 — Excel

Formula/Format/Insert/Edit use the shared green shell. Added intersection-based
unmerge, reversible B/I/U/strike toggles, independent range style preservation,
and validated size/color input instead of fixed values. Range transforms reuse
styles by source index. Existing virtualized grid, sheet lifecycle, formulas,
dependency/cycle detection, freeze panes and structural edits are retained.
Fixture tests cover save/reopen, unrelated parts, style preservation, unmerge
and style reuse. Freeze metadata is persisted; full frozen-pane rendering and
full Excel layout parity remain limitations of the existing grid.

## Phase 7 — PowerPoint

Slides follow presentation relationship order. Added native duplicate/add,
reorder and confirmed deck removal; removed slides retain package parts to
preserve inbound notes/hyperlinks. Notes-bearing duplication is explicitly
unsupported. Background, selected-shape borders/layer order and text styles
persist in DrawingML. Editing an empty placeholder creates its text run and
does not overwrite another shape. Controllers resynchronize after undo/redo.
The 14-shape catalog inserts native objects, with lightweight code-drawn
geometry and selection previews (no generated images). This remains a limited
presentation preview, not full animation/layout rendering.

## Phase 8 — PDF

PDF selection uses a drag rectangle mapped through page rotation/crop bounds.
Insert/markup/signature actions use the current page and selected region; the
deterministic fallback is retained for model-only callers. Page changes clear
off-screen annotation selection. Compose rotates, inserts, removes and reorders
pages through byte-producing undoable operations. Destructive apply/flatten/
delete require confirmation. Password retry keeps secrets in memory, and the
viewer receives the same password as the mutation adapter. Search/zoom no
longer unnecessarily rebuild the PDF. Coordinate, page-operation, annotation,
redaction and encrypted-edit reopen tests cover these paths. Native viewer,
printer and platform interactions still require device validation.

## Phase 9 — Responsive/accessibility/localization

Added EN/VI translations for tool options, editor dialogs, sheet management and
OCR/scan controls. Large-text layouts grow template cards, wrap narrow headers
and make the landscape navigation rail scrollable. Cells expose address and
selection semantics with minimum 48dp scaled row targets. File selection has
an explicit selected state. Editor controls pass labeled-action and Android
tap-target checks. Twelve actual-route locale/theme/viewport combinations at
1.6x text, three template category sizes at 2x text, and six editor-shell cases
pass. This is a layout/semantics matrix, not a new PNG golden comparison.
