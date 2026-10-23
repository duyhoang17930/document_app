import 'package:flutter/material.dart';
import 'package:pdf_cos/pdf_cos.dart' show CosPasswordException;
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import '../services/offline_document_tool_service.dart';
import '../l10n/app_localizations.dart';

Future<String?> promptPdfPassword(
  BuildContext context,
  FileItem item,
  OfflineDocumentToolService tool,
) async {
  if (!await tool.needsPdfPassword(item)) return '';
  var failed = false;
  while (true) {
    if (!context.mounted) return null;
    final l = AppLocalizations.of(context);
    final route = DialogRoute<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      barrierColor: Colors.black.withValues(alpha: .5),
      builder: (dialogContext) => AppPasswordDialog(
        title: l.pdfPassword,
        hintText: l.uiPassword,
        errorText: failed ? l.pdfPasswordIncorrect : null,
        cancelLabel: l.cancel,
        submitLabel: l.open,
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
