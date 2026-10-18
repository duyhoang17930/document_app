part of 'spreadsheet_document.dart';

extension _SpreadsheetCalculation on SpreadsheetDocument {
  void _expandSharedFormulas() {
    for (final part
        in _package.partNames
            .where((p) => RegExp(r'^xl/worksheets/[^/]+\.xml$').hasMatch(p))
            .toList()) {
      final xml = _package.readXml(part);
      final shared = xml
          .findAllElements('c')
          .where((c) => _attribute(_child(c, 'f'), 't') == 'shared')
          .toList();
      if (shared.isEmpty) continue;
      final anchors = <String, (String, String)>{};
      for (final cell in shared) {
        final formula = _child(cell, 'f')!;
        if (formula.innerText.isNotEmpty) {
          anchors[_attribute(formula, 'si')!] = (
            _attribute(cell, 'r')!,
            formula.innerText,
          );
        }
      }
      for (final cell in shared) {
        final formula = _child(cell, 'f')!;
        final anchor = anchors[_attribute(formula, 'si')];
        if (anchor == null) {
          throw const FormatException('Shared formula anchor is missing');
        }
        final address = _attribute(cell, 'r')!;
        formula.innerText = _formulaEngine.translateReferences(
          anchor.$2,
          rowDelta:
              int.parse(_rowPart(address)) - int.parse(_rowPart(anchor.$1)),
          columnDelta:
              _columnNumber(_columnPart(address)) -
              _columnNumber(_columnPart(anchor.$1)),
        );
        formula.attributes.removeWhere(
          (a) => {'t', 'si', 'ref'}.contains(a.name.local),
        );
      }
      _package.replacePart(part, utf8.encode(xml.toXmlString()));
    }
  }

  void _invalidateDependencies() {
    _dependencyRevision = -1;
  }

  void _ensureDependencies() {
    if (identical(_dependencyPackage, _package) &&
        _dependencyRevision == _package.revision) {
      return;
    }
    _dependencies = {};
    _dependents.clear();
    _dependenciesComplete = true;
    for (final sheet in sheets) {
      for (final cell
          in _readXml(sheet.part).descendants.whereType<XmlElement>().where(
            (e) => e.name.local == 'c' && _child(e, 'f') != null,
          )) {
        final address = _attribute(cell, 'r');
        if (address != null) {
          _updateDependency(
            '${sheet.part}!$address',
            _child(cell, 'f')!.innerText,
            sheet.part,
          );
        }
      }
    }
    _dependencyPackage = _package;
    _dependencyRevision = _package.revision;
  }

  void _updateDependency(String key, String? formula, String part) {
    for (final old in _dependencies.remove(key) ?? <String>{}) {
      _dependents[old]?.remove(key);
    }
    if (formula == null) return;
    final references = <String>{};
    try {
      if (RegExp(
        r'\b(INDIRECT|OFFSET)\s*\(',
        caseSensitive: false,
      ).hasMatch(formula)) {
        _dependenciesComplete = false;
      }
      for (final reference in _formulaEngine.references(formula)) {
        final ends = reference.split(':');
        references.addAll(
          _resolvedRangeAddresses(
            ends.first,
            ends.last,
            part,
          ).map((cell) => '${cell.$1}!${cell.$2}'),
        );
      }
    } catch (_) {
      _dependenciesComplete = false;
    }
    _dependencies[key] = references;
    for (final source in references) {
      _dependents.putIfAbsent(source, () => {}).add(key);
    }
  }

  void _recalculateAffected(String changed) {
    final affected = <String>{};
    final queue = <String>[changed];
    final visited = <String>{};
    while (queue.isNotEmpty) {
      final key = queue.removeLast();
      if (!visited.add(key)) continue;
      if (_dependencies.containsKey(key)) affected.add(key);
      queue.addAll(_dependents[key] ?? const <String>{});
    }
    _recalculateKeys(
      _dependenciesComplete ? affected : _dependencies.keys.toSet(),
    );
  }

  void recalculate() {
    _invalidateDependencies();
    _ensureDependencies();
    _recalculateKeys(_dependencies.keys.toSet());
  }

