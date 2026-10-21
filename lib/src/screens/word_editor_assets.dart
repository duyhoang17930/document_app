/// SVG assets supplied for the Word editor chrome.
class WordEditorAssets {
  const WordEditorAssets._();

  static const _toolbarRoot = 'assets/icons/word_editor/toolbar';
  static const _menuRoot = 'assets/icons/word_editor/menu';

  static String toolbar(String name) => '$_toolbarRoot/$name.svg';
  static String menu(String name) => '$_menuRoot/$name.svg';
}
