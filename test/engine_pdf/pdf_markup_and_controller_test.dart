import 'dart:ui';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PdfMarkup and PdfHighlightPalette', () {
    test('PdfHighlightPalette contains standard highlight colors', () {
      expect(PdfHighlightPalette.options.length, 6);
      final names = PdfHighlightPalette.options.map((o) => o.name).toList();
      expect(names, containsAll(['Vàng', 'Đỏ', 'Lục', 'Lam', 'Cam', 'Tím']));
      expect(PdfHighlightPalette.defaultColor, const Color(0xFFFFEB3B));
    });

    test('PdfMarkup and PdfTextQuad serialize to and from JSON', () {
      final markup = PdfMarkup(
        id: 'markup_1',
        pageNumber: 1,
        type: PdfMarkupType.highlight,
        color: const Color(0xFFFF5252),
        quads: [
          const PdfTextQuad(
            topLeft: Offset(10, 100),
            topRight: Offset(80, 100),
            bottomLeft: Offset(10, 80),
            bottomRight: Offset(80, 80),
          ),
        ],
      );

      final json = markup.toJson();
      final restored = PdfMarkup.fromJson(json);

      expect(restored.id, 'markup_1');
      expect(restored.pageNumber, 1);
      expect(restored.type, PdfMarkupType.highlight);
      expect(restored.color, markup.color);
      expect(restored.quads.length, 1);
      expect(restored.quads.first.topLeft, const Offset(10, 100));

      final jsonString = PdfMarkupCodec.encodeList([markup]);
      final list = PdfMarkupCodec.decodeList(jsonString);
      expect(list.length, 1);
      expect(list.first.id, 'markup_1');
    });

    test('PdfTextQuad converts to PdfRect correctly', () {
      const quad = PdfTextQuad(
        topLeft: Offset(20, 150),
        topRight: Offset(120, 150),
        bottomLeft: Offset(20, 130),
        bottomRight: Offset(120, 130),
      );

      final rect = quad.toPdfRect();
      expect(rect.left, 20);
      expect(rect.right, 120);
      expect(rect.top, 150);
      expect(rect.bottom, 130);
    });
  });

  group('PdfEditorController', () {
    test('tracks color, markup types, and dirty state', () {
      final controller = PdfEditorController();
      expect(controller.selectedColor, PdfHighlightPalette.defaultColor);
      expect(controller.selectedType, PdfMarkupType.highlight);
      expect(controller.isDirty, isFalse);
      expect(controller.hasSelection, isFalse);

      var notified = 0;
      controller.addListener(() => notified++);

      controller.setColor(const Color(0xFF40C4FF));
      expect(controller.selectedColor, const Color(0xFF40C4FF));
      expect(notified, 1);

      controller.setMarkupType(PdfMarkupType.underline);
      expect(controller.selectedType, PdfMarkupType.underline);
      expect(notified, 2);

      controller.loadMarkups([
        PdfMarkup(
          id: 'test_id',
          pageNumber: 1,
          type: PdfMarkupType.highlight,
          color: const Color(0xFFFFEB3B),
          quads: const [
            PdfTextQuad(
              topLeft: Offset(10, 50),
              topRight: Offset(50, 50),
              bottomLeft: Offset(10, 30),
              bottomRight: Offset(50, 30),
            ),
          ],
        ),
      ]);
      expect(controller.markups.length, 1);
      expect(controller.isDirty, isFalse);

      controller.removeLastMarkup();
      expect(controller.markups, isEmpty);
      expect(controller.isDirty, isTrue);

      controller.markSaved();
      expect(controller.isDirty, isFalse);

      controller.setMarkupType(PdfMarkupType.strikeThrough);
      expect(controller.selectedType, PdfMarkupType.strikeThrough);

      controller.loadMarkups([
        PdfMarkup(
          id: 'm1',
          pageNumber: 1,
          type: PdfMarkupType.highlight,
          color: const Color(0xFFFFEB3B),
          quads: const [],
        ),
        PdfMarkup(
          id: 'm2',
          pageNumber: 1,
          type: PdfMarkupType.underline,
          color: const Color(0xFF40C4FF),
          quads: const [],
        ),
      ]);
      expect(controller.markups.length, 2);

      controller.removeMarkup('m1');
      expect(controller.markups.length, 1);
      expect(controller.markups.first.id, 'm2');

      controller.clearAllMarkups();
      expect(controller.markups, isEmpty);
      expect(controller.isDirty, isTrue);

      controller.restoreMarkups([
        PdfMarkup(
          id: 'restored',
          pageNumber: 1,
          type: PdfMarkupType.highlight,
          color: const Color(0xFFFF5252),
          quads: const [],
        ),
      ]);
      expect(controller.markups.length, 1);
      expect(controller.markups.first.id, 'restored');
      expect(controller.isDirty, isTrue);
    });

    test('removeMarkupsInSelection returns false when no selection', () async {
      final controller = PdfEditorController();
      final removed = await controller.removeMarkupsInSelection();
      expect(removed, isFalse);
    });
  });
}

