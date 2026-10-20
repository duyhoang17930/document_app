# DocumentApp Design Guidelines

## Product identity

The UI must be original. Reference screenshots inform information architecture
only. Create original icons, illustrations, templates, and app naming.

## Visual language

Use semantic file-type tokens, not direct colors in feature widgets:

- Word/document: blue
- Excel/sheet: green
- PowerPoint/slides: orange
- PDF: red
- Primary text/background: dark navy

Final brand values remain provisional until the product name and identity are
approved.

## Interaction

- One clear purpose per screen.
- Keep primary actions reachable with one hand.
- Use shared empty, loading, offline, error, permission, and unsupported-content
  states.
- Use bottom navigation plus a center create/import action on phones; switch to
  side navigation/two-column layouts around 600dp.
- Native system surfaces may differ: file picker, print sheet, share sheet, and
  permission dialogs should not be imitated.

## Accessibility

- Every icon has a semantic label.
- Minimum touch targets: 48dp Android, 44pt iOS.
- Support system text scale, dark mode, contrast, reduced motion, TalkBack, and
  VoiceOver.
- Never communicate state using color alone.

## Refinement token contract (2026-10-20)

Keep existing app typography, font identity and semantic light/dark palette.
The reference CSS is approximate: its 30sp title does not replace the existing
34/28sp heading hierarchy. Existing blue/mint gradients and contrast-tested
document header colors take precedence over sampled screenshot colors.

Use `AppSpacing` 4/8/12 (`controlGap`)/16/24/32dp. `AppRadius` distinguishes
compact editor actions (8), badges (12), menus (16), app cards (20), sheets (24)
and pills (999). The existing 14dp button/input radius remains compatible.
Document pages, spreadsheet cells and slide canvases keep their real geometry.

Editor chrome uses `OfficeAppColors.editorChrome/onEditorChrome`, dividers use
`editorDivider`, and selected controls use `editorSelection/onEditorSelection`.
The surrounding workspace uses `editorCanvas`; never recolor document content
to match dark chrome. `DocumentSemanticColor.editorHeader/onEditorHeader`
is the accessible header pair; badge accents are decorative, not text colors.
Normal text/header labels target 4.5:1 contrast; state also needs a check,
selection outline or semantic selected flag.

`EditorTypography.control` is 14sp and `caption` 12sp, with proportional line
height. `EditorGeometry` defines 20/24dp glyphs and minimum 56dp header/72dp
ribbon heights. All interactive targets use `AppLayout.minHitTarget` (48dp)
on both platforms. A compact glyph does not imply a compact hitbox.
Icon roles: navigation/undo/redo use neutral chrome foreground; destructive
actions use the theme error pair; file identity uses document accents.

At 320dp or enlarged EN/VI text, move secondary Fit/View to More, then grow
the header into rows. Filename and saving/dirty status remain visible.
Formatting groups may scroll horizontally independently of the document.
Controls grow with text instead of clipping fixed-height labels. Include safe
areas and keyboard insets. Test 320/390/600/1024dp and 1x/1.6x/2x scaling.
Motion is a phase 4 contract; static references provide no timing evidence.
