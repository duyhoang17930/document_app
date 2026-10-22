import '../editing/editor_action.dart';

/// Reuses the matching outline artwork from the office icon set for PDF
/// actions. Actions without a close match keep their native editor glyph.
abstract final class PdfEditorAssets {
  static const toolbarRoot = 'assets/icons/word_editor/toolbar';

  static String toolbarFrom(String root, String name) => '$root/$name.svg';

  static String? toolbarFor(EditorAction action) => switch (action) {
    EditorAction.text => toolbarFrom(
      'assets/icons/pptx_editor/toolbar',
      'insert-text',
    ),
    EditorAction.image => toolbarFrom(
      'assets/icons/pptx_editor/toolbar',
      'insert-image',
    ),
    EditorAction.note => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'review-comment',
    ),
    EditorAction.color => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'draw-color',
    ),
    EditorAction.thickness => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'draw-thickness',
    ),
    EditorAction.erase => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'draw-delete',
    ),
    EditorAction.highlight => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'edit-fill-color',
    ),
    EditorAction.underline => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'edit-underline',
    ),
    EditorAction.strikeout => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'edit-strikethrough',
    ),
    EditorAction.delete => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'edit-delete',
    ),
    EditorAction.apply => toolbarFrom(
      'assets/icons/word_editor/toolbar',
      'review-accept',
    ),
    _ => null,
  };
}
