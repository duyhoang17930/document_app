import '../editing/editor_action.dart';

/// SVG assets supplied for the PowerPoint editor chrome.
class PptxEditorAssets {
  const PptxEditorAssets._();

  static const toolbarRoot = 'assets/icons/pptx_editor/toolbar';
  static const menuRoot = 'assets/icons/pptx_editor/menu';

  static String toolbar(String name) => '$toolbarRoot/$name.svg';
  static String menu(String name) => '$menuRoot/$name.svg';

  static String? toolbarFor(EditorAction action) => switch (action) {
    EditorAction.cut => toolbar('edit-cut'),
    EditorAction.copy => toolbar('edit-copy'),
    EditorAction.paste => toolbar('edit-paste'),
    EditorAction.delete => toolbar('edit-delete'),
    EditorAction.duplicate => toolbar('insert-duplicate'),
    EditorAction.bold => toolbar('edit-bold'),
    EditorAction.italic => toolbar('edit-italic'),
    EditorAction.underline => toolbar('edit-underline'),
    EditorAction.strike => toolbar('edit-strikethrough'),
    EditorAction.textColor => toolbar('edit-text-color'),
    EditorAction.fillColor => toolbar('edit-fill-color'),
    EditorAction.fontSize => toolbar('edit-font-size-plus'),
    EditorAction.alignLeft => toolbar('edit-align-left'),
    EditorAction.alignCenter => toolbar('edit-align-center'),
    EditorAction.alignRight => toolbar('edit-align-right'),
    EditorAction.alignMiddle => toolbar('edit-align-justify'),
    EditorAction.text => toolbar('insert-text'),
    EditorAction.image => toolbar('insert-image'),
    EditorAction.camera => toolbar('insert-camera'),
    EditorAction.shape => toolbar('insert-shape'),
    EditorAction.background => toolbar('format-fill-color'),
    EditorAction.border => toolbar('format-border'),
    EditorAction.bringForward => toolbar('format-bring-forward'),
    EditorAction.sendBackward => toolbar('format-send-backward'),
    EditorAction.top => toolbar('format-bring-to-front'),
    EditorAction.bottom => toolbar('format-send-to-back'),
    _ => null,
  };

  static String? menuFor(String value) => switch (value) {
    'save' => menu('menu-save'),
    'saveAs' => menu('menu-save-as'),
    'convert' => menu('menu-export-pdf'),
    'page' => menu('menu-go-to-page'),
    'print' => menu('menu-print'),
    'share' => menu('menu-share'),
    'info' => menu('menu-file-info'),
    'delete' => menu('menu-delete'),
    _ => null,
  };
}
