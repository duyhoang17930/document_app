# Task 03.11 — Scan & OCR final report

Date: 2026-10-27 (Asia/Saigon)
Reviewed baseline: `0cd9794410df23cbe0a787d2d35b4629b7cf7d8a`
Scope: scanner, offline OCR, and searchable-PDF integration only.

## 1. Two-column root cause

Tesseract PSM 3 full-page recognition returned correct hOCR boxes for many pages, but the generated text order on the synthetic English two-column page switched between columns by row. Reading the `ocr_line` sequence as returned therefore produced a row-major transcript. PSM 4 and PSM 6 also were evaluated; those modes did not correct the target two-column case in this corpus. Tesseract documents PSM 4 as a single-column mode and PSM 6 as a single uniform text block, so neither is a general two-column reading-order solution ([Tesseract page segmentation guidance](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html), [hOCR output and command-line modes](https://tesseract-ocr.github.io/tessdoc/Command-Line-Usage.html)).

The final path keeps the PSM 3 hOCR result unless both conditions hold: a central vertical projection-profile valley indicates a plausible gutter, and the hOCR box order visits the right side before switching back to the left. It then OCRs the two crops separately, emits left-column text followed by right-column text, and offsets right-side boxes back into source-image coordinates. This is a limited projection/gutter detector informed by whitespace-based XY-cut research; it is not a full XY-cut implementation ([XY-cut paper](https://digitalcommons.unl.edu/cseconfwork/48/)).

## 2. Before/after CER and WER

The profile A/B used the same 17-page English corpus in one Android profile run. CER/WER preserve punctuation and Unicode, collapse whitespace, and retain diacritics. The after pass was slower overall because it performs extra OCR only for a page whose hOCR order is interleaved; these single-run timings do not establish a stable performance change.

| Corpus slice | PSM 3 without column re-OCR | Final PSM 3 | Result |
| --- | ---: | ---: | --- |
| English corpus, 17 pages | CER 5.905%, WER 17.045%, 12.838 s | CER 3.017%, WER 14.394%, 13.601 s | Lower error; 0.763 s slower in this run |
| Single-column, 15 pages | All recognized text identical between runs | All recognized text identical | No single-column regression |
| English two-column fixture | CER 44.660%, WER 57.143% | CER 0.971%, WER 7.143% | Reading order corrected |
| Scientific two-column fixture | CER 9.091%, WER 38.889% | CER 9.091%, WER 38.889% | Existing order retained; no rescan |
| Vietnamese OCR, 2 fixtures | — | CER 0%, WER 0% | Separate Vietnamese PSM 3 pass |

PSM 4 and PSM 6 subset results, plus per-fixture output, are retained in the full profile artifact. The column re-OCR gate is deliberately conditional so pages already in column order are not rewritten.

Artifacts: [baseline metrics](artifacts/scan_ocr_benchmark/task03_11_baseline-metrics.json), [after metrics](artifacts/scan_ocr_benchmark/task03_11_after-metrics.json), [full profile and performance metrics](artifacts/scan_ocr_benchmark/task03_11_profile_final-metrics.json), [fixture ground truth](artifacts/scan_ocr_benchmark/fixture-ground-truth.json).

## 3. Android searchable PDF

The Android hOCR path now keeps actual word boxes and their confidence values. A searchable layer is rejected if any OCR box is missing, empty, outside the source image, or lacks a finite 0-100 confidence score. Ordinary OCR needs mean confidence of at least 80; every box on math/science text must score at least 90. The PDF exporter uses the original OCR box for each overlay and no longer invents proportional word boxes from a line rectangle.

The emulator profile generated a one-page, 56,633-byte PDF containing both the source image and text. Extracted text had CER 0%, all 17 text elements aligned to their OCR boxes, and the saved file was read and reopened successfully. A separate three-page scanned-PDF check retained page order `[0, 1, 2]` and measured CER 0.331%. All measured OCR boxes were within their source-image bounds.

## 4. iOS searchable PDF

Source inspection found that the current iOS OCR bridge exposes plain-text extraction and does not return hOCR geometry. No invisible text boxes are fabricated for this path. For scanned image pages without reliable geometry, export remains an image-only scan PDF plus an OCR TXT companion. A source PDF that already contains embedded text continues to pass through as its original PDF bytes.

**iOS runtime and device behavior: NOT TESTED.** There was no macOS/iOS runtime or physical iOS device available in this run.

## 5. Math and scientific content

The corpus included Greek symbols, superscripts/subscripts, fractions, inline equations, chemical formulas, and a scientific two-column page. Formula-heavy OCR remains poor: CER 33.333%, WER 77.778%, mean confidence 74.6. The scientific two-column page scored CER 9.091%, WER 38.889%, with mean confidence 85.5. Both fail the stricter math confidence threshold and are excluded from a searchable text layer. Their source scan remains the visual record, and OCR text stays in the TXT companion. No formula correction or large math model was added.

## 6. Camera and device verification

**Real-device camera and physical-device OCR: NOT TESTED.** The profile ran on Android emulator `emulator-5554`, x86_64, Android API 37 (Android 17); the guest reported 4,006,172 kB of RAM. The camera-style fixture is a generated synthetic image, not a camera capture. Emulator success is not treated as evidence that real camera capture or a low-memory phone passed.

## 7. Memory and performance

One profile pass measured repeated synthetic scanned-image batches. RSS is process RSS sampled every 50 ms; “peak increase” is sampled peak minus the starting RSS, not an OS high-water mark.

| Pages | Elapsed | Per page | Sampled RSS peak | Peak increase | Temp entries after |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 10 | 6.260 s | 626.0 ms | 432.6 MiB | 70.7 MiB | 0 |
| 30 | 17.262 s | 575.4 ms | 435.7 MiB | 28.8 MiB | 0 |
| 50 | 54.216 s | 1084.3 ms | 491.2 MiB | 91.4 MiB | 0 |

These are single-run emulator measurements and do not establish physical-device or low-memory performance. The RSS sampler can miss short-lived peaks.

## 8. Tests and validation

- Android profile integration benchmark: passed on the final tree, including OCR, searchable-PDF write/read, cancellation, page batches, and source-PDF checks.
  Command: lutter drive --profile -d emulator-5554 --driver=integration_test/scan_ocr_driver.dart --target=integration_test/scan_ocr_android_test.dart --dart-define=OCR_BENCHMARK_LABEL=task03_11_profile_final --no-pub.
- `flutter test --no-pub test/engine_scan`: 17 tests passed, including hOCR confidence/geometry, unknown-confidence rejection, formula rejection, timeout cleanup contract, and exact no-op PNG/JPEG preservation.
- `flutter test --no-pub test/checklist/09_scanner/scanner_test.dart`: 4 tests passed, covering camera permission handling, scan PDF save/reopen, crop/rotate/grayscale, and cancellation preserving source images.
- `flutter analyze --no-pub`: no issues found.
- `git diff --check`: passed.
- Runtime cancellation completed with `cancelled: true` and zero temporary entries. Timeout cleanup is covered with a fake native backend; a real native OCR hang was not induced. Searchable PDF was written, read, and reopened by the integration check; app-process restart was not tested.

## 9. Known limitations

- The corpus is synthetic. Real camera captures, varied phone sensors, glare, perspective distortion, and physical low-memory devices remain untested.
- The gutter detector handles a central whitespace valley and a specific hOCR right-to-left-to-left order switch. Irregular columns, full-width material between columns, off-center gutters, rotated layouts, and complex tables were not benchmarked.
- Formula OCR is not dependable. Confidence is a heuristic mean over OCR boxes, not a guarantee that every formula token is correct.
- iOS behavior is based on source inspection only; iOS geometry, orientation, search/copy, save/reopen, and fallback output were not exercised on-device.
- The integration run checked cancellation and cleanup, but not app restart or a real native timeout.
- Timings and sampled RSS are from one emulator profile run; do not interpret them as a device-wide speedup or peak-memory guarantee.
