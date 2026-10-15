import 'dart:typed_data';

import 'package:flutter/material.dart' show Color;
import 'package:pdf_document/pdf_document.dart';

enum PdfMutationCapability {
  textAnnotation,
  inkAnnotation,
  highlightAnnotation,
  underlineAnnotation,
  strikeOutAnnotation,
  noteAnnotation,
  linkAnnotation,
  stampAnnotation,
  imageAnnotation,
  attachmentAnnotation,
  redaction,
  flattening,
  signatureAppearance,
  annotationTransform,
}

enum PdfEditTool { freeText, image, link, stamp, note, ink, eraser, signature }

enum PdfMarkupKind { highlight, underline, strikeOut }

/// A stable handle for the most recently created or selected annotation.
///
/// The handle is backed by the PDF annotation name (`/NM`), not by an array
/// index, so it remains valid after an incremental save and reopen.
final class PdfAnnotationHandle {
  const PdfAnnotationHandle({required this.pageIndex, required this.name});

  final int pageIndex;
  final String name;
}

abstract interface class PdfMutationAdapter {
  Set<PdfMutationCapability> get supportedCapabilities;
}

/// Adapter around `pdf_document`'s real PDF editor.
///
/// Mutations are committed to PDF bytes immediately. This gives the screen
/// one source of truth: the viewer, undo/redo, and save all use the same
/// edited byte stream instead of a sidecar draft.
final class PdfEditingMutationAdapter implements PdfMutationAdapter {
  PdfEditingMutationAdapter(Uint8List bytes, {String password = ''})
    : _password = password,
      _initialBytes = Uint8List.fromList(bytes),
      _bytes = Uint8List.fromList(bytes),
      _document = PdfDocument.open(bytes, password: password) {
    _editor = PdfEditor(_document);
  }

  final String _password;
  Uint8List _initialBytes;
  Uint8List _bytes;
  PdfDocument _document;
  late PdfEditor _editor;
  final List<Uint8List> _undoStack = [];
  final List<Uint8List> _redoStack = [];
  PdfEditTool? _armedTool;
  PdfAnnotationHandle? _selectedAnnotation;
  int _annotationSequence = 0;
  int _color = 0x00D02020;
  double _strokeWidth = 2;

  @override
  Set<PdfMutationCapability> get supportedCapabilities => const {
    PdfMutationCapability.textAnnotation,
    PdfMutationCapability.inkAnnotation,
    PdfMutationCapability.highlightAnnotation,
    PdfMutationCapability.underlineAnnotation,
    PdfMutationCapability.strikeOutAnnotation,
    PdfMutationCapability.noteAnnotation,
    PdfMutationCapability.linkAnnotation,
    PdfMutationCapability.stampAnnotation,
    PdfMutationCapability.imageAnnotation,
    PdfMutationCapability.attachmentAnnotation,
    PdfMutationCapability.redaction,
    PdfMutationCapability.flattening,
    PdfMutationCapability.signatureAppearance,
    PdfMutationCapability.annotationTransform,
  };

  Uint8List get bytes => Uint8List.fromList(_bytes);

  bool get isModified => !_sameBytes(_initialBytes, _bytes);

  bool get canUndo => _undoStack.isNotEmpty;

  bool get canRedo => _redoStack.isNotEmpty;

  PdfEditTool? get armedTool => _armedTool;

  PdfAnnotationHandle? get selectedAnnotation => _selectedAnnotation;

  PdfRect pageCropBox([int pageIndex = 0]) {
    if (pageIndex < 0 || pageIndex >= _document.pageCount) {
      throw RangeError.index(pageIndex, _document.pages);
    }
    return _document.page(pageIndex).cropBox;
  }

  PdfRect? get selectedAnnotationRect {
    final annotation = _findSelectedAnnotation();
    return annotation?.rect;
  }

  void arm(PdfEditTool tool) => _armedTool = tool;

  void setColor(Color color) => _color = color.toARGB32() & 0x00FFFFFF;

  void setStrokeWidth(double width) => _strokeWidth = width.clamp(1, 24);

  /// Marks the current byte stream as the persisted baseline after a
  /// successful Save/Save As operation.
  void markSaved([Uint8List? savedBytes]) =>
      _initialBytes = Uint8List.fromList(savedBytes ?? bytes);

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

