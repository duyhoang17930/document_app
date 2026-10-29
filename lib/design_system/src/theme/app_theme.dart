import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'office_app_colors.dart';
import '../widgets/app_back_button.dart';

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double controlGap = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

abstract final class AppRadius {
  static const BorderRadius action = BorderRadius.all(Radius.circular(8));
  static const BorderRadius badge = BorderRadius.all(Radius.circular(12));
  static const BorderRadius thumbnail = BorderRadius.all(Radius.circular(8));
  static const BorderRadius menu = BorderRadius.all(Radius.circular(16));
  static const BorderRadius card = BorderRadius.all(Radius.circular(20));
  static const BorderRadius sheet = BorderRadius.all(Radius.circular(24));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(999));
  static const BorderRadius button = BorderRadius.all(Radius.circular(14));
}

/// Chrome minimums; content and system text scaling may increase these sizes.
abstract final class EditorGeometry {
  static const double headerMinHeight = 56;
  static const double ribbonMinHeight = 72;
  static const double smallIcon = 20;
  static const double icon = 24;
}

abstract final class EditorTypography {
  static const TextStyle control = TextStyle(fontSize: 14, height: 1.25);
  static const TextStyle caption = TextStyle(fontSize: 12, height: 1.3);
}

abstract final class AppTypography {
  static const String displayFamily = 'SF Pro Display';
  static const String textFamily = 'SF Pro Text';
  static const List<String> fallbackFamilies = ['NotoSans'];

  static const TextStyle displayLarge = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: fallbackFamilies,
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: -.8,
  );

  static const TextStyle displayMedium = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: fallbackFamilies,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    letterSpacing: -.6,
  );

  static const TextStyle displaySmall = TextStyle(
    fontFamily: displayFamily,
    fontFamilyFallback: fallbackFamilies,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: -.4,
  );

  static const TextStyle textRegular = TextStyle(
    fontFamily: textFamily,
    fontFamilyFallback: fallbackFamilies,
    fontWeight: FontWeight.w400,
  );

  static const TextStyle textSemibold = TextStyle(
    fontFamily: textFamily,
    fontFamilyFallback: fallbackFamilies,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle textBold = TextStyle(
    fontFamily: textFamily,
    fontFamilyFallback: fallbackFamilies,
    fontWeight: FontWeight.w700,
  );
}

abstract final class AppTheme {
  static const Color blue = Color(0xFF278BFA);
  static const Color actionBlue = Color(0xFF278BFA);
  static const Color navy = Color(0xFF0B2447);
  static const Color paper = Color(0xFFF5F8FC);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: blue,
      brightness: Brightness.light,
    );
    return _base(scheme);
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF8CC8FF),
      brightness: Brightness.dark,
    );
    return _base(scheme);
  }

  static ThemeData _base(ColorScheme scheme) {
    scheme = scheme.copyWith(primary: actionBlue);
    final isDark = scheme.brightness == Brightness.dark;
    return ThemeData(
      colorScheme: scheme,
      extensions: [OfficeAppColors.fromScheme(scheme)],
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const AppBackIcon(),
      ),
      scaffoldBackgroundColor: Colors.transparent,
      useMaterial3: true,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      fontFamily: AppTypography.textFamily,
      fontFamilyFallback: AppTypography.fallbackFamilies,
      textTheme: const TextTheme(
        displayLarge: AppTypography.displayLarge,
        displayMedium: AppTypography.displayMedium,
        displaySmall: AppTypography.displaySmall,
        headlineLarge: TextStyle(
          fontFamily: AppTypography.displayFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: 34,
          fontWeight: FontWeight.w700,
          letterSpacing: -.8,
        ),
        headlineMedium: TextStyle(
          fontFamily: AppTypography.displayFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -.5,
        ),
        headlineSmall: TextStyle(
          fontFamily: AppTypography.displayFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: TextStyle(
          fontFamily: AppTypography.textFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: TextStyle(
          fontFamily: AppTypography.textFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        titleSmall: AppTypography.textSemibold,
        bodyLarge: TextStyle(
          fontFamily: AppTypography.textFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: 16,
          fontWeight: FontWeight.w400,
          height: 1.35,
        ),
        bodyMedium: AppTypography.textRegular,
        bodySmall: AppTypography.textRegular,
        labelLarge: AppTypography.textSemibold,
        labelMedium: AppTypography.textSemibold,
        labelSmall: AppTypography.textRegular,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.brightness == Brightness.light
            ? Colors.white
            : scheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: AppRadius.button,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.button,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.button,
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.brightness == Brightness.light
            ? Colors.white
            : scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: isDark ? scheme.surface : Colors.white,
          systemNavigationBarIconBrightness: isDark
              ? Brightness.light
              : Brightness.dark,
          systemNavigationBarDividerColor: Colors.transparent,
        ),
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.displayFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          color: scheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: scheme.brightness == Brightness.light
            ? Colors.white
            : scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 78,
        backgroundColor: scheme.brightness == Brightness.light
            ? Colors.white.withValues(alpha: .94)
            : scheme.surface,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: const WidgetStatePropertyAll(
          AppTypography.textSemibold,
        ),
      ),
    );
  }
}
