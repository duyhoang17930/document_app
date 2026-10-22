import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Utility class to generate in-memory and on-disk test fixtures for the automated test suite.
class ChecklistTestFixtures {
  /// Generates a valid PDF with customizable page count, text content, and optional password encryption.
  static Uint8List createPdf({
    int pages = 1,
    String text = 'Tài liệu PDF mẫu - Tiếng Việt có dấu',
    String? userPassword,
    String? ownerPassword,
  }) {
    final document = sf.PdfDocument();
    if (userPassword != null || ownerPassword != null) {
      document.security.userPassword = userPassword ?? '';
      document.security.ownerPassword = ownerPassword ?? 'owner123';
      document.security.encryptionOptions =
          sf.PdfEncryptionOptions.encryptAllContents;
    }

    final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12);
    for (var i = 1; i <= pages; i++) {
      final page = document.pages.add();
      final content = '$text - Trang $i';
      page.graphics.drawString(
        content,
        font,
        bounds: const Rect.fromLTWH(20, 20, 500, 30),
      );
    }

    final bytes = Uint8List.fromList(document.saveSync());
    document.dispose();
    return bytes;
  }

  /// Generates a valid DOCX file with text, headings, table, and optional review/drawing XML.
  static Uint8List createDocx({
    String title = 'Tài liệu Word Tiêu đề Tiếng Việt',
    String paragraph = 'Nội dung đoạn văn mẫu kiểm thử tự động hoá.',
    bool includeTable = true,
  }) {
    final archive = Archive();

    const contentTypesXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';

    const rootRelsXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

    final tableXml = includeTable
        ? '''<w:tbl>
  <w:tblPr><w:tblW w:w="5000" w:type="dxa"/></w:tblPr>
  <w:tr>
    <w:tc><w:p><w:r><w:t>Cột 1</w:t></w:r></w:p></w:tc>
    <w:tc><w:p><w:r><w:t>Cột 2</w:t></w:r></w:p></w:tc>
  </w:tr>
  <w:tr>
    <w:tc><w:p><w:r><w:t>Dữ liệu 1</w:t></w:r></w:p></w:tc>
    <w:tc><w:p><w:r><w:t>Dữ liệu 2</w:t></w:r></w:p></w:tc>
  </w:tr>
</w:tbl>'''
        : '';

    final documentXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
      <w:r><w:t>$title</w:t></w:r>
    </w:p>
    <w:p>
      <w:r><w:t>$paragraph</w:t></w:r>
    </w:p>
    $tableXml
    <w:sectPr/>
  </w:body>
</w:document>''';

    archive.addFile(
      ArchiveFile(
        '[Content_Types].xml',
        contentTypesXml.length,
        utf8.encode(contentTypesXml),
      ),
    );
    archive.addFile(
      ArchiveFile('_rels/.rels', rootRelsXml.length, utf8.encode(rootRelsXml)),
    );
    archive.addFile(
      ArchiveFile(
        'word/document.xml',
        documentXml.length,
        utf8.encode(documentXml),
      ),
    );

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Generates a valid XLSX file with customizable rows, columns, and formula cells.
  static Uint8List createXlsx({
    int rows = 10,
    int cols = 5,
    bool includeFormulas = true,
  }) {
    final archive = Archive();

    const contentTypesXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
</Types>''';

    const rootRelsXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';

    const workbookXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="Sheet1" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>''';

    const workbookRelsXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
</Relationships>''';

    final sheetBuffer = StringBuffer();
    sheetBuffer.writeln(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    );
    sheetBuffer.writeln(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    );
    sheetBuffer.writeln('  <sheetData>');

    for (var r = 1; r <= rows; r++) {
      sheetBuffer.writeln('    <row r="$r">');
      for (var c = 1; c <= cols; c++) {
        final colLetter = String.fromCharCode(64 + c);
        final cellRef = '$colLetter$r';
        if (includeFormulas && r == rows && c == 1) {
          // Add a SUM formula
          sheetBuffer.writeln(
            '      <c r="$cellRef"><f>SUM(A1:A${rows - 1})</f><v>100</v></c>',
          );
        } else {
          sheetBuffer.writeln('      <c r="$cellRef"><v>${r * 10 + c}</v></c>');
        }
      }
      sheetBuffer.writeln('    </row>');
    }

    sheetBuffer.writeln('  </sheetData>');
    sheetBuffer.writeln('</worksheet>');

    final sheetXml = sheetBuffer.toString();

    archive.addFile(
      ArchiveFile(
        '[Content_Types].xml',
        contentTypesXml.length,
        utf8.encode(contentTypesXml),
      ),
    );
    archive.addFile(
      ArchiveFile('_rels/.rels', rootRelsXml.length, utf8.encode(rootRelsXml)),
    );
    archive.addFile(
      ArchiveFile(
        'xl/workbook.xml',
        workbookXml.length,
        utf8.encode(workbookXml),
      ),
    );
    archive.addFile(
      ArchiveFile(
        'xl/_rels/workbook.xml.rels',
        workbookRelsXml.length,
        utf8.encode(workbookRelsXml),
      ),
    );
    archive.addFile(
      ArchiveFile(
        'xl/worksheets/sheet1.xml',
        sheetXml.length,
        utf8.encode(sheetXml),
      ),
    );

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Generates a valid PPTX file with given number of slides and text shapes.
  static Uint8List createPptx({
    int slideCount = 1,
    String title = 'Thuyết trình mẫu',
  }) {
    final archive = Archive();

    const contentTypesXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
  <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
</Types>''';

    const rootRelsXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
</Relationships>''';

    const presentationXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <p:sldIdLst>
    <p:sldId id="256" r:id="rId1"/>
  </p:sldIdLst>
</p:presentation>''';

    const presRelsXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
</Relationships>''';

    final slideXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld>
    <p:spTree>
      <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:grpSpPr/></p:nvGrpSpPr>
      <p:sp>
        <p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr/></p:nvSpPr>
        <p:spPr/>
        <p:txBody>
          <a:bodyPr/>
          <a:p><a:r><a:t>$title</a:t></a:r></a:p>
        </p:txBody>
      </p:sp>
    </p:spTree>
  </p:cSld>
</p:sld>''';

    archive.addFile(
      ArchiveFile(
        '[Content_Types].xml',
        contentTypesXml.length,
        utf8.encode(contentTypesXml),
      ),
    );
    archive.addFile(
      ArchiveFile('_rels/.rels', rootRelsXml.length, utf8.encode(rootRelsXml)),
    );
    archive.addFile(
      ArchiveFile(
        'ppt/presentation.xml',
        presentationXml.length,
        utf8.encode(presentationXml),
      ),
    );
    archive.addFile(
      ArchiveFile(
        'ppt/_rels/presentation.xml.rels',
        presRelsXml.length,
        utf8.encode(presRelsXml),
      ),
    );
    archive.addFile(
      ArchiveFile(
        'ppt/slides/slide1.xml',
        slideXml.length,
        utf8.encode(slideXml),
      ),
    );

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Generates a corrupted ZIP file or a ZIP slip file attempting directory traversal.
  static Uint8List createCorruptZip({bool pathTraversal = false}) {
    final archive = Archive();
    if (pathTraversal) {
      const payload = 'Malicious path traversal attempt';
      archive.addFile(
        ArchiveFile('../../evil.txt', payload.length, utf8.encode(payload)),
      );
      archive.addFile(
        ArchiveFile(
          '..\\..\\evil_win.txt',
          payload.length,
          utf8.encode(payload),
        ),
      );
      return Uint8List.fromList(ZipEncoder().encode(archive));
    }
    // Pure garbage bytes
    return Uint8List.fromList([
      0x50,
      0x4B,
      0x03,
      0x04,
      0x00,
      0x00,
      0xFF,
      0xFF,
      0xDE,
      0xAD,
      0xBE,
      0xEF,
    ]);
  }

  /// Generates a valid sample PNG image bytes.
  static Uint8List createPngImage({int width = 100, int height = 100}) {
    final image = img.Image(width: width, height: height);
    img.fill(image, color: img.ColorRgb8(0, 120, 215));
    return Uint8List.fromList(img.encodePng(image));
  }
}
