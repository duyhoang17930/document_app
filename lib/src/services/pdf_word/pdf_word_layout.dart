import 'dart:math' as math;
import 'pdf_word_model.dart';

/// Geometry first. Never concatenate the PDF paint order across two columns.
List<WordBlock> reconstructWordPage(
  List<WordGlyph> glyphs,
  double pageWidth, {
  int rotation = 0,
  List<WordBox> rules = const [],
  List<WordPicture> pictures = const [],
}) {
  final remaining = glyphs
      .where((g) => g.text.trim().isNotEmpty && g.box.height > 0)
      .toList();
  final blocks = <WordBlock>[];
  // A table is accepted only for a complete ruled rectangular grid. No guess
  // from aligned prose, no invented merged cells, no cross-page table joining.
  final horizontal = rules.where((r) => r.height <= 2 && r.width > 30).toList();
  final vertical = rules.where((r) => r.width <= 2 && r.height > 15).toList();
  for (final top in horizontal) {
    final peers =
        horizontal
            .where(
              (r) =>
                  (r.left - top.left).abs() < 2 &&
                  (r.right - top.right).abs() < 2 &&
                  r.top >= top.top,
            )
            .toList()
          ..sort((a, b) => a.top.compareTo(b.top));
    if (peers.length < 3 || peers.length > 101) continue;
    final bottom = peers.last;
    final sides =
        vertical
            .where(
              (r) =>
                  (r.top - top.top).abs() < 2 &&
                  (r.bottom - bottom.top).abs() < 2 &&
                  r.left >= top.left - 2 &&
                  r.left <= top.right + 2,
            )
            .toList()
          ..sort((a, b) => a.left.compareTo(b.left));
    if (sides.length < 3 ||
        sides.length > 21 ||
        (sides.first.left - top.left).abs() > 2 ||
        (sides.last.left - top.right).abs() > 2) {
      continue;
    }
    final box = WordBox(top.left, top.top, top.width, bottom.top - top.top);
    if (blocks.any((b) => b.box.overlaps(box))) continue;
    final rows = <List<List<WordParagraph>>>[];
    for (var y = 0; y < peers.length - 1; y++) {
      final row = <List<WordParagraph>>[];
      for (var x = 0; x < sides.length - 1; x++) {
        final cell = WordBox(
          sides[x].left,
          peers[y].top,
          sides[x + 1].left - sides[x].left,
          peers[y + 1].top - peers[y].top,
        );
        final chars = remaining
            .where(
              (g) => cell.contains(
                g.box.left + g.box.width / 2,
                g.box.top + g.box.height / 2,
              ),
            )
            .toList();
        row.add(_paragraphs(chars, rotation: rotation));
      }
      rows.add(row);
    }
    if (rows.expand((r) => r).expand((c) => c).isEmpty) continue;
    blocks.add(
      WordTable(box, rows, [
        for (var x = 0; x < sides.length - 1; x++)
          sides[x + 1].left - sides[x].left,
      ]),
    );
    remaining.removeWhere(
      (g) => box.contains(
        g.box.left + g.box.width / 2,
        g.box.top + g.box.height / 2,
      ),
    );
  }
  blocks.addAll(_paragraphs(remaining, rotation: rotation));
  blocks.addAll(pictures);
  return _readingOrder(blocks, pageWidth);
}

WordBox _turn(WordBox b, int rotation) => switch (rotation) {
  90 => WordBox(-b.bottom, b.left, b.height, b.width),
  180 => WordBox(-b.right, -b.bottom, b.width, b.height),
  270 => WordBox(b.top, -b.right, b.height, b.width),
  _ => b,
};
List<WordParagraph> _paragraphs(List<WordGlyph> glyphs, {int rotation = 0}) {
  if (rotation == 0) return _flatParagraphs(glyphs);
  final normalized = [
    for (final g in glyphs)
      WordGlyph(
        g.text,
        _turn(g.box, (360 - rotation) % 360),
        bold: g.bold,
        italic: g.italic,
        color: g.color,
        wordBoundary: g.wordBoundary,
      ),
  ];
  return [
    for (final p in _flatParagraphs(normalized))
      WordParagraph(_turn(p.box, rotation), p.runs),
  ];
}

