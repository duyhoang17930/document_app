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
