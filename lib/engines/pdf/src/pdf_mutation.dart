import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Color;
import 'package:pdf_document/pdf_document.dart';
import 'package:pdf_cos/pdf_cos.dart'
    show CosString, CosDictionary, CosName, CosArray, CosInteger;

class UnsupportedPdfRedaction implements Exception {
  const UnsupportedPdfRedaction();
}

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

enum PdfMarkupKind { highlight, underline, squiggly, strikeOut }

/// A stable handle for the most recently created or selected annotation.
///
/// The handle is backed by the PDF annotation name (`/NM`), not by an array
/// index, so it remains valid after an incremental save and reopen.
final class PdfAnnotationHandle {
  const PdfAnnotationHandle({required this.pageIndex, this.name, this.index});

  final int pageIndex;
  final String? name;
  final int? index;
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
  static const _signatureAnnotationPrefix = 'document-app-signature-';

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
  int activePageIndex = 0;
  void activatePage(int index) {
    if (index == activePageIndex) return;
    activePageIndex = index.clamp(0, pageCount - 1);
    placement = null;
    _selectedAnnotation = null;
  }

  PdfRect? placement;
  List<PdfRect> annotationRects(int pageIndex) => [
    for (final annotation in _document.page(pageIndex).annotations)
      annotation.rect,
  ];

  List<PdfRect> freeTextRects(int pageIndex) => [
    for (final annotation in _document.page(pageIndex).annotations)
      if (annotation.subtype == 'FreeText') annotation.rect,
  ];

  void selectAnnotation(int pageIndex, int index) {
    activatePage(pageIndex);
    final annotation = _document.page(pageIndex).annotations[index];
    placement = null;
    _selectedAnnotation = PdfAnnotationHandle(
      pageIndex: pageIndex,
      name: annotation.name,
      index: index,
    );
  }

  void clearSelection() {
    _selectedAnnotation = null;
    placement = null;
  }

  /// Commits a complete pointer gesture as one undoable operation.
  bool transformSelected(PdfRect rect) {
    final annotation = _findSelectedAnnotation();
    if (annotation == null || !_hasFiniteArea(rect)) return false;
    final crop = pageCropBox();
    if (rect.left < crop.left ||
        rect.right > crop.right ||
        rect.bottom < crop.bottom ||
        rect.top > crop.top) {
      return false;
    }
    final current = annotation.rect;
    if ((current.left - rect.left).abs() < .001 &&
        (current.bottom - rect.bottom).abs() < .001 &&
        (current.width - rect.width).abs() < .001 &&
        (current.height - rect.height).abs() < .001) {
      return false;
    }
    final before = bytes;
    _commit(() {
      _nameSelected(annotation);
      final textStyle = annotation.freeTextStyle;
      final appearance = annotation.defaultAppearance;
      if (textStyle != null &&
          appearance != null &&
          annotation.richContent == null &&
          current.width > 6 &&
          current.height > 6) {
        // FreeText regenerates its appearance when resized, but preserves /DA's
        // font size unless we scale it explicitly. Keep its 3pt inner padding.
        final scale = math.min(
          (rect.width - 6) / (current.width - 6),
          (rect.height - 6) / (current.height - 6),
        );
        if (scale > 0 && (scale - 1).abs() > .001) {
          final size = textStyle.fontSize * scale;
          annotation.dict['DA'] = CosString.fromText(
            appearance.replaceAllMapped(
              RegExp(r'(/[^\s]+)\s+[\d.]+\s+Tf'),
              (match) => '${match[1]} $size Tf',
            ),
          );
        }
      }
      _editor.resizeAnnotation(activePageIndex, annotation, rect);
      return _editor.save();
    });
    return !_sameBytes(before, _bytes);
  }

  int get pageCount => _document.pageCount;
  int pageRotation(int index) => _document.page(index).rotation;
  bool get hasRedactions => _document.pages.any(
    (page) => page.annotations.any((a) => a.subtype == 'Redact'),
  );

  void selectPlacement(int pageIndex, PdfRect rect) {
    RangeError.checkValidIndex(pageIndex, _document.pages);
    activePageIndex = pageIndex;
    placement = rect;
    _selectedAnnotation = null;
    final annotations = _document.page(pageIndex).annotations;
    for (var index = annotations.length - 1; index >= 0; index--) {
      final annotation = annotations[index];
      final box = annotation.rect;
      if (box.left <= rect.right &&
          box.right >= rect.left &&
          box.bottom <= rect.top &&
          box.top >= rect.bottom) {
        _selectedAnnotation = PdfAnnotationHandle(
          pageIndex: pageIndex,
          name: annotation.name,
          index: index,
        );
        break;
      }
    }
  }

