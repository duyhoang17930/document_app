# Shared DOCX snapshot failure

Save, autosave, DOCX sharing and PDF export inside the mobile Word editor all
capture the live WebView document, then preserve and validate its OOXML. The
standalone conversion tool reads the saved file directly. Success in that tool
does not establish that live editor export succeeds or includes unsaved edits.

## Reproduced failure

A synthetic DOCX round-tripped through local LibreOffice, then edited and
exported by the bundled SuperDoc, failed in `preserveDocxExport` with:

```text
The Word export changed unsupported XML
(attribute:http://schemas.openxmlformats.org/markup-compatibility/2006|Ignorable).
```

SuperDoc expands `mc:Ignorable` to include additional extension prefixes. The
old guard compared the entire prefix string, rejecting a valid addition as
lost content before either storage or PDF rendering could begin.

`docx_export_compatibility.dart` compares this one attribute as a set of
namespace URIs resolved in the element's scope. Reordering, duplicate prefixes,
renaming equivalent prefixes and adding namespaces are accepted. Losing or
rebinding an original namespace, or using an unbound prefix, still fails.
Unknown XML, other extension attributes, opaque package parts and relationship
validation retain their existing guards. The exported declaration is kept;
this change does not modify text, images, ink or the atomic write path.

## Regression coverage

- `docx_markup_compatibility_test.dart`: live controller snapshot twice,
  validation and PDF preparation; compatible additions/aliases; rejection of
  removed/rebound/unbound namespaces and lost unknown XML/attributes.
- The browser fixture now includes Word-style compatibility declarations so
  existing autosave and preservation tests exercise the actual SuperDoc export
  and native preservation bridge with them.
- Optional local reproduction with a synthetic LibreOffice DOCX:
  `WORD_SAVE_SOURCE=/absolute/path/synthetic.docx npx playwright test save-document.spec.js --workers=1`

This reproduction identifies one shared-path defect. The user's generic draft
failure message alone cannot establish that every failure has this cause.
No phone testing or Word/WPS compatibility acceptance is implied.

Local verification: `flutter analyze` is clean; all 5 browser tests across
autosave, preservation and the explicit synthetic LibreOffice reproduction
passed. The Word/PDF/atomic-write suite passed 163 tests and timed out in two
drawing widget saves under parallel load. Rerunning the entire drawing widget
file alone passed all 6 tests, including both timed-out cases. The dedicated
compatibility/export controller group passed all 32 tests. These are local
structure, browser and widget results, not acceptance on the user's document
or Android device.
