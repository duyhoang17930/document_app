import 'package:flutter/material.dart';
import 'editor_action_button.dart';

class EditorActionGroup extends StatelessWidget {
  const EditorActionGroup({
    required this.actions,
    this.twoRows = false,
    this.compact = false,
    this.iconSize,
    super.key,
  });
  final List<EditorActionView> actions;
  final bool twoRows;
  final bool compact;
  final double? iconSize;
  @override
  Widget build(BuildContext context) {
    if (!twoRows) {
      return Row(
        children: [
          for (final action in actions)
            EditorActionButton(
              action: action,
              compact: compact,
              iconSize: iconSize,
            ),
        ],
      );
    }
    return Row(
      children: [
        for (var i = 0; i < actions.length; i += 2)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              EditorActionButton(action: actions[i], iconOnly: true),
              if (i + 1 < actions.length)
                EditorActionButton(action: actions[i + 1], iconOnly: true)
              else
                const SizedBox(height: 32),
            ],
          ),
      ],
    );
  }
}
