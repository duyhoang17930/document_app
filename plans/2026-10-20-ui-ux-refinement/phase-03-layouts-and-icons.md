# Phase 3 — Layouts and rounded icons

Status: implemented; native visual review pending. Priority: P1. Estimate: 20–28h. Depends on: phase 1.
Requirements: UX-01, UX-03, UX-08.

## Files

Modify under `D:/Flutter/document_app/`:
- `lib/src/screens/home_page.dart`, `files_page.dart`, `tools_page.dart`,
  `templates_page.dart`, `settings_page.dart`, `app_page_widgets.dart`
- `lib/design_system/src/widgets/document_type_badge.dart`,
  `app_action_sheet.dart`, `app_surface.dart`
- `lib/src/l10n/app_en.arb`, `app_vi.arb`
- `test/responsive_routes_test.dart`, `test/design_system/office_components_test.dart`

Create under `D:/Flutter/document_app/lib/design_system/src/widgets/`:
`app_icon.dart`, `tool_icon_badge.dart`.
Create `D:/Flutter/document_app/plans/2026-10-20-ui-ux-refinement/reports/icon-inventory.md`.
Launcher icon is excluded by explicit user instruction. Icons here mean the in-app Word, Excel, PDF and PowerPoint controls. Keep existing Android/iOS launcher assets unchanged.

## Steps

1. Audit semantic purpose, glyph source, stroke, size and shape. Centralize
   reusable glyphs; create original vector/code artwork for generic identities.
2. Apply rounded badges and clipped press feedback; 20–24dp glyphs, 48dp targets.
3. Align Home search/tools/filters/files and safe-area navigation.
4. Refine Files creation/import/selection sheet with truthful copy-import wording.
5. Standardize Tools categories/tiles, Template previews and Settings groups.
   Adapt column counts to width and text scale rather than fixed screenshots.
6. Use bundled rounded glyphs consistently in all four editor headers, ribbons and menus. Preserve launcher artwork.
7. Check EN/VI, phone/tablet, portrait/landscape, light/dark, 1x/2x text.

## Acceptance

- [x] Equivalent actions use consistent icons and badge radii.
- [x] Launcher assets unchanged; in-editor rounded glyphs applied.
- [x] No clipped labels, covered file rows or unreachable create control.
- [x] Layout/semantics tests and analyzer pass.

## Risks, safety and next step

Do not round pages/grid cells or copy brand artwork. No raster generation or
new icon dependency is required by default. Preserve library and provider
contracts. Next: phase 4 motion; phase 8 navigation journeys.

Evidence: 48 targeted layout/editor tests passed; after the card-clipping review fix, 17 responsive/component tests passed. Analyzer clean. EN/VI, light/dark, 320dp portrait, landscape and tablet routes tested at 2x text.