  void rotateCurrentPage() => _commit(() {
    _editor.rotatePages([activePageIndex], 90);
    placement = null;
    return _editor.save();
  });
  void insertBlankPage() => _commit(() {
    final box = pageCropBox(activePageIndex);
    _editor.insertBlankPage(
      at: activePageIndex + 1,
      width: box.width,
      height: box.height,
    );
    return _editor.save();
  });
  void deleteCurrentPage() {
    if (pageCount <= 1) throw StateError('Keep at least one page');
    _commit(() {
      _editor.removePage(activePageIndex);
      return _editor.save();
    });
    _selectedAnnotation = null;
    placement = null;
  }

  void moveCurrentPage(int to) {
    _commit(() {
      _editor.movePage(activePageIndex, to);
      return _editor.save();
    });
    activePageIndex = to;
    _selectedAnnotation = null;
    placement = null;
  }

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

  PdfAnnotationHandle? get selectedAnnotation =>
      _findSelectedAnnotation() == null ? null : _selectedAnnotation;

  int? get selectedAnnotationIndex {
    final annotation = _findSelectedAnnotation();
    if (annotation == null) return null;
    return _document.page(activePageIndex).annotations.indexOf(annotation);
  }

  PdfRect pageCropBox([int? pageIndex]) {
    pageIndex ??= activePageIndex;
    if (pageIndex < 0 || pageIndex >= _document.pageCount) {
      throw RangeError.index(pageIndex, _document.pages);
    }
    return _document.page(pageIndex).cropBox;
  }

  PdfRect pageTextBounds(int pageIndex) {
    final page = _document.page(pageIndex);
    final crop = page.cropBox;
    final media = page.mediaBox;
    return PdfRect(
      math.max(crop.left, media.left),
      math.max(crop.bottom, media.bottom),
      math.min(crop.right, media.right),
      math.min(crop.top, media.top),
    );
  }

  PdfRect? get selectedAnnotationRect {
    final annotation = _findSelectedAnnotation();
    return annotation?.rect;
  }

  void arm(PdfEditTool tool) => _armedTool = tool;

  Color get color => Color(0xff000000 | _color);
  double get strokeWidth => _strokeWidth;
  bool get hasAnnotations =>
      _document.pages.any((page) => page.annotations.isNotEmpty);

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

  void addFreeText(String text, {int? pageIndex, PdfRect? rect}) {
    if (text.trim().isEmpty) return;
    final targetPage = pageIndex ?? activePageIndex;
    if (targetPage < 0 || targetPage >= pageCount) return;
    _mutate(
      pageIndex: pageIndex,
      rect: rect ?? placement ?? _textPlacement(text.trim(), targetPage),
      operation: (editor, page, box, name) {
        editor.addFreeText(page, box, text.trim(), color: _color, name: name);
      },
    );
  }

  PdfRect _textPlacement(String text, int pageIndex) {
    // Match addFreeText's font, padding and wrapping in pdf_document.
    const fontSize = 12.0;
    const padding = 3.0;
    final PdfTextFont font = text.codeUnits.any((c) => c > 0xff)
        ? PdfUnicodeFont(PdfStandardFont.helvetica)
        : PdfStandardFont.helvetica;
    final crop = pageCropBox(pageIndex);
    final rotated = pageRotation(pageIndex) % 180 != 0;
    final pageWidth = rotated ? crop.height : crop.width;
    final pageHeight = rotated ? crop.width : crop.height;
    final inset = math.min(24.0, math.min(pageWidth, pageHeight) / 10);
    final maxWidth = math.min(280.0, pageWidth - 2 * inset);
    final lines = pdfWrapText(
      text,
      math.max(1, maxWidth - 2 * padding),
      (line) => font.measure(line, fontSize),
    );
    final width = math.min(
      maxWidth,
      lines.fold<double>(
            0,
            (width, line) => math.max(width, font.measure(line, fontSize)),
          ) +
          2 * padding +
          .01,
    );
    final height = math.min(
      pageHeight - 2 * inset,
      fontSize +
          (lines.length - 1) * fontSize * kPdfFreeTextDefaultLineSpacing +
          2 * padding,
    );
    return _topLeftPlacement(
      pageIndex,
      rotated ? height : width,
      rotated ? width : height,
      inset,
      inset,
    );
  }

