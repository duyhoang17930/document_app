import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:pdfrx/pdfrx.dart';

enum PdfMarkupType {
  highlight,
  underline,
  strikeThrough,
}

class HighlightColorOption {
  const HighlightColorOption({
    required this.name,
    required this.color,
  });

  final String name;
  final Color color;
}

class PdfHighlightPalette {
  static const List<HighlightColorOption> options = [
    HighlightColorOption(name: 'Vàng', color: Color(0xFFFFEB3B)),
    HighlightColorOption(name: 'Đỏ', color: Color(0xFFFF5252)),
    HighlightColorOption(name: 'Lục', color: Color(0xFF69F0AE)),
    HighlightColorOption(name: 'Lam', color: Color(0xFF40C4FF)),
    HighlightColorOption(name: 'Cam', color: Color(0xFFFFAB40)),
    HighlightColorOption(name: 'Tím', color: Color(0xFFE040FB)),
  ];

  static const Color defaultColor = Color(0xFFFFEB3B);
}

class PdfMarkup {
  const PdfMarkup({
    required this.id,
    required this.pageNumber,
    required this.type,
    required this.color,
    required this.quads,
  });

  final String id;

  // Trang bắt đầu từ 1.
  final int pageNumber;
  final PdfMarkupType type;
  final Color color;

  // Tọa độ trong trang PDF, không phải tọa độ màn hình.
  // Mỗi dòng chữ có thể có một hoặc nhiều vùng.
  final List<PdfTextQuad> quads;

  Map<String, dynamic> toJson() => {
    'id': id,
    'pageNumber': pageNumber,
    'type': type.name,
    'color': color.toARGB32(),
    'quads': quads.map((q) => q.toJson()).toList(),
  };

  factory PdfMarkup.fromJson(Map<String, dynamic> json) => PdfMarkup(
    id: json['id'] as String,
    pageNumber: json['pageNumber'] as int,
    type: PdfMarkupType.values.byName(json['type'] as String),
    color: Color((json['color'] as num).toInt()),
    quads: (json['quads'] as List<dynamic>)
        .map((q) => PdfTextQuad.fromJson(q as Map<String, dynamic>))
        .toList(),
  );
}

class PdfTextQuad {
  const PdfTextQuad({
    required this.topLeft,
    required this.topRight,
    required this.bottomLeft,
    required this.bottomRight,
  });

  final Offset topLeft;
  final Offset topRight;
  final Offset bottomLeft;
  final Offset bottomRight;

  PdfRect toPdfRect() {
    final left = math.min(topLeft.dx, bottomLeft.dx);
    final top = math.max(topLeft.dy, topRight.dy);
    final right = math.max(topRight.dx, bottomRight.dx);
    final bottom = math.min(bottomLeft.dy, bottomRight.dy);
    return PdfRect(left, top, right, bottom);
  }

  factory PdfTextQuad.fromPdfRect(PdfRect rect) => PdfTextQuad(
    topLeft: Offset(rect.left, rect.top),
    topRight: Offset(rect.right, rect.top),
    bottomLeft: Offset(rect.left, rect.bottom),
    bottomRight: Offset(rect.right, rect.bottom),
  );

  Map<String, dynamic> toJson() => {
    'topLeft': [topLeft.dx, topLeft.dy],
    'topRight': [topRight.dx, topRight.dy],
    'bottomLeft': [bottomLeft.dx, bottomLeft.dy],
    'bottomRight': [bottomRight.dx, bottomRight.dy],
  };

  factory PdfTextQuad.fromJson(Map<String, dynamic> json) {
    final tl = json['topLeft'] as List;
    final tr = json['topRight'] as List;
    final bl = json['bottomLeft'] as List;
    final br = json['bottomRight'] as List;
    return PdfTextQuad(
      topLeft: Offset((tl[0] as num).toDouble(), (tl[1] as num).toDouble()),
      topRight: Offset((tr[0] as num).toDouble(), (tr[1] as num).toDouble()),
      bottomLeft: Offset((bl[0] as num).toDouble(), (bl[1] as num).toDouble()),
      bottomRight: Offset((br[0] as num).toDouble(), (br[1] as num).toDouble()),
    );
  }
}

class PdfMarkupCodec {
  static String encodeList(List<PdfMarkup> markups) {
    return jsonEncode(markups.map((m) => m.toJson()).toList());
  }

  static List<PdfMarkup> decodeList(String jsonString) {
    if (jsonString.trim().isEmpty) return [];
    try {
      final list = jsonDecode(jsonString) as List<dynamic>;
      return list
          .map((item) => PdfMarkup.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}