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
      Theme.of(context).brightness == Brightness.light
      ? Colors.white
      : Theme.of(context).colorScheme.surface;
  static const blue = AppTheme.blue;
  static const selected = Color(0xFFE8F1FF);
  static const radius = BorderRadius.all(Radius.circular(10));
  static Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 180);
}

String wordPaletteName(BuildContext context, String name) =>
    wordStrings(context).wordColorName(switch (name) {
      'Đen' => 'black',
      'Xám đậm' => 'gray',
      'Đỏ' => 'red',
      'Xanh lam' => 'blue',
      'Xanh lục' => 'green',
      'Cam' => 'orange',
      'Tím' => 'purple',
      'Không màu' => 'none',
      'Vàng' => 'yellow',
      'Xanh lá sáng' => 'lime',
      'Xanh lơ' => 'cyan',
      'Hồng' => 'magenta',
      'Vàng đậm' => 'darkYellow',
      _ => 'other',
    });
