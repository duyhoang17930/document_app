# Task 03.10 — PDF to Word round-trip and scientific fidelity

## Result

The tested PDF content opens, edits, saves, closes, and reopens in SuperDoc in both Chromium and the Android WebView editor. The supported text, table, and image content survived the round trips and Microsoft Word opened the editor-saved DOCX and exported it to PDF.

Two verified fidelity defects were fixed in the PDF-to-Word path:

- Tight superscript/subscript glyph boxes could split a math line and scramble reading order. Line grouping now compares a glyph with every glyph already on a candidate line. The regression fixture preserves `Powers: x² + y₁ = z₀` exactly.
- The writer hardcoded `Noto Sans`, which was absent on the Word test machine and rendered as unreadable substituted glyphs. New documents now declare Arial for run and document defaults. The Word PDF render was visually checked after the change.

Android OCR also ran with `vie+eng` instead of `eng+vie`. The on-device scanned Vietnamese fixture then retained `Tiếng Việt Đặng Thị Ánh` and its English line. OCR output continues to include `ocr-check-text` so users know to verify recognition.

## Round-trip coverage

| Area | Observed result |
| --- | --- |
| Browser | `@playwright/test` and Chromium were available. The real SuperDoc browser flow edited, saved, reopened, and saved a second time. Text, Unicode, table cells, two images, and edits survived both passes. |
| Android | Android 16 emulator conversion used PDFium and bundled Tesseract. The real WebView editor accepted an edit, saved, reopened, and saved again. Vietnamese and the edit marker survived. Source PDFs remained byte-identical. |
| Word renderer | Microsoft Word COM reported version 12.0. It opened the twice-saved DOCX and exported a two-page PDF with one table and two inline images. Extracted text and rendered page images were inspected. |
| English, Vietnamese, line breaks | Text and paragraph breaks remained editable and readable in the output. |
| Greek/math Unicode | Greek letters, superscripts/subscripts, `½`, micro/degree units, chemistry subscripts, and inline/display symbols remained text. The regression case verifies superscript/subscript reading order. |
| Tables and images | The ruled grid became one editable table with six cells. The mixed-page illustration and full-page scan fallback remained two valid image parts after save/reopen. The fallback image dimensions retain the source page aspect ratio. |
| Columns, header/footer | Two-column text was ordered left-to-right and retained, but reflowed into one body-text flow. Top and footer text remained in the body, not Word header/footer parts. |
| Rotation | Existing focused service coverage verified a rotated page’s landscape dimensions and text extraction. A separate visual Word rendering comparison for rotated pages was not performed. |

## Math classification

- **A — editable text:** Greek, superscript/subscript, `1/2` and `½`, units, chemistry notation, and inline/display strings survived as Unicode/text. Integral, sum, root, matrix, and limit examples in the PDF corpus are literal readable text forms (`x dx`, `i = 1 to n`, `sqrt(2)`, `[1 2; 3 4]`, and `lim ...`), not semantic equations.
- **B — OMML:** none. The converted DOCX contains no `m:oMath` or `m:oMathPara`; the editor round-trip test checks this explicitly. The converter does not infer equation structure from glyph positions.
- **C — preserved image:** an OCR-unavailable scanned scientific page, including its formula-like content, remains a page-sized PNG through editor save/reopen and Word export.
- **D — incorrect/missing:** no missing or changed text was observed in the tested editable corpus. Complex equations are not made semantically editable; they remain text or a whole-page image where the source is scanned.

The scan fallback is page-level, not formula-region-level. The app does not currently have a confidence-calibrated equation detector that can safely isolate only a formula region.

## Research decision

The upstream project references were checked because the corpus exercises equation and scan limits:

- [Marker](https://github.com/datalab-to/marker) distinguishes a text-layer-oriented fast path from a model-assisted path for math-heavy documents.
- [MinerU](https://github.com/opendatalab/MinerU) recognizes formulas into LaTeX and supports complex layout, but requires its document-model pipeline.
- [pix2tex / LaTeX-OCR](https://github.com/lukas-blecher/LaTeX-OCR) maps formula images to LaTeX using a PyTorch model and downloaded checkpoints; its output is a recognition prediction, not guaranteed semantics.
- [pdf2docx](https://github.com/ArtifexSoftware/pdf2docx) documents a rule-based layout reconstruction approach and is no longer actively maintained by Artifex.

No model or external runtime was added. The existing evidence supports preserving uncertain scanned content as an image; it does not support serializing guessed OMML. Region-level equation recognition remains future work.

## Performance and runtime limits

The Windows PDFium synthetic-page benchmark measured:

| Pages | Input | DOCX | Conversion |
| ---: | ---: | ---: | ---: |
| 1 | 4.6 KB | 2.1 KB | 21 ms |
| 10 | 42.6 KB | 2.2 KB | 50 ms |
| 49 | 211 KB | 2.4 KB | 274 ms |
| 50 | 216 KB | 2.4 KB | 184 ms |
| 100 | 433 KB | 2.7 KB | 239 ms |

These are single synthetic host runs, not a production workload benchmark. The test records process RSS before and after conversion, but does not measure peak memory, so no peak-memory claim is made. Android editor startup was about 7.0 seconds on first open and 4.1 seconds on reopen; editor exports took about 0.6 and 0.4 seconds. iOS runtime verification was unavailable on this Windows host.

## Remaining limitations

- DOCX equation structures (OMML) are not generated. Unicode math text is editable but is not a fraction, root, matrix, or equation object.
- Multi-column layout, headers, and footers are not rebuilt as Word layout structures; the text remains in the body and may reflow.
- Font family fidelity is not extracted from the PDF. Arial provides a readable Office-compatible default, and the output continues to report `font-substitution`.
- OCR can still make high-confidence recognition errors. The Android sample passed with Vietnamese-first recognition, but the `ocr-check-text` warning remains necessary.
- Scanned-page fallback preserves the complete page as one image, not just a formula region.

## Verification

- Focused suite with Chromium enabled: **29 passed, 1 skipped** (the opt-in host OCR test); includes the two-pass browser round trip and 1/10/49/50/100-page cases.
- Android integration on `emulator-5556` (Android 16): **passed**, including conversion, real OCR, WebView editing, save/reopen, and a second save.
- Microsoft Word open/export: **passed** for the editor-saved DOCX; two A4 pages, one table, two inline images.
- `flutter analyze --no-pub`: passed with no issues.
- `git diff --check`: passed with no whitespace errors.
