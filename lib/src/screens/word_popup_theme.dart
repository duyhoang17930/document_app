import 'package:flutter/material.dart';

import 'package:document_app/design_system/design_system.dart';

/// Word's white toolbars use light floating controls even with a dark app theme.
/// Scope both the surface and foreground colors together to retain contrast.
Widget wordPopupContent(BuildContext context, WidgetBuilder builder) {
  final inherited = Theme.of(context);
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1B5EBE),
    brightness: Brightness.light,
  ).copyWith(surface: Colors.white);
  return Theme(
    data: ThemeData(
      useMaterial3: inherited.useMaterial3,
      colorScheme: colors,
      fontFamily: AppTypography.textFamily,
      fontFamilyFallback: AppTypography.fallbackFamilies,
      textTheme: inherited.textTheme.apply(
        bodyColor: Colors.black87,
        displayColor: Colors.black87,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        textStyle: AppTypography.textRegular.copyWith(color: Colors.black87),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
    ),
    child: Builder(builder: builder),
  );
}
