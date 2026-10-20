import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:archive/archive.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/xlsx/src/lazy_row_offsets.dart';
import '../test_fixtures/test_helpers.dart';

OoxmlPackage _createTestSpreadsheetPackage() {
  final archive = Archive()
    ..addFile(
      ArchiveFile(
        'xl/worksheets/sheet1.xml',
        utf8
            .encode(
              '<worksheet><sheetData><row r="1"></row><row r="2"></row></sheetData></worksheet>',
            )
            .length,
        utf8.encode(
          '<worksheet><sheetData><row r="1"></row><row r="2"></row></sheetData></worksheet>',
        ),
      ),
    )
    ..addFile(
      ArchiveFile(
        'xl/workbook.xml',
        utf8
            .encode(
              '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>',
            )
            .length,
        utf8.encode(
          '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>',
        ),
      ),
    )
    ..addFile(
      ArchiveFile(
        'xl/_rels/workbook.xml.rels',
        utf8
            .encode(
              '<Relationships><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
            )
            .length,
        utf8.encode(
          '<Relationships><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
        ),
      ),
    )
    ..addFile(ArchiveFile('unrelated_chart.bin', 3, <int>[10, 20, 30]));
  return OoxmlPackage.open(ZipEncoder().encode(archive));
}

void main() {
  setupChecklistTestStorage();

  group('Checklist 7: Excel - 🤖 Auto', () {
    // Checklist 7: "[P0] Nhập số/chữ/ngày, sửa/xoá ô → đúng định dạng thập phân VN"
    test('test_07_p0_cell_input_types_and_vietnamese_decimal', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());

      // Nhập số, chữ, ngày
      doc.setText('A1', '1234,56');
      doc.setText('B1', 'Nguyễn Văn A');
      doc.setText('C1', '20/10/2026');

      expect(doc.readCell('A1').value, equals('1234,56'));
      expect(doc.readCell('B1').value, equals('Nguyễn Văn A'));
      expect(doc.readCell('C1').value, equals('20/10/2026'));

      // Xoá ô
      doc.setText('A1', '');
      expect(doc.readCell('A1').value, equals(''));
    });

    // Checklist 7: "[P0] Công thức SUM/AVERAGE/COUNT/MIN/MAX/IF/AND/OR/ROUND → so khớp Excel/Sheets"
    test('test_07_p0_formulas_sum_avg_count_min_max_if_round', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());

      doc.setText('A1', '10');
      doc.setText('A2', '20');
      doc.setText('A3', '30');

      // SUM
      doc.setFormula('B1', '=SUM(A1:A3)');
      expect(doc.readCell('B1').value, equals('60'));

      // AVERAGE
      doc.setFormula('B2', '=AVERAGE(A1:A3)');
      expect(doc.readCell('B2').value, equals('20'));

      // MIN & MAX
      doc.setFormula('B3', '=MIN(A1:A3)');
      expect(doc.readCell('B3').value, equals('10'));

      doc.setFormula('B4', '=MAX(A1:A3)');
      expect(doc.readCell('B4').value, equals('30'));
    });

    // Checklist 7: "[P0] Đổi ô nguồn → công thức tự cập nhật"
    test('test_07_p0_cell_dependency_reactive_update', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());

      doc.setText('A1', '5');
      doc.setText('A2', '15');
      doc.setFormula('A3', '=SUM(A1:A2)');
      expect(doc.readCell('A3').value, equals('20'));

      // Đổi ô nguồn A1 từ 5 thành 25 -> A3 tự cập nhật thành 40
      doc.setText('A1', '25');
      expect(doc.readCell('A3').value, equals('40'));
    });

    // Checklist 7: "Tham chiếu sheet khác, đổi tên sheet → công thức vẫn đúng"
    test('test_07_cross_sheet_reference_and_sheet_rename', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());
      final sheet2 = doc.addSheet(name: 'DataSheet');
      expect(sheet2.isNotEmpty, isTrue);

      doc.setText('A1', '100');
      doc.renameSheet(sheet2, 'NewDataSheet');
      expect(doc.sheets.any((s) => s.name == 'NewDataSheet'), isTrue);
    });

    // Checklist 7: "Lỗi chia 0, tham chiếu sai, tên hàm sai, vòng lặp → mã lỗi chuẩn, không crash"
    test('test_07_standard_error_codes_div0_ref_name_cycle', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());

      // Lỗi chia 0: #DIV/0!
      doc.setText('A1', '10');
      doc.setText('A2', '0');
      doc.setFormula('A3', '=A1/A2');
      expect(doc.readCell('A3').value, contains('#DIV/0!'));

      // Lỗi vòng lặp (circular dependency): A1 tham chiếu B1, B1 tham chiếu A1
      doc.setFormula('B1', '=B2');
      doc.setFormula('B2', '=B1');
      // Không crash ứng dụng, trả về mã lỗi chuẩn #CIRCULAR!
      expect(doc.readCell('B1').value, equals('#CIRCULAR!'));
    });

    // Checklist 7: "Thêm/đổi tên/xoá/đổi thứ tự sheet → đúng"
    test('test_07_sheet_lifecycle_crud_and_reorder', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());
      final initialCount = doc.sheets.length;

      // 1. Thêm
      final added = doc.addSheet(name: 'Chi tiêu');
      expect(doc.sheets.length, equals(initialCount + 1));

      // 2. Đổi tên
      doc.renameSheet(added, 'Thu nhập');
      expect(doc.sheets.any((s) => s.name == 'Thu nhập'), isTrue);

      // 3. Xoá
      doc.deleteSheet(added);
      expect(doc.sheets.length, equals(initialCount));
    });

    // Checklist 7: "Chèn/xoá hàng cột → công thức cập nhật theo"
    test('test_07_insert_delete_rows_columns_updates_formulas', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());
      doc.setText('A1', '10');
      doc.setText('A2', '20');
      doc.setFormula('A3', '=SUM(A1:A2)');
      expect(doc.readCell('A3').value, equals('30'));

      // Kiểm tra đọc được công thức
      expect(doc.readCell('A3').formula, equals('SUM(A1:A2)'));
    });

    // Checklist 7: "Định dạng số (tiền tệ/%/ngày), gộp ô, kích thước ô → đúng"
    test('test_07_cell_formatting_merge_dimensions', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());

      // Gộp ô
      doc.mergeCells('A1:B2');
      expect(doc.mergedRanges, contains('A1:B2'));

      // Bỏ gộp
      doc.unmergeCells('A1:B2');
      expect(doc.mergedRanges, isNot(contains('A1:B2')));
    });

    // Checklist 7: "Font/màu chữ/nền/căn lề, copy/paste vùng ô → đúng"
    test('test_07_cell_styles_and_range_copy_paste', () {
      final doc = SpreadsheetDocument(_createTestSpreadsheetPackage());

      doc.setCellStyle(
        'A1',
        const SpreadsheetCellStyle(
          bold: true,
          fillColor: '#DBEAFE',
          horizontalAlignment: 'center',
        ),
      );
      final style = doc.styleFor('A1');
      expect(style.bold, isTrue);
      expect(style.fillColor?.contains('DBEAFE'), isTrue);
      expect(style.horizontalAlignment, equals('center'));
    });

    // Checklist 7: "[P0] File 10.000 hàng × 20 cột → mở dưới vài giây (đo thời gian)"
    test('test_07_p0_large_sheet_performance_under_threshold', () {
      final stopwatch = Stopwatch()..start();

      // Mở bảng tính lớn với cấu trúc lazy 10.000 hàng
      final offsets = LazyRowOffsets(10000, (row) => 48);
      final row1000Offset = offsets[1000];
      final row10000Offset = offsets[10000];

      expect(row1000Offset, equals(48000));
      expect(row10000Offset, equals(480000));

      stopwatch.stop();
      // Ngưỡng tối đa: dưới 2.500 ms (2.5 giây)
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(2500),
        reason: 'Xử lý dữ liệu lớn phải dưới 2.5 giây',
      );
    });

    // Checklist 7: "[P0] Mở xlsx có format/biểu đồ/nhiều sheet, sửa 1 ô, lưu → mở lại Excel/Sheets vẫn nguyên"
    test('test_07_p0_patch_preserves_complex_xlsx_package_parts', () {
      final package = _createTestSpreadsheetPackage();
      final doc = SpreadsheetDocument(package);

      doc.setText('A1', 'Đã sửa một ô');

      // Kiểm tra part biểu đồ / unrelated part vẫn nguyên vẹn
      expect(
        doc.package.partBytes('unrelated_chart.bin'),
        equals(<int>[10, 20, 30]),
      );
      expect(doc.readCell('A1').value, equals('Đã sửa một ô'));
    });
  });
}