  void addNote(String text, {int? pageIndex, PdfRect? rect}) {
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
    int? pageIndex,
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

  void addMarkup(PdfMarkupKind kind, {int? pageIndex, PdfRect? rect}) {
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
          case PdfMarkupKind.squiggly:
            editor.addSquiggly(page, quads, color: _color, name: name);
          case PdfMarkupKind.strikeOut:
            editor.addStrikeOut(page, quads, color: _color, name: name);
        }
      },
    );
  }

  void addRedaction({int? pageIndex, PdfRect? rect}) {
    _mutate(
      pageIndex: pageIndex,
      rect: rect,
      operation: (editor, page, box, name) {
        editor.addRedaction(page, [box], fillColor: 0xffffff, name: name);
      },
    );
  }

  void addLink(String uri, {int? pageIndex, PdfRect? rect}) {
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

  void addStamp(String text, {int? pageIndex, PdfRect? rect}) {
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
  /// Generic images intentionally stretch to fill their placement rectangle.
  void addImage(Uint8List imageBytes, {int? pageIndex, PdfRect? rect}) {
    if (imageBytes.isEmpty) return;
    final image = PdfEmbeddableImage.decode(imageBytes);
    final targetPage = pageIndex ?? activePageIndex;
    if (targetPage < 0 || targetPage >= _document.pageCount) return;
    final targetRect =
        rect ??
        placement ??
        _defaultImagePlacement(targetPage, image.width / image.height);
    _mutate(
      pageIndex: targetPage,
      rect: targetRect,
      operation: (editor, page, box, name) {
        editor.addImageStamp(page, box, image, name: name);
      },
    );
  }

  /// Inserts a handwritten signature without distorting its intrinsic image
  /// ratio. [rect] and the selected placement are maximum bounds; the image is
  /// fitted and centered inside them. This remains an image appearance, not a
  /// cryptographic signature or proof of signer identity.
  bool addSignatureImage(
    Uint8List imageBytes, {
    int? pageIndex,
    PdfRect? rect,
  }) {
    if (imageBytes.isEmpty) return false;
    final PdfEmbeddableImage image;
    try {
      image = PdfEmbeddableImage.decode(imageBytes);
    } on Object {
      return false;
    }
    if (image.width <= 0 || image.height <= 0) return false;

    final targetPage = pageIndex ?? activePageIndex;
    if (targetPage < 0 || targetPage >= _document.pageCount) return false;
    final aspectRatio = image.width / image.height;
    if (!aspectRatio.isFinite || aspectRatio <= 0) return false;

    final crop = _document.page(targetPage).cropBox;
    final bounds =
        rect ?? placement ?? _defaultImagePlacement(targetPage, aspectRatio);
    final targetRect = _fitSignatureWithin(bounds, aspectRatio, crop);
    if (targetRect == null) return false;

    final before = bytes;
    _mutate(
      pageIndex: targetPage,
      rect: targetRect,
      namePrefix: _signatureAnnotationPrefix,
      operation: (editor, page, box, name) {
        editor.addImageStamp(page, box, image, name: name);
      },
    );
    return !_sameBytes(before, _bytes);
  }

  void addAttachment({
    required String fileName,
    required Uint8List data,
    int? pageIndex,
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
      _nameSelected(annotation);
      _editor.moveAnnotation(pageIndex, annotation, dx, dy);
      return _editor.save();
    });
    return !_sameBytes(before, _bytes);
  }

  bool resizeSelected({required double width, required double height}) {
    final annotation = _findSelectedAnnotation();
    if (annotation == null ||
        !width.isFinite ||
        !height.isFinite ||
        width <= 0 ||
        height <= 0) {
      return false;
    }
    final pageIndex = _selectedAnnotation!.pageIndex;
    final rect = annotation.rect;
    final PdfRect targetRect;
    if (annotation.name?.startsWith(_signatureAnnotationPrefix) ?? false) {
      final crop = _document.page(pageIndex).cropBox;
      final fitted = _resizeSignatureWithinPage(rect, width, height, crop);
      if (fitted == null) return false;
      targetRect = fitted;
    } else {
      targetRect = PdfRect(
        rect.left,
        rect.top - height,
        rect.left + width,
        rect.top,
      );
    }
    final before = bytes;
    _commit(() {
      _nameSelected(annotation);
      _editor.resizeAnnotation(pageIndex, annotation, targetRect);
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
  void validateRedactions({Map<int, List<PdfRect>> textRegions = const {}}) {
    for (var index = 0; index < pageCount; index++) {
      final page = _document.page(index);
      final regions = [
        ...?textRegions[index],
        for (final annotation in page.annotations)
          if (annotation.subtype == 'Redact') annotation.rect,
      ];
      if (regions.isEmpty) continue;
      // pdf_document 3.8 retains partially covered XObjects/inline images and
      // drops whole Type0 text operations. Fail closed instead of disguising
      // retained content or removing neighboring words. Inspect used elements,
      // not merely resources (which may contain unused fonts/forms).
      final elements = PdfPageElements.of(_document, index).elements;
      final fonts = _document.cos.resolve(page.resources['Font']);
      for (final element in elements) {
        if (element.kind == PdfElementKind.form ||
            element.kind == PdfElementKind.image ||
            element.kind == PdfElementKind.inlineImage) {
          throw const UnsupportedPdfRedaction();
        }
        if (element.kind == PdfElementKind.text &&
            element.resourceName != null &&
            fonts is CosDictionary) {
          final font = _document.cos.resolve(fonts[element.resourceName!]);
          if (font is CosDictionary) {
            final subtype = _document.cos.resolve(font['Subtype']);
            if (subtype is CosName && subtype.value == 'Type0') {
              throw const UnsupportedPdfRedaction();
            }
          }
        }
      }
      for (final annotation in page.annotations) {
        if (annotation.subtype == 'Redact') continue;
        final box = annotation.rect;
        final intersects = regions.any(
          (r) =>
              box.left < r.right &&
              box.right > r.left &&
              box.bottom < r.top &&
              box.top > r.bottom,
        );
        final covered = regions.any(
          (r) =>
              box.left >= r.left &&
              box.right <= r.right &&
              box.bottom >= r.bottom &&
              box.top <= r.top,
        );
        if (intersects && !covered) throw const UnsupportedPdfRedaction();
      }
    }
  }

  bool applyRedactions({Map<int, List<PdfRect>> textRegions = const {}}) {
    validateRedactions(textRegions: textRegions);
    final hasRedaction = [
      for (var page = 0; page < _document.pageCount; page++)
        ..._document.page(page).annotations,
    ].any((annotation) => annotation.subtype == 'Redact');
    if (!hasRedaction &&
        textRegions.values.every((regions) => regions.isEmpty)) {
      return false;
    }
    _commit(() {
      // Apply the white-fill policy to existing marks as well as new ones.
      for (final page in _document.pages) {
        for (final annotation in page.annotations) {
          if (annotation.subtype == 'Redact') {
            annotation.dict['IC'] = CosArray([
              const CosInteger(1),
              const CosInteger(1),
              const CosInteger(1),
            ]);
          }
        }
      }
      for (final entry in textRegions.entries) {
        if (entry.value.isNotEmpty) {
          _editor.addRedaction(
            entry.key,
            entry.value,
            fillColor: 0xffffff,
            name: _nextAnnotationName(),
          );
        }
      }
      return _editor.applyRedactions();
    });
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
    required int? pageIndex,
    required PdfRect? rect,
    required void Function(
      PdfEditor editor,
      int page,
      PdfRect rect,
      String name,
    )
    operation,
    bool selectLast = false,
    String namePrefix = 'document-app-',
  }) {
    pageIndex ??= activePageIndex;
    if (pageIndex < 0 || pageIndex >= _document.pageCount) return;
    final box = rect ?? placement ?? _defaultPlacement(pageIndex);
    final name = _nextAnnotationName(namePrefix);
    final before = bytes;
    final after = _commit(
      () => _saveMutation((editor) {
        operation(editor, pageIndex!, box, name);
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
        if (last != null) {
          _selectedAnnotation = PdfAnnotationHandle(
            pageIndex: pageIndex,
            name: last.name,
            index: annotations.length - 1,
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
    final inset = math.min(24.0, math.min(box.width, box.height) / 10);
    final width = math.min(280.0, box.width - inset * 2);
    final height = math.min(64.0, box.height - inset * 2);
    return _topLeftPlacement(pageIndex, width, height, inset, inset);
  }

  PdfRect get defaultInsertionRect => _defaultPlacement(activePageIndex);

  PdfRect _topLeftPlacement(
    int pageIndex,
    double width,
    double height,
    double insetX,
    double insetY,
  ) {
    final box = pageCropBox(pageIndex);
    final rotation = pageRotation(pageIndex) % 360;
    final left =
        (rotation == 180 || rotation == 270
                ? box.right - insetX - width
                : box.left + insetX)
            .clamp(box.left, box.right - width)
            .toDouble();
    final bottom =
        (rotation == 90 || rotation == 180
                ? box.bottom + insetY
                : box.top - insetY - height)
            .clamp(box.bottom, box.top - height)
            .toDouble();
    return PdfRect(left, bottom, left + width, bottom + height);
  }

  PdfRect _defaultImagePlacement(int pageIndex, double aspectRatio) {
    final box = _document.page(pageIndex).cropBox;
    final ratio = aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : 1.0;
    final insetX = math.min(36.0, box.width / 2);
    final insetY = math.min(36.0, box.height / 2);
    final maxWidth = math.max(1.0, math.min(280.0, box.width - insetX * 2));
    final maxHeight = math.max(1.0, math.min(120.0, box.height - insetY * 2));
    var width = maxWidth;
    var height = width / ratio;
    if (height > maxHeight) {
      height = maxHeight;
      width = height * ratio;
    }
    width = math.min(width, box.width);
    height = math.min(height, box.height);
    return _topLeftPlacement(pageIndex, width, height, insetX, insetY);
  }

  PdfRect? _fitSignatureWithin(
    PdfRect bounds,
    double aspectRatio,
    PdfRect pageBounds,
  ) {
    if (!_hasFiniteArea(bounds) ||
        !_hasFiniteArea(pageBounds) ||
        !aspectRatio.isFinite ||
        aspectRatio <= 0 ||
        bounds.left < pageBounds.left ||
        bounds.bottom < pageBounds.bottom ||
        bounds.right > pageBounds.right ||
        bounds.top > pageBounds.top) {
      return null;
    }

    var width = bounds.width;
    var height = width / aspectRatio;
    if (height > bounds.height) {
      height = bounds.height;
      width = height * aspectRatio;
    }
    if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
      return null;
    }
    final centerX = (bounds.left + bounds.right) / 2;
    final centerY = (bounds.bottom + bounds.top) / 2;
    final fitted = PdfRect(
      centerX - width / 2,
      centerY - height / 2,
      centerX + width / 2,
      centerY + height / 2,
    );
    return _hasFiniteArea(fitted) ? fitted : null;
  }

  PdfRect? _resizeSignatureWithinPage(
    PdfRect current,
    double maxWidth,
    double maxHeight,
    PdfRect pageBounds,
  ) {
    if (!_hasFiniteArea(current) || !_hasFiniteArea(pageBounds)) return null;
    final aspectRatio = current.width / current.height;
    if (!aspectRatio.isFinite || aspectRatio <= 0) return null;

    final widthLimit = math.min(maxWidth, pageBounds.width);
    final heightLimit = math.min(maxHeight, pageBounds.height);
    final width = math.min(widthLimit, heightLimit * aspectRatio);
    final height = width / aspectRatio;
    if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
      return null;
    }

    final centerX = ((current.left + current.right) / 2).clamp(
      pageBounds.left + width / 2,
      pageBounds.right - width / 2,
    );
    final centerY = ((current.bottom + current.top) / 2).clamp(
      pageBounds.bottom + height / 2,
      pageBounds.top - height / 2,
    );
    final resized = PdfRect(
      centerX - width / 2,
      centerY - height / 2,
      centerX + width / 2,
      centerY + height / 2,
    );
    return _hasFiniteArea(resized) ? resized : null;
  }

  bool _hasFiniteArea(PdfRect rect) =>
      rect.left.isFinite &&
      rect.bottom.isFinite &&
      rect.right.isFinite &&
      rect.top.isFinite &&
      rect.width.isFinite &&
      rect.height.isFinite &&
      rect.width > 0 &&
      rect.height > 0;

  PdfAnnotation? _findSelectedAnnotation() {
    final selected = _selectedAnnotation;
    if (selected != null &&
        selected.pageIndex == activePageIndex &&
        selected.pageIndex >= 0 &&
        selected.pageIndex < _document.pageCount) {
      final annotations = _document.page(selected.pageIndex).annotations;
      if (selected.name == null) {
        final index = selected.index;
        return index != null && index >= 0 && index < annotations.length
            ? annotations[index]
            : null;
      }
      for (final annotation in annotations) {
        if (annotation.name == selected.name) return annotation;
      }
    }
    return null;
  }

  void _nameSelected(PdfAnnotation annotation) {
    if (annotation.name != null) return;
    final name = _nextAnnotationName();
    _editor.setAnnotationName(activePageIndex, annotation, name);
    _selectedAnnotation = PdfAnnotationHandle(
      pageIndex: activePageIndex,
      name: name,
    );
  }

  String _nextAnnotationName([String prefix = 'document-app-']) {
    _annotationSequence++;
    return '$prefix${DateTime.now().microsecondsSinceEpoch}-$_annotationSequence';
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
    if (_selectedAnnotation?.name == null) _selectedAnnotation = null;
    _bytes = Uint8List.fromList(bytes);
    _document = PdfDocument.open(_bytes, password: _password);
    _editor = PdfEditor(_document);
    activePageIndex = activePageIndex.clamp(0, _document.pageCount - 1);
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
