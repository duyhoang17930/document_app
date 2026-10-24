import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:document_app/core/document_app_core.dart';
import '../l10n/word_localizations.dart';
import 'word_asset_icon.dart';
import 'word_popup_theme.dart';
import 'word_ui_tokens.dart';

enum WordSaveChoice { discard, save }

class WordSaveChangesDialog extends StatelessWidget {
  const WordSaveChangesDialog({super.key});

  static Future<WordSaveChoice?> show(BuildContext context) =>
      showDialog<WordSaveChoice>(
        context: context,
        animationStyle: AppMotion.dialog(context),
        requestFocus: false,
        barrierColor: Colors.black.withValues(alpha: .2),
        builder: (_) => const WordSaveChangesDialog(),
      );

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
    Widget action(String label, WordSaveChoice choice, Color color) => Expanded(
      child: TextButton(
        key: ValueKey('word-save-choice-${choice.name}'),
        onPressed: () => Navigator.pop(context, choice),
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(0, 44),
          shape: const RoundedRectangleBorder(),
          textStyle: const TextStyle(fontFamily: 'SFProText', fontSize: 18),
        ),
        child: Text(label),
      ),
    );
    return Dialog(
      key: const ValueKey('word-save-changes-dialog'),
      backgroundColor: const Color(0xFFF2F2F2),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      constraints: const BoxConstraints(maxWidth: 270),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  strings.wordSavePromptTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'SFProText',
                    color: Colors.black,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  strings.wordSavePromptMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'SFProText',
                    color: Colors.black,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: .5, color: Color(0xFFC7C7CC)),
          IntrinsicHeight(
            child: Row(
              children: [
                action(
                  'Discard',
                  WordSaveChoice.discard,
                  const Color(0xFFFF3B30),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: .5,
                  color: Color(0xFFC7C7CC),
                ),
                action(
                  strings.wordSavePromptTitle,
                  WordSaveChoice.save,
                  const Color(0xFF007AFF),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String wordDocumentBaseName(String name) => name.toLowerCase().endsWith('.docx')
    ? name.substring(0, name.length - 5)
    : name;

const _promptText = TextStyle(
  fontFamily: 'SFProText',
  letterSpacing: 0,
  fontSize: 14,
  height: 1.2,
  color: Color(0xFF171717),
);

class _WordPrompt extends StatelessWidget {
  const _WordPrompt({
    required this.title,
    required this.subtitle,
    required this.field,
    required this.confirmLabel,
    required this.onConfirm,
    required this.confirmKey,
    this.isFileName = false,
  });

  final String title, subtitle, confirmLabel;
  final Widget field;
  final VoidCallback? onConfirm;
  final Key confirmKey;
  final bool isFileName;

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
    return AlertDialog(
      backgroundColor: isFileName ? Colors.white : const Color(0xFFF8F8F8),
      surfaceTintColor: Colors.transparent,
      elevation: isFileName ? 16 : 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width * (isFileName ? .15 : .12),
        vertical: 24,
      ),
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        width: isFileName ? 320 : 360,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: _promptText.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: _promptText.copyWith(
                  color: isFileName
                      ? const Color(0xFF909090)
                      : const Color(0xFF171717),
                  fontWeight: isFileName ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              SizedBox(height: isFileName ? 18 : 16),
              field,
              SizedBox(height: isFileName ? 28 : 14),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        Navigator.pop(context);
                      },
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFE5E5E5),
                        foregroundColor: const Color(0xFF898989),
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        textStyle: _promptText.copyWith(
                          fontWeight: isFileName
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      child: Text(strings.cancel),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: confirmKey,
                      onPressed: onConfirm,
                      style: FilledButton.styleFrom(
                        backgroundColor: WordUi.activeColor(context),
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: const Color(0xFFADC5F8),
                        disabledForegroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        textStyle: _promptText.copyWith(
                          fontWeight: isFileName
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      child: Text(confirmLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration _promptDecoration(String hint, {Color? fill, Widget? suffix}) =>
    InputDecoration(
      hintText: hint,
      hintStyle: _promptText.copyWith(color: const Color(0xFFBDBDBD)),
      filled: true,
      fillColor: fill ?? Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      suffixIconConstraints: const BoxConstraints.tightFor(
        width: 32,
        height: 40,
      ),
      suffixIcon: suffix,
    );

class WordGoToPageDialog extends StatefulWidget {
  const WordGoToPageDialog({super.key, required this.totalPages});
  final int totalPages;

  static Future<int?> show(BuildContext context, {required int totalPages}) =>
      showDialog<int>(
        context: context,
        animationStyle: AppMotion.dialog(context),
        barrierColor: Colors.black.withValues(alpha: .5),
        builder: (context) => wordPopupContent(
          context,
          (_) => WordGoToPageDialog(totalPages: totalPages),
        ),
      );

  @override
  State<WordGoToPageDialog> createState() => _WordGoToPageDialogState();
}

class _WordGoToPageDialogState extends State<WordGoToPageDialog> {
  final _controller = TextEditingController();
  int? get _page {
    final value = int.tryParse(_controller.text.trim());
    return value != null && value >= 1 && value <= widget.totalPages
        ? value
        : null;
  }

  void _submit() {
    if (_page == null) return;
    FocusScope.of(context).unfocus();
    Navigator.pop(context, _page);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = WordLocalizations.of(context);
    return _WordPrompt(
      title: s.wordGoToPageTitle,
      subtitle: s.wordPagePrompt(widget.totalPages),
      confirmLabel: s.wordPageGo,
      confirmKey: const ValueKey('word-go-to-page-confirm'),
      onConfirm: _page == null ? null : _submit,
      field: TextField(
        key: const ValueKey('word-go-to-page-input'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.go,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: _promptText,
        decoration: _promptDecoration(s.wordPageNumber),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}

class WordSaveAsDialog extends StatefulWidget {
  const WordSaveAsDialog({super.key, required this.documentName});
  final String documentName;

  static Future<String?> show(
    BuildContext context, {
    required String documentName,
  }) => showDialog<String>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    barrierColor: Colors.black.withValues(alpha: .5),
    builder: (context) => wordPopupContent(
      context,
      (_) => WordSaveAsDialog(documentName: documentName),
    ),
  );

  @override
  State<WordSaveAsDialog> createState() => _WordSaveAsDialogState();
}

class _WordSaveAsDialogState extends State<WordSaveAsDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final name = wordDocumentBaseName(widget.documentName);
    _controller = TextEditingController(text: name)
      ..selection = TextSelection.collapsed(offset: name.length);
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    FocusScope.of(context).unfocus();
    Navigator.pop(context, name);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = WordLocalizations.of(context);
    return _WordPrompt(
      title: s.wordFileName,
      subtitle: s.wordNewFileName,
      confirmLabel: s.wordConfirm,
      confirmKey: const ValueKey('word-save-as-confirm'),
      isFileName: true,
      onConfirm: _controller.text.trim().isEmpty ? null : _submit,
      field: TextField(
        key: const ValueKey('word-save-as-input'),
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        style: _promptText.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
        decoration: _promptDecoration(
          s.wordFileName,
          fill: const Color(0xFFE8E8E8),
          suffix: IconButton(
            key: const ValueKey('word-save-as-clear'),
            tooltip: s.wordClearFileName,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 40),
            onPressed: () {
              _controller.clear();
              setState(() {});
            },
            icon: const WordAssetIcon(
              'word_editor/menu/menu-close-circle',
              size: 20,
              preserveColors: true,
            ),
          ),
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}

class WordFileInfoSheet extends StatelessWidget {
  const WordFileInfoSheet({
    super.key,
    required this.item,
    required this.sizeBytes,
  });
  final FileItem item;
  final int sizeBytes;

  static Future<void> show(
    BuildContext context, {
    required FileItem item,
    required int sizeBytes,
  }) => showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.sheet(context),
    isScrollControlled: true,
    backgroundColor: const Color(0xFFF8F8F8),
    barrierColor: Colors.black.withValues(alpha: .3),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (context) => wordPopupContent(
      context,
      (_) => WordFileInfoSheet(item: item, sizeBytes: sizeBytes),
    ),
  );

  String get _size {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final s = WordLocalizations.of(context);
    final rows = [
      (s.wordInfoName, wordDocumentBaseName(item.name)),
      (s.wordInfoSize, _size),
      (s.wordInfoType, item.type.name),
      (
        s.wordInfoLocation,
        switch (item.location) {
          SandboxLocation() => s.wordInApp,
          ExternalLocation() => s.wordExternalLocation,
          MissingLocation() => s.wordMissingLocation,
        },
      ),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE1E1E1),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              s.wordFileInformation,
              style: _promptText.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 24),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        thickness: .5,
                        color: Color(0xFFF0F0F0),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 62,
                            child: Text(
                              rows[i].$1,
                              style: _promptText.copyWith(
                                color: const Color(0xFFBBBBBB),
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              rows[i].$2,
                              style: _promptText,
                              key: ValueKey('word-file-info-$i'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
