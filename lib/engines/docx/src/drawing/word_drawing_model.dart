import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:document_app/core/document_app_core.dart';
import 'word_drawing_stroke.dart';
export 'word_drawing_stroke.dart';

class WordDrawingModel extends ChangeNotifier {
  final visualChanges = ChangeNotifier();
  void repaint() => visualChanges.notifyListeners();
  final List<WordDrawingStroke> strokes = [];
  String? selectedId;
  WordDrawingStroke? get selected =>
      strokes.where((s) => s.id == selectedId).firstOrNull;
  bool get isSelected => selected != null;
  void select(String? id) {
    selectedId = strokes.any((s) => s.id == id) ? id : null;
    repaint();
  }

  String encode() => jsonEncode({
    'version': 1,
    'strokes': strokes.map((s) => s.toJson()).toList(),
  });
  void restore(String value) {
    final json = jsonDecode(value) as Map<String, dynamic>;
    final list = json['strokes'] as List;
    if (json['version'] != 1 || list.length > 10000) {
      throw const FormatException('Unsupported drawing data.');
    }
    // Version 1 without IDs migrates by array index, deterministically. Never group.
    final decoded = list.indexed
        .map(
          (s) => WordDrawingStroke.fromJson(
            s.$2 as Map<String, dynamic>,
            legacyId: 'legacy-${s.$1}',
          ),
        )
        .toList();
    if (decoded.map((s) => s.id).toSet().length != decoded.length ||
        decoded.fold<int>(0, (sum, s) => sum + s.points.length) > 500000) {
      throw const FormatException('Invalid drawing identities or size.');
    }
    strokes
      ..clear()
      ..addAll(decoded);
    if (!strokes.any((s) => s.id == selectedId)) selectedId = null;
    notifyListeners();
    repaint();
  }

  Rect? get bounds {
    final s = selected;
    if (s == null || s.points.isEmpty) return null;
    return Rect.fromPoints(s.points.first, s.points.first)
        .expandToInclude(
          s.points.fold(
            Rect.fromPoints(s.points.first, s.points.first),
            (r, p) => r.expandToInclude(Rect.fromPoints(p, p)),
          ),
        )
        .inflate(s.strokeWidth / 2);
  }

  void deleteSelected() {
    strokes.removeWhere((s) => s.id == selectedId);
    selectedId = null;
    repaint();
  }

  void clear() {
    strokes.clear();
    selectedId = null;
    repaint();
  }

  @override
  void dispose() {
    visualChanges.dispose();
    super.dispose();
  }
}

/// Drawing gestures form individual commands, separate from text editor history.
class WordDrawingHistory {
  WordDrawingHistory(this.model)
    : _committed = model.encode(),
      _saved = model.encode();
  final WordDrawingModel model;
  final CommandHistory history = CommandHistory();
  String _committed;
  String _saved;
  bool get isDirty => model.encode() != _saved;
  void load(String value) {
    model.restore(value);
    _committed = model.encode();
    _saved = _committed;
    history.clear();
  }

  void commit() {
    final after = model.encode(), before = _committed;
    final selected = model.selectedId;
    if (before == after) return;
    history.execute(
      CallbackEditCommand(
        onApply: () {
          model.restore(after);
          model.select(selected);
          _committed = after;
        },
        onUndo: () {
          model.restore(before);
          model.select(selected);
          _committed = before;
        },
      ),
    );
  }

  void markSaved(String snapshot) {
    _saved = snapshot;
  }

  void undo() => history.undo();
  void redo() => history.redo();
}
