import 'package:flutter/material.dart';

/// Give Word's floating controls the same light/dark surface as the app.
Widget wordPopupContent(BuildContext context, WidgetBuilder builder) {
  final inherited = Theme.of(context);
  final colors = inherited.colorScheme;
  return Theme(
    data: inherited.copyWith(
      colorScheme: colors,
      textTheme: inherited.textTheme.apply(
        bodyColor: colors.onSurface,
        displayColor: colors.onSurface,
      ),
      popupMenuTheme: inherited.popupMenuTheme.copyWith(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: colors.onSurface),
      ),
      dialogTheme: inherited.dialogTheme.copyWith(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: inherited.bottomSheetTheme.copyWith(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
    ),
    child: Builder(builder: builder),
  );
}
