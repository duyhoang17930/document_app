part of 'non_word_document_editor_page.dart';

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
            icon: const AppIconifyMaterial(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: canRedo ? onRedo : null,
            icon: const AppIconifyMaterial(Icons.redo_rounded),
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
              canSave ? Icons.ios_share_rounded : Icons.visibility_rounded,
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
    'Information' => Icons.info_outline_rounded,
    'Logical' => Icons.rule_rounded,
    'Lookup' => Icons.menu_book_rounded,
    'Math' => Icons.functions_rounded,
    'Statistics' => Icons.bar_chart_rounded,
    'Date/Time' => Icons.history_rounded,
    'Engineering' => Icons.build_rounded,
    'Financial' => Icons.attach_money_rounded,
    'Width' => Icons.width_normal_rounded,
    'Height' => Icons.height_rounded,
    'Merge' => Icons.table_view_rounded,
    'Wrap' => Icons.wrap_text_rounded,
    'Border' => Icons.border_all_rounded,
    'Number' || 'Currency' || 'Percent' => Icons.looks_3_rounded,
    'Insert row' || 'Delete row' => Icons.table_rows_rounded,
    'Insert column' || 'Delete column' => Icons.view_column_rounded,
    'Freeze row' || 'Freeze column' => Icons.push_pin_rounded,
    'Cut' => Icons.content_cut_rounded,
    'Copy' => Icons.copy_rounded,
    'Paste' => Icons.content_paste_rounded,
    'Bold' => Icons.format_bold_rounded,
    'Italic' => Icons.format_italic_rounded,
    'Underline' => Icons.format_underlined_rounded,
    'Strike' => Icons.strikethrough_s_rounded,
    'Font size' => Icons.format_size_rounded,
    'Text color' => Icons.format_color_text_rounded,
    'Fill color' => Icons.format_color_fill_rounded,
    'Align left' => Icons.format_align_left_rounded,
    'Align center' => Icons.format_align_center_rounded,
    'Align right' => Icons.format_align_right_rounded,
    'Align middle' => Icons.vertical_align_center_rounded,
    'Duplicate' => Icons.library_add_rounded,
    'Image' => Icons.image_rounded,
    'Camera' => Icons.camera_alt_rounded,
    'Shape' => Icons.category_rounded,
    'Background' => Icons.palette_rounded,
    'Bring forward' || 'Top' => Icons.layers_rounded,
    'Send backward' || 'Bottom' => Icons.layers_clear_rounded,
    'Text' => Icons.text_fields_rounded,
    'Link' => Icons.link_rounded,
    'Stamp' => Icons.approval_rounded,
    'Attachment' => Icons.attach_file_rounded,
    'Note' || 'Comment' => Icons.comment_rounded,
    'Pen' => Icons.edit_rounded,
    'Color' => Icons.color_lens_rounded,
    'Thickness' => Icons.line_weight_rounded,
    'Erase' || 'Delete' => Icons.delete_outline_rounded,
    'Highlight' => Icons.highlight_rounded,
    'Strikeout' => Icons.strikethrough_s_rounded,
    'Redact' => Icons.block_rounded,
    'Apply' => Icons.check_circle_outline_rounded,
    'New signature' => Icons.draw_rounded,
    'History' => Icons.history_rounded,
    'Move signature' => Icons.open_with_rounded,
    'Resize signature' => Icons.aspect_ratio_rounded,
    'Search' => Icons.search_rounded,
    'Zoom in' => Icons.zoom_in_rounded,
    'Zoom out' => Icons.zoom_out_rounded,
    'Previous' => Icons.chevron_left_rounded,
    'Next' => Icons.chevron_right_rounded,
    'Accept' => Icons.check_rounded,
    'Reject' => Icons.close_rounded,
    _ => Icons.tune_rounded,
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
            'Insert' => ['Duplicate', 'Text', 'Image', 'Camera', 'Shape'],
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
            'Compose' => [
              'Previous',
              'Next',
              'Rotate page',
              'Insert page',
              'Delete page',
              'Accept',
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
                : Icons.tune_rounded;
            return TextButton.icon(
              onPressed: () => onAction(action),
              icon: AppIconifyMaterial(icon, color: accent, size: 18),
              label: Text(action),
            );
          },
        ),
      ),
    );
  }
}
