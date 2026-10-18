part of 'presentation_document.dart';

XmlElement? _vChild(XmlElement? node, String name) =>
    node?.childElements.where((e) => e.name.local == name).firstOrNull;
XmlElement? _vDesc(XmlElement? node, String name) => node?.descendants
    .whereType<XmlElement>()
    .where((e) => e.name.local == name)
    .firstOrNull;
double _vNum(XmlElement? node, String key, [double fallback = 0]) =>
    double.tryParse(node?.getAttribute(key) ?? '') ?? fallback;

extension PresentationVisualReading on PresentationDocument {
  String? _relatedPart(String part, String kind) {
    final rels = _relationshipsPartName(part);
    if (!package.partNames.contains(rels)) return null;
    final rel = package
        .readXml(rels)
        .rootElement
        .childElements
        .where((e) => e.getAttribute('Type')?.endsWith('/$kind') ?? false)
        .firstOrNull;
    return rel == null
        ? null
        : _resolveRelationshipTarget(part, rel.getAttribute('Target')!);
  }

  PresentationChart? readChart(String part) {
    if (!package.partNames.contains(part)) return null;
    final root = package.readXml(part).rootElement;
    final plot = _vDesc(root, 'plotArea');
    final charts =
        plot?.childElements
            .where((e) => e.name.local.endsWith('Chart'))
            .toList() ??
        [];
    if (charts.length != 1) return null;
    final chart = charts.single;
    if (!{
      'barChart',
      'lineChart',
      'pieChart',
      'doughnutChart',
    }.contains(chart.name.local)) {
      return null;
    }
    final grouping = _vChild(chart, 'grouping')?.getAttribute('val');
    if (grouping == 'stacked' ||
        grouping == 'percentStacked' ||
        _vChild(chart, 'barDir')?.getAttribute('val') == 'bar') {
      return null;
    }
    if (chart.descendants.whereType<XmlElement>().any(
      (e) => e.name.local == 'smooth' && e.getAttribute('val') == '1',
    )) {
      return null;
    }
    final series = chart.childElements
        .where((e) => e.name.local == 'ser')
        .toList();
    if ({'pieChart', 'doughnutChart'}.contains(chart.name.local) &&
        series.length != 1) {
      return null;
    }
    List<String> values(XmlElement? node) {
      final points =
          node?.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'pt')
              .toList() ??
          [];
      points.sort(
        (a, b) => (int.tryParse(a.getAttribute('idx') ?? '') ?? 0).compareTo(
          int.tryParse(b.getAttribute('idx') ?? '') ?? 0,
        ),
      );
      if (points.isEmpty) return [];
      final count =
          int.tryParse(_vDesc(node, 'ptCount')?.getAttribute('val') ?? '') ??
          ((int.tryParse(points.last.getAttribute('idx') ?? '') ?? 0) + 1);
      if (count < 0 || count > 100000) {
        throw const FormatException('Chart cache is too large.');
      }
      final result = List.filled(count, '');
      for (final point in points) {
        final index = int.tryParse(point.getAttribute('idx') ?? '');
        if (index != null && index >= 0 && index < count) {
          result[index] = _vChild(point, 'v')?.innerText ?? '';
        }
      }
      return result;
    }

