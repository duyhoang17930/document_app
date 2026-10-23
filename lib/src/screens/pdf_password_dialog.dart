import 'package:flutter/material.dart';
import 'package:pdf_cos/pdf_cos.dart' show CosPasswordException;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import '../services/offline_document_tool_service.dart';

Future<String?> promptPdfPassword(
  BuildContext context,
  FileItem item,
  OfflineDocumentToolService tool,
) async {
  if (!await tool.needsPdfPassword(item)) return '';
  var failed = false;
  while (true) {
    if (!context.mounted) return null;
    final route = DialogRoute<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      barrierColor: Colors.black.withValues(alpha: .5),
      builder: (dialogContext) => AppPasswordDialog(
        title: 'Input password to open PDF',
        errorText: failed ? 'Incorrect password. Try again.' : null,
        cancelLabel: 'Cancel',
        submitLabel: 'Open',
        onCancel: () => Navigator.pop(dialogContext),
        onSubmit: (password) => Navigator.pop(dialogContext, password),
      ),
    );
    final password = await Navigator.of(context).push(route);
    await route.completed;
    if (password == null) return null;
    try {
      await tool.validateInput(
        item,
        allowedTypes: const {DocumentFileType.pdf},
        password: password,
      );
      return password;
    } on CosPasswordException {
      failed = true;
    }
  }
}
