import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';

import 'package:document_app/core/document_app_core.dart';

final class LocalDocumentLibrary {
  LocalDocumentLibrary._();

  static final instance = LocalDocumentLibrary._();

  final InMemoryFileRepository repository = InMemoryFileRepository();
  SandboxFileService? _fileService;

  Future<SandboxFileService?> initialize() async {
    if (_fileService != null) return _fileService;
    try {
      final directory = await getApplicationDocumentsDirectory();
      _fileService = SandboxFileService(
        root: Directory('${directory.path}${Platform.pathSeparator}documents'),
      );
    } on Object {
      // Widget tests and unsupported platforms may not expose path_provider.
      return null;
    }
    return _fileService;
  }

  SandboxFileService? get fileService => _fileService;
}

final class LocalDocumentFactory {
  const LocalDocumentFactory._();

  static Uint8List docx({String text = 'New document'}) {
    return _zip(<String, String>{
      'word/document.xml':
          '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:body><w:p><w:r><w:t>${_xmlEscape(text)}</w:t></w:r></w:p></w:body>'
          '</w:document>',
    });
  }

  static Uint8List xlsx() {
    return _zip(<String, String>{
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData><row r="1"><c r="A1" t="inlineStr"><is><t></t></is></c>'
          '<c r="B1" t="inlineStr"><is><t></t></is></c></row></sheetData></worksheet>',
    });
  }

  static Uint8List pptx({String text = 'New presentation'}) {
    return _zip(<String, String>{
      'ppt/slides/slide1.xml':
          '<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
          '<p:cSld><p:spTree><a:t>${_xmlEscape(text)}</a:t></p:spTree></p:cSld></p:sld>',
    });
  }

  static Uint8List _zip(Map<String, String> parts) {
    final archive = Archive();
    for (final entry in parts.entries) {
      archive.addFile(ArchiveFile.bytes(entry.key, utf8.encode(entry.value)));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _xmlEscape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
