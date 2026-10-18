# Phase 1 foundation inventory

Baseline: `49323e7`, clean working tree at implementation start. The older audit's
uncommitted-file warning no longer applies. No engine or storage implementation
is changed in this phase.

## Routes and state ownership

| Route | Presentation | Input contract |
|---|---|---|
| `/home` | HomePage | Local search, favorites, selection, filter, list/grid |
| `/files` | FilesPage | Local library and native import |
| `/tools` | ToolsPage | Capability-driven tool selection |
| `/templates` | TemplatesPage | Local template catalog |
| `/settings` | SettingsPage | Riverpod settings |
| `/editor` | DocumentEditorPage | FileItem |
| `/result` | ConversionResultPage | FileItem |
| `/tool-input` | ToolInputPage | ToolInputArgs |
| `/scan-review` | ScanReviewPage | List of ScanPage |
| `/ocr-review` | ScanOcrPage | OcrReviewArgs |
| `/tool-preview` | ToolOutputPreviewPage | ToolOutputDraft |

The four main routes retain AppShell; all public route paths, extras, and page
types are preserved. Invalid extras now use localized errors with a Home action.
Feature files use Dart `part` declarations to preserve existing private-widget
access and state ownership during extraction. They are not independent libraries.
Editor presentation widgets are extracted into `document_editor_widgets.dart`;
loading, saving, history, and format mutations stay in DocumentEditorPage.

Riverpod providers remain in `src/app.dart`: themeMode, locale, showThumbnails,
showExtensions, settingsRepository, and router. SettingsRepository restores and
persists preferences; LocalDocumentLibrary owns repository/file-service access.

## Engine boundaries

DocumentEngine retains open/view/perform/save/export. DOCX, XLSX, and PPTX retain
their existing model/engine adapters and CallbackEditCommand history bridges.
PDF retains PdfEditingMutationAdapter, byte-backed mutations and PDF save/export
services. Scanner/OCR and native picker/print/share stay on their existing paths.
The Word editor body and extracted widget implementations are unchanged.

## Shared foundation

- OfficeAppColors theme extension: gradient endpoints, cards, dividers, shadows,
  chip states, neutral editor canvas. AppGradients consumes these tokens.
- DocumentSemanticColor retains existing badge accents and adds a contrasting
  editor-header/background pair for later editor phases. DocumentTypeBadge adds
  theme-aware document/tool icon presentation.
- AppLayout names hit targets, safe-area minimums, content width and breakpoints.
  Existing AppSpacing, AppRadius, and AppTheme typography remain authoritative.
- AppPageHeader/AppSettingsButton, AppSurface/AppSectionHeader,
  AppSegmentedTabs/AppFilterChips, AppActionSheet and AppStatusView are exported
  through design_system.dart. Action sheets scroll with keyboard insets and gate
  busy, disabled, completed and unsupported actions.
- UiLoadStatus, UiActionState, immutable UiSelection and UiFilter define shared
  presentation contracts. They do not move engine or feature state into globals.

## Localization

Actual catalogs are `lib/l10n/app_en.arb` and `app_vi.arb`, not the paths stated
in the original checklist. All 79 handwritten messages were migrated into the
catalogs; new state and route errors are in both. Flutter gen-l10n now generates
`lib/src/l10n/app_localizations*.dart` using `l10n.yaml`. Material, Cupertino and
Widgets delegates now support Vietnamese as well as app messages.

Reading source as UTF-8 showed no corrupted Vietnamese in the handwritten
delegate. Some previous console output was decoded incorrectly. Catalog drift
was resolved using the existing runtime translations. Reference-app branding
was replaced with the existing DocumentApp name.

## Verification harness

`test/goldens/shell_golden_test.dart` renders the real AppShell with a deterministic
OfficeFixture, bundled Noto Sans and Material icon fonts, no system fonts, no
repositories, no network, no current timestamps, and devicePixelRatio 1.
Eight baselines cover 414x896 phone / 834x1194 tablet, light/dark, English/Vietnamese.
These are foundation regression fixtures, not final Home screen design approval.

Generate intentionally: `flutter test test/goldens --update-goldens`.
Compare: `flutter test test/goldens`.
Component tests cover locale parity, immutable selection/filter drafts,
action enablement, scrolling, tabs/chips, and narrow layouts at 2x text scale.

Native device testing, landscape, complete feature-screen goldens, and all final
reference alignment remain in subsequent phases. No release build is requested.

Final validation: `flutter analyze` reports no issues; `flutter test` passes all
82 tests, including comparison against the eight existing baselines. The golden
harness was rerun successfully after loading its icon font and restoring its
shadow debug flag after each test. The user's later instruction is to generate
no further images. Code review found no blocking regressions; its header-token
completeness note was addressed with contrasting semantic header colors and a
4.5:1 contrast test for every document family in both themes.

## Plan numbering

The overview table has 10 phases but groups them differently from the 10 detailed
files: the table separates shell from Home/Files, while detailed phase 2 combines
them; detailed phase 9 covers responsive/accessibility/localization. Implementation
and commits follow the detailed phase files, starting with this phase 1.
