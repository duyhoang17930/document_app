import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:document_app/core/document_app_core.dart';
import '../l10n/app_localizations.dart';
import '../services/local_document_library.dart';
import '../services/zip_archive_service.dart';
import 'file_type_artwork.dart';

class ZipArchivePage extends StatefulWidget {
  const ZipArchivePage({required this.item, this.fileService, super.key});
  final FileItem item;
  final SandboxFileService? fileService;
  @override
  State<ZipArchivePage> createState() => _ZipArchivePageState();
}

class _ZipArchivePageState extends State<ZipArchivePage> {
  final _service = ZipArchiveService();
  late final Future<List<ArchiveFile>> _entries = _load();
  SandboxFileService? _files;
  bool _opening = false;
  final Map<ArchiveFile, FileItem> _extracted = {};

  Future<List<ArchiveFile>> _load() async {
    _files =
        widget.fileService ??
        await LocalDocumentLibrary.instance.initializeForDisplay();
    if (_files == null) throw const PermissionFailure();
    return _service.read(await _files!.read(widget.item));
  }

  Future<void> _open(ArchiveFile entry) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final item = _extracted[entry] ?? await _service.extract(entry, _files!);
      if (widget.fileService == null) {
        await LocalDocumentLibrary.instance.repository.save(item);
      }
      _extracted[entry] = item;
      if (mounted) await context.push('/editor', extra: item);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).actionFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.item.name)),
      body: FutureBuilder<List<ArchiveFile>>(
        future: _entries,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text(l.actionFailed));
          final entries = snapshot.data;
          if (entries == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (entries.isEmpty) return Center(child: Text(l.zipArchiveEmpty));
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.zipArchiveOpenHint),
              ),
              if (_opening) const LinearProgressIndicator(),
              Expanded(
                child: ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final type = DocumentFileType.fromFileName(entry.name);
                    final supported = type != DocumentFileType.unknown;
                    return ListTile(
                      leading: SizedBox(
                        width: 35,
                        height: 46,
                        child: FileTypeArtwork(type: type),
                      ),
                      title: Text(entry.name),
                      subtitle: Text(
                        '${(entry.size / 1024).toStringAsFixed(1)} KB${supported ? '' : ' · ${l.unsupportedMessage}'}',
                      ),
                      trailing: supported
                          ? const Icon(Icons.chevron_right)
                          : null,
                      onTap: supported && !_opening ? () => _open(entry) : null,
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
