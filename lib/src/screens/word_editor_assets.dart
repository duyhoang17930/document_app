/// SVG assets supplied for the Word editor chrome.
class WordEditorAssets {
  const WordEditorAssets._();

  static const toolbarRoot = 'assets/icons/word_editor/toolbar';
  static const menuRoot = 'assets/icons/word_editor/menu';

  static String toolbar(String name) => '$toolbarRoot/$name.svg';
  static String menu(String name) => '$menuRoot/$name.svg';
}
