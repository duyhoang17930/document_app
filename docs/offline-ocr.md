# Offline OCR support

The scanner uses `flutter_tesseract_ocr` with Tesseract 4 on Android and iOS. The
English and Vietnamese `tessdata_fast` models are bundled in `assets/tessdata/`,
so recognition does not download a model or call a service at runtime.

## Supported workflow

- Scanner review can crop, rotate, reorder, and then run OCR on every page.
- Tool Hub can OCR an imported image or PDF. PDFs are rasterized page by page.
- OCR results are editable and copyable before export.
- Export creates a PDF containing the original page image plus an invisible text
  layer. Tesseract hOCR line bounding boxes are used for text placement.
- Export also offers a UTF-8 `.txt` companion file.
- Outputs are previewed first, then saved through `LocalToolOutputStore`, which
  writes and registers them in the persistent document repository.

## Platform and model limits

OCR is intentionally reported as unsupported on web, Windows, macOS, and Linux.
Those targets do not currently have the bundled native Tesseract adapter wired
into this application. The existing scanner is also mobile-platform oriented.

Recognition quality depends on the image. Empty recognition is preserved as an
empty editable page rather than fabricated text. Edited text is reflowed across
the detected line boxes, so its placement is approximate after editing.

The searchable PDF generator itself is platform-independent and uses the bundled
Noto Sans font for Vietnamese glyphs. It runs in a Dart isolate so PDF creation
does not block the Flutter UI isolate.

## Verification

`test/engine_scan/searchable_pdf_test.dart` parses the generated PDF with a
separate PDF parser and verifies two pages contain English and Vietnamese text
operators. `test/engine_scan/offline_ocr_contract_test.dart` verifies the model
assets and unsupported-platform error path. Real native OCR recognition must be
run on an Android or iOS device; it cannot execute on the Windows test host.
