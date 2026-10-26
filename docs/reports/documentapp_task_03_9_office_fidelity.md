# Task 03.9 — Office to PDF Fidelity

## Result

The two PPTX text-coverage failures reported by Task 03.4 have been reproduced and traced through source XML, the presentation model, PDF drawing, and PDF text extraction. The confirmed business deck clipping/visibility problems and event deck line-break loss are fixed. The 9 XLSX and 7 PPTX fixture benchmark now reports 100% text coverage, valid page counts, no export errors, and unchanged source bytes.

Independent Office/LibreOffice visual comparison is **BLOCKED** in this environment. The results below establish semantic and structural checks, not visual parity.

## Baseline and after

Task 03.4 reported:

| Fixture | Task 03.4 PDF text coverage | Task 03.9 PDF text coverage | Export/pages after |
| --- | ---: | ---: | --- |
| `business-productivity.pptx` | 85.71% (6 missing source tokens) | 100% | 9/9 slides |
| `event-celebration.pptx` | 97.02% (5 missing source tokens) | 100% | 19/19 slides |
| Other 5 PPTX fixtures | 100% | 100% | All slide counts match |
| 9 XLSX fixtures | 100% | 100% | All exported; each has at least one page |

The refreshed metrics are in [`after_metrics.json`](artifacts/office_pdf_benchmark/after_metrics.json). All 16 entries have no export error, no PDF text tokens missing under the benchmark's source-to-PDF check, and `sourceUnchanged=true`.

## PPTX missing-token investigation

The trace was:

```text
slide XML (<a:t>, <a:br>, shape properties)
  -> PresentationDocument visual objects
  -> OfficePdfExporter presentation drawing
  -> PDF text extraction
```

### Business productivity

The six Task 03.4 misses were the full `industry.` sentence, `45%`, `10%`, `Our Team around the world`, and the tails of two long paragraph strings. These were real output problems: fixed-size text boxes clipped text at the source font size, and the narrow no-wrap percentage labels lost `%`. The parser also discarded `bodyPr wrap="none"`, so the exporter could not preserve the source's no-wrap intent. Separately, percentage text was white over circles whose source fill was white with 19% alpha; parsing only the fill color made the circles opaque and hid the labels.

The parser now retains no-wrap and fill opacity metadata. PDF text is scaled down within its source bounds when necessary, and PPTX shape fills apply alpha. The permanent regression test checks all six original strings and the 19% ellipse fill opacity.

### Event celebration

The five misses were `opportunity sizing`, `mirjam@contoso.com`, `commences`, `subscribers`, and `kicks off`. Their text runs existed in source XML and in the model. The parser dropped explicit DrawingML `<a:br/>` line breaks, joining adjacent lines such as “Financial planning” and “commences”. This caused bad word boundaries in rendered text and made the token coverage check fail. `_drawingText` now preserves those paragraph line breaks; all five strings are found in the resulting PDF.

This was not deletion of the underlying words in the XML or model. It was a real layout/word-boundary error in the generated PDF, now covered by regression checks. The refreshed benchmark still reports `product swot` in `sourceTokensMissingFromParsedVisuals`: that diagnostic compares each individual XML text run for exact equality with a whole visual object's text. The PDF source-to-output check finds that token, so this remaining diagnostic is not evidence of missing PDF text.

## XLSX print fidelity

The source scan found three defined print-area rules in two workbooks: one in `project-tracker.xlsx` and two in `sales-tracker.xlsx`. Several sheets contain `pageSetup` scale and orientation values, including `fitToHeight="0"`; no sampled sheet contains `rowBreaks` or `colBreaks`.

The layout exporter uses populated-cell/drawing extents, maps orientation to A4 portrait or landscape, and uses a fixed 28-point page margin. It does not apply the defined print areas, `pageSetup` scale/fit settings, paper size, source margins, or manual page breaks. Consequently the XLSX benchmark proves that fixture content is exported and extractable, but it does not prove Excel-equivalent print areas, pagination, paper size, or clipping. Those remain unsupported pending a valid independent renderer and targeted implementation work.

## Charts, shapes, images, and fonts

- The fix preserves DrawingML fill alpha, which corrected the business deck's translucent circle backgrounds. Basic source shape geometry and drawing bounds continue through the current renderer.
- Charts are drawn from parsed/cached series and rasterized into the PDF. Fixture chart parsing/export diagnostics did not produce export failures, but this run did not perform a visual or independent chart-value comparison.
- Custom geometry, gradients, shadows, rotation/transforms, advanced chart styling, and complete theme/color transforms are not guaranteed to match Office.
- PPTX fonts still use available PDF/theme fallbacks. Run-level typography, kerning, line spacing, autofit, and text placement are not Office-equivalent. The fit-to-bounds correction may reduce text size for long content.
- This work does not claim image, shape, chart, or font pixel parity.

## Reference renderer status

Microsoft PowerPoint is installed, but a usable automation reference could not be established: the `PowerPoint.Application` COM registration in the current user hive resolves to WPS Office, even though the Microsoft `POWERPNT.EXE` binary is present. A WPS PDF render was inspected as a diagnostic and showed corrupted theme-font/glyph rendering in the event deck, so it is not a trustworthy reference. LibreOffice is not installed, and no WSL distribution is available here.

Windows documents that `HKEY_CLASSES_ROOT` merges machine and per-user class registrations, with per-user registration taking precedence; this is consistent with the observed COM routing. See [HKEY_CLASSES_ROOT key](https://learn.microsoft.com/en-us/windows/win32/sysinfo/hkey-classes-root-key) and [RegOverridePredefKey](https://learn.microsoft.com/en-us/windows/win32/api/winreg/nf-winreg-regoverridepredefkey). No PDF from DocumentApp was used as an independent reference, and visual parity is not claimed.

## Fixes made

- Preserve explicit DrawingML line breaks when building text objects.
- Preserve shape fill alpha and apply it while rasterizing PDF shape backgrounds.
- Retain the `wrap="none"` text-body setting and scale oversized text to fit its object bounds.
- Add regression assertions for every previously missing PPTX string and the translucent business-deck shape.

## Verification

- Focused suite: `flutter test --no-pub test/services/nonword_audit_regressions_test.dart test/engine_pptx/presentation_template_rendering_test.dart test/office_pdf_fidelity_benchmark_test.dart test/office_pdf_missing_content_test.dart --reporter expanded` — 23 tests passed. The benchmark covered all 9 XLSX and 7 PPTX fixtures; the regression test checked the previously missing content and source immutability.
- `flutter analyze --no-pub` — no issues found.
- `git diff --check` — passed.
- `flutter devices` found Windows, Chrome, and Edge only; no Android device or emulator was available.
- No dedicated cancellation or memory-stress measurement was run. The fixture benchmark records one host elapsed time per file and is not a performance distribution or mobile benchmark.

## Remaining limitations

Print-area and page-break fidelity, Office-equivalent page sizing/margins/scaling, full PPTX font/layout behavior, custom shape and chart appearance, independent chart-value comparison, and pixel-level Office comparison remain unverified or unsupported. The focused host tests establish that the previously identified corpus text misses no longer occur; they do not establish Android/iOS runtime behavior or Office visual equivalence.
