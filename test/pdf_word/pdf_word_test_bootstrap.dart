import 'dart:io';

import 'package:pdfrx/pdfrx.dart' show Pdfrx;

/// Configures the native PDFium asset explicitly for host-side PDF→Word tests.
///
/// The native-assets resolver writes platform-specific paths, so tests must not
/// assume the Linux asset path when they run on Windows or macOS. A missing
/// asset remains a hard failure: silently skipping the PDFium setup would make
/// the conversion tests pass without exercising the real parser.
Future<Directory> configurePdfWordTestEnvironment(String prefix) async {
  final cache = await Directory.systemTemp.createTemp(prefix);
  final relativePath = switch (true) {
    _ when Platform.isWindows => 'build/native_assets/windows/pdfium.dll',
    _ when Platform.isMacOS => 'build/native_assets/macos/libpdfium.dylib',
    _ => 'build/native_assets/linux/libpdfium.so',
  };
  final module = File(relativePath);
  if (!module.existsSync()) {
    throw StateError(
      'PDFium native asset not found at ${module.path}. '
      'Run flutter pub get/build native assets before running PDF→Word tests.',
    );
  }
  Pdfrx.cacheDirectoryPath = cache.path;
  Pdfrx.pdfiumModulePath = module.absolute.path;
  return cache;
}
