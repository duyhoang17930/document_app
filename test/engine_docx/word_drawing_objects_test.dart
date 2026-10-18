import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_geometry.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_preview.dart';
import 'package:document_app/src/screens/word_drawing_overlay.dart';

List<WordDrawingAnchor> get anchors => List.generate(
  3,
  (i) => WordDrawingAnchor(
    'P$i',
    Rect.fromLTWH(20, 30 + i * 200, 250, 20),
    1,
    page: i,
    pageBounds: Rect.fromLTWH(0, i * 200, 300, 180),
  ),
);
WordDrawingStroke stroke(int i) => WordDrawingStroke(
  id: 'S$i',
  paragraph: 'P$i',
  points: [const Offset(10, 10), const Offset(50, 30)],
  color: Colors.red,
  strokeWidth: 4,
);
void main() {
  test('legacy migration retains every stroke with stable independent IDs', () {
    final old = jsonEncode({
      'version': 1,
      'strokes': List.generate(
        3,
        (i) => stroke(i).toJson()
          ..remove('id')
          ..remove('position'),
      ),
    });
    final model = WordDrawingModel()..restore(old);
    final saved = model.encode();
    expect(model.strokes.map((s) => s.id).toSet().length, 3);
    model.restore(old);
    expect(model.encode(), saved);
    model.restore(saved);
    expect(model.encode(), saved);
    final duplicate = jsonDecode(saved);
    duplicate['strokes'][1]['id'] = 'legacy-0';
    expect(() => model.restore(jsonEncode(duplicate)), throwsFormatException);
    expect(model.encode(), saved);
  });
  test(
    'three page selection, segment hits, stacking, resize and history isolate objects',
    () {
      final model = WordDrawingModel()
        ..strokes.addAll(List.generate(3, stroke));
      final history = WordDrawingHistory(model);
      final initial = model.encode();
      model.select('S1');
      expect(history.isDirty, isFalse);
      expect(drawingHitTest(model, anchors, const Offset(50, 250)), 'S1');
      expect(drawingHitTest(model, anchors, const Offset(250, 250)), isNull);
      expect(drawingHitTest(model, anchors, const Offset(50, 190)), isNull);
      final target = model.selected!, original = target.copy();
      final b = strokeViewportBounds(target, anchors)!;
      final corner = b.inflate(12).bottomRight;
      resizeDrawing(
        target,
        original,
        anchors[1],
        b,
        3,
        corner + (b.bottomRight - b.topLeft),
      );
      expect(strokeViewportBounds(target, anchors)!.topLeft, b.topLeft);
      history.commit();
      expect(model.strokes[0].toJson(), stroke(0).toJson());
      expect(model.strokes[2].toJson(), stroke(2).toJson());
      expect(model.selected!.strokeWidth, 8);
      history.undo();
      expect(model.encode(), initial);
      history.redo();
      expect(model.selected!.strokeWidth, 8);
      model.deleteSelected();
      history.commit();
      expect(model.strokes.map((s) => s.id), ['S0', 'S2']);
      history.undo();
      expect(model.strokes[1].id, 'S1');
      model.clear();
      history.commit();
      history.undo();
      expect(model.strokes.length, 3);
      final top = stroke(0);
      model.strokes.add(
        WordDrawingStroke(
          id: 'top',
          paragraph: top.paragraph,
          points: top.points,
          color: top.color,
          strokeWidth: 1,
        ),
      );
      expect(drawingHitTest(model, anchors, const Offset(30, 40)), 'top');
    },
  );
  testWidgets(
    'single points render separate previews, even in the same paragraph',
    (t) async {
      final model = WordDrawingModel()
        ..strokes.addAll([stroke(0), stroke(0).copy()]);
      // Give the second gesture its own identity, as the pointer implementation does.
      model.strokes[1] = WordDrawingStroke(
        id: 'dot',
        paragraph: 'P0',
        points: [const Offset(100, 90)],
        color: Colors.blue,
        strokeWidth: 3,
      );
      final previews = await t.runAsync(
        () => renderDrawingPreviews(model.encode()),
      );
      expect(previews!.length, 2);
      expect(previews[1].width, 5);
      expect(previews[1].png, isNotEmpty);
    },
  );
  testWidgets(
    'pointer crossing page gap splits strokes; cancel, selection, drag and corner resize',
    (t) async {
      final model = WordDrawingModel();
      final history = WordDrawingHistory(model);
      var pen = true;
      var commits = 0;
      late StateSetter rebuild;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (c, set) {
                rebuild = set;
                return SizedBox(
                  width: 300,
                  height: 600,
                  child: WordDrawingOverlay(
                    isDrawMode: true,
                    isDrawingEnabled: pen,
                    drawColor: Colors.red,
                    strokeWidth: 4,
                    drawingModel: model,
                    anchors: anchors,
                    onDrawingChanged: () {
                      commits++;
                      history.commit();
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );
      final origin = t.getTopLeft(find.byType(WordDrawingOverlay));
      final gesture = await t.startGesture(origin + const Offset(30, 40));
      await gesture.moveTo(origin + const Offset(60, 60));
      await t.pump();
      expect(commits, 0);
      await gesture.moveTo(origin + const Offset(65, 190));
      await t.pump();
      expect(commits, 1);
      await gesture.moveTo(origin + const Offset(30, 240));
      await t.pump();
      await gesture.up();
      await t.pump();
      expect(model.strokes.map((s) => s.paragraph), ['P0', 'P1']);
      expect(commits, 2);
      final first = model.strokes.first.toJson();
      rebuild(() => pen = false);
      await t.pump();
      await t.tapAt(origin + const Offset(30, 40));
      await t.pump();
      expect(model.selectedId, model.strokes.first.id);
      await t.tapAt(origin + const Offset(220, 250));
      await t.pump();
      expect(model.selectedId, isNull);
      // Drag the dot on page 2. Page 1 remains byte-for-byte unchanged.
      await t.dragFrom(origin + const Offset(30, 240), const Offset(35, 20));
      await t.pump();
      expect(model.strokes.first.toJson(), first);
      expect(commits, 3);
      final moved = model.encode();
      final corner = strokeViewportBounds(
        model.selected!,
        anchors,
      )!.inflate(12).bottomRight;
      await t.dragFrom(origin + corner, const Offset(30, 30));
      await t.pump();
      expect(commits, 4);
      expect(model.encode(), isNot(moved));
      history.undo();
      expect(model.encode(), moved);
      final start = strokeViewportBounds(model.strokes.last, anchors)!.center;
      final cancel = await t.startGesture(origin + start);
      await cancel.moveBy(const Offset(30, 20));
      await t.pump();
      await cancel.cancel();
      await t.pump();
      expect(model.encode(), moved);
      expect(commits, 4);
      history.undo();
      expect(model.strokes.first.toJson(), first);
      history.undo();
      expect(model.strokes.length, 1);
      history.redo();
      expect(model.strokes.length, 2);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
