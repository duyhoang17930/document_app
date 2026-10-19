import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';
import 'word_review.dart';

part 'docx_formatting.dart';
part 'docx_run_utils.dart';
part 'docx_numbering.dart';
part 'docx_text_patch.dart';
part 'docx_images.dart';
part 'docx_tables.dart';
part 'docx_review.dart';
part 'docx_review_text.dart';
part 'docx_comments.dart';
part 'docx_page_break.dart';

class DocxDocument {
  DocxDocument(this.package);

  final OoxmlPackage package;
  String? selectedImageId;
  String reviewAuthor = 'User';
  bool showReviewChanges = true;
  String? activeCommentId;
  String? activeChangeId;

  static bool isWordElement(XmlElement node, [String? local]) =>
      (local == null || node.name.local == local) &&
      const {
        'http://schemas.openxmlformats.org/wordprocessingml/2006/main',
        'http://purl.oclc.org/ooxml/wordprocessingml/main',
      }.contains(node.namespaceUri);

  static bool isWordParagraph(XmlElement node) =>
      isWordElement(node, 'p') &&
      node.ancestors.whereType<XmlElement>().every(
        (parent) => isWordElement(parent),
      );

  XmlDocument get xml => package.readXml('word/document.xml');

  String get documentXml => xml.toXmlString();

  void restoreXml(String value) {
    final restored = XmlDocument.parse(value);
    package.patchXml('word/document.xml', (document) {
      document.children.clear();
      document.children.addAll(restored.children.map((node) => node.copy()));
    });
  }

  List<XmlElement> get paragraphs =>
      xml.descendants.whereType<XmlElement>().where(isWordParagraph).toList();

  static Iterable<XmlElement> paragraphContent(XmlElement paragraph) =>
      _textContent(paragraph);

  static String paragraphText(XmlElement paragraph) =>
      paragraphContent(paragraph)
          .map(
            (element) => switch (element.name.local) {
              't' => element.innerText,
              'tab' => '\t',
              'br' || 'cr' => '\n',
              _ => '',
            },
          )
          .join();

  String get plainText => paragraphs.map(paragraphText).join('\n');

  // Whole-document replacement is only safe for a single plain paragraph.
  void replacePlainText(String value) {
    if (paragraphs.length != 1 ||
        xml.descendants.whereType<XmlElement>().any(
          (node) => isWordElement(node, 'tbl'),
        )) {
      throw StateError('Use paragraph editing for structured documents.');
    }
    replaceParagraphText(0, value);
  }

  void replaceParagraphText(int index, String value) {
    selectedParagraphIndex = index;
    final previousText = paragraphText(paragraphs[index]);
    if (trackChanges && previousText != value) {
      _replaceTrackedText(index, previousText, value);
      return;
    }
    package.patchXml('word/document.xml', (document) {
      final paragraph = document.descendants
          .whereType<XmlElement>()
          .where(isWordParagraph)
          .elementAt(index);
      final nodes = _textContent(paragraph).toList();
      final before = paragraphText(paragraph);
      if (before == value) return;
      if (nodes.isEmpty) {
        final prefix = paragraph.name.prefix;
        final run = XmlElement(XmlName('r', prefix));
        final text = XmlElement(XmlName('t', prefix), [], [XmlText(value)]);
        run.children.add(text);
        paragraph.children.add(run);
        _writeText(text, value);
        return;
      }
      var start = 0;
      while (start < before.length &&
          start < value.length &&
          before[start] == value[start]) {
        start++;
      }
      var end = before.length;
      var newEnd = value.length;
      while (end > start &&
          newEnd > start &&
          before[end - 1] == value[newEnd - 1]) {
        end--;
        newEnd--;
      }
      final inserted = value.substring(start, newEnd);
      var offset = 0;
      var insertedOnce = false;
      for (final node in nodes) {
        final original = switch (node.name.local) {
          't' => node.innerText,
          'tab' => '\t',
          _ => '\n',
        };
        final nodeEnd = offset + original.length;
        if (nodeEnd >= start && offset <= end) {
          final left = (start - offset).clamp(0, original.length);
          final right = (end - offset).clamp(0, original.length);
          final addition = insertedOnce ? '' : inserted;
          final replacement =
              original.substring(0, left) +
              addition +
              original.substring(right);
          insertedOnce = true;
          if (replacement != original) {
            _replaceTextNode(node, left, right, addition);
          }
        }
        offset = nodeEnd;
      }
    });
    if (_typingProperties.isNotEmpty) {
      var start = 0;
      while (start < previousText.length &&
          start < value.length &&
          previousText[start] == value[start]) {
        start++;
      }
      var oldEnd = previousText.length;
      var newEnd = value.length;
      while (oldEnd > start &&
          newEnd > start &&
          previousText[oldEnd - 1] == value[newEnd - 1]) {
        oldEnd--;
        newEnd--;
      }
      if (newEnd > start) {
        package.patchXml('word/document.xml', (document) {
          final paragraph = _paragraphAt(document, selectedParagraphIndex);
          for (final run in _runsInRange(paragraph, start, newEnd)) {
            for (final entry in _typingProperties.entries) {
              _setProperty(run, 'rPr', entry.key, entry.value);
            }
          }
        });
      }
    }
  }

  // Word stores line breaks and tabs as elements rather than literal text.
  static void _writeText(XmlElement node, String value) {
    _replaceTextNode(
      node,
      0,
      node.name.local == 't' ? node.innerText.length : 1,
      value,
    );
  }

  void appendPlainText(String value) {
    package.patchXml('word/document.xml', (document) {
      final body = document.descendants.whereType<XmlElement>().firstWhere(
        (element) => isWordElement(element, 'body'),
      );
      final prefix = body.name.prefix;
      final paragraph = XmlElement(XmlName('p', prefix), [], [
        XmlElement(XmlName('r', prefix), [], [
          XmlElement(
            XmlName('t', prefix),
            [XmlAttribute(XmlName('space', 'xml'), 'preserve')],
            [XmlText(value)],
          ),
        ]),
      ]);
      final section = body.children.indexWhere(
        (node) => node is XmlElement && isWordElement(node, 'sectPr'),
      );
      body.children.insert(
        section < 0 ? body.children.length : section,
        paragraph,
      );
      _writeText(paragraph.childElements.single.childElements.single, value);
    });
  }

  int _selectedParagraphIndex = 0;
  int? _selectionStart;
  int? _selectionEnd;
  final Map<String, Map<String, String>?> _typingProperties = {};

  bool get hasTextSelection => _selectionStart != null && _selectionEnd != null;

  int get selectedParagraphIndex => _selectedParagraphIndex;
  set selectedParagraphIndex(int value) {
    if (value == _selectedParagraphIndex) return;
    _selectedParagraphIndex = value;
    _selectionStart = _selectionEnd = null;
    _typingProperties.clear();
  }

  void selectText(
    int paragraph,
    int start,
    int end, {
    bool keepTyping = false,
  }) {
    final changed =
        paragraph != _selectedParagraphIndex ||
        start != _selectionStart ||
        end != _selectionEnd;
    selectedParagraphIndex = paragraph;
    _selectionStart = start;
    _selectionEnd = end;
    if (changed && !keepTyping) _typingProperties.clear();
  }
}