List<WordParagraph> _flatParagraphs(List<WordGlyph> glyphs) {
  glyphs.sort((a, b) => a.box.top.compareTo(b.box.top));
  final lines = <List<WordGlyph>>[];
  for (final glyph in glyphs) {
    List<WordGlyph>? target;
    // PDF engines return tight boxes around each glyph. Superscripts can have
    // only a small vertical overlap with the ordinary glyphs on their line;
    // keep that lower threshold so they do not become a separate paragraph.
    for (final line in lines.reversed.take(8)) {
      final sameLine = line.any((existing) {
        final overlap =
            math.min(existing.box.bottom, glyph.box.bottom) -
            math.max(existing.box.top, glyph.box.top);
        return overlap >=
                math.min(existing.box.height, glyph.box.height) * .25 ||
            (existing.box.bottom - glyph.box.bottom).abs() <= 1;
      });
      if (sameLine) {
        target = line;
        break;
      }
    }
    (target ?? (lines..add([])).last).add(glyph);
  }
  final result = <WordParagraph>[];
  for (final line in lines) {
    line.sort((a, b) => a.box.left.compareTo(b.box.left));
    final groups = <List<WordGlyph>>[[]];
    for (final glyph in line) {
      final current = groups.last;
      if (current.isNotEmpty &&
          glyph.box.left - current.last.box.right >
              math.max(20, glyph.box.height * 2.5)) {
        groups.add([]);
      }
      groups.last.add(glyph);
    }
    for (final group in groups) {
      if (group.isEmpty) continue;
      final runs = <WordRun>[];
      final text = StringBuffer();
      WordGlyph? previous;
      WordGlyph style = group.first;
      final lineSize = (group.map((g) => g.box.height).reduce(math.max) * 1.25)
          .clamp(6.0, 72.0);
      void flush() {
        if (text.isNotEmpty) {
          runs.add(
            WordRun(
              text.toString(),
              size: lineSize,
              bold: style.bold,
              italic: style.italic,
              color: style.color,
            ),
          );
          text.clear();
        }
      }

      for (final g in group) {
        if (g.bold != style.bold ||
            g.italic != style.italic ||
            g.color != style.color) {
          flush();
          style = g;
        }
        if (previous != null &&
            g.wordBoundary &&
            !previous.text.endsWith(' ') &&
            !g.text.startsWith(' ')) {
          text.write(' ');
        }
        text.write(g.text);
        previous = g;
      }
      flush();
      final left = group.map((g) => g.box.left).reduce(math.min),
          right = group.map((g) => g.box.right).reduce(math.max);
      final top = group.map((g) => g.box.top).reduce(math.min),
          bottom = group.map((g) => g.box.bottom).reduce(math.max);
      result.add(
        WordParagraph(WordBox(left, top, right - left, bottom - top), runs),
      );
    }
  }
  result.sort((a, b) => a.box.top.compareTo(b.box.top));
  return result;
}

List<WordBlock> _readingOrder(List<WordBlock> blocks, double width) {
  if (blocks.length < 2) return blocks;
  // Recursive XY cut: first separate full-width headings/figures horizontally,
  // then persistent white gutters. This keeps an entire column before the next.
  List<WordBlock> cut(List<WordBlock> values, int depth) {
    if (values.length < 2 || depth > 16) {
      return values..sort((a, b) => a.box.top.compareTo(b.box.top));
    }
    final xs = values.toList()
      ..sort((a, b) => a.box.left.compareTo(b.box.left));
    var edge = xs.first.box.right;
    for (var i = 1; i < xs.length; i++) {
      if (xs[i].box.left - edge > math.max(18, width * .035)) {
        return [
          ...cut(xs.sublist(0, i), depth + 1),
          ...cut(xs.sublist(i), depth + 1),
        ];
      }
      edge = math.max(edge, xs[i].box.right);
    }
    final ys = values.toList()..sort((a, b) => a.box.top.compareTo(b.box.top));
    edge = ys.first.box.bottom;
    var best = 0.0, split = 0;
    for (var i = 1; i < ys.length; i++) {
      final gap = ys[i].box.top - edge;
      if (gap > 4) {
        final below = ys.sublist(i).toList()
          ..sort((a, b) => a.box.left.compareTo(b.box.left));
        if (below.length >= 4) {
          var rightEdge = below.first.box.right;
          for (var j = 1; j < below.length; j++) {
            if (below[j].box.left - rightEdge > math.max(18, width * .035) &&
                j >= 2 &&
                below.length - j >= 2) {
              return [
                ...cut(ys.sublist(0, i), depth + 1),
                ...cut(ys.sublist(i), depth + 1),
              ];
            }
            rightEdge = math.max(rightEdge, below[j].box.right);
          }
        }
      }
      if (gap > best) {
        best = gap;
        split = i;
      }
      edge = math.max(edge, ys[i].box.bottom);
    }
    if (best > 4 && split > 0) {
      return [
        ...cut(ys.sublist(0, split), depth + 1),
        ...cut(ys.sublist(split), depth + 1),
      ];
    }
    return ys;
  }

  final ordered = cut(blocks, 0);
  final merged = <WordBlock>[];
  for (final block in ordered) {
    final previous = merged.isEmpty ? null : merged.last;
    if (block is WordParagraph &&
        previous is WordParagraph &&
        (block.box.left - previous.box.left).abs() < 3 &&
        block.box.top >= previous.box.bottom &&
        block.box.top - previous.box.bottom < block.box.height * .8 &&
        (block.runs.first.size - previous.runs.last.size).abs() < 1 &&
        !RegExp(r'^[•●▪\-]|^\d+[.)]\s').hasMatch(block.text) &&
        !RegExp(r'[.!?:;]$').hasMatch(previous.text)) {
      merged[merged.length - 1] = WordParagraph(
        WordBox(
          previous.box.left,
          previous.box.top,
          math.max(previous.box.width, block.box.width),
          block.box.bottom - previous.box.top,
        ),
        [
          ...previous.runs,
          WordRun(' ', size: previous.runs.last.size),
          ...block.runs,
        ],
      );
    } else {
      merged.add(block);
    }
  }
  return merged;
}
