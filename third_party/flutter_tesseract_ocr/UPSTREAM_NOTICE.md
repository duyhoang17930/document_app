# Managed upstream snapshot

This directory is a DocumentApp-managed local fork of the `flutter_tesseract_ocr`
package, version **0.4.31**, copied from the resolved pub.dev archive before the
DocumentApp changes below.

- Upstream: https://github.com/khjde1207/tesseract_ocr
- Package source: https://pub.dev/packages/flutter_tesseract_ocr/versions/0.4.31
- Resolved archive SHA-256 from `pubspec.lock`:
  `63552ab444f3fa3b2e86485ad3a40cfcf70408fcd14cd061d87bfd3c7ff22a0e`
- Upstream Git revision: not embedded in the published package metadata, so it
  is intentionally not guessed.
- The upstream BSD 3-Clause `LICENSE`, Android/iOS sources, Dart API, bundled
  Android AAR, and declared package assets are preserved.
- The upstream example application is omitted; it is not part of the package
  runtime or its registered plugin implementation.

DocumentApp changes are limited to Android `TessBaseAPI` ownership, serialized
native work, failure reporting, and engine-detach cleanup. The Tesseract engine,
bundled AAR, OCR models, Dart API, iOS source, and recognition behavior are not
replaced.
