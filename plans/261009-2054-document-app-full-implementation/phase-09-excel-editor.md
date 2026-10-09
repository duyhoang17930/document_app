# Phase 09 — Excel/XLSX Editor and Formula Engine

## Context links

- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (XLS)
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md` (XLSX and formulas)
- `D:/Flutter/document_app/requirement/files/04-giao-dien.md` (Excel toolbar)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-07-ooxml-infrastructure.md`

## Overview

- Priority: XLS-01/02/03/07/08 P0; XLS-04/05 P0/P1; XLS-06/09 P1/P2.
- Calendar: weeks 11–18.
- Goal: deliver a virtualized, safe spreadsheet model with a bounded formula subset.

## Requirements

- Virtualized grid targeting 10,000×50, fixed headers, selection, ranges, resize, formula bar.
- Multiple sheets and basic sheet operations.
- P0 formulas: SUM, AVERAGE, COUNT, MIN, MAX, IF, AND, OR, ROUND, CONCAT.
- Dependency graph, topological recalc, circular-reference detection, standard errors.
- Basic formatting, merge, insert/delete rows/columns; freeze panes P1.
- Sort/filter/charts/conditional formatting P2.

## Architecture

Use `TableView` for visible-cell virtualization. Separate `WorkbookModel`, `WorksheetModel`, `CellValue`, `CellStyle`, and `FormulaAst`. The formula engine is pure Dart and runs in an isolate for large recalculations. XLSX XML remains the persistence source; cached values are not blindly trusted after edits.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/engine_xlsx/lib/engine_xlsx.dart`
- `D:/Flutter/document_app/packages/engine_xlsx/lib/src/model/`
- `D:/Flutter/document_app/packages/engine_xlsx/lib/src/formula/`
- `D:/Flutter/document_app/packages/engine_xlsx/lib/src/grid/`
- `D:/Flutter/document_app/packages/engine_xlsx/lib/src/patches/`
- `D:/Flutter/document_app/packages/engine_xlsx/test/`
- `D:/Flutter/document_app/packages/engine_xlsx/test/fixtures/`

### Modify

- `D:/Flutter/document_app/packages/design_system/lib/src/widgets/editor_toolbar/`
- `D:/Flutter/document_app/packages/core/lib/src/editing/`

## Implementation steps

1. Parse workbook relationships, sheets, shared strings, styles, dimensions, and cell references.
2. Implement virtualized grid with stable selection and viewport-aware cell creation.
3. Implement formula tokenizer/parser/AST/evaluator and error values.
4. Build dependency graph and topological recalculation with circular detection.
5. Add formula bar, edit mode, clipboard, and cell/range commands.
6. Implement number/date/currency/percentage formats through locale-aware formatting.
7. Implement sheet add/rename/delete/reorder and row/column operations.
8. Implement merge, width/height, freeze panes, and basic styling.
9. Add sort/filter/charts/conditional formatting only after P0 performance and round-trip gates.

## Todo

- [ ] XLS-01/02/03/07/08 pass unit/integration tests.
- [ ] P0 formula list and error codes pass fixture tests.
- [ ] 10,000×50 benchmark is within the stated target or has a documented limit.
- [ ] XLSX styles and untouched parts survive save.
- [ ] P2 chart implementation has a separate capability flag.

## Success criteria

- Editing a cell and recalculating dependent cells is deterministic.
- Large sheets scroll without building the full grid.
- Invalid formulas show localized errors and never crash the editor.
- Workbook reopens in an external viewer after supported edits.

## Risks and mitigation

- Formula compatibility is broad. Publish a supported-function matrix and preserve unsupported formulas as source text.
- Merged cells and styles are easy to corrupt. Use fixture-driven patch tests before enabling multi-cell operations.

## Security considerations

- Never execute macros or external workbook links.
- Bound formula complexity and recursion to avoid denial-of-service inputs.

## Next steps

Phase 10 builds the PPTX object model independently and Phase 12 benchmarks all engines together.