    return PresentationChart(
      chart.name.local,
      series.isEmpty
          ? []
          : values(
              _vChild(series.first, 'cat') ?? _vChild(series.first, 'xVal'),
            ),
      [
        for (final s in series)
          values(
            _vChild(s, 'val') ?? _vChild(s, 'yVal'),
          ).map((v) => double.tryParse(v) ?? double.nan).toList(),
      ],
      [for (final s in series) _vDesc(_vChild(s, 'tx'), 'v')?.innerText ?? ''],
    );
  }

  List<(XmlElement, String, bool)> _flattenVisualNodes(String part) {
    final layout = _relatedPart(part, 'slideLayout');
    final master = layout == null ? null : _relatedPart(layout, 'slideMaster');
    final sources = [
      if (master != null) master,
      if (layout != null) layout,
      part,
    ];
    final roots = {
      for (final source in sources) source: package.readXml(source).rootElement,
    };
    final result = <(XmlElement, String, bool)>[];
    var generated = 0;
    XmlElement shape(
      XmlElement text,
      double x,
      double y,
      double w,
      double h, {
      String? fill,
      String? border,
    }) {
      final sp = XmlDocument.parse(
        '<sp><nvSpPr><cNvPr id="generated-${generated++}"/></nvSpPr><spPr><xfrm><off x="$x" y="$y"/><ext cx="$w" cy="$h"/></xfrm><prstGeom prst="rect"/></spPr><txBody/></sp>',
      ).rootElement.copy();
      final properties = _vChild(sp, 'spPr')!;
      if (fill != null) {
        properties.children.add(
          XmlDocument.parse(
            '<solidFill><srgbClr val="$fill"/></solidFill>',
          ).rootElement.copy(),
        );
      }
      if (border != null) {
        properties.children.add(
          XmlDocument.parse(
            '<ln w="12700"><solidFill><srgbClr val="$border"/></solidFill></ln>',
          ).rootElement.copy(),
        );
      }
      _vChild(
        sp,
        'txBody',
      )!.children.addAll(text.childElements.map((p) => p.copy()));
      return sp;
    }

    void walk(
      XmlElement tree,
      String source,
      double sx,
      double sy,
      double tx,
      double ty,
      bool nested,
    ) {
      for (final raw in tree.childElements) {
        if (raw.name.local == 'grpSp') {
          final xf = _vChild(_vChild(raw, 'grpSpPr'), 'xfrm');
          final off = _vChild(xf, 'off'),
              ext = _vChild(xf, 'ext'),
              childOff = _vChild(xf, 'chOff'),
              childExt = _vChild(xf, 'chExt');
          final gx =
              _vNum(ext, 'cx', 1) /
              _vNum(childExt, 'cx', 1).clamp(1, double.infinity);
          final gy =
              _vNum(ext, 'cy', 1) /
              _vNum(childExt, 'cy', 1).clamp(1, double.infinity);
          walk(
            raw,
            source,
            sx * gx,
            sy * gy,
            tx + sx * (_vNum(off, 'x') - _vNum(childOff, 'x') * gx),
            ty + sy * (_vNum(off, 'y') - _vNum(childOff, 'y') * gy),
            true,
          );
          continue;
        }
        if (!{'sp', 'pic', 'cxnSp', 'graphicFrame'}.contains(raw.name.local)) {
          continue;
        }
        final ph = _vDesc(raw, 'ph');
        if (source != part && ph != null) continue;
        final object = raw.copy();
        var transform = _vDesc(object, 'xfrm');
        if (transform == null && ph != null) {
          for (final ancestor in [
            if (layout != null) layout,
            if (master != null) master,
          ]) {
            final matching = roots[ancestor]!.descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == 'sp')
                .where((e) {
                  final other = _vDesc(e, 'ph');
                  return other != null &&
                      (other.getAttribute('idx') ?? '0') ==
                          (ph.getAttribute('idx') ?? '0') &&
                      (other.getAttribute('type') ?? 'body') ==
                          (ph.getAttribute('type') ?? 'body');
                })
                .firstOrNull;
            final inherited = _vDesc(matching, 'xfrm');
            if (inherited != null) {
              final properties =
                  _vChild(object, 'spPr') ?? XmlElement(XmlName('spPr'));
              if (properties.parent == null) object.children.add(properties);
              transform = inherited.copy();
              properties.children.insert(0, transform);
              break;
            }
          }
        }
        transform ??= _vDesc(object, 'xfrm');
        final off = _vChild(transform, 'off'), ext = _vChild(transform, 'ext');
        final x = tx + sx * _vNum(off, 'x'), y = ty + sy * _vNum(off, 'y');
        final w = sx * _vNum(ext, 'cx', slideSize.width * 12700),
            h = sy * _vNum(ext, 'cy', slideSize.height * 12700);
        if (raw.name.local == 'graphicFrame') {
          final table = _vDesc(raw, 'tbl');
          if (table != null) {
            final widths = _vChild(
              table,
              'tblGrid',
            )!.childElements.map((c) => _vNum(c, 'w', 1)).toList();
            final rows = table.childElements
                .where((e) => e.name.local == 'tr')
                .toList();
            final totalW = widths
                .fold<double>(0, (a, b) => a + b)
                .clamp(1, double.infinity);
            final totalH = rows
                .fold<double>(0, (a, b) => a + _vNum(b, 'h', 1))
                .clamp(1, double.infinity);
            var cy = y;
            for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
              final row = rows[rowIndex];
              final rh = h * _vNum(row, 'h', 1) / totalH;
              var cx = x, column = 0;
              for (final cell in row.childElements.where(
                (e) => e.name.local == 'tc',
              )) {
                if (column >= widths.length) break;
                final cw = w * widths[column] / totalW;
                if (cell.getAttribute('hMerge') != '1' &&
                    cell.getAttribute('vMerge') != '1') {
                  final span =
                      int.tryParse(cell.getAttribute('gridSpan') ?? '') ?? 1;
                  final cellWidth =
                      widths
                          .skip(column)
                          .take(span)
                          .fold<double>(0, (a, b) => a + b) *
                      w /
                      totalW;
                  final fill = _vDesc(
                    _vChild(_vChild(cell, 'tcPr'), 'solidFill'),
                    'srgbClr',
                  )?.getAttribute('val');
                  result.add((
                    shape(
                      _vChild(cell, 'txBody') ?? XmlElement(XmlName('txBody')),
                      cx,
                      cy,
                      cellWidth,
                      rows
                              .skip(rowIndex)
                              .take(
                                int.tryParse(
                                      cell.getAttribute('rowSpan') ?? '',
                                    ) ??
                                    1,
                              )
                              .fold<double>(
                                0,
                                (sum, row) => sum + _vNum(row, 'h', 1),
                              ) *
                          h /
                          totalH,
                      fill: fill,
                      border: '808080',
                    ),
                    source,
                    false,
                  ));
                }
                cx += cw;
                column++;
              }
              cy += rh;
            }
            continue;
          }
          if (_vDesc(raw, 'chart') != null) {
            if (off != null) {
              off.setAttribute('x', '$x');
              off.setAttribute('y', '$y');
            }
            if (ext != null) {
              ext.setAttribute('cx', '$w');
              ext.setAttribute('cy', '$h');
            }
            result.add((object, source, false));
            continue;
          }
          // SmartArt packages commonly contain a pre-laid-out DrawingML fallback.
          final diagram = _vDesc(raw, 'relIds');
          if (diagram != null) {
            final dmId = diagram.attributes
                .where((a) => a.name.local == 'dm')
                .firstOrNull
                ?.value;
            final relsName = _relationshipsPartName(source);
            final dmRelation = package.partNames.contains(relsName)
                ? package
                      .readXml(relsName)
                      .rootElement
                      .childElements
                      .where((r) => r.getAttribute('Id') == dmId)
                      .firstOrNull
                : null;
            final dataPart = dmRelation == null
                ? null
                : _resolveRelationshipTarget(
                    source,
                    dmRelation.getAttribute('Target')!,
                  );
            final drawing =
                (dataPart == null
                    ? null
                    : _relatedPart(dataPart, 'diagramDrawing')) ??
                _relatedPart(source, 'diagramDrawing');
            if (drawing != null && package.partNames.contains(drawing)) {
              final drawingTree = _vDesc(
                package.readXml(drawing).rootElement,
                'spTree',
              );
              if (drawingTree != null) {
                final group = _vChild(_vChild(drawingTree, 'grpSpPr'), 'xfrm');
                final groupExt = _vChild(group, 'ext');
                walk(
                  drawingTree,
                  drawing,
                  w / _vNum(groupExt, 'cx', w).clamp(1, double.infinity),
                  h / _vNum(groupExt, 'cy', h).clamp(1, double.infinity),
                  x,
                  y,
                  true,
                );
                continue;
              }
            }
          }
          final notice = XmlElement(XmlName('txBody'), [], [
            XmlElement(XmlName('p'), [], [
              XmlElement(XmlName('r'), [], [
                XmlElement(XmlName('t'), [], [
                  XmlText(
                    'This diagram requires its original presentation viewer.',
                  ),
                ]),
              ]),
            ]),
          ]);
          final fallback = shape(notice, x, y, w, h, border: '808080')
            ..setAttribute('unsupported', '1');
          result.add((fallback, source, false));
          continue;
        }
        if (off != null) {
          off.setAttribute('x', '$x');
          off.setAttribute('y', '$y');
        }
        if (ext != null) {
          ext.setAttribute('cx', '$w');
          ext.setAttribute('cy', '$h');
        }
        result.add((object, source, source == part && !nested));
      }
    }

    for (final source in sources) {
      if (source != part &&
          {'0', 'false'}.contains(roots[part]?.getAttribute('showMasterSp'))) {
        continue;
      }
      if (source == master &&
          {
            '0',
            'false',
          }.contains(roots[layout]?.getAttribute('showMasterSp'))) {
        continue;
      }
      final tree = _vDesc(roots[source], 'spTree');
      if (tree != null) walk(tree, source, 1, 1, 0, 0, false);
    }
    return result;
  }
}
