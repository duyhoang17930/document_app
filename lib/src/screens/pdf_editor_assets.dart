import '../editing/editor_action.dart';

/// Reuses the matching outline artwork from the office icon set for PDF
/// actions. Actions without a close match keep their native editor glyph.
abstract final class PdfEditorAssets {
  static const toolbarRoot = 'assets/icons/word_editor/toolbar';

  static String toolbarFrom(String root, String name) => '$root/$name.svg';

  static String? toolbarFor(
    EditorAction action, {
    String? mode,
  }) => switch (action) {
    EditorAction.text => toolbarFrom(toolbarRoot, 'word-insert-text'),
    EditorAction.image => toolbarFrom(
      'assets/icons/pptx_editor/toolbar',
      'insert-image',
    ),
    EditorAction.note => toolbarFrom(toolbarRoot, 'word-insert-note'),
    EditorAction.color => toolbarFrom(toolbarRoot, 'word-draw-color'),
    EditorAction.thickness => toolbarFrom(toolbarRoot, 'word-draw-thickness'),
    EditorAction.pen => toolbarFrom(toolbarRoot, 'word-draw-toggle'),
    EditorAction.erase => toolbarFrom(toolbarRoot, 'word-draw-delete'),
    EditorAction.highlight => toolbarFrom(
      toolbarRoot,
      'word-annotate-highlight',
    ),
    EditorAction.underline => toolbarFrom(
      toolbarRoot,
      'word-annotate-underline',
    ),
    EditorAction.squiggly => toolbarFrom(toolbarRoot, 'word-annotate-squiggly'),
    EditorAction.strikeout => toolbarFrom(
      toolbarRoot,
      'word-annotate-strikethrough',
    ),
    EditorAction.markText => toolbarFrom(toolbarRoot, 'word-edit-mark-text'),
    EditorAction.markArea ||
    EditorAction.redact => toolbarFrom(toolbarRoot, 'word-edit-mark-area'),
    EditorAction.delete => toolbarFrom(toolbarRoot, switch (mode) {
      'Annotate' => 'word-annotate-delete',
      'Draw' => 'word-draw-delete',
      'Insert' => 'word-insert-delete',
      _ => 'word-edit-delete',
    }),
    EditorAction.apply => toolbarFrom(toolbarRoot, 'word-edit-apply'),
    EditorAction.link => toolbarFrom(toolbarRoot, 'word-insert-link'),
    EditorAction.stamp => toolbarFrom(toolbarRoot, 'word-insert-stamp'),
    EditorAction.attachment => toolbarFrom(
      toolbarRoot,
      'word-insert-attachment',
    ),
    EditorAction.newSignature => toolbarFrom(
      toolbarRoot,
      'word-sign-new-signature',
    ),
    EditorAction.history => toolbarFrom(toolbarRoot, 'word-sign-history'),
    _ => null,
  };
}
