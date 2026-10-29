import 'dart:convert';

import 'package:document_app/core/document_app_core.dart';

enum ThemePreference { system, light, dark }

final class SettingsSnapshot {
  const SettingsSnapshot({
    this.languageCode = 'en',
    this.theme = ThemePreference.system,
    this.showThumbnails = false,
    this.showExtensions = true,
    this.biometricLock = false,
  });

  final String languageCode;
  final ThemePreference theme;
  final bool showThumbnails;
  final bool showExtensions;
  final bool biometricLock;

  SettingsSnapshot copyWith({
    String? languageCode,
    ThemePreference? theme,
    bool? showThumbnails,
    bool? showExtensions,
    bool? biometricLock,
  }) {
    return SettingsSnapshot(
      languageCode: languageCode ?? this.languageCode,
      theme: theme ?? this.theme,
      showThumbnails: showThumbnails ?? this.showThumbnails,
      showExtensions: showExtensions ?? this.showExtensions,
      biometricLock: biometricLock ?? this.biometricLock,
    );
  }
}

abstract interface class SettingsRepository {
  Future<SettingsSnapshot> load();

  Future<void> save(SettingsSnapshot settings);
}

final class SecureSettingsRepository implements SettingsRepository {
  const SecureSettingsRepository(this.store);

  static const _key = 'document_app.settings';
  final SecureValueStore store;

  @override
  Future<SettingsSnapshot> load() async {
    final encoded = await store.read(_key);
    if (encoded == null) return const SettingsSnapshot();
    Object? decoded;
    try {
      decoded = jsonDecode(encoded);
    } on FormatException {
      return const SettingsSnapshot();
    }

    if (decoded is! Map<String, dynamic>) {
      return const SettingsSnapshot();
    }

    // Validate each value independently so one stale field cannot discard
    // other valid settings.
    return SettingsSnapshot(
      languageCode: _languageCode(decoded['languageCode']),
      theme: _themePreference(decoded['theme']),
      showThumbnails: _boolean(decoded['showThumbnails'], fallback: false),
      showExtensions: _boolean(decoded['showExtensions'], fallback: true),
      biometricLock: _boolean(decoded['biometricLock'], fallback: false),
    );
  }

  static String _languageCode(Object? value) => value == 'vi' ? 'vi' : 'en';

  static ThemePreference _themePreference(Object? value) {
    if (value is String) {
      for (final preference in ThemePreference.values) {
        if (preference.name == value) return preference;
      }
    }
    return ThemePreference.system;
  }

  static bool _boolean(Object? value, {required bool fallback}) =>
      value is bool ? value : fallback;

  @override
  Future<void> save(SettingsSnapshot settings) {
    return store.write(
      _key,
      jsonEncode({
        'languageCode': settings.languageCode,
        'theme': settings.theme.name,
        'showThumbnails': settings.showThumbnails,
        'showExtensions': settings.showExtensions,
        'biometricLock': settings.biometricLock,
      }),
    );
  }
}
