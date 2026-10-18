import 'package:xml/xml.dart';

/// Retain inherited namespace bindings while a subtree is detached or moved.
XmlElement copyWithNamespaces(XmlElement element) {
  final copy = element.copy();
  for (final ancestor in element.ancestors.whereType<XmlElement>()) {
    for (final attribute in ancestor.attributes) {
      if ((attribute.name.prefix == 'xmlns' ||
              attribute.name.qualified == 'xmlns') &&
          copy.getAttribute(attribute.name.qualified) == null) {
        copy.attributes.add(attribute.copy());
      }
    }
  }
  return copy;
}
