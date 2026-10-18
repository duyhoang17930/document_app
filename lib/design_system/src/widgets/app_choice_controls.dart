import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/office_app_colors.dart';

@immutable
class AppChoice<T> {
  const AppChoice(this.value, this.label);
  final T value;
  final String label;
}

/// Scrolls rather than truncating translated labels at large text scales.
class AppSegmentedTabs<T> extends StatelessWidget {
  const AppSegmentedTabs({
    required this.choices,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<AppChoice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: SegmentedButton<T>(
      segments: [
        for (final choice in choices)
          ButtonSegment(value: choice.value, label: Text(choice.label)),
      ],
      selected: {selected},
      showSelectedIcon: false,
      onSelectionChanged: (values) => onSelected(values.single),
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
          Size(0, AppLayout.minHitTarget),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          final colors = OfficeAppColors.of(context);
          return states.contains(WidgetState.selected)
              ? colors.chipSelected
              : colors.chipIdle;
        }),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? OfficeAppColors.of(context).onChipSelected
              : Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ),
  );
}

class AppFilterChips<T> extends StatelessWidget {
  const AppFilterChips({
    required this.choices,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<AppChoice<T>> choices;
  final Set<T> selected;
  final ValueChanged<Set<T>> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final choice in choices)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: FilterChip(
              materialTapTargetSize: MaterialTapTargetSize.padded,
              selectedColor: OfficeAppColors.of(context).chipSelected,
              label: Text(choice.label),
              selected: selected.contains(choice.value),
              onSelected: (value) {
                final next = selected.toSet();
                value ? next.add(choice.value) : next.remove(choice.value);
                onChanged(Set.unmodifiable(next));
              },
            ),
          ),
      ],
    ),
  );
}
