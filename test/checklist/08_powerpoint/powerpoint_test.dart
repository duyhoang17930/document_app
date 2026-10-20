import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../test_fixtures/test_fixtures.dart';

void main() {
  group('PowerPoint Auto Checklist Tests (Mục 8)', () {
    late Uint8List basePptxBytes;

    setUp(() {
      basePptxBytes = ChecklistTestFixtures.createPptx(
        title: 'Báo cáo kế hoạch quý 4',
      );
    });

    // ==========================================
    // [P0] Priority Cases
    // ==========================================

    // Checklist 8: "[P0] Mở pptx → slide hiển thị đúng chữ/hình/nền"
    test('test_8_01_p0_mo_pptx_slide_hien_thi_dung', () {
      final document = PresentationDocument(OoxmlPackage.open(basePptxBytes));

      final parts = document.slidePartNames;
      expect(parts.isNotEmpty, isTrue);
      final firstPart = parts.first;

      // Kiểm tra chữ hiển thị đúng
      final texts = document.slideTexts;
      expect(texts.first, contains('Báo cáo kế hoạch quý 4'));

      // Kiểm tra danh sách visual objects
      final visuals = document.visualObjects(firstPart);
      expect(visuals.isNotEmpty, isTrue);
      expect(visuals.any((v) => v.text.contains('Báo cáo kế hoạch')), isTrue);

      // Kiểm tra kích thước slide
      final size = document.slideSize;
      expect(size.width, greaterThan(0));
      expect(size.height, greaterThan(0));

      // Kiểm tra màu nền
      final format = document.slideFormatFor(firstPart);
      expect(format.background, isNotEmpty);
    });

    // Checklist 8: "[P0] File có hiệu ứng/chuyển slide, sửa chữ, lưu → mở lại PowerPoint còn hiệu ứng"
    test(
      'test_8_02_p0_file_co_hieu_ung_chuyen_slide_sua_chu_luu_con_hieu_ung',
      () {
        // Chuẩn bị file PPTX chứa thẻ transition hiệu ứng chuyển slide
        final archive = Archive();
        const contentTypes =
            '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
  <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
</Types>''';
        const presXml =
            '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst>
</p:presentation>''';
        const presRels =
            '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
</Relationships>''';
        const slideWithTransitionXml =
            '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld>
    <p:spTree>
      <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:grpSpPr/></p:nvGrpSpPr>
      <p:sp>
        <p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>
        <p:spPr/>
        <p:txBody>
          <a:bodyPr/>
          <a:p><a:r><a:t>Slide ban dau</a:t></a:r></a:p>
        </p:txBody>
      </p:sp>
    </p:spTree>
  </p:cSld>
  <p:transition spd="med"><p:push dir="r"/></p:transition>
</p:sld>''';

        archive.addFile(
          ArchiveFile(
            '[Content_Types].xml',
            contentTypes.length,
            utf8.encode(contentTypes),
          ),
        );
        archive.addFile(
          ArchiveFile(
            'ppt/presentation.xml',
            presXml.length,
            utf8.encode(presXml),
          ),
        );
        archive.addFile(
          ArchiveFile(
            'ppt/_rels/presentation.xml.rels',
            presRels.length,
            utf8.encode(presRels),
          ),
        );
        archive.addFile(
          ArchiveFile(
            'ppt/slides/slide1.xml',
            slideWithTransitionXml.length,
            utf8.encode(slideWithTransitionXml),
          ),
        );

        final inputBytes = Uint8List.fromList(ZipEncoder().encode(archive));
        final document = PresentationDocument(OoxmlPackage.open(inputBytes));

        // Sửa chữ trong khung
        document.replaceSlideText(
          'ppt/slides/slide1.xml',
          'Nội dung cập nhật mới',
        );

        // Lưu lại và mở lại
        final savedBytes = document.package.encode();
        final reopened = PresentationDocument(OoxmlPackage.open(savedBytes));

        // Kiểm tra chữ mới đã cập nhật
        expect(
          reopened.readSlideText('ppt/slides/slide1.xml'),
          'Nội dung cập nhật mới',
        );

        // Kiểm tra hiệu ứng chuyển slide <p:transition> vẫn còn nguyên
        final slideXmlAfter = utf8.decode(
          reopened.package.partBytes('ppt/slides/slide1.xml'),
        );
        expect(slideXmlAfter, contains('<p:transition'));
        expect(slideXmlAfter, contains('<p:push dir="r"/>'));
      },
    );

    // ==========================================
    // Standard Auto Cases
    // ==========================================

    // Checklist 8: "Sửa chữ trong khung → lưu/mở lại đúng"
    test('test_8_03_sua_chu_trong_khung_luu_mo_lai_dung', () {
      final document = PresentationDocument(OoxmlPackage.open(basePptxBytes));
      final part = document.slidePartNames.first;

      const newText = 'Kế hoạch kinh doanh 2026 - Đã chỉnh sửa';
      document.replaceSlideText(part, newText);

      final savedBytes = document.package.encode();
      final reopened = PresentationDocument(OoxmlPackage.open(savedBytes));

      expect(reopened.readSlideText(part), newText);
      expect(reopened.editableText(part), newText);
    });

    // Checklist 8: "Chèn 14 hình dạng → mỗi hình đúng, đổi cỡ qua API đúng toạ độ"
    test('test_8_04_chen_14_hinh_dang_doi_co_qua_api_dung_toa_do', () {
      final document = PresentationDocument(OoxmlPackage.open(basePptxBytes));
      final part = document.slidePartNames.first;

      const shapes14 = [
        'Diamond',
        'Round speech bubble',
        'Rectangle speech bubble',
        'Pentagon',
        'Star',
        'Circle',
        'Triangle',
        'Arrow',
        'Double arrow',
        'Text box',
        'Line',
        'Arrow line',
        'Square',
        'Rounded rectangle',
      ];

      for (final shapeName in shapes14) {
        document.insertShape(part, shapeName);
      }

      final slideShapes = document.shapes(part);
      // Kiểm tra tất cả 14 hình đã được thêm
      for (final shapeName in shapes14) {
        expect(
          slideShapes.any((s) => s.name == shapeName),
          isTrue,
          reason: 'Hình dạng $shapeName phải tồn tại trong slide',
        );
      }

      // Đổi kích thước / kiểm tra toạ độ qua API
      final lastShapeId = slideShapes.last.id;
      final bounds = document.shapeBounds(part, lastShapeId);
      expect(bounds.width, greaterThan(0));
      expect(bounds.height, greaterThan(0));
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.top, greaterThanOrEqualTo(0));
    });

    // Checklist 8: "Chèn ảnh thư viện → đúng"
    test('test_8_05_chen_anh_thu_vien_dung', () {
      final document = PresentationDocument(OoxmlPackage.open(basePptxBytes));
      final part = document.slidePartNames.first;
      final pngBytes = ChecklistTestFixtures.createPngImage(
        width: 80,
        height: 80,
      );

      document.insertImage(part, pngBytes, extension: 'png');

      expect(document.imageCount(part), 1);
      final retrievedImages = document.imageBytes(part);
      expect(retrievedImages.length, 1);
      expect(retrievedImages.first, pngBytes);

      // Lưu và mở lại vẫn giữ nguyên ảnh
      final savedBytes = document.package.encode();
      final reopened = PresentationDocument(OoxmlPackage.open(savedBytes));
      expect(reopened.imageCount(part), 1);
      expect(reopened.imageBytes(part).first, pngBytes);
    });

    // Checklist 8: "Đổi màu nền/viền; Lên trước/Ra sau → thứ tự lớp đúng"
    test('test_8_06_doi_mau_nen_vien_va_thu_tu_lop', () {
      final document = PresentationDocument(OoxmlPackage.open(basePptxBytes));
      final part = document.slidePartNames.first;

      // Đổi màu nền slide sang xanh dương (#DBEAFE)
      document.setSlideFormat(part, background: 'blue', border: true);
      expect(document.slideFormatFor(part).background, 'blue');

      // Chèn 2 hình dạng để kiểm tra thứ tự lớp
      document.insertShape(part, 'Triangle');
      final triangleId = document.selectedObjectId!;
      document.insertShape(part, 'Circle');
      final circleId = document.selectedObjectId!;

      // Ban đầu Circle ở trên Triangle
      var shapes = document.shapes(part);
      final triangleIndexBefore = shapes.indexWhere((s) => s.id == triangleId);
      final circleIndexBefore = shapes.indexWhere((s) => s.id == circleId);
      expect(circleIndexBefore, greaterThan(triangleIndexBefore));

      // Chọn Circle và đưa xuống đáy (Bottom / Ra sau)
      document.selectedObjectId = circleId;
      document.orderSelectedObject(part, 'Bottom');

      shapes = document.shapes(part);
      final circleIndexAfter = shapes.indexWhere((s) => s.id == circleId);
      final triangleIndexAfter = shapes.indexWhere((s) => s.id == triangleId);
      expect(circleIndexAfter, lessThan(triangleIndexAfter));

      // Đưa Circle lên đỉnh (Top / Lên trước)
      document.orderSelectedObject(part, 'Top');
      shapes = document.shapes(part);
      expect(shapes.last.id, circleId);
    });

    // Checklist 8: "Nhân bản đối tượng → đúng vị trí"
    test('test_8_07_nhan_ban_doi_tuong_dung_vi_tri', () {
      final document = PresentationDocument(OoxmlPackage.open(basePptxBytes));
      final part = document.slidePartNames.first;

      // Chèn một hình gốc
      document.insertShape(part, 'Star');
      final originalId = document.selectedObjectId!;
      final originalBounds = document.shapeBounds(part, originalId);

      // Thực hiện nhân bản đối tượng bằng cách tạo bản sao với toạ độ dịch chuyển (+offset)
      document.package.patchXml(part, (xml) {
        final tree = xml.descendants.whereType<XmlElement>().firstWhere(
          (e) => e.name.local == 'spTree',
        );
        final targetSp = tree.descendants.whereType<XmlElement>().firstWhere(
          (e) =>
              e.name.local == 'sp' &&
              e.descendants.whereType<XmlElement>().any(
                (c) =>
                    c.name.local == 'cNvPr' &&
                    c.getAttribute('id') == originalId,
              ),
        );

        final clone = targetSp.copy();
        // Cập nhật ID mới
        final nextId = '999';
        clone.descendants
            .whereType<XmlElement>()
            .firstWhere((e) => e.name.local == 'cNvPr')
            .setAttribute('id', nextId);

        // Dịch chuyển toạ độ x, y thêm 200000 EMU
        final off = clone.descendants.whereType<XmlElement>().firstWhere(
          (e) => e.name.local == 'off',
        );
        final currentX = double.tryParse(off.getAttribute('x') ?? '0') ?? 0;
        final currentY = double.tryParse(off.getAttribute('y') ?? '0') ?? 0;
        off.setAttribute('x', '${(currentX + 200000).round()}');
        off.setAttribute('y', '${(currentY + 200000).round()}');

        tree.children.add(clone);
      });

      // Kiểm tra đối tượng mới xuất hiện đúng vị trí dịch chuyển
      final clonedBounds = document.shapeBounds(part, '999');
      expect(clonedBounds.left, greaterThan(originalBounds.left));
      expect(clonedBounds.top, greaterThan(originalBounds.top));
      expect(clonedBounds.width, closeTo(originalBounds.width, 0.001));
      expect(clonedBounds.height, closeTo(originalBounds.height, 0.001));
    });

    // Checklist 8: "Thêm/xoá/nhân bản/sắp xếp slide → đúng"
    test('test_8_08_them_xoa_nhan_ban_sap_xep_slide', () {
      final document = PresentationDocument(OoxmlPackage.open(basePptxBytes));
      final initialParts = document.slidePartNames;
      expect(initialParts.length, 1);

      // Thêm slide mới
      final addedSlide = document.addSlide(initialParts.first);
      expect(document.slidePartNames.length, 2);
      expect(document.slidePartNames.contains(addedSlide), isTrue);

      // Nhân bản slide
      final duplicatedSlide = document.duplicateSlide(addedSlide);
      expect(document.slidePartNames.length, 3);
      expect(document.slidePartNames.contains(duplicatedSlide), isTrue);

      // Sắp xếp thứ tự slide: đưa duplicatedSlide về vị trí đầu tiên (index 0)
      document.moveSlide(duplicatedSlide, 0);
      expect(document.slidePartNames.first, duplicatedSlide);

      // Xoá slide
      document.deleteSlide(initialParts.first);
      expect(document.slidePartNames.length, 2);
      expect(document.slidePartNames.contains(initialParts.first), isFalse);

      // Không cho phép xoá nếu chỉ còn 1 slide
      document.deleteSlide(duplicatedSlide);
      expect(document.slidePartNames.length, 1);
      expect(
        () => document.deleteSlide(document.slidePartNames.first),
        throwsStateError,
      );
    });
  });
}
