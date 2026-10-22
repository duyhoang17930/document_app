import 'package:flutter/material.dart';

/// Semantic main-app colors. Editor canvases deliberately do not use the gradient.
@immutable
class OfficeAppColors extends ThemeExtension<OfficeAppColors> {
  const OfficeAppColors({
    required this.backgroundStart,
    required this.backgroundEnd,
    required this.accentBorder,
    required this.card,
    required this.divider,
    required this.shadow,
    required this.chipSelected,
    required this.onChipSelected,
    required this.chipIdle,
    required this.editorCanvas,
    required this.editorChrome,
    required this.onEditorChrome,
    required this.editorDivider,
    required this.editorSelection,
    required this.onEditorSelection,
  });

  factory OfficeAppColors.fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return OfficeAppColors(
      backgroundStart: dark ? const Color(0xFF0D2138) : const Color(0xFFEAF2FF),
      backgroundEnd: dark ? const Color(0xFF10233B) : const Color(0xFFEBF3FE),
      accentBorder: dark
          ? scheme.primary.withValues(alpha: .34)
          : scheme.primary.withValues(alpha: .20),
      card: dark ? scheme.surfaceContainer : Colors.white,
      divider: scheme.outlineVariant.withValues(alpha: .35),
      shadow: dark ? const Color(0x33000000) : const Color(0x120B2447),
      chipSelected: scheme.primaryContainer,
      onChipSelected: scheme.onPrimaryContainer,
      chipIdle: scheme.surfaceContainerLow,
      editorCanvas: scheme.surfaceContainerLow,
      editorChrome: dark ? scheme.surfaceContainer : Colors.white,
      onEditorChrome: scheme.onSurface,
      editorDivider: scheme.outlineVariant,
      editorSelection: scheme.primaryContainer,
      onEditorSelection: scheme.onPrimaryContainer,
    );
  }

  static OfficeAppColors of(BuildContext context) =>
      Theme.of(context).extension<OfficeAppColors>() ??
      OfficeAppColors.fromScheme(Theme.of(context).colorScheme);

  final Color backgroundStart;
  final Color backgroundEnd;
  final Color accentBorder;
  final Color card;
  final Color divider;
  final Color shadow;
  final Color chipSelected;
  final Color onChipSelected;
  final Color chipIdle;
  final Color editorCanvas;
  final Color editorChrome;
  final Color onEditorChrome;
  final Color editorDivider;
  final Color editorSelection;
  final Color onEditorSelection;

  @override
  OfficeAppColors copyWith({
    Color? backgroundStart,
    Color? backgroundEnd,
    Color? accentBorder,
    Color? card,
    Color? divider,
    Color? shadow,
    Color? chipSelected,
    Color? onChipSelected,
    Color? chipIdle,
    Color? editorCanvas,
    Color? editorChrome,
    Color? onEditorChrome,
    Color? editorDivider,
    Color? editorSelection,
    Color? onEditorSelection,
  }) => OfficeAppColors(
    backgroundStart: backgroundStart ?? this.backgroundStart,
    backgroundEnd: backgroundEnd ?? this.backgroundEnd,
    accentBorder: accentBorder ?? this.accentBorder,
    card: card ?? this.card,
    divider: divider ?? this.divider,
    shadow: shadow ?? this.shadow,
    chipSelected: chipSelected ?? this.chipSelected,
    onChipSelected: onChipSelected ?? this.onChipSelected,
    chipIdle: chipIdle ?? this.chipIdle,
    editorCanvas: editorCanvas ?? this.editorCanvas,
    editorChrome: editorChrome ?? this.editorChrome,
    onEditorChrome: onEditorChrome ?? this.onEditorChrome,
    editorDivider: editorDivider ?? this.editorDivider,
    editorSelection: editorSelection ?? this.editorSelection,
    onEditorSelection: onEditorSelection ?? this.onEditorSelection,
  );

  @override
  OfficeAppColors lerp(OfficeAppColors? other, double t) {
    if (other == null) return this;
    return OfficeAppColors(
      backgroundStart: Color.lerp(backgroundStart, other.backgroundStart, t)!,
      backgroundEnd: Color.lerp(backgroundEnd, other.backgroundEnd, t)!,
      accentBorder: Color.lerp(accentBorder, other.accentBorder, t)!,
      card: Color.lerp(card, other.card, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      chipSelected: Color.lerp(chipSelected, other.chipSelected, t)!,
      onChipSelected: Color.lerp(onChipSelected, other.onChipSelected, t)!,
      chipIdle: Color.lerp(chipIdle, other.chipIdle, t)!,
      editorCanvas: Color.lerp(editorCanvas, other.editorCanvas, t)!,
      editorChrome: Color.lerp(editorChrome, other.editorChrome, t)!,
      onEditorChrome: Color.lerp(onEditorChrome, other.onEditorChrome, t)!,
      editorDivider: Color.lerp(editorDivider, other.editorDivider, t)!,
      editorSelection: Color.lerp(editorSelection, other.editorSelection, t)!,
      onEditorSelection: Color.lerp(
        onEditorSelection,
        other.onEditorSelection,
        t,
      )!,
    );
  }
}

abstract final class AppLayout {
  static const double minHitTarget = 48;
  static const double tabletBreakpoint = 600;
  static const double maxContentWidth = 1200;
  static const EdgeInsets pagePadding = EdgeInsets.all(16);
  static const EdgeInsets safeAreaMinimum = EdgeInsets.only(bottom: 8);
}