  void _recalculateKeys(Set<String> keys) {
    lastRecalculatedCells = Set.unmodifiable(keys);
    final memo = <String, Object>{};
    for (final key in _dependencies.keys.where((key) => !keys.contains(key))) {
      final ref = _resolveReference(key, _sheetPart);
      final cached = _readCellInPart(ref.$1, ref.$2).value;
      if (cached != null) {
        final node = _cachedCell(ref.$1, ref.$2);
        memo[key] = _attribute(node, 't') == 'b'
            ? _child(node, 'v')?.innerText == '1'
            : cached;
      }
    }
    final updates = <String, Map<String, Object>>{};
    for (final key in keys) {
      final ref = _resolveReference(key, _sheetPart);
      updates.putIfAbsent(ref.$1, () => {})[ref.$2] = _evaluateCell(
        key,
        <String>{},
        null,
        memo,
      );
    }
    for (final entry in updates.entries) {
      _package.patchXml(entry.key, (document) {
        final cells = {
          for (final cell in document.descendants.whereType<XmlElement>().where(
            (e) => e.name.local == 'c',
          ))
            _attribute(cell, 'r'): cell,
        };
        for (final update in entry.value.entries) {
          final cell = cells[update.key];
          if (cell == null) continue;
          final value = update.value is bool
              ? (update.value == true ? '1' : '0')
              : _formatValue(update.value);
          final cached = _child(cell, 'v') ?? _append(cell, 'v');
          cached.innerText = value;
          _setAttribute(
            cell,
            't',
            update.value is bool
                ? 'b'
                : value.startsWith('#')
                ? 'e'
                : num.tryParse(value) == null
                ? 'str'
                : null,
          );
        }
      });
    }
    _dependencyPackage = _package;
    _dependencyRevision = _package.revision;
  }

  Map<String, Set<String>> formulaDependencies() {
    final graph = <String, Set<String>>{};
    for (final sheet in sheets) {
      final document = _package.readXml(sheet.part);
      for (final cell in document.descendants.whereType<XmlElement>().where(
        (element) => element.name.local == 'c' && _child(element, 'f') != null,
      )) {
        final address = _attribute(cell, 'r');
        final formula = _child(cell, 'f')?.innerText;
        if (address == null || formula == null) continue;
        final key = '${sheet.part}!${_normalizeAddress(address)}';
        final dependencies = <String>{};
        for (final reference in _formulaEngine.references(formula)) {
          final range = reference.split(':');
          final start = _resolveReference(range.first, sheet.part);
          final end = _resolveReference(
            range.length > 1 ? range[1] : range.first,
            start.$1,
          );
          for (final item in _rangeAddresses(start.$2, end.$2)) {
            dependencies.add('${start.$1}!$item');
          }
        }
        graph[key] = dependencies;
      }
    }
    return graph;
  }

  Map<String, String> formulaErrors() {
    final errors = <String, String>{};
    for (final entry in formulaDependencies().keys) {
      final value = _evaluateCell(entry, <String>{});
      if (value is String && value.startsWith('#')) errors[entry] = value;
    }
    return errors;
  }

  Object _evaluateCell(
    String address,
    Set<String> stack, [
    String? fallbackPart,
    Map<String, Object>? memo,
  ]) {
    final reference = _resolveReference(address, fallbackPart ?? _sheetPart);
    final key = '${reference.$1}!${reference.$2}';
    if (memo?.containsKey(key) ?? false) return memo![key]!;
    if (!stack.add(key)) return '#CIRCULAR!';
    final cell = _readCellInPart(reference.$1, reference.$2);
    final formula = cell.formula;
    if (formula == null) {
      stack.remove(key);
      if (_attribute(_cachedCell(reference.$1, reference.$2), 't') == 'b') {
        return cell.value == '1';
      }
      return cell.value ?? '';
    }
    final result = _formulaEngine.evaluate(
      formula,
      readCell: (value) => _evaluateCell(value, stack, reference.$1, memo),
      readRange: (start, end) => [
        for (final item in _resolvedRangeAddresses(start, end, reference.$1))
          _evaluateCell('${item.$1}!${item.$2}', stack, null, memo),
      ],
    );
    stack.remove(key);
    memo?[key] = result;
    return result;
  }

  (String, String) _resolveReference(String reference, String fallbackPart) {
    final bang = reference.lastIndexOf('!');
    final address = _normalizeAddress(
      bang < 0 ? reference : reference.substring(bang + 1),
    );
    if (bang < 0) return (fallbackPart, address);
    final explicitPart = reference.substring(0, bang);
    if (_package.partNames.contains(explicitPart)) {
      return (explicitPart, address);
    }
    final sheetName = _unquoteSheet(explicitPart);
    final part = sheets
        .where((sheet) => sheet.name.toLowerCase() == sheetName.toLowerCase())
        .map((sheet) => sheet.part)
        .firstOrNull;
    if (part == null) throw const SpreadsheetFormulaError('#REF!');
    return (part, address);
  }

  List<(String, String)> _resolvedRangeAddresses(
    String start,
    String end,
    String fallbackPart,
  ) {
    final first = _resolveReference(start, fallbackPart);
    final last = _resolveReference(end, first.$1);
    return [
      for (final address in _rangeAddresses(first.$2, last.$2))
        (first.$1, address),
    ];
  }
}
