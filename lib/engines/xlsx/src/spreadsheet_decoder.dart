part of 'xlsx_engine.dart';

SpreadsheetDocument _decodeSpreadsheet(Uint8List bytes) {
  final watch = Stopwatch()..start();
  final package = OoxmlPackage.open(bytes);
  final document = SpreadsheetDocument(package);
  if (kDebugMode) {
    debugPrint(
      '[XlsxOpen] package-decoded elapsedMs=${watch.elapsedMilliseconds}',
    );
  }
  return document;
}
