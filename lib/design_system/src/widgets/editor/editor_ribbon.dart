import 'package:flutter/material.dart';
import '../../theme/office_app_colors.dart';
import 'editor_action_button.dart';
import 'editor_action_group.dart';

class EditorChromeRibbon extends StatelessWidget {
  const EditorChromeRibbon({
    required this.actions,
    this.twoRows = false,
    this.compact = false,
    this.minHeight,
    this.iconSize,
    super.key,
  });
  final List<EditorActionView> actions;
  final bool twoRows;
  final bool compact;
  final double? minHeight;
  final double? iconSize;
  @override
  Widget build(BuildContext context) {
    final colors = OfficeAppColors.of(context);
    final groups = <String, List<EditorActionView>>{};
    for (final action in actions) {
      (groups[action.group] ??= []).add(action);
    }
    return Material(
      color: colors.editorChrome,
      child: Container(
        constraints: BoxConstraints(
          minHeight: minHeight ?? (compact ? 52 : 72),
        ),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.editorDivider)),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: compact ? 1 : 4,
          ),
          child: Row(
            children: [
              for (final entry in groups.entries) ...[
                if (entry.key != groups.keys.first)
                  Container(
                    width: 1,
                    height: twoRows
                        ? 80
                        : compact
                        ? 40
                        : 48,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: colors.editorDivider,
                  ),
                EditorActionGroup(
                  actions: entry.value,
                  twoRows: twoRows,
                  compact: compact,
                  iconSize: iconSize,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
