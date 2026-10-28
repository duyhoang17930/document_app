import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../l10n/app_localizations.dart';
import '../services/cloud_documents.dart';
import '../services/local_document_library.dart';

class CloudFilesPage extends StatefulWidget {
  const CloudFilesPage({required this.provider, super.key});
  final CloudProvider provider;
  @override
  State<CloudFilesPage> createState() => _CloudFilesPageState();
}

class _CloudFilesPageState extends State<CloudFilesPage> {
  late final CloudDocuments cloud = CloudDocuments(widget.provider);
  final List<(String, String)> folders = [('', 'Files')];
  final List<CloudFile> files = [];
  String? cursor, error;
  bool busy = false, connected = false;
  Future<void> _load({bool more = false}) async {
    if (!mounted || busy) return;
    setState(() {
      busy = true;
      error = null;
      if (!more) {
        files.clear();
        cursor = null;
      }
    });
    try {
      if (!connected) {
        await cloud.connect();
        connected = true;
      }
      final result = await cloud.list(
        folder: folders.last.$1,
        cursor: more ? cursor : null,
      );
      if (mounted) {
        setState(() {
          if (!more) files.clear();
          files.addAll(result.files);
          cursor = result.cursor;
        });
      }
    } on CloudCancelled {
      /* Closing sign-in leaves local documents untouched. */
    } catch (_) {
      if (mounted) {
        setState(() => error = AppLocalizations.of(context).actionFailed);
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _import(CloudFile file) async {
    if (file.folder) {
      folders.add((file.id, file.name));
      await _load();
      return;
    }
    setState(() => busy = true);
    try {
      final data = await cloud.download(file);
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw StateError('Local storage unavailable.');
      final saved = await service.importBytes(bytes: data.$2, name: data.$1);
      await library.repository.save(saved);
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionSucceeded,
          kind: AppAnnouncementKind.success,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = AppLocalizations.of(context).actionFailed);
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _upload() async {
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      final result = await FilePicker.pickFiles(withData: true);
      if (result == null) return;
      final file = result.files.single;
      if (file.bytes == null) throw StateError('Could not read selected file.');
      await cloud.upload(file.name, file.bytes!, folder: folders.last.$1);
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionSucceeded,
          kind: AppAnnouncementKind.success,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = AppLocalizations.of(context).actionFailed);
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.provider == CloudProvider.googleDrive
            ? 'Google Drive'
            : 'Dropbox',
      ),
      actions: [
        if (connected)
          IconButton(
            tooltip: AppLocalizations.of(context).cloudDisconnect,
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await cloud.disconnect();
                      if (mounted) {
                        setState(() {
                          connected = false;
                          files.clear();
                          folders.removeRange(1, folders.length);
                        });
                      }
                    } catch (_) {
                      if (context.mounted) {
                        setState(
                          () =>
                              error = AppLocalizations.of(context).actionFailed,
                        );
                        AppAnnouncementBar.show(
                          context,
                          message: AppLocalizations.of(context).actionFailed,
                          kind: AppAnnouncementKind.error,
                        );
                      }
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            icon: const AppIconifyMaterial(Icons.logout),
          ),
      ],
    ),
    body: Column(
      children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(error!)),
        if (!cloud.configured)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(AppLocalizations.of(context).cloudUnavailable),
          ),
        if (!connected)
          FilledButton(
            onPressed: busy || !cloud.configured ? null : () => _load(),
            child: Text(AppLocalizations.of(context).cloudConnect),
          ),
        if (connected)
          Wrap(
            spacing: 8,
            children: [
              if (folders.length > 1)
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          folders.removeLast();
                          _load();
                        },
                  child: Text(AppLocalizations.of(context).cloudParentFolder),
                ),
              TextButton(
                onPressed: busy ? null : () => _load(),
                child: Text(AppLocalizations.of(context).cloudRefresh),
              ),
              TextButton(
                onPressed: busy ? null : _upload,
                child: Text(AppLocalizations.of(context).cloudUploadFile),
              ),
            ],
          ),
        if (connected)
          Text(
            folders.length > 1
                ? folders.last.$2
                : AppLocalizations.of(context).allFiles,
          ),
        Expanded(
          child: ListView.builder(
            itemCount: files.length + (cursor != null ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == files.length) {
                return TextButton(
                  onPressed: busy ? null : () => _load(more: true),
                  child: Text(AppLocalizations.of(context).cloudLoadMore),
                );
              }
              final file = files[index];
              return ListTile(
                leading: AppIconifyMaterial(
                  file.folder ? Icons.folder : Icons.description_outlined,
                ),
                title: Text(file.name),
                trailing: AppIconifyMaterial(
                  file.folder ? Icons.chevron_right : Icons.download,
                ),
                onTap: busy ? null : () => _import(file),
              );
            },
          ),
        ),
      ],
    ),
  );
}
