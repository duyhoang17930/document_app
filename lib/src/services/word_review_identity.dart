import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Offline identity preference; document review data remains in the DOCX.
class WordReviewIdentity {
  const WordReviewIdentity({this.root});
  final Directory? root;

  Future<File> _file() async {
    final directory = root ?? await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    return File('${directory.path}/word-review-author.txt');
  }

  Future<String> load() async {
    try {
      final name = (await (await _file()).readAsString()).trim();
      if (name.isNotEmpty && name.length <= 120) return name;
    } catch (_) {
      // First launch or a platform without a preference directory.
    }
    return 'User';
  }

  Future<void> save(String name) async {
    if (name.trim().isEmpty || name.length > 120) {
      throw ArgumentError.value(name, 'name');
    }
    final file = await _file();
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(name.trim(), flush: true);
    await pending.rename(file.path);
  }
}
