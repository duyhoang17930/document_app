import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import '../l10n/app_localizations_vi.dart';

AppLocalizations wordStrings(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ??
    (Localizations.maybeLocaleOf(context)?.languageCode == 'vi'
        ? AppLocalizationsVi()
        : AppLocalizationsEn());

abstract final class WordUi {
  static Color surface(BuildContext context) =>
      OfficeAppColors.of(context).editorChrome;

  /// The Word chrome follows the bright blue used by the iOS reference UI.
  /// Keep the editor header independent from the app's dark-theme seed color.
  static const editorBlue = Color(0xFF2D6FDD);
  static Color blueColor(BuildContext context) => editorBlue;
  static Color activeColor(BuildContext context) => editorBlue;
  static Color selectedColor(BuildContext context) =>
      OfficeAppColors.of(context).editorSelection;
  static const blue = Color(0xFF2D6EDF);
  static const active = Color(0xFF3478FF);
  static const selected = Color(0xFFE8F1FF);
  static const radius = BorderRadius.all(Radius.circular(10));
  static Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 180);
}

String wordPaletteName(BuildContext context, String name) =>
    wordStrings(context).wordColorName(switch (name) {
      'Black' => 'black',
      'Gray' => 'gray',
      'Red' => 'red',
      'Blue' => 'blue',
      'Green' => 'green',
      'Orange' => 'orange',
      'Purple' => 'purple',
      'No color' => 'none',
      'Yellow' => 'yellow',
      'Lime' => 'lime',
      'Cyan' => 'cyan',
      'Magenta' => 'magenta',
      'Dark yellow' => 'darkYellow',
      _ => 'other',
    });
