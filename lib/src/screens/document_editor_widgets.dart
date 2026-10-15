part of 'document_editor_page.dart';

class _NonWordEditorAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const _NonWordEditorAppBar({
    required this.accent,
    required this.mode,
    required this.modes,
    required this.canUndo,
    required this.canRedo,
    required this.saving,
    required this.canSave,
    required this.onBack,
    required this.onSave,
    required this.onUndo,
    required this.onRedo,
    required this.onShare,
    required this.onMore,
    required this.onModeChanged,
  });

  final Color accent;
  final String mode;
  final List<String> modes;
  final bool canUndo;
  final bool canRedo;
  final bool saving;
  final bool canSave;
  final VoidCallback onBack;
  final VoidCallback onSave;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final VoidCallback onShare;
  final VoidCallback onMore;
  final ValueChanged<String?> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final selected = modes.contains(mode) ? mode : modes.first;
    return AppBar(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: onBack,
        icon: const Icon(Icons.arrow_back),
      ),
      title: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selected,
                isExpanded: true,
                isDense: true,
                iconSize: 18,
                icon: const Icon(Icons.unfold_more, color: Colors.black87),
                dropdownColor: Colors.white,
                borderRadius: BorderRadius.circular(16),
                style: const TextStyle(color: Colors.black87, fontSize: 16),
                items: [
                  for (final item in modes)
                    DropdownMenuItem(
                      value: item,
                      child: Text(item, overflow: TextOverflow.ellipsis),
                    ),
                ],
                selectedItemBuilder: (context) => [
                  for (final item in modes)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(item, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: onModeChanged,
              ),
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Save',
          onPressed: canSave && !saving ? onSave : null,
          icon: saving
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check),
        ),
        IconButton(
          tooltip: 'Undo',
          onPressed: canUndo ? onUndo : null,
          icon: const Icon(Icons.undo),
        ),
        IconButton(
          tooltip: 'Redo',
          onPressed: canRedo ? onRedo : null,
          icon: const Icon(Icons.redo),
        ),
        IconButton(
          tooltip: 'Export or share',
          onPressed: onShare,
          icon: const Icon(Icons.ios_share_outlined),
        ),
        IconButton(
          tooltip: 'More',
          onPressed: onMore,
          icon: const Icon(Icons.more_horiz),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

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
            icon: const Icon(Icons.undo_outlined),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: canRedo ? onRedo : null,
            icon: const Icon(Icons.redo_outlined),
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
            icon: Icon(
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
    required this.spreadsheet,
    required this.presentation,
    required this.pdf,
    required this.onAction,
  });

  final String mode;
  final Color accent;
  final bool spreadsheet;
  final bool presentation;
  final bool pdf;
  final ValueChanged<String> onAction;

  IconData _actionIcon(String action) => switch (action) {
    'Information' => Icons.info_outline,
    'Logical' => Icons.rule_outlined,
    'Lookup' => Icons.menu_book_outlined,
    'Math' => Icons.functions,
    'Statistics' => Icons.bar_chart_outlined,
    'Date/Time' => Icons.history,
    'Engineering' => Icons.build_outlined,
    'Financial' => Icons.attach_money,
    'Width' => Icons.width_normal_outlined,
    'Height' => Icons.height,
    'Merge' => Icons.table_view_outlined,
    'Wrap' => Icons.wrap_text,
    'Border' => Icons.border_all,
    'Number' || 'Currency' || 'Percent' => Icons.looks_3_outlined,
    'Insert row' || 'Delete row' => Icons.table_rows_outlined,
    'Insert column' || 'Delete column' => Icons.view_column_outlined,
    'Freeze row' || 'Freeze column' => Icons.push_pin_outlined,
    'Cut' => Icons.content_cut,
    'Copy' => Icons.copy_outlined,
    'Paste' => Icons.content_paste,
    'Bold' => Icons.format_bold,
    'Italic' => Icons.format_italic,
    'Underline' => Icons.format_underlined,
    'Strike' => Icons.strikethrough_s,
    'Font size' => Icons.format_size,
    'Text color' => Icons.format_color_text,
    'Fill color' => Icons.format_color_fill,
    'Align left' => Icons.format_align_left,
    'Align center' => Icons.format_align_center,
    'Align right' => Icons.format_align_right,
    'Align middle' => Icons.vertical_align_center,
    'Duplicate' => Icons.library_add_outlined,
    'Image' => Icons.image_outlined,
    'Camera' => Icons.camera_alt_outlined,
    'Shape' => Icons.category_outlined,
    'Background' => Icons.palette_outlined,
    'Bring forward' || 'Top' => Icons.layers_outlined,
    'Send backward' || 'Bottom' => Icons.layers_clear_outlined,
    'Text' => Icons.text_fields,
    'Link' => Icons.link,
    'Stamp' => Icons.approval_outlined,
    'Attachment' => Icons.attach_file,
    'Note' || 'Comment' => Icons.comment_outlined,
    'Pen' => Icons.edit,
    'Color' => Icons.color_lens_outlined,
    'Thickness' => Icons.line_weight,
    'Erase' || 'Delete' => Icons.delete_outline,
    'Highlight' => Icons.highlight,
    'Strikeout' => Icons.strikethrough_s,
    'Redact' => Icons.block_outlined,
    'Apply' => Icons.check_circle_outline,
    'New signature' => Icons.draw_outlined,
    'History' => Icons.history,
    'Move signature' => Icons.open_with,
    'Resize signature' => Icons.aspect_ratio,
    'Search' => Icons.search,
    'Zoom in' => Icons.zoom_in,
    'Zoom out' => Icons.zoom_out,
    'Previous' => Icons.chevron_left,
    'Next' => Icons.chevron_right,
    'Accept' => Icons.check,
    'Reject' => Icons.close,
    _ => Icons.tune_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final actions = spreadsheet
        ? switch (mode) {
            'Insert' => [
              'Insert row',
              'Delete row',
              'Insert column',
              'Delete column',
              'Freeze row',
              'Freeze column',
            ],
            'Format' => [
              'Width',
              'Height',
              'Merge',
              'Number',
              'Currency',
              'Percent',
              'Wrap',
              'Border',
            ],
            'Formula' => [..._spreadsheetFormulaGroups.keys],
            _ => [
              'Cut',
              'Copy',
              'Paste',
              'Find/Replace',
              'Fill down',
              'Fill right',
              'Sort ascending',
              'Sort descending',
              'Filter',
              'Bold',
              'Italic',
              'Underline',
              'Strike',
              'Font size',
              'Text color',
              'Fill color',
              'Align left',
              'Align center',
              'Align right',
              'Align middle',
            ],
          }
        : presentation
        ? switch (mode) {
            'Insert' => ['Duplicate', 'Image', 'Camera', 'Shape'],
            'Format' => [
              'Background',
              'Border',
              'Bring forward',
              'Send backward',
              'Top',
              'Bottom',
            ],
            _ => [
              'Cut',
              'Copy',
              'Paste',
              'Bold',
              'Italic',
              'Underline',
              'Strike',
            ],
          }
        : pdf
        ? switch (mode) {
            'Edit' => [
              'Search',
              'Zoom in',
              'Zoom out',
              'Redact',
              'Apply',
              'Delete',
            ],
            'Insert' => ['Text', 'Link', 'Stamp', 'Attachment', 'Note'],
            'Draw' => ['Pen', 'Color', 'Thickness', 'Erase'],
            'Annotate' => ['Highlight', 'Underline', 'Strikeout', 'Delete'],
            'Sign' => [
              'New signature',
              'History',
              'Move signature',
              'Resize signature',
            ],
            'Review' => [
              'Search',
              'Zoom in',
              'Zoom out',
              'Comment',
              'Previous',
              'Next',
              'Accept',
              'Reject',
            ],
            _ => ['Search', 'Zoom in', 'Zoom out'],
          }
        : switch (mode) {
            'Insert' => ['Text', 'Image', 'Link', 'Table'],
            'Draw' => ['Pen', 'Color', 'Thickness', 'Erase'],
            'Annotate' => ['Highlight', 'Underline', 'Strikeout', 'Delete'],
            'Sign' => ['New signature', 'History'],
            'Formula' => ['SUM', 'AVERAGE', 'COUNT', 'IF'],
            'Format' => ['Width', 'Height', 'Merge', 'Number'],
            'Review' => ['Comment', 'Previous', 'Next', 'Accept', 'Reject'],
            _ => ['Cut', 'Copy', 'Bold', 'Italic', 'Underline'],
          };
    return SizedBox(
      height: 66,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          scrollDirection: Axis.horizontal,
          itemCount: actions.length,
          separatorBuilder: (context, index) =>
              const SizedBox(width: AppSpacing.xs),
          itemBuilder: (context, index) {
            final action = actions[index];
            final icon = (spreadsheet || presentation || pdf)
                ? _actionIcon(action)
                : Icons.tune_outlined;
            return TextButton.icon(
              onPressed: () => onAction(action),
              icon: Icon(icon, color: accent, size: 18),
              label: Text(action),
            );
          },
        ),
      ),
    );
  }
}
