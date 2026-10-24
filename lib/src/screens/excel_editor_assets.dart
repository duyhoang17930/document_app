import '../editing/editor_action.dart';

/// SVG assets supplied for the Excel editor chrome.
class ExcelEditorAssets {
  const ExcelEditorAssets._();

  static const toolbarRoot = 'assets/icons/excel_editor/toolbar';
  static const menuRoot = 'assets/icons/excel_editor/menu';

  static String toolbar(String name) => '$toolbarRoot/$name.svg';
  static String menu(String name) => '$menuRoot/$name.svg';

  static String? toolbarFor(EditorAction action) => switch (action) {
    EditorAction.cut => toolbar('edit-cut'),
    EditorAction.copy => toolbar('edit-copy'),
    EditorAction.paste => toolbar('edit-paste'),
    EditorAction.deleteRow || EditorAction.deleteColumn => toolbar(
      action == EditorAction.deleteRow
          ? 'insert-delete-row'
          : 'insert-delete-column',
    ),
    EditorAction.bold => toolbar('edit-bold'),
    EditorAction.italic => toolbar('edit-italic'),
    EditorAction.underline => toolbar('edit-underline'),
    EditorAction.strike => toolbar('edit-strikethrough'),
    EditorAction.textColor => toolbar('edit-text-color'),
    EditorAction.fillColor => toolbar('format-fill-color'),
    EditorAction.fontSize => toolbar('edit-font-size-plus'),
    EditorAction.alignLeft => toolbar('align-middle-left-box'),
    EditorAction.alignCenter => toolbar('align-middle-center-box'),
    EditorAction.alignRight => toolbar('align-middle-right-box'),
    EditorAction.alignMiddle => toolbar('align-middle-center-box'),
    EditorAction.width => toolbar('cell-width'),
    EditorAction.height => toolbar('cell-height'),
    EditorAction.border => toolbar('format-border'),
    EditorAction.merge => toolbar('format-merge-cells'),
    EditorAction.unmerge => toolbar('format-minus'),
    EditorAction.number ||
    EditorAction.currency ||
    EditorAction.percent => toolbar('format-number'),
    EditorAction.insertRow => toolbar('insert-add-row'),
    EditorAction.insertColumn => toolbar('insert-add-column-left'),
    EditorAction.freezeRow => toolbar('insert-freeze-top-row'),
    EditorAction.freezeColumn => toolbar('insert-freeze-first-column'),
    EditorAction.information => toolbar('formula-information'),
    EditorAction.logical => toolbar('formula-logical'),
    EditorAction.lookup => toolbar('formula-lookup'),
    EditorAction.math => toolbar('formula-math'),
    EditorAction.text => toolbar('formula-text'),
    EditorAction.statistics => toolbar('formula-statistics'),
    EditorAction.dateTime => toolbar('formula-datetime'),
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
    'saveToApp' => menu('menu-save-to-app'),
    _ => null,
  };
}
