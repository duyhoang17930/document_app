import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';

Future<Color?> showDocumentColorPicker(
  BuildContext context, {
  Color? current,
  String? title,
}) {
  final l = AppLocalizations.of(context);
  return showEditorColorPicker(
    context,
    title: title ?? l.editorColor,
    cancelLabel: l.cancel,
    applyLabel: l.editorApply,
    invalidLabel: l.actionFailed,
    current: current,
  );
}
