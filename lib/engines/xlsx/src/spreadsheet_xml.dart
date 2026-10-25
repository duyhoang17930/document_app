part of 'spreadsheet_document.dart';

String _firstSheetPart(OoxmlPackage package) {
  const workbookPart = 'xl/workbook.xml';
  const relationshipsPart = 'xl/_rels/workbook.xml.rels';
  if (package.partNames.contains(workbookPart) &&
      package.partNames.contains(relationshipsPart)) {
    final workbook = package.readXml(workbookPart);
    final relationships = package.readXml(relationshipsPart);
    final targets = {
      for (final relationship in relationships.rootElement.childElements.where(
        (element) => element.name.local == 'Relationship',
      ))
        if (_attribute(relationship, 'Id') case final String id)
          if (_attribute(relationship, 'Target') case final String target)
            id: _relationshipTarget(target),
    };
    final sheets =
        _child(workbook.rootElement, 'sheets')?.childElements
            .where((element) => element.name.local == 'sheet')
            .toList() ??
        const <XmlElement>[];
    final visible = [
      for (final sheet in sheets)
        if (!{'hidden', 'veryHidden'}.contains(_attribute(sheet, 'state')))
          if (_attribute(sheet, 'id') case final String id)
            if (targets[id] case final String part) part,
    ];
    final activeTab = int.tryParse(
      _attribute(
            _child(_child(workbook.rootElement, 'bookViews'), 'workbookView'),
            'activeTab',
          ) ??
          '',
    );
    if (activeTab != null && activeTab >= 0 && activeTab < sheets.length) {
      final active = sheets[activeTab];
      final id = _attribute(active, 'id');
      final part = id == null ? null : targets[id];
      if (part != null && visible.contains(part)) return part;
    }
    if (visible.isNotEmpty) return visible.first;
  }
  return package.partNames
          .where(
            (name) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(name),
          )
          .toList()
          .cast<String>()
          .firstOrNull ??
      'xl/worksheets/sheet1.xml';
}

XmlElement? _findCell(XmlDocument document, String address) => document
    .descendants
    .whereType<XmlElement>()
    .where(
      (element) =>
          element.name.local == 'c' && _attribute(element, 'r') == address,
    )
    .firstOrNull;
XmlElement? _child(XmlElement? element, String localName) => element?.children
    .whereType<XmlElement>()
    .where((child) => child.name.local == localName)
    .firstOrNull;

XmlElement? _descendant(XmlElement? element, String localName) => element
    ?.descendants
    .whereType<XmlElement>()
    .where((child) => child.name.local == localName)
    .firstOrNull;
XmlElement _append(XmlElement parent, String name) {
  final child = XmlElement(XmlName(name));
  parent.children.add(child);
  return child;
}

XmlElement _ensureCell(XmlDocument document, String address) {
  final existing = _findCell(document, address);
  if (existing != null) return existing;
  final row =
      _findRow(document, int.parse(_rowPart(address))) ??
      _ensureRow(document, int.parse(_rowPart(address)));
  final cell = XmlElement(XmlName('c'), [XmlAttribute(XmlName('r'), address)]);
  row.children.add(cell);
  return cell;
}

XmlElement _ensureRow(XmlDocument document, int row) {
  final sheetData =
      _child(document.rootElement, 'sheetData') ??
      _append(document.rootElement, 'sheetData');
  final element = XmlElement(XmlName('row'), [
    XmlAttribute(XmlName('r'), '$row'),
  ]);
  sheetData.children.add(element);
  return element;
}

XmlElement? _findRow(XmlDocument document, int row) => document.descendants
    .whereType<XmlElement>()
    .where(
      (element) =>
          element.name.local == 'row' && _attribute(element, 'r') == '$row',
    )
    .firstOrNull;
