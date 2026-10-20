import 'dart:typed_data';

/// Coordinates are points, origin top-left in the displayed (rotated) page.
class WordBox {
  const WordBox(this.left, this.top, this.width, this.height);
  final double left, top, width, height;
  double get right => left + width;
  double get bottom => top + height;
  bool contains(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;
  bool overlaps(WordBox other) =>
      left < other.right &&
      right > other.left &&
      top < other.bottom &&
      bottom > other.top;
}

class WordGlyph {
  const WordGlyph(
    this.text,
    this.box, {
    this.bold = false,
    this.italic = false,
    this.color = '000000',
    this.wordBoundary = false,
  });
  final String text;
  final WordBox box;
  final bool bold, italic, wordBoundary;
  final String color;
}

class WordRun {
  const WordRun(
    this.text, {
    this.size = 11,
    this.bold = false,
    this.italic = false,
    this.color = '000000',
  });
  final String text, color;
  final double size;
  final bool bold, italic;
}

sealed class WordBlock {
  const WordBlock(this.box);
  final WordBox box;
}

class WordParagraph extends WordBlock {
  const WordParagraph(super.box, this.runs, {this.heading = false});
  final List<WordRun> runs;
  final bool heading;
  String get text => runs.map((r) => r.text).join();
}

class WordTable extends WordBlock {
  const WordTable(super.box, this.rows, this.widths);
  final List<List<List<WordParagraph>>> rows;
  final List<double> widths;
}

class WordPicture extends WordBlock {
  const WordPicture(super.box, this.png);
  final Uint8List png;
}

enum PdfWordPageKind { text, scan, mixed, damagedText, blank }

class WordPage {
  const WordPage(this.width, this.height, this.kind, this.blocks);
  final double width, height;
  final PdfWordPageKind kind;
  final List<WordBlock> blocks;
}

class PdfWordResult {
  const PdfWordResult(this.bytes, this.pages, this.warnings);
  final Uint8List bytes;
  final List<PdfWordPageKind> pages;
  final List<String> warnings;
}

enum PdfWordStage {
  analyzing,
  recognizing,
  building,
  publishing,
  completed,
  cancelling,
  cancelled,
  failed,
}

class PdfWordProgress {
  const PdfWordProgress(
    this.stage, {
    this.completedPages = 0,
    this.totalPages,
    this.page,
  });
  final PdfWordStage stage;
  final int completedPages;
  final int? totalPages, page;
}

class PdfWordFailure implements Exception {
  const PdfWordFailure(this.code, {this.page, this.cause, this.originalStack});
  final String code;
  final Object? cause;
  final StackTrace? originalStack;
  final int? page;
  @override
  String toString() => 'PDF→DOCX: $code${page == null ? '' : ' (page $page)'}';
}

class PdfWordCancelled implements Exception {
  const PdfWordCancelled();
}

class PdfWordCancellation {
  bool _cancelled = false;
  final _listeners = <void Function()>[];
  bool get isCancelled => _cancelled;
  void check() {
    if (_cancelled) throw const PdfWordCancelled();
  }

  void Function() listen(void Function() callback) {
    if (_cancelled) {
      callback();
      return () {};
    }
    _listeners.add(callback);
    return () => _listeners.remove(callback);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final callback in List.of(_listeners)) {
      callback();
    }
    _listeners.clear();
  }
}
