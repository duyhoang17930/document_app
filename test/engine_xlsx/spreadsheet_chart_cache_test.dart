import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:document_app/src/services/document_template_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('chart cache indices preserve missing categories and value gaps', () {
    final model = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    model.package.addPart(
      'xl/charts/chart1.xml',
      Uint8List.fromList(
        utf8.encode('''
<c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart">
  <c:chart><c:plotArea><c:barChart><c:grouping val="stacked"/><c:ser>
    <c:cat><c:strRef><c:strCache><c:ptCount val="3"/>
      <c:pt idx="0"><c:v>Jan</c:v></c:pt>
      <c:pt idx="2"><c:v>Mar</c:v></c:pt>
    </c:strCache></c:strRef></c:cat>
    <c:val><c:numRef><c:numCache><c:ptCount val="3"/>
      <c:pt idx="0"><c:v>4</c:v></c:pt>
      <c:pt idx="2"><c:v>8</c:v></c:pt>
    </c:numCache></c:numRef></c:val>
  </c:ser></c:barChart></c:plotArea></c:chart>
</c:chartSpace>'''),
      ),
    );

    final chart = model.chartForPart('xl/charts/chart1.xml')!;
    expect(chart.categories, ['Jan', '', 'Mar']);
    expect(chart.series.single.values[0], 4);
    expect(chart.series.single.values[1].isNaN, isTrue);
    expect(chart.series.single.values[2], 8);
    expect(chart.series.single.grouping, 'stacked');
  });

  test('stacked and percent-stacked columns share a category slot', () async {
    for (final grouping in ['stacked', 'percentStacked']) {
      final bytes = await renderSpreadsheetChartPng(
        SpreadsheetChart(
          kind: 'column',
          title: '',
          categories: const ['Jan'],
          series: [
            SpreadsheetChartSeries(
              name: 'First',
              values: [grouping == 'stacked' ? 4 : 25],
              color: 'FF0000',
              kind: 'column',
              grouping: grouping,
            ),
            SpreadsheetChartSeries(
              name: 'Second',
              values: [grouping == 'stacked' ? 6 : 75],
              color: '0000FF',
              kind: 'column',
              grouping: grouping,
            ),
          ],
        ),
        width: 320,
        height: 240,
      );
      final image = img.decodePng(bytes)!;
      final first = _colorBounds(image, red: true);
      final second = _colorBounds(image, red: false);
      expect(first, isNotNull, reason: '$grouping first series is drawn');
      expect(second, isNotNull, reason: '$grouping second series is drawn');
      expect(
        math.max(first!.left, second!.left),
        lessThan(math.min(first.right, second.right)),
        reason: '$grouping series should occupy the same stacked slot',
      );
    }
  });

  test(
    'sparse area chart does not shade across a missing cache point',
    () async {
      final bytes = await renderSpreadsheetChartPng(
        SpreadsheetChart(
          kind: 'area',
          title: '',
          categories: const ['Jan', 'Feb', 'Mar'],
          series: [
            SpreadsheetChartSeries(
              name: 'Area',
              values: [8, double.nan, 8],
              color: '0000FF',
              kind: 'area',
            ),
          ],
        ),
        width: 320,
        height: 240,
      );
      final image = img.decodePng(bytes)!;
      final gap = image.getPixel(177, 50);
      expect(gap.b - gap.r, lessThan(20));
    },
  );
}

({int left, int right})? _colorBounds(img.Image image, {required bool red}) {
  int? left, right;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final pixel = image.getPixel(x, y);
      final matches = red
          ? pixel.r > 220 && pixel.g < 40 && pixel.b < 40
          : pixel.b > 220 && pixel.r < 40 && pixel.g < 40;
      if (!matches) continue;
      left = left == null ? x : math.min(left, x);
      right = right == null ? x : math.max(right, x);
    }
  }
  return left == null || right == null ? null : (left: left, right: right);
}
