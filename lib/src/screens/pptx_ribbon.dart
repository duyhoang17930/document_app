import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import '../editing/editor_action.dart';
import '../l10n/app_localizations.dart';
import 'pptx_editor_assets.dart';

class PptxRibbon extends StatelessWidget {
  const PptxRibbon({
    super.key,
    required this.mode,
    required this.isEnabled,
    required this.onAction,
    required this.onFormat,
    this.selected,
  });
  final EditorMode mode;
  final bool Function(EditorAction) isEnabled;
  final ValueChanged<EditorAction> onAction;
  final void Function(String, Object) onFormat;
  final PresentationVisual? selected;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final enabled = isEnabled(EditorAction.bold);
    final colors = Theme.of(context).colorScheme;
    final ink = colors.onSurface;
    Widget divider() => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(height: 48, child: VerticalDivider(width: 1)),
    );
    Widget button(
      String label,
      IconData icon,
      VoidCallback? action, {
      String? asset,
      bool active = false,
    }) => Tooltip(
      message: label,
      child: IconButton(
        tooltip: label,
        onPressed: action,
        style: IconButton.styleFrom(
          backgroundColor: active
              ? colors.primaryContainer
              : Colors.transparent,
          minimumSize: const Size(28, 26),
          maximumSize: const Size(34, 29),
          padding: const EdgeInsets.all(3),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: asset == null
            ? Icon(icon, size: EditorToolbarMetrics.iconSize)
            : SizedBox.square(
                dimension: EditorToolbarMetrics.iconSize,
                child: OverflowBox(
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: EditorToolbarMetrics.iconSize * 1.5,
                  maxHeight: EditorToolbarMetrics.iconSize * 1.5,
                  child: AppIconifyMaterial(
                    icon,
                    assetPath: asset,
                    assetColor: action == null
                        ? ink.withValues(alpha: .25)
                        : ink,
                    size: EditorToolbarMetrics.iconSize * 1.5,
                  ),
                ),
              ),
      ),
    );
    Widget tool(EditorAction action) => button(
      action.label(l),
      action.icon,
      isEnabled(action) ? () => onAction(action) : null,
      asset: PptxEditorAssets.toolbarFor(action),
      active: switch (action) {
        EditorAction.bold => selected?.bold ?? false,
        EditorAction.italic => selected?.italic ?? false,
        EditorAction.underline => selected?.underline ?? false,
        EditorAction.strike => selected?.strikeThrough ?? false,
        _ => false,
      },
    );
    Widget format(String label, IconData icon, String kind, Object value) =>
        button(label, icon, enabled ? () => onFormat(kind, value) : null);
    final height = EditorToolbarMetrics.heightFor(context);
    return Material(
      color: colors.surface,
      child: SizedBox(
        height: height,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EditorToolbarMetrics.padding,
          child: mode != EditorMode.edit
              ? Row(
                  children: [
                    for (final action
                        in (mode == EditorMode.insert
                            ? [
                                EditorAction.duplicate,
                                EditorAction.image,
                                EditorAction.camera,
                                EditorAction.shape,
                                EditorAction.text,
                              ]
                            : editorActions(EditorKind.slide, mode))) ...[
                      if (action == EditorAction.bringForward) divider(),
                      SizedBox(
                        width: action == EditorAction.duplicate ? 86 : 70,
                        child: EditorActionButton(
                          compact: true,
                          action: EditorActionView(
                            id: action.name,
                            label: action.label(l),
                            icon: action.icon,
                            assetPath: PptxEditorAssets.toolbarFor(action),
                            onPressed: isEnabled(action)
                                ? () => onAction(action)
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ],
                )
              : Row(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            tool(EditorAction.cut),
                            tool(EditorAction.paste),
                          ],
                        ),
                        Row(
                          children: [
                            tool(EditorAction.copy),
                            format(
                              l.delete,
                              Icons.delete_outline,
                              'delete',
                              true,
                            ),
                          ],
                        ),
                      ],
                    ),
                    divider(),
                    SizedBox(
                      width: 240,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 26,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: colors.outlineVariant,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      isExpanded: true,
                                      hint: const Text('Font'),
                                      value:
                                          [
                                            'Arial',
                                            'Calibri',
                                            'Times New Roman',
                                            'Verdana',
                                          ].contains(selected?.fontFamily)
                                          ? selected?.fontFamily
                                          : null,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: ink,
                                      ),
                                      items: [
                                        for (final font in [
                                          'Arial',
                                          'Calibri',
                                          'Times New Roman',
                                          'Verdana',
                                        ])
                                          DropdownMenuItem(
                                            value: font,
                                            child: Text(
                                              font,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ],
                                      onChanged: enabled
                                          ? (font) {
                                              if (font != null) {
                                                onFormat('font', font);
                                              }
                                            }
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              format(
                                l.editorFontSize,
                                Icons.remove_circle_outline,
                                'size',
                                (selected?.fontSize ?? 18) - 1,
                              ),
                              SizedBox(
                                width: 24,
                                child: Text(
                                  selected == null
                                      ? ''
                                      : selected!.fontSize.round().toString(),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              format(
                                l.editorFontSize,
                                Icons.add_circle_outline,
                                'size',
                                (selected?.fontSize ?? 18) + 1,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              tool(EditorAction.bold),
                              tool(EditorAction.italic),
                              tool(EditorAction.underline),
                              tool(EditorAction.strike),
                              format(
                                EditorAction.textColor.label(l),
                                Icons.format_color_text,
                                'color',
                                true,
                              ),
                              format(
                                EditorAction.fillColor.label(l),
                                Icons.format_color_fill,
                                'fill',
                                true,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    divider(),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            format(
                              EditorAction.alignLeft.label(l),
                              Icons.format_align_left,
                              'align',
                              'l',
                            ),
                            format(
                              EditorAction.alignRight.label(l),
                              Icons.format_align_right,
                              'align',
                              'r',
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            format(
                              EditorAction.alignCenter.label(l),
                              Icons.format_align_center,
                              'align',
                              'ctr',
                            ),
                            format(
                              EditorAction.alignMiddle.label(l),
                              Icons.format_align_justify,
                              'align',
                              'just',
                            ),
                          ],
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
