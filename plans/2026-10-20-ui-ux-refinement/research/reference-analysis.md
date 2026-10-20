# Reference and code audit

## Method and limits

Read requirements, development/design rules, UI progress, theme and toolbar code.
Directly inspected eight representative images: `main.jpg`, `files_ui.jpg`,
`tools_ui.jpg`, `word_ui.jpg`, `word_ui4.jpg`, `word_menu.jpg`, `excel_ui.jpg`,
`powerpoint_ui.jpg`. Remaining variants are inventoried by filename and assigned
to phase-specific review; they have not all been visually inspected.
Gemini CLI/environment credentials were unavailable; local vision was used.
No image was uploaded to an external analysis service.

Screenshots contain pixels, not CSS, font metadata, animation durations or
logical scale. Values below are normalized design estimates. Dark mode/motion
are proposed additions. CSS is a specification, not runtime Flutter styling.

## Observations and application

| Evidence | Observation | Application |
|---|---|---|
| `main.jpg` | Blue/mint background, strong heading, pill search, rounded tool card, Recent/Favorites, raised create button | Shared spacing, typography, file density and safe-area rules |
| `files_ui.jpg` | Rounded creation sheet, large open/import choices, document-type tiles | Clear copy-import wording; no unsupported direct-original claim |
| `tools_ui.jpg` | Conversion/PDF/other groups, repeated rounded icon tiles, multiline labels | Common badges, adaptive columns, original glyphs |
| `word_ui.jpg`, `word_ui4.jpg` | Colored single-row header, white mode capsule, flat grouped ribbon | Shared header/ribbon; keyboard-aware editor canvas |
| `word_menu.jpg` | Anchored rounded menu, aligned rows, separators, destructive last action | Common menu treatment with editor-specific capabilities |
| `excel_ui.jpg` | Same toolbar grammar in green; formula field, grid, sheet tabs | Preserve independent formula/grid state |
| `powerpoint_ui.jpg` | Same toolbar grammar in orange; format group dividers, neutral workspace | Shared style/layer controls and selected-object state |

Phase 1 correction: direct inspection of `convert_to_pdf.jpg` reveals a PDF
editor with red header and grouped redaction controls. This is direct PDF
presentation evidence despite the filename. Pixel matching and redaction
behavior cannot be inferred from the screenshot. All 35 remaining variants
are mapped in [the baseline report](../reports/baseline.md).

## CSS-to-Flutter mapping

| Concept | Flutter target | Starting value |
|---|---|---|
| Surface/text/borders | `OfficeAppColors`, `ThemeData` | Semantic light/dark colors |
| File accents | `DocumentSemanticColor`, Word adapter | Blue/green/orange/red |
| Spacing | Extend `AppSpacing` | 4/8/12/16/24/32dp |
| Radius | Extend `AppRadius` | Action 8, badge 12, menu 16, card 20, sheet 24dp |
| Typography | Shared `TextTheme` | Body 16, control 14, caption 12, title 30sp |
| Toolbar geometry | Shared presentation widgets | Header min 56, standard ribbon min 72dp |
| Icon/touch | Semantic icon and hit region | Glyph 20–24dp; target 48dp |
| Motion | New `AppMotion` | 120/180/240/280ms, ease-out |
| Reduced motion | `MediaQueryData.disableAnimations` | Remove decorative movement |

Header height excludes safe areas; toolbar height may grow for large text.
Keep the app's font identity; references do not identify a licensed font.

## Code evidence

- `lib/src/screens/word_editor_ui.dart`: separate Word header/ribbons/menu;
  38×40 minimum targets, hardcoded colors and hidden filename need refinement.
- `lib/src/editing/editor_shell.dart`: non-Word 64/112dp header and 78dp
  ribbon; separate save/status/share row and hardcoded white ribbon surface.
- `lib/src/screens/non_word_document_editor_page.dart`: actual non-Word
  integration. `_supports` broadly enables spreadsheet/slide actions;
  `_dispatch` reports applied after void handlers, even for canceled/no-op paths.
  Add selection/capability-aware states and real command outcomes.
- `lib/src/editing/editor_action.dart`: retain typed action IDs and modes;
  do not dispatch by translated labels.
- `lib/src/screens/document_editor_presentation.dart`: background color uses
  text input; a shared validated color picker is a concrete feature refinement.
- `lib/design_system/src/theme/app_theme.dart`: extend existing tokens.
- `lib/design_system/src/widgets/document_type_badge.dart`: badges already
  have rounded containers; audit consistency and glyphs instead of claiming
  all existing icons lack rounding.
- `docs/ui-phase-progress.md`: existing flows and known engine/device limits;
  historical results are not fresh runtime validation.

## Technical references

Profile on physical devices in profile mode per
[Flutter performance profiling](https://docs.flutter.dev/perf/ui-performance).
Honor platform motion preferences using
[`MediaQueryData.disableAnimations`](https://api.flutter.dev/flutter/widgets/MediaQueryData/disableAnimations.html).
Verify API availability against the installed SDK; no SDK upgrade is requested.