  void addFreeText(String text, {int pageIndex = 0, PdfRect? rect}) {
    if (text.trim().isEmpty) return;
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        editor.addFreeText(page, box, text.trim(), color: _color, name: name);
      },
    );
  }

  void addNote(String text, {int pageIndex = 0, PdfRect? rect}) {
    if (text.trim().isEmpty) return;
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        editor.addNote(
          page,
          box.left,
          box.top,
          text.trim(),
          color: _color,
          name: name,
        );
      },
    );
  }

  void addInk({
    int pageIndex = 0,
    PdfRect? rect,
    List<List<(double, double)>>? strokes,
  }) {
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        final y = box.bottom + box.height / 2;
        editor.addInk(
          page,
          strokes ??
              <List<(double, double)>>[
                [
                  (box.left, y),
                  (box.left + box.width / 2, y + 18),
                  (box.right, y),
                ],
              ],
          color: _color,
          strokeWidth: _strokeWidth,
          name: name,
        );
      },
    );
  }

  void addMarkup(PdfMarkupKind kind, {int pageIndex = 0, PdfRect? rect}) {
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        final quads = [box];
        switch (kind) {
          case PdfMarkupKind.highlight:
            editor.addHighlight(page, quads, color: _color, name: name);
          case PdfMarkupKind.underline:
            editor.addUnderline(page, quads, color: _color, name: name);
          case PdfMarkupKind.strikeOut:
            editor.addStrikeOut(page, quads, color: _color, name: name);
        }
      },
    );
  }

  void addRedaction({int pageIndex = 0, PdfRect? rect}) {
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        editor.addRedaction(page, [box], fillColor: 0x000000, name: name);
      },
    );
  }

  void addLink(String uri, {int pageIndex = 0, PdfRect? rect}) {
    if (uri.trim().isEmpty) return;
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        editor.addLinkToUri(
          page,
          [box],
          uri: uri.trim(),
          underlineColor: _color,
          name: name,
        );
      },
    );
  }

  void addStamp(String text, {int pageIndex = 0, PdfRect? rect}) {
    if (text.trim().isEmpty) return;
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        editor.addStamp(page, box, text.trim(), color: _color, name: name);
      },
    );
  }

  /// Inserts an image as a real PDF image-stamp annotation.
  ///
  /// Handwritten signatures use this path. It is intentionally separate from
  /// cryptographic PDF signing: an image appearance does not establish signer
  /// identity or document integrity.
  void addImage(Uint8List imageBytes, {int pageIndex = 0, PdfRect? rect}) {
    if (imageBytes.isEmpty) return;
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        final image = PdfEmbeddableImage.decode(imageBytes);
        editor.addImageStamp(page, box, image, name: name);
      },
    );
  }

  void addAttachment({
    required String fileName,
    required Uint8List data,
    int pageIndex = 0,
    PdfRect? rect,
  }) {
    if (fileName.trim().isEmpty || data.isEmpty) return;
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      selectLast: true,
      operation: (editor, page, box, name) {
        editor.addFileAttachmentAnnotation(
          page,
          fileName: fileName,
          data: data,
          rect: box,
          description: 'Attached from DocumentApp',
        );
        // pdf_document 3.8.0 does not expose a /NM argument for attachments.
        // _mutate selects the last annotation after this operation.
      },
    );
  }

  bool moveSelected({required double dx, required double dy}) {
    final annotation = _findSelectedAnnotation();
    if (annotation == null) return false;
    final pageIndex = _selectedAnnotation!.pageIndex;
    final before = bytes;
    _commit(() {
      _editor.moveAnnotation(pageIndex, annotation, dx, dy);
      return _editor.save();
    });
    return !_sameBytes(before, _bytes);
  }

  bool resizeSelected({required double width, required double height}) {
    final annotation = _findSelectedAnnotation();
    if (annotation == null || width <= 0 || height <= 0) return false;
    final pageIndex = _selectedAnnotation!.pageIndex;
    final rect = annotation.rect;
    final before = bytes;
    _commit(() {
      _editor.resizeAnnotation(
        pageIndex,
        annotation,
        PdfRect(rect.left, rect.top - height, rect.left + width, rect.top),
      );
      return _editor.save();
    });
    return !_sameBytes(before, _bytes);
  }

  void deleteSelected() {
    final selected = _findSelectedAnnotation();
    if (selected == null) return;
    final handle = _selectedAnnotation!;
    _commit(() {
      _editor.removeAnnotation(handle.pageIndex, selected);
      return _editor.save();
    });
    _selectedAnnotation = null;
  }

  /// Applies marked redactions through the engine's content-stream rewrite.
  /// The result is compacted, so the previous content revision is not kept in
  /// the exported bytes and redacted text cannot be recovered from it.
  bool applyRedactions() {
    final hasRedaction = [
      for (var page = 0; page < _document.pageCount; page++)
        ..._document.page(page).annotations,
    ].any((annotation) => annotation.subtype == 'Redact');
    if (!hasRedaction) return false;
    _commit(() => _editor.applyRedactions());
    _selectedAnnotation = null;
    return true;
  }

  /// Bakes supported annotation appearances into page content and removes
  /// their interactive dictionaries. The reopened document therefore has no
  /// editable annotation for the flattened item.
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
      return _editor.compress().bytes;
    });
    _selectedAnnotation = null;
    return true;
  }

  void _mutate({
    required int pageIndex,
    required PdfRect? rect,
    required void Function(
      PdfEditor editor,
      int page,
      PdfRect rect,
      String name,
    )
    operation,
    bool selectLast = false,
  }) {
    if (pageIndex < 0 || pageIndex >= _document.pageCount) return;
    final box = rect ?? _defaultPlacement(pageIndex);
    final name = _nextAnnotationName();
    final before = bytes;
    final after = _commit(
      () => _saveMutation((editor) {
        operation(editor, pageIndex, box, name);
      }),
    );
    if (!_sameBytes(before, after)) {
      _selectedAnnotation = PdfAnnotationHandle(
        pageIndex: pageIndex,
        name: name,
      );
      if (selectLast) {
        final annotations = _document.page(pageIndex).annotations;
        final last = annotations.isEmpty ? null : annotations.last;
        if (last?.name != null) {
          _selectedAnnotation = PdfAnnotationHandle(
            pageIndex: pageIndex,
            name: last!.name!,
          );
        }
      }
    }
  }

  Uint8List _saveMutation(void Function(PdfEditor editor) operation) {
    operation(_editor);
    return _editor.save();
  }

  PdfRect _defaultPlacement(int pageIndex) {
    final box = _document.page(pageIndex).cropBox;
    final width = box.width.clamp(120, 280).toDouble();
    final height = box.height.clamp(28, 64).toDouble();
    final left = box.left + 36;
    final bottom = (box.bottom + box.height * 0.65).clamp(
      box.bottom,
      box.top - height,
    );
    return PdfRect(left, bottom, left + width, bottom + height);
  }

  PdfAnnotation? _findSelectedAnnotation() {
    final selected = _selectedAnnotation;
    if (selected != null &&
        selected.pageIndex >= 0 &&
        selected.pageIndex < _document.pageCount) {
      for (final annotation in _document.page(selected.pageIndex).annotations) {
        if (annotation.name == selected.name) return annotation;
      }
    }
    if (_document.pageCount == 0) return null;
    final annotations = _document.page(0).annotations;
    if (annotations.isEmpty) return null;
    final last = annotations.last;
    if (last.name == null) return null;
    _selectedAnnotation = PdfAnnotationHandle(pageIndex: 0, name: last.name!);
    return last;
  }

  String _nextAnnotationName() {
    _annotationSequence++;
    return 'document-app-${DateTime.now().microsecondsSinceEpoch}-$_annotationSequence';
  }

  Uint8List _commit(Uint8List Function() save) {
    final before = bytes;
    late Uint8List after;
    try {
      after = save();
    } on Object {
      // A failed mutation must not leave the in-memory editor half-mutated.
      // Rebuild it from the last known-good byte stream before propagating the
      // error to the screen.
      _document = PdfDocument.open(before, password: _password);
      _editor = PdfEditor(_document);
      rethrow;
    }
    if (_sameBytes(before, after)) return before;
    _undoStack.add(before);
    _redoStack.clear();
    _replace(after);
    return after;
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
