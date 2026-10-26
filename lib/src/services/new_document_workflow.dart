import 'package:flutter/material.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';

import '../l10n/app_localizations.dart';
import 'local_document_library.dart';

/// Reuses the existing blank-document creation contract from every entry point.
///
/// This function deliberately stops after the name dialog when the user
/// cancels, and only imports bytes after the dialog has returned a valid name.
Future<FileItem?> createBlankDocument(
  BuildContext context, {
  required String extension,
}) async {
  final l = AppLocalizations.of(context);
  final name = await TextInputDialog.show(
    context,
    title: l.nameLabel,
    initialText: l.blankDocument,
    confirmLabel: l.create,
    cancelLabel: l.cancel,
    validator: (value) => value.trim().isEmpty ? l.uiNameRequired : null,
  );
  if (name == null) return null;
  if (!context.mounted) return null;

  final library = LocalDocumentLibrary.instance;
  final service = await library.initialize();
  if (service == null) throw const PermissionFailure();
  final bytes = switch (extension) {
    'xlsx' => LocalDocumentFactory.xlsx(),
    'pptx' => LocalDocumentFactory.pptx(text: ''),
    _ => LocalDocumentFactory.docx(text: ''),
  };
  final fileName = name.toLowerCase().endsWith('.$extension')
      ? name
      : '$name.$extension';
  final item = await service.importBytes(bytes: bytes, name: fileName);
  await library.repository.save(item);
  return item;
}