XmlElement _insertBeforeSheetData(XmlElement root, String name) {
  final element = XmlElement(XmlName(name));
  final index = root.children.indexWhere(
    (node) => node is XmlElement && node.name.local == 'sheetData',
  );
  if (index < 0) {
    root.children.add(element);
  } else {
    root.children.insert(index, element);
  }
  return element;
}

void _removeChildren(XmlElement parent, Set<String> names) =>
    parent.children.removeWhere(
      (node) => node is XmlElement && names.contains(node.name.local),
    );
String? _attribute(XmlElement? element, String localName) => element?.attributes
    .where((attribute) => attribute.name.local == localName)
    .map((attribute) => attribute.value)
    .firstOrNull;
void _setAttribute(XmlElement element, String localName, String? value) {
  final attribute = element.attributes
      .where((item) => item.name.local == localName)
      .firstOrNull;
  if (value == null) {
    if (attribute != null) element.attributes.remove(attribute);
    return;
  }
  if (attribute != null) {
    attribute.value = value;
  } else {
    element.attributes.add(XmlAttribute(XmlName(localName), value));
  }
}

String _normalizeAddress(String address) =>
    address.replaceAll(r'$', '').toUpperCase();
String _normalizeRange(String range) {
  final parts = range.split(':');
  return parts.length == 2
      ? '${_normalizeAddress(parts[0])}:${_normalizeAddress(parts[1])}'
      : _normalizeAddress(range);
}

String _columnPart(String address) =>
    RegExp(r'^[A-Za-z]+').firstMatch(address)?.group(0) ?? 'A';
String _rowPart(String address) =>
    RegExp(r'[0-9]+$').firstMatch(address)?.group(0) ?? '1';
int _columnNumber(String column) {
  var result = 0;
  for (final char in column.replaceAll(r'$', '').toUpperCase().codeUnits) {
    result = result * 26 + char - 64;
  }
  return result - 1;
}

String _columnName(int number) {
  var value = number + 1;
  final output = StringBuffer();
  while (value > 0) {
    final remainder = (value - 1) % 26;
    output.writeCharCode(65 + remainder);
    value = (value - 1) ~/ 26;
  }
  return output.toString().split('').reversed.join();
}

List<String> _rangeAddresses(String start, String end) {
  final startColumn = _columnNumber(_columnPart(start));
  final endColumn = _columnNumber(_columnPart(end));
  final startRow = int.parse(_rowPart(start));
  final endRow = int.parse(_rowPart(end));
  return [
    for (var row = startRow; row <= endRow; row++)
      for (var column = startColumn; column <= endColumn; column++)
        '${_columnName(column)}$row',
  ];
}

String _shiftAddress(String address, int delta, bool row) => row
    ? '${_columnPart(address)}${int.parse(_rowPart(address)) + delta}'
    : '${_columnName(_columnNumber(_columnPart(address)) + delta)}${_rowPart(address)}';

String _shiftRangeReference(
  String range,
  int delta,
  int at, {
  required bool row,
}) {
  return const SpreadsheetFormulaEngine().translateReferences(
    range,
    rowDelta: row ? delta : 0,
    columnDelta: row ? 0 : delta,
    rowAt: row ? at : null,
    columnAt: row ? null : at,
  );
}

String _formatValue(Object value) =>
    value is double && value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();
String _fallbackName(String part) =>
    'Sheet ${RegExp(r'sheet(\d+)\.xml$').firstMatch(part)?.group(1) ?? '?'}';
String _relationshipTarget(String target) {
  final normalized = target.replaceAll('\\', '/');
  final parts = <String>[];
  if (!normalized.startsWith('/')) parts.add('xl');
  for (final part in normalized.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(part);
    }
  }
  return parts.join('/');
}

String _argb(String color) {
  final value = color.replaceAll('#', '').toUpperCase();
  return value.length == 6 ? 'FF$value' : value;
}

int _numberFormatId(String format) => switch (format.toLowerCase()) {
  'number' => 4,
  'currency' => 164,
  'percent' => 10,
  'date' => 14,
  _ => 0,
};
