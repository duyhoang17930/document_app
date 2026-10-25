import 'package:cunning_document_scanner/cunning_document_scanner.dart';

class ScanPage {
  const ScanPage({required this.path, required this.index});

  final String path;
  final int index;
}

abstract interface class ScannerService {
  Future<List<ScanPage>> scan({int maxPages = 100});
}

final class CunningScannerService implements ScannerService {
  const CunningScannerService({this.iosScannerOptions});

  final IosScannerOptions? iosScannerOptions;

  @override
  Future<List<ScanPage>> scan({int maxPages = 100}) async {
    final paths = await CunningDocumentScanner.getPictures(
      noOfPages: maxPages,
      asPdf: false,
      iosScannerOptions: iosScannerOptions,
    );
    if (paths == null) return const [];
    return [
      for (var index = 0; index < paths.length; index++)
        ScanPage(path: paths[index], index: index),
    ];
  }
}
