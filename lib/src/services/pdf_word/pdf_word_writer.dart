import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'pdf_word_model.dart';

const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _r =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _defaultWordFont = 'Arial';
String _escape(String value) => XmlText(
  value.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), ''),
).toXmlString();
int _twips(double points) => (points * 20).round();

/// New OOXML package. PDF bytes never enter the source-DOCX preserver.
Uint8List buildPdfWordDocument(List<WordPage> pages) {
  if (pages.isEmpty ||
      !pages.any(
        (p) =>
            p.blocks.whereType<WordParagraph>().any(
              (b) => b.text.trim().isNotEmpty,
            ) ||
            p.blocks.whereType<WordTable>().any(
              (t) => t.rows
                  .expand((r) => r)
                  .expand((c) => c)
                  .any((p) => p.text.trim().isNotEmpty),
            ) ||
            p.blocks.whereType<WordPicture>().isNotEmpty,
      )) {
    throw const PdfWordFailure('no-editable-text');
  }
  final parts = <String, List<int>>{};
  final relations = StringBuffer(
    '<Relationship Id="styles" Type="$_r/styles" Target="styles.xml"/><Relationship Id="numbering" Type="$_r/numbering" Target="numbering.xml"/>',
  );
  var pictureId = 0;
  String paragraph(WordParagraph p) {
    return '<w:p><w:pPr><w:spacing w:after="60" w:line="240" w:lineRule="auto"/></w:pPr>${p.runs.map((r) => '<w:r><w:rPr><w:rFonts w:ascii="$_defaultWordFont" w:hAnsi="$_defaultWordFont" w:eastAsia="$_defaultWordFont" w:cs="$_defaultWordFont"/><w:sz w:val="${(r.size * 2).round()}"/>${r.bold ? '<w:b/>' : ''}${r.italic ? '<w:i/>' : ''}<w:color w:val="${RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(r.color) ? r.color : '000000'}"/></w:rPr><w:t xml:space="preserve">${_escape(r.text)}</w:t></w:r>').join()}</w:p>';
  }

  String block(WordBlock value, double availableWidth) {
    if (value is WordParagraph) return paragraph(value);
    if (value is WordTable) {
      return '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/><w:tblBorders>${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((s) => '<w:$s w:val="single" w:sz="4" w:color="808080"/>').join()}</w:tblBorders></w:tblPr><w:tblGrid>${value.widths.map((v) => '<w:gridCol w:w="${_twips(v)}"/>').join()}</w:tblGrid>${value.rows.map((row) => '<w:tr>${row.indexed.map((cell) => '<w:tc><w:tcPr><w:tcW w:w="${_twips(value.widths[cell.$1])}" w:type="dxa"/></w:tcPr>${cell.$2.isEmpty ? '<w:p/>' : cell.$2.map(paragraph).join()}</w:tc>').join()}</w:tr>').join()}</w:tbl>';
    }
    final image = value as WordPicture;
    final id = ++pictureId;
    parts['word/media/picture$id.png'] = image.png;
    relations.write(
      '<Relationship Id="image$id" Type="$_r/image" Target="media/picture$id.png"/>',
    );
    final width = image.box.width.clamp(1, availableWidth);
    final cx = (width * 12700).round(),
        cy = (width * image.box.height / image.box.width * 12700).round();
    return '<w:p><w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$id" name="Illustration $id"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="Illustration $id"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="image$id"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
  }

  String section(WordPage page) =>
      '<w:sectPr><w:type w:val="nextPage"/><w:pgSz w:w="${_twips(page.width)}" w:h="${_twips(page.height)}"${page.width > page.height ? ' w:orient="landscape"' : ''}/><w:pgMar w:top="360" w:right="360" w:bottom="360" w:left="360" w:header="0" w:footer="0" w:gutter="0"/></w:sectPr>';
  final body = StringBuffer();
  for (final (i, page) in pages.indexed) {
    for (final b in page.blocks) {
      body.write(block(b, page.width - 36));
    }
    if (page.blocks.isEmpty) body.write('<w:p/>');
    body.write(
      i == pages.length - 1
          ? section(page)
          : '<w:p><w:pPr>${section(page)}</w:pPr></w:p>',
    );
  }
  void xml(String name, String content) {
    parts[name] = utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>$content',
    );
  }

  xml(
    'word/document.xml',
    '<w:document xmlns:w="$_w" xmlns:r="$_r" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><w:body>$body</w:body></w:document>',
  );
  xml(
    'word/_rels/document.xml.rels',
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$relations</Relationships>',
  );
  xml(
    '_rels/.rels',
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="document" Type="$_r/officeDocument" Target="word/document.xml"/></Relationships>',
  );
  xml(
    'word/styles.xml',
    '<w:styles xmlns:w="$_w"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="$_defaultWordFont" w:hAnsi="$_defaultWordFont" w:eastAsia="$_defaultWordFont" w:cs="$_defaultWordFont"/><w:sz w:val="22"/></w:rPr></w:rPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style></w:styles>',
  );
  xml('word/numbering.xml', '<w:numbering xmlns:w="$_w"/>');
  xml(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/></Types>',
  );
  final archive = Archive();
  for (final entry in parts.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
  validateDocxBytes(bytes);
  return bytes;
}
