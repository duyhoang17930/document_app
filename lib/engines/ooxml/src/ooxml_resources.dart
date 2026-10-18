import 'dart:convert';

import 'package:xml/xml.dart';

import 'ooxml_package.dart';

/// Package resources are shared by Word, spreadsheets and presentations.
class OoxmlResources {
  const OoxmlResources(this.package, this.owner);
  final OoxmlPackage package;
  final String owner;
  static const relationshipsNamespace =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  static const contentTypesNamespace =
      'http://schemas.openxmlformats.org/package/2006/content-types';

  String get relationshipsPath {
    final slash = owner.lastIndexOf('/');
    return '${owner.substring(0, slash + 1)}_rels/${owner.substring(slash + 1)}.rels';
  }

  XmlDocument get relationships => package.partNames.contains(relationshipsPath)
      ? package.readXml(relationshipsPath)
      : XmlDocument.parse('<Relationships xmlns="$relationshipsNamespace"/>');

  String? resolve(String id) {
    final rel = relationships.rootElement.childElements
        .where((node) => node.getAttribute('Id') == id)
        .firstOrNull;
    if (rel == null || rel.getAttribute('TargetMode') == 'External') {
      return null;
    }
    final target = rel.getAttribute('Target');
    if (target == null) return null;
    final uri = Uri.parse(owner).resolve(target);
    if (uri.hasScheme || uri.hasAuthority || uri.hasQuery || uri.hasFragment) {
      return null;
    }
    return uri.path.replaceFirst(RegExp(r'^/'), '');
  }

  String addRelationship({required String type, required String target}) {
    final document = relationships;
    final ids = document.rootElement.childElements
        .map((node) => node.getAttribute('Id'))
        .toSet();
    var number = 1;
    while (ids.contains('rId$number')) {
      number++;
    }
    final id = 'rId$number';
    document.rootElement.children.add(
      XmlElement(XmlName('Relationship', document.rootElement.name.prefix), [
        XmlAttribute(XmlName('Id'), id),
        XmlAttribute(XmlName('Type'), type),
        XmlAttribute(XmlName('Target'), target),
      ]),
    );
    package.setPart(relationshipsPath, utf8.encode(document.toXmlString()));
    return id;
  }

  void ensureContentType(String part, String contentType) {
    package.patchXml('[Content_Types].xml', (document) {
      final root = document.rootElement;
      final path = '/$part';
      final existing = root.childElements
          .where(
            (node) =>
                node.name.local == 'Override' &&
                node.getAttribute('PartName') == path,
          )
          .firstOrNull;
      if (existing != null) {
        if (existing.getAttribute('ContentType') != contentType) {
          throw StateError('Conflicting resource content type.');
        }
        return;
      }
      final extension = part.split('.').last;
      if (root.childElements.any(
        (node) =>
            node.name.local == 'Default' &&
            node.getAttribute('Extension') == extension &&
            node.getAttribute('ContentType') == contentType,
      )) {
        return;
      }
      root.children.add(
        XmlElement(XmlName('Override', root.name.prefix), [
          XmlAttribute(XmlName('PartName'), path),
          XmlAttribute(XmlName('ContentType'), contentType),
        ]),
      );
    });
  }

  String addResource({
    required List<int> bytes,
    required String extension,
    required String contentType,
    required String relationshipType,
  }) {
    if (!RegExp(r'^[a-z0-9]+$').hasMatch(extension)) {
      throw const FormatException('Invalid resource extension.');
    }
    final folder = owner.substring(0, owner.lastIndexOf('/') + 1);
    var number = 1;
    String path() => '${folder}media/document-app-$number.$extension';
    while (package.partNames.contains(path())) {
      number++;
    }
    final name = path();
    ensureContentType(name, contentType);
    package.addPart(name, bytes);
    return addRelationship(
      type: relationshipType,
      target: name.substring(folder.length),
    );
  }
}
