import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as image;
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_preview.dart';

Future<Uint8List> wordPdfFixture({
  int pages = 3,
  bool longTable = false,
  bool mixed = false,
  bool breakOnlyInk = false,
  String marker = '',
  bool landscape = false,
  int marginTwips = 1440,
}) async {
  const w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  const r =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  String id(int i) => (0xA1000000 + i).toRadixString(16).toUpperCase();
  String section(bool landscape) =>
      '<w:sectPr><w:headerReference w:type="default" r:id="header"/>'
      '<w:footerReference w:type="default" r:id="footer"/>'
      '<w:pgSz w:w="${landscape ? 16838 : 11906}" w:h="${landscape ? 11906 : 16838}"${landscape ? ' w:orient="landscape"' : ''}/>'
      '<w:pgMar w:top="$marginTwips" w:right="$marginTwips" w:bottom="$marginTwips" w:left="$marginTwips" w:header="720" w:footer="720"/></w:sectPr>';
  final body = StringBuffer();
  for (var i = 1; i <= pages; i++) {
    body.write(
      '<w:p w14:paraId="${id(i)}"><w:pPr>'
      '${!mixed && i > 1 && !(breakOnlyInk && i == 2) ? '<w:pageBreakBefore/>' : ''}'
      '<w:jc w:val="${i % 2 == 0 ? 'center' : 'left'}"/><w:spacing w:after="240"/>'
      '</w:pPr><w:r><w:rPr><w:rFonts w:ascii="${i % 2 == 0 ? 'Cambria' : 'Calibri'}"/>'
      '<w:b/><w:sz w:val="32"/><w:color w:val="2455AA"/><w:highlight w:val="yellow"/>'
      '</w:rPr><w:t>PAGE-${i.toString().padLeft(2, '0')} – Tiếng Việt: Đặng Thị Ánh &amp; Ω $marker</w:t></w:r></w:p>',
    );
    if (i == 1) body.write(_picture);
    if (i == 2 || (longTable && i == pages ~/ 2)) {
      body.write(
        '<w:tbl><w:tblPr><w:tblW w:w="7000" w:type="dxa"/><w:tblLayout w:type="fixed"/>'
        '<w:tblBorders><w:top w:val="single" w:sz="8"/>'
        '<w:bottom w:val="single" w:sz="8"/><w:left w:val="single" w:sz="8"/>'
        '<w:right w:val="single" w:sz="8"/><w:insideH w:val="single" w:sz="8"/>'
        '<w:insideV w:val="single" w:sz="8"/></w:tblBorders></w:tblPr>'
        '<w:tblGrid><w:gridCol w:w="3500"/><w:gridCol w:w="3500"/></w:tblGrid>'
        '<w:tr><w:tc><w:tcPr><w:tcW w:w="7000" w:type="dxa"/><w:gridSpan w:val="2"/></w:tcPr><w:p><w:r><w:t>MERGED-CELL-$i</w:t></w:r></w:p></w:tc></w:tr>',
      );
      for (var row = 0; row < (longTable && i == pages ~/ 2 ? 95 : 4); row++) {
        body.write(
          '<w:tr><w:tc><w:tcPr><w:tcW w:w="3500" w:type="dxa"/></w:tcPr><w:p><w:r><w:t>ROW-$i-${row.toString().padLeft(3, '0')}</w:t></w:r></w:p></w:tc>'
          '<w:tc><w:tcPr><w:tcW w:w="3500" w:type="dxa"/></w:tcPr><w:p><w:r><w:t>Số lượng ${row + 1}</w:t></w:r></w:p></w:tc></w:tr>',
        );
      }
      body.write('</w:tbl>');
    }
    if (mixed && i < pages) {
      body.write('<w:p><w:pPr>${section(i.isEven)}</w:pPr></w:p>');
    }
    if (breakOnlyInk && i == 1) {
      body.write(
        '<w:p w14:paraId="A1FF0001"><w:r><w:br w:type="page"/></w:r></w:p>',
      );
    }
  }
  body.write(section(landscape));
  final original = image.Image(width: 60, height: 30)
    ..clear(image.ColorRgb8(255, 128, 0));
  final parts = <String, List<int>>{
    '[Content_Types].xml': utf8.encode(
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="xml" ContentType="application/xml"/><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
      '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/></Types>',
    ),
    '_rels/.rels': utf8.encode(
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="doc" Type="$r/officeDocument" Target="word/document.xml"/></Relationships>',
    ),
    'word/_rels/document.xml.rels': utf8.encode(
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="picture" Type="$r/image" Target="media/original.png"/>'
      '<Relationship Id="header" Type="$r/header" Target="header1.xml"/>'
      '<Relationship Id="footer" Type="$r/footer" Target="footer1.xml"/></Relationships>',
    ),
    'word/document.xml': utf8.encode(
      '<w:document xmlns:w="$w" xmlns:r="$r" xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><w:body>$body</w:body></w:document>',
    ),
    'word/header1.xml': utf8.encode(
      '<w:hdr xmlns:w="$w"><w:p><w:r><w:t>HEADER-ACCEPTANCE</w:t></w:r></w:p></w:hdr>',
    ),
    'word/footer1.xml': utf8.encode(
      '<w:ftr xmlns:w="$w"><w:p><w:r><w:t>FOOTER – Trang </w:t></w:r><w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r></w:fldSimple></w:p></w:ftr>',
    ),
    'word/media/original.png': image.encodePng(original),
  };
  final archive = Archive();
  for (final p in parts.entries) {
    archive.addFile(ArchiveFile.bytes(p.key, p.value));
  }
  final raw = Uint8List.fromList(ZipEncoder().encode(archive));
  final ink = WordDrawingModel();
  for (var i = 1; i <= pages; i++) {
    ink.strokes.add(
      WordDrawingStroke(
        id: 'pdf-stroke-$i',
        paragraph: id(i),
        points: const [Offset(10, 48), Offset(160, 68)],
        strokeWidth: 4,
        color: [Colors.red, Colors.blue, Colors.green][(i - 1) % 3],
      ),
    );
  }
  if (breakOnlyInk) {
    ink.strokes.add(
      WordDrawingStroke(
        id: 'legacy-break-ink',
        paragraph: 'A1FF0001',
        points: const [Offset(10, 8), Offset(150, 20)],
        strokeWidth: 4,
        color: Colors.purple,
      ),
    );
  }
  final encoded = ink.encode();
  ink.dispose();
  return encodeDrawingDocument((
    raw,
    encoded,
    await renderDrawingPreviews(encoded),
  ));
}

const _picture =
    '<w:p><w:r><w:drawing><wp:inline><wp:extent cx="1143000" cy="571500"/>'
    '<wp:docPr id="1" name="Original orange image"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
    '<pic:pic><pic:nvPicPr><pic:cNvPr id="1" name="original.png"/><pic:cNvPicPr/></pic:nvPicPr>'
    '<pic:blipFill><a:blip r:embed="picture"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
    '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="1143000" cy="571500"/></a:xfrm>'
    '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
