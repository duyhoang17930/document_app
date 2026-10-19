import 'package:document_app/engines/docx/src/docx_export_preserver.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/src/docx_export_xml.dart';

DocxDocument document([String text = 'Hello world']) =>
    DocxDocument(OoxmlPackage.open(LocalDocumentFactory.docx(text: text)));

void main() {
  test(
    'deleting last exported comment keeps empty parts without resurrecting data',
    () {
      for (final opaque in [false, true]) {
        final source = document();
        final id = source.addReviewComment('Delete this comment');
        if (opaque) {
          source.package.patchXml('word/comments.xml', (xml) {
            xml.rootElement.setAttribute('xmlns:x', 'urn:unhandled-review');
            xml
                .findAllElements('w:comment')
                .single
                .children
                .add(
                  XmlElement(XmlName('privateData', 'x'), [], [
                    XmlText('preserve'),
                  ]),
                );
          });
        }
        final original = source.package.encode();
        final exported = DocxDocument(OoxmlPackage.open(original));
        exported.deleteReviewComment(id);
        exported.package.removePart('word/comments.xml');
        exported.package.patchXml('word/_rels/document.xml.rels', (xml) {
          xml.rootElement.children.removeWhere(
            (e) =>
                e is XmlElement &&
                (e.getAttribute('Type') ?? '').endsWith('/comments'),
          );
        });
        exported.package.patchXml('[Content_Types].xml', (xml) {
          xml.rootElement.children.removeWhere(
            (e) =>
                e is XmlElement &&
                e.getAttribute('PartName') == '/word/comments.xml',
          );
        });
        if (opaque) {
          expect(
            () => preserveDocxExport((original, exported.package.encode())),
            throwsStateError,
          );
        } else {
          final result = preserveDocxExport((
            original,
            exported.package.encode(),
          ));
          validateDocxBytes(result);
          final reopened = DocxDocument(OoxmlPackage.open(result));
          expect(reopened.reviewComments, isEmpty);
          expect(reopened.xml.findAllElements('w:commentReference'), isEmpty);
          expect(reopened.package.partNames, contains('word/comments.xml'));
        }
      }
    },
  );

  test('tracked property snapshots follow the live properties in XML', () {
    final doc = document();
    doc.setTrackChanges(true);
    doc.selectText(0, 0, 5);
    doc.toggleBold();
    final properties = doc.xml
        .findAllElements('w:rPr')
        .firstWhere((e) => e.findElements('w:rPrChange').isNotEmpty);
    expect(properties.childElements.last.name.local, 'rPrChange');
    doc.decideAllChanges(accept: false);
    expect(doc.xml.findAllElements('w:b'), isEmpty);
  });

  test('bulk decisions span all body paragraphs and preserve comments', () {
    for (final accept in [true, false]) {
      final doc = document('Xin chào bạn 😀');
      doc.reviewAuthor = 'Nguyễn B';
      doc.selectText(0, 9, 12);
      final id = doc.addReviewComment('Góp ý');
      doc.setTrackChanges(true);
      doc.replaceParagraphText(0, 'Xin chào mọi người 😀');
      expect(doc.reviewState.changes, isNotEmpty);
      expect(doc.canDecideAllChanges, isTrue);
      doc.decideAllChanges(accept: accept);
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      expect(
        reopened.plainText,
        accept ? 'Xin chào mọi người 😀' : 'Xin chào bạn 😀',
      );
      expect(reopened.reviewState.changes, isEmpty);
      expect(reopened.reviewComments.single.id, id);
      reopened.selectReviewComment(id);
    }
  });

  test('bulk rejects unsupported structure or other stories before mutation', () {
    final doc = document();
    doc.setTrackChanges(true);
    doc.replaceParagraphText(0, 'New text');
    doc.package.patchXml('word/document.xml', (xml) {
      final paragraph = xml.findAllElements('w:p').first;
      paragraph.children.insert(
        0,
        XmlDocument.parse(
          '<w:pPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:rPr><w:del w:id="901" w:author="Imported"/></w:rPr></w:pPr>',
        ).rootElement.copy(),
      );
    });
    final before = doc.documentXml;
    expect(doc.canDecideAllChanges, isFalse);
    expect(doc.reviewState.hasUnsupportedChanges, isTrue);
    expect(doc.reviewState.changes.any((e) => e.id == 'del:901'), isFalse);
    expect(() => doc.decideAllChanges(accept: true), throwsUnsupportedError);
    expect(doc.documentXml, before);
  });

  test('comment edits, shifted anchors, deletion and reopen use OOXML', () {
    final doc = document('Một hai ba 😀');
    doc.reviewAuthor = 'Tác giả B';
    doc.selectText(0, 4, 7);
    final id = doc.addReviewComment('Bản nháp');
    doc.replaceParagraphText(0, 'Thêm Một hai ba 😀');
    doc.selectReviewComment(id);
    final (start, end) = doc.selectionRange;
    expect(doc.plainText.substring(start, end), 'hai');
    doc.editReviewComment(id, '<b>Ý kiến & sửa</b>\nDòng 2');
    final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
    expect(reopened.reviewComments.single.text, '<b>Ý kiến & sửa</b>\nDòng 2');
    expect(reopened.reviewComments.single.author, 'Tác giả B');
    reopened.deleteReviewComment(id);
    expect(reopened.reviewComments, isEmpty);
    for (final name in [
      'commentRangeStart',
      'commentRangeEnd',
      'commentReference',
    ]) {
      expect(reopened.xml.findAllElements('w:$name'), isEmpty);
    }
    final again = DocxDocument(OoxmlPackage.open(reopened.package.encode()));
    expect(again.reviewComments, isEmpty);
    expect(again.plainText, 'Thêm Một hai ba 😀');
  });

  test(
    'deciding tracked text leaves drawings and field markers outside deletions',
    () {
      for (final accept in [true, false]) {
        final doc = document('ABC');
        doc.package.patchXml('word/document.xml', (xml) {
          final run = xml.findAllElements('w:r').first;
          run.children.insert(0, XmlElement(XmlName('drawing', 'w')));
          run.children.add(
            XmlElement(XmlName('fldChar', 'w'), [
              XmlAttribute(XmlName('fldCharType', 'w'), 'begin'),
            ]),
          );
        });
        doc.setTrackChanges(true);
        doc.replaceParagraphText(0, '');
        expect(
          doc.xml
              .findAllElements('w:del')
              .expand((e) => e.findAllElements('w:drawing')),
          isEmpty,
        );
        for (final change in doc.reviewState.changes) {
          doc.decideChange(change.id, accept: accept);
        }
        final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
        expect(reopened.xml.findAllElements('w:drawing'), hasLength(1));
        expect(reopened.xml.findAllElements('w:fldChar'), hasLength(1));
        expect(reopened.plainText, accept ? '' : 'ABC');
        final contents = reopened.paragraphs.first.childElements
            .where((e) => e.name.local == 'r')
            .expand((e) => e.childElements)
            .map((e) => e.name.local)
            .toList();
        expect(contents.first, 'drawing');
        expect(contents.last, 'fldChar');
      }
    },
  );
  test('changing the tracking setting retains unknown metadata', () {
    final doc = document();
    doc.setTrackChanges(true);
    doc.package.patchXml('word/settings.xml', (settings) {
      final tracking = settings.findAllElements('w:trackRevisions').single;
      tracking.setAttribute('xmlns:u', 'urn:opaque');
      tracking.setAttribute('u:value', 'keep');
      tracking.setAttribute(
        'xmlns:v',
        'http://schemas.openxmlformats.org/wordprocessingml/2006/main',
      );
      tracking.setAttribute('v:val', '1');
    });
    doc.setTrackChanges(false);
    expect(doc.trackChanges, isFalse);
    doc.setTrackChanges(true);
    expect(doc.trackChanges, isTrue);
    expect(
      doc.package
          .readXml('word/settings.xml')
          .findAllElements('w:trackRevisions')
          .single
          .getAttribute('value', namespace: 'urn:opaque'),
      'keep',
    );
  });
  test(
    'review extension records can grow while unknown metadata remains protected',
    () {
      final source = XmlDocument.parse(
        '<w15:commentsEx xmlns:w15="http://schemas.microsoft.com/office/word/2012/wordml" xmlns:u="urn:opaque"><w15:commentEx w15:paraId="A" w15:done="0"><u:metadata>keep</u:metadata></w15:commentEx></w15:commentsEx>',
      );
      final updated = source.copy();
      updated.rootElement.children.add(
        XmlElement(XmlName('commentEx', 'w15'), [
          XmlAttribute(XmlName('paraId', 'w15'), 'B'),
        ]),
      );
      expect(() => guardProtectedXml(source, updated), returnsNormally);
      updated.findAllElements('u:metadata').single.parent!.children.clear();
      expect(() => guardProtectedXml(source, updated), throwsStateError);
    },
  );
  test(
    'tracked emoji replacements keep complete Unicode scalars through reopen and rejection',
    () {
      final doc = document('A😀B');
      doc.setTrackChanges(true);
      doc.replaceParagraphText(0, 'A😃B');
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      expect(reopened.plainText, 'A😃B');
      expect(
        reopened.reviewState.changes.firstWhere((c) => c.kind == 'del').text,
        '😀',
      );
      for (final change in reopened.reviewState.changes) {
        reopened.decideChange(change.id, accept: false);
      }
      expect(reopened.plainText, 'A😀B');
    },
  );
  test(
    'deletion excerpt spans formatted runs and rejection preserves whitespace',
    () {
      final doc = document('A  B C');
      doc.selectText(0, 3, 5);
      doc.toggleBold();
      doc.setTrackChanges(true);
      doc.replaceParagraphText(0, 'AC');
      expect(doc.reviewState.changes.single.text, '  B ');
      doc.decideChange(doc.reviewState.changes.single.id, accept: false);
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      expect(reopened.plainText, 'A  B C');
      expect(
        reopened.xml
            .findAllElements('w:t')
            .where((e) => e.innerText.contains(' '))
            .every((e) => e.getAttribute('xml:space') == 'preserve'),
        isTrue,
      );
    },
  );
  test(
    'tracking persists, replacement keeps deleted text and supports independent decisions',
    () {
      final doc = document()..reviewAuthor = 'Nguyễn B';
      doc.setTrackChanges(true);
      doc.replaceParagraphText(0, 'Hello team');
      expect(doc.plainText, 'Hello team');
      expect(doc.reviewState.changes.map((c) => c.kind).toSet(), {
        'ins',
        'del',
      });
      expect(
        doc.reviewState.changes.every(
          (c) => c.author == 'Nguyễn B' && DateTime.tryParse(c.date) != null,
        ),
        isTrue,
      );
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      validateDocxBytes(reopened.package.encode());
      expect(reopened.trackChanges, isTrue);
      final insertion = reopened.reviewState.changes.firstWhere(
        (e) => e.kind == 'ins',
      );
      final deletion = reopened.reviewState.changes.firstWhere(
        (e) => e.kind == 'del',
      );
      reopened.decideChange(insertion.id, accept: false);
      reopened.decideChange(deletion.id, accept: false);
      expect(reopened.plainText, 'Hello world');
      expect(reopened.reviewState.changes, isEmpty);
    },
  );

  test(
    'accepting replacement preserves new content, unrelated resources and undo snapshot',
    () {
      final doc = document();
      doc.package.addPart('custom/opaque.bin', [1, 2, 3]);
      doc.setTrackChanges(true);
      doc.replaceParagraphText(0, 'Hello team');
      final before = doc.package.snapshot();
      for (final change in doc.reviewState.changes) {
        doc.decideChange(change.id, accept: true);
      }
      expect(doc.plainText, 'Hello team');
      expect(doc.reviewState.changes, isEmpty);
      doc.package.restore(before);
      expect(doc.reviewState.changes, hasLength(2));
      expect(doc.package.partBytes('custom/opaque.bin'), [1, 2, 3]);
    },
  );

  test(
    'reject formatting restores the original run and paragraph properties',
    () {
      final doc = document();
      doc.setTrackChanges(true);
      doc.selectText(0, 0, 5);
      doc.toggleBold();
      doc.setFontSize(20);
      expect(
        doc.reviewState.changes.where((e) => e.kind == 'rPrChange'),
        hasLength(1),
      );
      doc.decideChange(doc.reviewState.changes.single.id, accept: false);
      expect(doc.isBold, isFalse);
      expect(doc.fontSize, 12);
      doc.setAlignment('center');
      expect(doc.reviewState.changes.single.kind, 'pPrChange');
      doc.decideChange(doc.reviewState.changes.single.id, accept: false);
      expect(doc.alignment, 'left');
    },
  );

  test(
    'comments anchor a substring, escape text and survive reopen with history restore',
    () {
      final doc = document()..reviewAuthor = 'B';
      doc.selectText(0, 6, 11);
      final before = doc.package.snapshot();
      final id = doc.addReviewComment('<b>Xin chào & góp ý</b>\nDòng hai');
      final after = doc.package.snapshot();
      final reopened = DocxDocument(OoxmlPackage.open(doc.package.encode()));
      validateDocxBytes(reopened.package.encode());
      expect(
        reopened.reviewComments.single.text,
        '<b>Xin chào & góp ý</b>\nDòng hai',
      );
      expect(reopened.reviewComments.single.author, 'B');
      reopened.selectReviewComment(id);
      expect(reopened.selectedText, 'world');
      expect(reopened.plainText, 'Hello world');
      doc.package.restore(before);
      expect(doc.reviewComments, isEmpty);
      doc.package.restore(after);
      expect(doc.reviewComments.single.id, id);
    },
  );

  test(
    'caret comment has ordered start, end and reference and unique comment ids',
    () {
      final doc = document();
      doc.selectText(0, 3, 3);
      final first = doc.addReviewComment('one');
      final nodes = doc.paragraphs.first.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local.startsWith('comment'))
          .map((e) => e.name.local)
          .toList();
      expect(nodes, [
        'commentRangeStart',
        'commentRangeEnd',
        'commentReference',
      ]);
      doc.selectText(0, 6, 11);
      expect(doc.addReviewComment('two'), isNot(first));
      expect(doc.reviewComments, hasLength(2));
    },
  );

  test(
    'typing inside and deleting own insertion remains a pending insertion',
    () {
      final doc = document('AB');
      doc.setTrackChanges(true);
      doc.replaceParagraphText(0, 'AXYB');
      doc.replaceParagraphText(0, 'AXB');
      expect(doc.plainText, 'AXB');
      expect(doc.reviewState.changes.where((e) => e.kind == 'del'), isEmpty);
      final changes = doc.reviewState.changes;
      for (final change in changes) {
        doc.decideChange(change.id, accept: false);
      }
      expect(doc.plainText, 'AB');
    },
  );
}
