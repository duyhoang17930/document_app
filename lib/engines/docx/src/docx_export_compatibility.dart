part of 'docx_export_xml.dart';

const _compatibilityNamespace =
    'http://schemas.openxmlformats.org/markup-compatibility/2006';

/// mc:Ignorable is a set of namespace prefixes, not an opaque string. The
/// mobile exporter adds supported extensions and can reorder/rename prefixes.
/// Require every original namespace to survive, while accepting added ones.
/// Unknown elements and all other extension attributes remain guarded.
bool _recordIgnorableNamespaces(
  XmlElement node,
  XmlAttribute attribute,
  void Function(String) record,
) {
  if (_attributeNamespace(attribute) != _compatibilityNamespace ||
      attribute.name.local != 'Ignorable') {
    return false;
  }
  final namespaces = <String>{};
  for (final prefix in attribute.value.split(RegExp(r'\s+'))) {
    if (prefix.isEmpty) continue;
    String? namespace;
    for (final scope in [node, ...node.ancestors.whereType<XmlElement>()]) {
      namespace = scope.getAttribute('xmlns:$prefix');
      if (namespace != null) break;
    }
    if (namespace == null || namespace.isEmpty) {
      throw PreservationFailure(
        code: 'compatibility-prefix-unbound',
        operation: 'protected-xml',
        originalStack: StackTrace.current,
      );
    }
    namespaces.add(namespace);
  }
  for (final namespace in namespaces) {
    record(
      'attribute:$_compatibilityNamespace|Ignorable=${jsonEncode(namespace)}',
    );
  }
  return true;
}
