part of 'presentation_document.dart';

XmlElement? _vChild(XmlElement? node, String name) =>
    node?.childElements.where((e) => e.name.local == name).firstOrNull;
XmlElement? _vDesc(XmlElement? node, String name) => node?.descendants
    .whereType<XmlElement>()
    .where((e) => e.name.local == name)
    .firstOrNull;
double _vNum(XmlElement? node, String key, [double fallback = 0]) =>
    double.tryParse(node?.getAttribute(key) ?? '') ?? fallback;

double _lineWidth(XmlElement? line) =>
    line == null || _vChild(line, 'noFill') != null
    ? 0
    : _vNum(line, 'w', 12700);

Iterable<XmlElement> _visualShapes(XmlElement? tree) sync* {
  if (tree == null) return;
  for (final element in tree.childElements) {
    if (element.name.local == 'grpSp') {
      yield* _visualShapes(element);
    } else if ({
      'sp',
      'pic',
      'cxnSp',
      'graphicFrame',
    }.contains(element.name.local)) {
      yield element;
    }
  }
}

String? _placeholderKey(XmlElement object) {
  final nonVisual = object.childElements
      .where(
        (e) => {
          'nvSpPr',
          'nvPicPr',
          'nvCxnSpPr',
          'nvGraphicFramePr',
        }.contains(e.name.local),
      )
      .firstOrNull;
  final placeholder = _vChild(_vChild(nonVisual, 'nvPr'), 'ph');
  if (placeholder == null) return null;
  return '${placeholder.getAttribute('type') ?? 'body'}:'
      '${placeholder.getAttribute('idx') ?? '0'}';
}

// Numeric commands are prepared in the opening isolate. The UI creates a Path
// without splitting or reparsing a large string of curve coordinates.
Float64List? _normalizedCustomPath(XmlElement? geometry) {
  if (geometry == null) return null;
  final output = <double>[];
  for (final path
      in _vChild(geometry, 'pathLst')?.childElements ?? const <XmlElement>[]) {
    final width = _vNum(path, 'w', 1).abs().clamp(1, double.infinity);
    final height = _vNum(path, 'h', 1).abs().clamp(1, double.infinity);
    for (final command in path.childElements) {
      final points = command.childElements
          .where((e) => e.name.local == 'pt')
          .toList();
      final (opcode, count) = switch (command.name.local) {
        'moveTo' => (0, 1),
        'lnTo' => (1, 1),
        'cubicBezTo' => (2, 3),
        'quadBezTo' => (3, 2),
        'close' => (4, 0),
        _ => (-1, 0),
      };
      if (opcode < 0 || points.length != count) continue;
      output.add(opcode.toDouble());
      for (final point in points) {
        output.add(_vNum(point, 'x') / width);
        output.add(_vNum(point, 'y') / height);
      }
    }
  }
  return output.isEmpty ? null : Float64List.fromList(output);
}

