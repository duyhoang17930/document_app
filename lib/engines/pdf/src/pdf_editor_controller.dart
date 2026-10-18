import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';
import 'pdf_markup.dart';

class PdfEditorController extends ChangeNotifier {
  PdfViewerController? _viewerController;
  final List<PdfMarkup> _markups = [];
  Color _selectedColor = PdfHighlightPalette.defaultColor;
  PdfMarkupType _selectedType = PdfMarkupType.highlight;
  PdfTextSelection? _currentSelection;
  bool _hasSelection = false;
  int _revision = 0;
  int _savedRevision = 0;

  PdfViewerController? get viewerController => _viewerController;
  bool get isDirty => _revision != _savedRevision;
  int get revision => _revision;
  List<PdfMarkup> get markups => List.unmodifiable(_markups);
  Color get selectedColor => _selectedColor;
  PdfMarkupType get selectedType => _selectedType;
  bool get hasSelection => _hasSelection;
  PdfTextSelection? get currentSelection => _currentSelection;

  void attachViewer(PdfViewerController controller) {
    _viewerController = controller;
  }

  void updateSelection(PdfTextSelection selection) {
    _currentSelection = selection;
    final hasText = selection.hasSelectedText;
    if (_hasSelection != hasText) {
      _hasSelection = hasText;
      notifyListeners();
    }
  }

  void setColor(Color color) {
    if (_selectedColor != color) {
      _selectedColor = color;
      notifyListeners();
    }
  }

  void setMarkupType(PdfMarkupType type) {
    if (_selectedType != type) {
      _selectedType = type;
      notifyListeners();
    }
  }

  /// Applies highlight or other markup to currently selected text.
  /// Returns `true` if markup was applied, `false` if there is no selected text.
  Future<bool> applyMarkupToSelection({
    PdfMarkupType? type,
    Color? color,
  }) async {
    final effectiveType = type ?? _selectedType;
    final effectiveColor = color ?? _selectedColor;
    final delegate = _viewerController?.textSelectionDelegate;
    if (delegate == null || !delegate.hasSelectedText) {
      return false;
    }

    final ranges = await delegate.getSelectedTextRanges();
    if (ranges.isEmpty) return false;

    for (final range in ranges) {
      final quads = <PdfTextQuad>[];
      for (final rect in range.enumerateFragmentBoundingRects()) {
        quads.add(PdfTextQuad.fromPdfRect(rect.bounds));
      }
      if (quads.isNotEmpty) {
        _markups.add(
          PdfMarkup(
            id: '${DateTime.now().microsecondsSinceEpoch}_${range.start}',
            pageNumber: range.pageNumber,
            type: effectiveType,
            color: effectiveColor,
            quads: quads,
          ),
        );
      }
    }

    _revision++;
    _hasSelection = false;
    _currentSelection = null;
    await delegate.clearTextSelection();
    notifyListeners();
    return true;
  }

  /// Removes all markups (regardless of type or color) intersecting with the current selection.
  /// Returns `true` if any markups were removed, `false` otherwise.
  Future<bool> removeMarkupsInSelection() async {
    final delegate = _viewerController?.textSelectionDelegate;
    if (delegate == null || !delegate.hasSelectedText) {
      return false;
    }

    final ranges = await delegate.getSelectedTextRanges();
    if (ranges.isEmpty) return false;

    final initialCount = _markups.length;

    for (final range in ranges) {
      final pageNumber = range.pageNumber;
      final selRects = <PdfRect>[];
      for (final fragment in range.enumerateFragmentBoundingRects()) {
        selRects.add(fragment.bounds);
      }

      _markups.removeWhere((markup) {
        if (markup.pageNumber != pageNumber) return false;
        for (final quad in markup.quads) {
          final mRect = quad.toPdfRect();
          for (final sRect in selRects) {
            if (_rectsIntersect(mRect, sRect)) {
              return true;
            }
          }
        }
        return false;
      });
    }

    final removed = _markups.length < initialCount;
    if (removed) {
      _revision++;
      notifyListeners();
    }
    _hasSelection = false;
    _currentSelection = null;
    await delegate.clearTextSelection();
    return removed;
  }

  static bool _rectsIntersect(PdfRect a, PdfRect b) {
    final aMinX = math.min(a.left, a.right);
    final aMaxX = math.max(a.left, a.right);
    final aMinY = math.min(a.top, a.bottom);
    final aMaxY = math.max(a.top, a.bottom);

    final bMinX = math.min(b.left, b.right);
    final bMaxX = math.max(b.left, b.right);
    final bMinY = math.min(b.top, b.bottom);
    final bMaxY = math.max(b.top, b.bottom);

    const margin = 2.0;
    return aMinX <= bMaxX + margin &&
        aMaxX >= bMinX - margin &&
        aMinY <= bMaxY + margin &&
        aMaxY >= bMinY - margin;
  }

  void removeLastMarkup() {
    if (_markups.isNotEmpty) {
      _markups.removeLast();
      _revision++;
      notifyListeners();
    }
  }

  void removeMarkup(String id) {
    _markups.removeWhere((m) => m.id == id);
    _revision++;
    notifyListeners();
  }

  void clearAllMarkups() {
    if (_markups.isNotEmpty) {
      _markups.clear();
      _revision++;
      notifyListeners();
    }
  }

  void restoreMarkups(List<PdfMarkup> markups) {
    _markups.clear();
    _markups.addAll(markups);
    _revision++;
    notifyListeners();
  }

  void loadMarkups(List<PdfMarkup> loaded) {
    _markups.clear();
    _markups.addAll(loaded);
    _revision = 0;
    _savedRevision = 0;
    notifyListeners();
  }

  void markSaved() {
    _savedRevision = _revision;
    notifyListeners();
  }
}

