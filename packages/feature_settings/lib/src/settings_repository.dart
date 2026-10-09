import 'dart:convert';

import 'package:document_app_core/document_app_core.dart';

enum ThemePreference { system, light, dark }

final class SettingsSnapshot {
  const SettingsSnapshot({
    this.languageCode = 'en',
    this.theme = ThemePreference.system,
    this.showThumbnails = true,
    this.networkConversionConsent = false,
    this.biometricLock = false,
  });

  final String languageCode;
  final ThemePreference theme;
  final bool showThumbnails;
  final bool networkConversionConsent;
  final bool biometricLock;

  SettingsSnapshot copyWith({
    String? languageCode,
    ThemePreference? theme,
    bool? showThumbnails,
    bool? networkConversionConsent,
    bool? biometricLock,
  }) {
    return SettingsSnapshot(
      languageCode: languageCode ?? this.languageCode,
      theme: theme ?? this.theme,
      showThumbnails: showThumbnails ?? this.showThumbnails,
      networkConversionConsent:
          networkConversionConsent ?? this.networkConversionConsent,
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
    try {
      final json = jsonDecode(encoded);
      if (json is! Map<String, dynamic>) return const SettingsSnapshot();
      return SettingsSnapshot(
        languageCode: json['languageCode'] as String? ?? 'en',
        theme: ThemePreference.values.byName(
          json['theme'] as String? ?? ThemePreference.system.name,
        ),
        showThumbnails: json['showThumbnails'] as bool? ?? true,
        networkConversionConsent:
            json['networkConversionConsent'] as bool? ?? false,
        biometricLock: json['biometricLock'] as bool? ?? false,
      );
    } on FormatException {
      return const SettingsSnapshot();
    } on ArgumentError {
      return const SettingsSnapshot();
    }
  }

  @override
  Future<void> save(SettingsSnapshot settings) {
    return store.write(
      _key,
      jsonEncode({
        'languageCode': settings.languageCode,
        'theme': settings.theme.name,
        'showThumbnails': settings.showThumbnails,
        'networkConversionConsent': settings.networkConversionConsent,
        'biometricLock': settings.biometricLock,
      }),
    );
  }
}
