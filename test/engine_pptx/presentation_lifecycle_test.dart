import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  test(
    'text toolbar formatting survives save and delete supports undo snapshot',
    () {
      final document = PresentationDocument(
        OoxmlPackage.open(LocalDocumentFactory.pptx()),
      );
      final part = document.slidePartNames.first;
      document.insertShape(part, 'Text box');
      final id = document.selectedObjectId;
      document.formatSelectedText(
        part,
        fontFamily: 'Verdana',
        fontSize: 32,
        color: '#123456',
        fill: '#ABCDEF',
        alignment: 'r',
      );
      final saved = document.snapshot();
      final reopened = PresentationDocument(
        OoxmlPackage.open(saved.packageBytes),
      );
      final visual = reopened.visualObjects(part).firstWhere((o) => o.id == id);
      expect(visual.fontFamily, 'Verdana');
      expect(visual.fontSize, 32);
      expect(visual.fontColor, '123456');
      expect(visual.fill, 'ABCDEF');
      expect(visual.textAlign, 'r');
      document.deleteSelectedObject(part);
      expect(document.visualObjects(part).any((o) => o.id == id), isFalse);
      document.restore(saved);
      expect(document.visualObjects(part).any((o) => o.id == id), isTrue);
    },
  );

  test('visual cache invalidates after edits and undo restores content', () {
    final document = PresentationDocument(
      OoxmlPackage.open(LocalDocumentFactory.pptx()),
    );
    final part = document.slidePartNames.first;
    final before = document.snapshot();
    final visuals = document.visualObjects(part);
    expect(identical(visuals, document.visualObjects(part)), isTrue);
    document.insertShape(part, 'Text box');
    final edited = document.visualObjects(part);
    expect(edited.length, visuals.length + 1);
    expect(identical(edited, document.visualObjects(part)), isTrue);
    document.restore(before);
    expect(document.visualObjects(part).length, visuals.length);
    expect(identical(visuals, document.visualObjects(part)), isFalse);
  });
  test(
    'empty selected placeholder gets a text run without changing others',
    () {
      final document = PresentationDocument(
        OoxmlPackage.open(LocalDocumentFactory.pptx(text: 'Keep me')),
      );
      final part = document.slidePartNames.first;
      document.insertShape(part, 'Text box');
      final selected = document.selectedObjectId;
      document.package.patchXml(part, (xml) {
        final shape = xml.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'sp')
            .last;
        shape.descendants
            .whereType<XmlElement>()
            .firstWhere((e) => e.name.local == 'p')
            .children
            .clear();
      });
      document.replaceSlideText(part, 'New text');
      final reopened = PresentationDocument(
        OoxmlPackage.open(document.package.encode()),
      )..selectedObjectId = selected;
      expect(reopened.editableText(part), 'New text');
      expect(reopened.readSlideText(part), contains('Keep me'));
    },
  );
  test('slide lifecycle and native background survive reopen', () {
    final document = PresentationDocument(
      OoxmlPackage.open(LocalDocumentFactory.pptx()),
    );
    final first = document.slidePartNames.first;
    final second = document.duplicateSlide(first);
    document.replaceSlideText(second, 'Second');
    document.setSlideFormat(second, background: '#123456');
    document.moveSlide(second, 0);
    final reopened = PresentationDocument(
      OoxmlPackage.open(document.package.encode()),
    );
    expect(reopened.slidePartNames, [second, first]);
    expect(reopened.slideFormatFor(second).background, '#123456');
    expect(reopened.editableText(second), 'Second');
    reopened.deleteSlide(first);
    expect(reopened.slidePartNames, [second]);
    expect(
      reopened.package.partNames,
      contains(first),
      reason: 'Retain targets for notes and internal links',
    );
    expect(() => reopened.deleteSlide(second), throwsStateError);
  });
  test('selected shape edits preserve other text and layer order', () {
    final document = PresentationDocument(
      OoxmlPackage.open(LocalDocumentFactory.pptx(text: 'Keep me')),
    );
    final part = document.slidePartNames.first;
    document.insertShape(part, 'Pentagon');
    document.replaceSlideText(part, 'Selected');
    document.toggleTextStyle(part, 'Bold');
    expect(document.readSlideText(part), contains('Keep me'));
    expect(document.editableText(part), 'Selected');
    expect(document.shapes(part).last.preset, 'pentagon');
    final selected = document.selectedObjectId;
    document.orderSelectedObject(part, 'Bottom');
    expect(document.shapes(part).first.id, selected);
    final reopened = PresentationDocument(
      OoxmlPackage.open(document.package.encode()),
    )..selectedObjectId = selected;
    expect(reopened.textStyleFor(part).bold, isTrue);
    reopened.toggleTextStyle(part, 'Bold');
    expect(reopened.textStyleFor(part).bold, isFalse);
  });
}
