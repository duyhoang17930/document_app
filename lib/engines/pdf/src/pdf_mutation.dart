import 'dart:typed_data';

import 'package:flutter/material.dart' show Color;
import 'package:pdf_document/pdf_document.dart';

enum PdfMutationCapability {
  textAnnotation,
  inkAnnotation,
  highlightAnnotation,
  redaction,
}

enum PdfEditTool { freeText, image, link, stamp, note, ink, eraser, signature }

enum PdfMarkupKind { highlight, underline, strikeOut }

abstract interface class PdfMutationAdapter {
  Set<PdfMutationCapability> get supportedCapabilities;
}

/// Adapter around `pdf_document`'s real PDF editor.
///
/// Every mutation is committed to PDF bytes immediately. This gives the
/// screen one source of truth: the viewer, undo/redo, and save all use the
/// same edited byte stream instead of a sidecar draft.
final class PdfEditingMutationAdapter implements PdfMutationAdapter {
  PdfEditingMutationAdapter(Uint8List bytes, {String password = ''})
    : _password = password,
      _initialBytes = Uint8List.fromList(bytes),
      _bytes = Uint8List.fromList(bytes),
      _document = PdfDocument.open(bytes, password: password) {
    _editor = PdfEditor(_document);
  }

  final String _password;
  final Uint8List _initialBytes;
  Uint8List _bytes;
  PdfDocument _document;
  late PdfEditor _editor;
  final List<Uint8List> _undoStack = [];
  final List<Uint8List> _redoStack = [];
  PdfEditTool? _armedTool;
  int _color = 0x00D02020;
  double _strokeWidth = 2;

  @override
  Set<PdfMutationCapability> get supportedCapabilities => const {
    PdfMutationCapability.textAnnotation,
    PdfMutationCapability.inkAnnotation,
    PdfMutationCapability.highlightAnnotation,
    PdfMutationCapability.redaction,
  };

  Uint8List get bytes => Uint8List.fromList(_bytes);

  bool get isModified => !_sameBytes(_initialBytes, _bytes);

  bool get canUndo => _undoStack.isNotEmpty;

  bool get canRedo => _redoStack.isNotEmpty;

  PdfEditTool? get armedTool => _armedTool;

  void arm(PdfEditTool tool) => _armedTool = tool;

  void setColor(Color color) => _color = color.toARGB32() & 0x00FFFFFF;

  void setStrokeWidth(double width) => _strokeWidth = width.clamp(1, 24);

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(bytes);
    _replace(_undoStack.removeLast());
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(bytes);
    _replace(_redoStack.removeLast());
  }

  void addFreeText(String text) {
    if (text.trim().isEmpty) return;
    _mutate((editor, page, rect) {
      editor.addFreeText(page, rect, text.trim(), color: _color);
    });
  }

  void addNote(String text) {
    if (text.trim().isEmpty) return;
    _mutate((editor, page, rect) {
      editor.addNote(page, rect.left, rect.top, text.trim(), color: _color);
    });
  }

  void addInk() {
    _mutate((editor, page, rect) {
      final y = rect.bottom + rect.height / 2;
      editor.addInk(
        page,
        <List<(double, double)>>[
          [
            (rect.left, y),
            (rect.left + rect.width / 2, y + 18),
            (rect.right, y),
          ],
        ],
        color: _color,
        strokeWidth: _strokeWidth,
      );
    });
  }

  void addMarkup(PdfMarkupKind kind) {
    _mutate((editor, page, rect) {
      final quads = [rect];
      switch (kind) {
        case PdfMarkupKind.highlight:
          editor.addHighlight(page, quads, color: _color);
        case PdfMarkupKind.underline:
          editor.addUnderline(page, quads, color: _color);
        case PdfMarkupKind.strikeOut:
          editor.addStrikeOut(page, quads, color: _color);
      }
    });
  }

  void addRedaction() {
    _mutate((editor, page, rect) {
      editor.addRedaction(page, [rect], fillColor: 0x000000);
    });
  }

  void addLink(String uri) {
    if (uri.trim().isEmpty) return;
    _mutate((editor, page, rect) {
      editor.addLinkToUri(
        page,
        [rect],
        uri: uri.trim(),
        underlineColor: _color,
      );
    });
  }

  void addStamp(String text) {
    if (text.trim().isEmpty) return;
    _mutate((editor, page, rect) {
      editor.addStamp(page, rect, text.trim(), color: _color);
    });
  }

  void addImage(Uint8List imageBytes) {
    _mutate((editor, page, rect) {
      final image = PdfEmbeddableImage.decode(imageBytes);
      editor.addImageStamp(page, rect, image);
    });
  }

  void addAttachment({required String fileName, required Uint8List data}) {
    _mutate((editor, page, rect) {
      editor.addFileAttachmentAnnotation(
        page,
        fileName: fileName,
        data: data,
        rect: rect,
        description: 'Attached from DocumentApp',
      );
    });
  }

  void deleteSelected() {
    _mutate((editor, page, _) {
      final annotations = _document.page(page).annotations;
      if (annotations.isNotEmpty) {
        editor.removeAnnotation(page, annotations.last);
      }
    });
  }

  bool applyRedactions() {
    final hasRedaction = [
      for (var page = 0; page < _document.pageCount; page++)
        ..._document.page(page).annotations,
    ].any((annotation) => annotation.subtype == 'Redact');
    if (!hasRedaction) return false;
    _commit(() => _editor.applyRedactions());
    return true;
  }

  bool flattenAnnotations() {
    var found = false;
    for (var page = 0; page < _document.pageCount; page++) {
      found |= _document.page(page).annotations.isNotEmpty;
    }
    if (!found) return false;
    _commit(() {
      for (var page = 0; page < _document.pageCount; page++) {
        _editor.flattenAnnotations(page);
      }
      return _editor.save();
    });
    return true;
  }

  void _mutate(
    void Function(PdfEditor editor, int page, PdfRect rect) operation,
  ) {
    if (_document.pageCount == 0) return;
    const page = 0;
    final box = _document.page(page).cropBox;
    final width = box.width.clamp(120, 280).toDouble();
    final height = box.height.clamp(28, 64).toDouble();
    final left = box.left + 36;
    final bottom = (box.bottom + box.height * 0.65).clamp(
      box.bottom,
      box.top - height,
    );
    final rect = PdfRect(left, bottom, left + width, bottom + height);
    _commit(() {
      operation(_editor, page, rect);
      return _editor.save();
    });
  }

  void _commit(Uint8List Function() save) {
    final before = bytes;
    final after = save();
    if (_sameBytes(before, after)) return;
    _undoStack.add(before);
    _redoStack.clear();
    _replace(after);
  }

  void _replace(Uint8List bytes) {
    _bytes = Uint8List.fromList(bytes);
    _document = PdfDocument.open(_bytes, password: _password);
    _editor = PdfEditor(_document);
  }

  static bool _sameBytes(Uint8List left, Uint8List right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }
}

class UnsupportedPdfMutation implements Exception {
  const UnsupportedPdfMutation(this.operation);

  final String operation;

  @override
  String toString() => 'PDF operation is not supported yet: $operation';
}
