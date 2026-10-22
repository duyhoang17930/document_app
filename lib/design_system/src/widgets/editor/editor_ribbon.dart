import 'package:flutter/material.dart';
import '../../theme/office_app_colors.dart';
import 'editor_action_button.dart';
import 'editor_action_group.dart';

class EditorChromeRibbon extends StatelessWidget {
  const EditorChromeRibbon({
    required this.actions,
    this.twoRows = false,
    super.key,
  });
  final List<EditorActionView> actions;
  final bool twoRows;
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
        constraints: const BoxConstraints(minHeight: 72),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.editorDivider)),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              for (final entry in groups.entries) ...[
                if (entry.key != groups.keys.first)
                  Container(
                    width: 1,
                    height: twoRows ? 80 : 48,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: colors.editorDivider,
                  ),
                EditorActionGroup(actions: entry.value, twoRows: twoRows),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
