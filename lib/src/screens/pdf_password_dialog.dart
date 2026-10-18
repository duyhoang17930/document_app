import 'package:flutter/material.dart';
import 'package:pdf_cos/pdf_cos.dart' show CosPasswordException;
import 'package:document_app/core/document_app_core.dart';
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
    final controller = TextEditingController();
    final route = DialogRoute<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Password for ${item.name}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(
            errorText: failed ? 'Incorrect password. Try again.' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    final password = await Navigator.of(context).push(route);
    await route.completed;
    controller.dispose();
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
