import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:document_app/core/document_app_core.dart';

final class LocalDocumentLibrary {
  LocalDocumentLibrary._();

  static final instance = LocalDocumentLibrary._();

  final InMemoryFileRepository repository = InMemoryFileRepository();
  SandboxFileService? _fileService;
  File? _metadataFile;
  bool _loaded = false;

  Future<SandboxFileService?> initialize() async {
    if (_loaded) return _fileService;
    try {
      final directory = await getApplicationDocumentsDirectory();
      final root = Directory(
        '${directory.path}${Platform.pathSeparator}documents',
      );
      _fileService = SandboxFileService(root: root);
      _metadataFile = File(
        '${root.path}${Platform.pathSeparator}.document-app-metadata.json',
      );
      await _loadMetadata();
      try {
        await _seedWelcomeFiles();
      } on Object {
        // A partially unavailable storage provider must not hide existing files.
      }
    } on Object {
      // Widget tests and unsupported platforms may not expose path_provider.
      return null;
    }
    _loaded = true;
    return _fileService;
  }

  SandboxFileService? get fileService => _fileService;

  Future<void> persistMetadata() async {
    final file = _metadataFile;
    if (file == null) return;
    final items = await repository.list();
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode([
        for (final item in items)
          {
            'id': item.id,
            'name': item.name,
            'type': item.type.name,
            'path': item.location is SandboxLocation
                ? (item.location as SandboxLocation).path
                : null,
            'sizeBytes': item.sizeBytes,
            'modifiedAt': item.modifiedAt.toIso8601String(),
            'lastOpenedAt': item.lastOpenedAt?.toIso8601String(),
            'isFavorite': item.isFavorite,
            'folderId': item.folderId,
          },
      ]),
      flush: true,
    );
  }

  Future<void> markOpened(FileItem item) async {
    await repository.save(item.copyWith(lastOpenedAt: DateTime.now()));
    await persistMetadata();
  }

  Future<void> _loadMetadata() async {
    final file = _metadataFile;
    if (file == null || !await file.exists()) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return;
      for (final raw in decoded.whereType<Map>()) {
        final path = raw['path'];
        final typeName = raw['type'];
        if (path is! String || typeName is! String) continue;
        final type = DocumentFileType.values.firstWhere(
          (value) => value.name == typeName,
          orElse: () => DocumentFileType.unknown,
        );
        final item = FileItem(
          id: raw['id'] as String? ?? path,
          name:
              raw['name'] as String? ?? path.split(Platform.pathSeparator).last,
          type: type,
          location: SandboxLocation(path),
          sizeBytes: raw['sizeBytes'] as int? ?? 0,
          modifiedAt:
              DateTime.tryParse(raw['modifiedAt'] as String? ?? '') ??
              DateTime.now(),
          lastOpenedAt: DateTime.tryParse(raw['lastOpenedAt'] as String? ?? ''),
          isFavorite: raw['isFavorite'] as bool? ?? false,
          folderId: raw['folderId'] as String?,
        );
        if (await File(path).exists()) await repository.save(item);
      }
    } on Object {
      // A corrupt metadata file must not block access to the user's files.
    }
  }

  Future<void> _seedWelcomeFiles() async {
    final service = _fileService;
    if (service == null || (await repository.list()).isNotEmpty) return;
    final welcome = <(String, List<int>)>[
      (
        'Welcome Word Document.docx',
        LocalDocumentFactory.docx(text: 'Welcome to DocumentApp'),
      ),
      ('Welcome Spreadsheet.xlsx', LocalDocumentFactory.xlsx()),
      (
        'Welcome Presentation.pptx',
        LocalDocumentFactory.pptx(text: 'Welcome to DocumentApp'),
      ),
      ('Welcome PDF Document.pdf', await _welcomePdf()),
    ];
    for (final entry in welcome) {
      final item = await service.importBytes(bytes: entry.$2, name: entry.$1);
      await repository.save(item);
    }
    await persistMetadata();
  }

  Future<Uint8List> _welcomePdf() async {
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Center(
          child: pw.Text(
            'Welcome to DocumentApp',
            style: pw.TextStyle(fontSize: 24),
          ),
        ),
      ),
    );
    return document.save();
  }
}

final class LocalDocumentFactory {
  const LocalDocumentFactory._();

  static Uint8List docx({String text = 'New document'}) {
    return _zip(<String, String>{
      '[Content_Types].xml':
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
          '</Types>',
      '_rels/.rels':
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
          '</Relationships>',
      'word/document.xml':
          '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
          '<w:body><w:p><w:r><w:t>${_xmlEscape(text)}</w:t></w:r></w:p></w:body>'
          '</w:document>',
    });
  }

  static Uint8List xlsx() {
    final rows = StringBuffer();
    for (var row = 1; row <= 20; row++) {
      rows.write('<row r="$row">');
      for (var column = 0; column < 6; column++) {
        final address = '${String.fromCharCode(65 + column)}$row';
        rows.write('<c r="$address" t="inlineStr"><is><t></t></is></c>');
      }
      rows.write('</row>');
    }
    return _zip(<String, String>{
      'xl/worksheets/sheet1.xml':
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
          '<sheetData>$rows</sheetData></worksheet>',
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
