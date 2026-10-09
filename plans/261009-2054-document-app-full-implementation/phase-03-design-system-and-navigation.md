# Phase 03 — Design System, Navigation, Localization, and Responsive Shell

## Context links

- `D:/Flutter/document_app/requirement/files/04-giao-dien.md`
- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (HOME, EDT)
- `D:/Flutter/document_app/.agents/workflows/development-rules.md`
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-02-core-architecture-and-storage.md`

## Overview

- Priority: P0.
- Calendar: weeks 3–5.
- Goal: build an original, accessible shell that supports every later feature without copying the reference app.

## Requirements

- Four tabs: Home, Files, Tools, Templates; center FAB.
- Settings entry and editor routes.
- Original visual identity; file-type colors may communicate type but icons/layout/content are new.
- Vietnamese and English ARB strings; no mixed-language screens.
- Light/dark/system themes, text scaling, safe areas, 48dp/44pt touch targets.
- Phone and tablet layout switch near 600dp.

## Architecture

Use `MaterialApp.router` with go_router and a stateful shell. The navigation shell owns only navigation state; features own screen state through Riverpod providers. Define reusable primitives in `design_system`: app bars, cards, file rows, empty/error/loading states, bottom sheets, dialogs, tool tiles, editor toolbar, and semantic icon buttons.

Use semantic file-type tokens (`documentWord`, `documentSheet`, `documentSlide`, `documentPdf`) rather than raw colors in feature code.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/design_system/pubspec.yaml`
- `D:/Flutter/document_app/packages/design_system/lib/design_system.dart`
- `D:/Flutter/document_app/packages/design_system/lib/src/theme/`
- `D:/Flutter/document_app/packages/design_system/lib/src/widgets/`
- `D:/Flutter/document_app/lib/l10n/app_en.arb`
- `D:/Flutter/document_app/lib/l10n/app_vi.arb`
- `D:/Flutter/document_app/lib/src/navigation/app_router.dart`
- `D:/Flutter/document_app/lib/src/navigation/app_shell.dart`
- `D:/Flutter/document_app/test/golden/`

### Modify

- `D:/Flutter/document_app/lib/main.dart`
- `D:/Flutter/document_app/pubspec.yaml`
- `D:/Flutter/document_app/analysis_options.yaml`

## Implementation steps

1. Establish typography, spacing, radii, elevation, color tokens, motion limits, and semantic labels.
2. Build the root shell with typed routes and placeholder feature screens.
3. Add locale selection and ARB generation; audit every visible string.
4. Implement adaptive navigation: bottom bar on narrow screens, side navigation/two-column shell on wide screens.
5. Implement universal loading, empty, offline, permission, corrupt-file, unsupported-content, and storage-full states.
6. Add screen-reader labels, focus order, keyboard navigation, large-text behavior, reduced motion, and contrast tests.
7. Create golden baselines for small phone, large phone, tablet, light, and dark themes.

## Todo

- [ ] Root shell routes compile.
- [ ] All visible shell strings are localized.
- [ ] Golden baselines exist for five target form factors/modes.
- [ ] Accessibility smoke tests cover all shared controls.
- [ ] No reference-app assets or names are copied.

## Success criteria

- A user can navigate all planned top-level areas and return without losing state.
- Theme/locale changes apply immediately.
- Shared widgets meet touch-target and semantics requirements.
- Feature packages do not duplicate shell styling.

## Risks and mitigation

- Design drift from reference screenshots: use requirements for information architecture only; document original tokens and assets.
- Localization expansion causes layout overflow: test long Vietnamese/English labels and text scale at every golden size.

## Security considerations

- Settings must not expose secrets or passwords.
- External links use an allowlisted URL policy and clear failure state.

## Next steps

Phase 04 replaces placeholder screens with file-backed Home, Files, Tools, and Templates flows.
