part of 'document_editor_page.dart';

class _EditorToolbar extends StatelessWidget {
  const _EditorToolbar({
    required this.accent,
    required this.canSave,
    required this.canUndo,
    required this.canRedo,
    required this.onUndo,
    required this.onRedo,
    required this.mode,
    required this.modes,
    required this.onModeChanged,
    required this.onAction,
  });

  final Color accent;
  final bool canSave;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final String mode;
  final List<String> modes;
  final ValueChanged<String?> onModeChanged;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final selectedMode = modes.contains(mode)
        ? mode
        : (modes.isEmpty ? null : modes.first);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      color: Theme.of(context).colorScheme.surface,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Undo',
            onPressed: canUndo ? onUndo : null,
            icon: const AppIconifyMaterial(Icons.undo_outlined),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: canRedo ? onRedo : null,
            icon: const AppIconifyMaterial(Icons.redo_outlined),
          ),
          const Spacer(),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: selectedMode,
              borderRadius: AppRadius.button,
              items: [
                for (final item in modes)
                  DropdownMenuItem(value: item, child: Text(item)),
              ],
              onChanged: onModeChanged,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            tooltip: canSave ? 'Export' : 'Preview',
            onPressed: () => onAction(
              canSave ? 'Export is available from More.' : 'Preview only',
            ),
            icon: AppIconifyMaterial(
              canSave ? Icons.ios_share_outlined : Icons.visibility_outlined,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContextToolbar extends StatelessWidget {
  const _ContextToolbar({
    required this.mode,
    required this.accent,
    required this.onAction,
    this.pdfEditor,
  });

  final String mode;
  final Color accent;
  final ValueChanged<String> onAction;
  final PdfEditorController? pdfEditor;

  Widget _buildAnnotateButton({
    required BuildContext context,
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback onPressed,
  }) {
    final theme = Theme.of(context);
    final isYellow = activeColor == const Color(0xFFFFEB3B);
    final effectiveIconColor = isSelected
        ? (isYellow ? Colors.amber.shade900 : activeColor)
        : theme.colorScheme.onSurfaceVariant;
    final effectiveBgColor = isSelected
        ? (label == 'Highlight'
              ? activeColor.withValues(alpha: 0.28)
              : theme.colorScheme.secondaryContainer)
        : null;

    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: effectiveBgColor,
        foregroundColor: isSelected
            ? (label == 'Highlight' && isYellow ? Colors.amber.shade900 : null)
            : null,
        side: isSelected
            ? BorderSide(
                color: effectiveIconColor.withValues(alpha: 0.6),
                width: 1.5,
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 36),
        visualDensity: VisualDensity.compact,
      ),
      onPressed: onPressed,
      icon: AppIconifyMaterial(icon, color: effectiveIconColor, size: 18),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAnnotate = mode == 'Annotate' && pdfEditor != null;

    if (isAnnotate) {
      final selectedType = pdfEditor!.selectedType;
      final selectedColor = pdfEditor!.selectedColor;
      final theme = Theme.of(context);

      return Material(
        color: theme.colorScheme.surface,
        elevation: 1,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.15),
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Hàng 1: Các chức năng highlight, underline, strikeout
              SizedBox(
                height: 38,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildAnnotateButton(
                        context: context,
                        label: 'Highlight',
                        icon: Icons.highlight,
                        isSelected: selectedType == PdfMarkupType.highlight,
                        activeColor: selectedColor,
                        onPressed: () {
                          pdfEditor!.setMarkupType(PdfMarkupType.highlight);
                          onAction('Highlight');
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _buildAnnotateButton(
                        context: context,
                        label: 'Underline',
                        icon: Icons.format_underlined,
                        isSelected: selectedType == PdfMarkupType.underline,
                        activeColor: accent,
                        onPressed: () {
                          pdfEditor!.setMarkupType(PdfMarkupType.underline);
                          onAction('Underline');
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _buildAnnotateButton(
                        context: context,
                        label: 'Strikeout',
                        icon: Icons.format_strikethrough,
                        isSelected: selectedType == PdfMarkupType.strikeThrough,
                        activeColor: accent,
                        onPressed: () {
                          pdfEditor!.setMarkupType(PdfMarkupType.strikeThrough);
                          onAction('Strikeout');
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // Hàng 2: Chọn màu sắc và nút xóa
              SizedBox(
                height: 38,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      AppIconifyMaterial(
                        Icons.palette_outlined,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Color:',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      for (final option in PdfHighlightPalette.options) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Tooltip(
                            message: 'Color ${option.name}',
                            child: InkWell(
                              onTap: () {
                                pdfEditor!.setColor(option.color);
                                if (pdfEditor!.hasSelection) {
                                  pdfEditor!.applyMarkupToSelection(
                                    type: pdfEditor!.selectedType,
                                    color: option.color,
                                  );
                                }
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: option.color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selectedColor == option.color
                                        ? theme.colorScheme.onSurface
                                        : Colors.black26,
                                    width: selectedColor == option.color
                                        ? 2.5
                                        : 1,
                                  ),
                                  boxShadow: selectedColor == option.color
                                      ? [
                                          BoxShadow(
                                            color: option.color.withValues(
                                              alpha: 0.6,
                                            ),
                                            blurRadius: 4,
                                            spreadRadius: 1,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: selectedColor == option.color
                                    ? const AppIconifyMaterial(
                                        Icons.check,
                                        size: 16,
                                        color: Colors.black87,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),
                      Container(
                        width: 1,
                        height: 20,
                        color: theme.dividerColor.withValues(alpha: 0.3),
                      ),
                      const SizedBox(width: 10),
                      Tooltip(
                        message: pdfEditor!.hasSelection
                            ? 'Delete selected markup'
                            : (pdfEditor!.markups.isNotEmpty
                                  ? 'Delete all (${pdfEditor!.markups.length}) markups'
                                  : 'Delete all markups'),
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                            backgroundColor: theme.colorScheme.errorContainer
                                .withValues(alpha: 0.45),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => onAction('Delete'),
                          icon: AppIconifyMaterial(
                            pdfEditor!.hasSelection
                                ? Icons.backspace_outlined
                                : Icons.delete_sweep_outlined,
                            size: 16,
                          ),
                          label: Text(
                            pdfEditor!.hasSelection
                                ? 'Delete selected'
                                : 'Delete all',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final actions = switch (mode) {
      'Insert' => ['Text', 'Image', 'Link', 'Table'],
      'Draw' => ['Pen', 'Color', 'Thickness', 'Erase'],
      'Annotate' => ['Highlight', 'Underline', 'Strikeout', 'Delete'],
      'Sign' => ['New signature', 'History'],
      'Formula' => ['SUM', 'AVERAGE', 'COUNT', 'IF'],
      'Format' => ['Width', 'Height', 'Merge', 'Number'],
      'Review' => ['Comment', 'Previous', 'Next', 'Accept', 'Reject'],
      _ => ['Cut', 'Copy', 'Bold', 'Italic', 'Underline'],
    };

    IconData iconFor(String action) => switch (action) {
      'Highlight' => Icons.highlight,
      'Underline' => Icons.format_underlined,
      'Strikeout' => Icons.format_strikethrough,
      'Delete' => Icons.backspace_outlined,
      'Text' => Icons.text_fields,
      'Image' => Icons.image_outlined,
      'Pen' => Icons.edit_outlined,
      'Bold' => Icons.format_bold,
      'Italic' => Icons.format_italic,
      'Comment' => Icons.comment_outlined,
      _ => Icons.tune_outlined,
    };

    return SizedBox(
      height: 66,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 10,
          ),
          scrollDirection: Axis.horizontal,
          children: [
            for (final action in actions) ...[
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xs),
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => onAction(action),
                  icon: AppIconifyMaterial(
                    iconFor(action),
                    color: accent,
                    size: 18,
                  ),
                  label: Text(action),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WordGoToPageDialog extends StatefulWidget {
  const _WordGoToPageDialog({
    required this.currentPage,
    required this.totalPages,
    required this.strings,
  });

  final int currentPage;
  final int totalPages;
  final WordLocalizations strings;

  @override
  State<_WordGoToPageDialog> createState() => _WordGoToPageDialogState();
}

class _WordGoToPageDialogState extends State<_WordGoToPageDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final initial = '${widget.currentPage}';
    _controller = TextEditingController(text: initial)
      ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed > widget.totalPages) {
      setState(() {
        _errorText = widget.strings.wordGoToPageInvalid(widget.totalPages);
      });
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(strings.wordGoToPageTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.wordGoToPageSubtitle(widget.currentPage, widget.totalPages),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('word-go-to-page-input'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: strings.wordGoToPageHint(widget.totalPages),
              errorText: _errorText,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: Text(strings.cancel),
        ),
        FilledButton(
          key: const ValueKey('word-go-to-page-confirm'),
          onPressed: _submit,
          child: Text(strings.wordGoToPageAction),
        ),
      ],
    );
  }
}