String? _transformColor(String? rgb, XmlElement color) {
  final value = rgb == null ? null : int.tryParse(rgb, radix: 16);
  if (value == null) return rgb;
  var r = ((value >> 16) & 255) / 255.0;
  var g = ((value >> 8) & 255) / 255.0;
  var b = (value & 255) / 255.0;
  for (final modifier in color.childElements) {
    final factor = _vNum(modifier, 'val') / 100000;
    switch (modifier.name.local) {
      case 'lumMod':
      case 'lumOff':
        final maximum = [r, g, b].reduce((a, b) => a > b ? a : b);
        final minimum = [r, g, b].reduce((a, b) => a < b ? a : b);
        final delta = maximum - minimum;
        final lightness = (maximum + minimum) / 2;
        final saturation = delta == 0
            ? 0.0
            : delta / (1 - (2 * lightness - 1).abs());
        final hue = delta == 0
            ? 0.0
            : maximum == r
            ? ((g - b) / delta) % 6
            : maximum == g
            ? (b - r) / delta + 2
            : (r - g) / delta + 4;
        final adjusted =
            (modifier.name.local == 'lumMod'
                    ? lightness * factor
                    : lightness + factor)
                .clamp(0.0, 1.0);
        final chroma = (1 - (2 * adjusted - 1).abs()) * saturation;
        final x = chroma * (1 - ((hue % 2) - 1).abs());
        final m = adjusted - chroma / 2;
        final channels = switch (hue.floor()) {
          0 => (chroma, x, 0.0),
          1 => (x, chroma, 0.0),
          2 => (0.0, chroma, x),
          3 => (0.0, x, chroma),
          4 => (x, 0.0, chroma),
          _ => (chroma, 0.0, x),
        };
        r = channels.$1 + m;
        g = channels.$2 + m;
        b = channels.$3 + m;
      case 'shade':
        r *= factor;
        g *= factor;
        b *= factor;
      case 'tint':
        r += (1 - r) * factor;
        g += (1 - g) * factor;
        b += (1 - b) * factor;
    }
  }
  return [r, g, b]
      .map(
        (c) =>
            (c.clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0'),
      )
      .join()
      .toUpperCase();
}

String? _themeColor(
  PresentationDocument document,
  XmlElement? holder,
  String sourcePart,
) {
  final color = holder?.descendants
      .whereType<XmlElement>()
      .where(
        (element) =>
            element.name.local == 'srgbClr' ||
            element.name.local == 'sysClr' ||
            element.name.local == 'schemeClr',
      )
      .firstOrNull;
  if (color == null) return null;
  final kind = color.name.local;
  if (kind == 'srgbClr') {
    return _transformColor(color.getAttribute('val'), color);
  }
  if (kind == 'sysClr') {
    return _transformColor(
      color.getAttribute('lastClr') ?? color.getAttribute('val'),
      color,
    );
  }

  final layout = sourcePart.contains('/slideLayouts/')
      ? sourcePart
      : document._relatedPart(sourcePart, 'slideLayout');
  final master = sourcePart.contains('/slideMasters/')
      ? sourcePart
      : layout == null
      ? null
      : document._relatedPart(layout, 'slideMaster');
  final theme = master == null ? null : document._relatedPart(master, 'theme');
  if (theme == null || !document.package.partNames.contains(theme)) return null;
  final schemeName = switch (color.getAttribute('val')) {
    'bg1' => 'lt1',
    'tx1' => 'dk1',
    'bg2' => 'lt2',
    'tx2' => 'dk2',
    final name => name,
  };
  final cacheKey = '$theme:$schemeName';
  final cached = document._themeColorCache[cacheKey];
  if (cached != null) return _transformColor(cached, color);
  final scheme = _vDesc(document._visualXml(theme).rootElement, 'clrScheme');
  final entry = scheme?.childElements
      .where((element) => element.name.local == schemeName)
      .firstOrNull;
  final value = entry?.descendants
      .whereType<XmlElement>()
      .where(
        (element) =>
            element.name.local == 'srgbClr' || element.name.local == 'sysClr',
      )
      .firstOrNull;
  final resolved = value?.name.local == 'sysClr'
      ? value?.getAttribute('lastClr') ?? value?.getAttribute('val')
      : value?.getAttribute('val');
  if (resolved != null) document._themeColorCache[cacheKey] = resolved;
  return _transformColor(resolved, color);
}

double _colorOpacity(XmlElement? holder) {
  final color =
      _vDesc(holder, 'srgbClr') ??
      _vDesc(holder, 'sysClr') ??
      _vDesc(holder, 'schemeClr');
  if (color == null) return 1;
  var opacity = 1.0;
  for (final modifier in color.childElements) {
    final value = _vNum(modifier, 'val') / 100000;
    switch (modifier.name.local) {
      case 'alpha':
        opacity = value;
      case 'alphaMod':
        opacity *= value;
      case 'alphaOff':
        opacity += value;
    }
  }
  return opacity.clamp(0.0, 1.0);
}

String _drawingText(XmlElement? body) =>
    body?.childElements
        .where((element) => element.name.local == 'p')
        .map((paragraph) {
          final text = StringBuffer();
          for (final element in paragraph.descendants.whereType<XmlElement>()) {
            if (element.name.local == 't') {
              text.write(element.innerText);
            } else if (element.name.local == 'br') {
              text.write('\n');
            }
          }
          return text.toString();
        })
        .join('\n') ??
    '';

XmlElement? _matchingPlaceholder(
  PresentationDocument document,
  String part,
  XmlElement object,
) {
  final key = _placeholderKey(object);
  if (key == null) return null;
  final layout = document._relatedPart(part, 'slideLayout');
  final master = layout == null
      ? null
      : document._relatedPart(layout, 'slideMaster');
  for (final source in [
    if (layout != null) layout,
    if (master != null) master,
  ]) {
    if (!document.package.partNames.contains(source)) continue;
    final match = document._placeholderDefinitions(source)[key];
    if (match != null) return match;
  }
  return null;
}

extension PresentationVisualReading on PresentationDocument {
  Map<String, String> _relationshipTargets(String part) =>
      _relationshipTargetCache.putIfAbsent(part, () {
        final relationships = _relationshipsPartName(part);
        if (!package.partNames.contains(relationships)) return const {};
        return {
          for (final relation in _visualXml(
            relationships,
          ).rootElement.childElements)
            if (relation.getAttribute('TargetMode') != 'External' &&
                relation.getAttribute('Id') != null &&
                relation.getAttribute('Target') != null)
              relation.getAttribute('Id')!: _resolveRelationshipTarget(
                part,
                relation.getAttribute('Target')!,
              ),
        };
      });

  String? _relatedPart(String part, String kind) {
    final cached = _relatedPartCache.putIfAbsent(part, () => {});
    if (cached.containsKey(kind)) return cached[kind];
    final relationships = _relationshipsPartName(part);
    if (!package.partNames.contains(relationships)) {
      cached[kind] = null;
      return null;
    }
    final rel = _visualXml(relationships).rootElement.childElements
        .where((e) => e.getAttribute('Type')?.endsWith('/$kind') ?? false)
        .firstOrNull;
    final target = rel == null
        ? null
        : _resolveRelationshipTarget(part, rel.getAttribute('Target')!);
    cached[kind] = target;
    return target;
  }

  PresentationChart? readChart(String part) {
    if (!package.partNames.contains(part)) return null;
    final root = _visualXml(part).rootElement;
    final plot = _vDesc(root, 'plotArea');
    final charts =
        plot?.childElements
            .where((e) => e.name.local.endsWith('Chart'))
            .toList() ??
        [];
    if (charts.length != 1) return null;
    final chart = charts.first;
    const supportedChartTypes = {
      'barChart',
      'lineChart',
      'pieChart',
      'doughnutChart',
    };
    if (!supportedChartTypes.contains(chart.name.local)) return null;
    final grouping = _vChild(chart, 'grouping')?.getAttribute('val');
    if (chart.name.local == 'barChart' &&
        grouping != null &&
        grouping != 'clustered') {
      return null;
    }
    if (chart.name.local == 'lineChart' &&
        grouping != null &&
        grouping != 'standard') {
      return null;
    }
    if (chart.name.local == 'barChart' &&
        _vChild(chart, 'barDir')?.getAttribute('val') == 'bar') {
      return null;
    }
    final series = chart.childElements.where((e) => e.name.local == 'ser');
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
      for (final source in sources) source: _visualXml(source).rootElement,
    };
    final inheritedPlaceholders = <String, XmlElement>{};
    for (final ancestor in [
      if (layout != null) layout,
      if (master != null) master,
    ]) {
      final tree = _vDesc(roots[ancestor], 'spTree');
      for (final element in _visualShapes(tree)) {
        if (!{
          'sp',
          'pic',
          'cxnSp',
          'graphicFrame',
        }.contains(element.name.local)) {
          continue;
        }
        final key = _placeholderKey(element);
        if (key != null) inheritedPlaceholders.putIfAbsent(key, () => element);
      }
    }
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
        final placeholderKey = _placeholderKey(raw);
        if (source != part && placeholderKey != null) continue;
        final visualRaw = raw;
        final visualSource = source;
        final hasPlaceholder = placeholderKey != null;
        // Only transformed group children or inherited placements need a copy.
        // Decorative paths can contain hundreds of thousands of XML nodes.
        final object =
            nested || (hasPlaceholder && _vDesc(visualRaw, 'xfrm') == null)
            ? visualRaw.copy()
            : visualRaw;
        var transform = _vDesc(object, 'xfrm');
        if (transform == null && hasPlaceholder) {
          final inherited = inheritedPlaceholders[_placeholderKey(visualRaw)];
          final inheritedTransform = _vDesc(inherited, 'xfrm');
          if (inheritedTransform != null) {
            final properties =
                _vChild(object, 'spPr') ?? XmlElement(XmlName('spPr'));
            if (properties.parent == null) object.children.add(properties);
            transform = inheritedTransform.copy();
            properties.children.insert(0, transform);
          }
        }
        transform ??= _vDesc(object, 'xfrm');
        final off = _vChild(transform, 'off'), ext = _vChild(transform, 'ext');
        final x = tx + sx * _vNum(off, 'x'), y = ty + sy * _vNum(off, 'y');
        final w = sx * _vNum(ext, 'cx', slideSize.width * 12700),
            h = sy * _vNum(ext, 'cy', slideSize.height * 12700);
        if (visualRaw.name.local == 'graphicFrame') {
          final table = _vDesc(visualRaw, 'tbl');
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
                    visualSource,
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
          if (_vDesc(visualRaw, 'chart') != null) {
            if (nested && off != null) {
              off.setAttribute('x', '$x');
              off.setAttribute('y', '$y');
            }
            if (nested && ext != null) {
              ext.setAttribute('cx', '$w');
              ext.setAttribute('cy', '$h');
            }
            result.add((object, visualSource, false));
            continue;
          }
          // SmartArt packages commonly contain a pre-laid-out DrawingML fallback.
          final diagram = _vDesc(visualRaw, 'relIds');
          if (diagram != null) {
            final dmId = diagram.attributes
                .where((a) => a.name.local == 'dm')
                .firstOrNull
                ?.value;
            final relsName = _relationshipsPartName(visualSource);
            final dmRelation = package.partNames.contains(relsName)
                ? _visualXml(relsName).rootElement.childElements
                      .where((r) => r.getAttribute('Id') == dmId)
                      .firstOrNull
                : null;
            final dataPart = dmRelation == null
                ? null
                : _resolveRelationshipTarget(
                    visualSource,
                    dmRelation.getAttribute('Target')!,
                  );
            final drawing =
                (dataPart == null
                    ? null
                    : _relatedPart(dataPart, 'diagramDrawing')) ??
                _relatedPart(visualSource, 'diagramDrawing');
            if (drawing != null && package.partNames.contains(drawing)) {
              final drawingTree = _vDesc(
                _visualXml(drawing).rootElement,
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
          result.add((fallback, visualSource, false));
          continue;
        }
        if (nested && off != null) {
          off.setAttribute('x', '$x');
          off.setAttribute('y', '$y');
        }
        if (nested && ext != null) {
          ext.setAttribute('cx', '$w');
          ext.setAttribute('cy', '$h');
        }
        result.add((object, visualSource, visualSource == part && !nested));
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
