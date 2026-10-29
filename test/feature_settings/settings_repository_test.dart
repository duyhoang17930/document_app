import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/features/settings/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round-trips preferences through the secure value boundary', () async {
    final repository = SecureSettingsRepository(InMemorySecureValueStore());
    const original = SettingsSnapshot(
      languageCode: 'vi',
      theme: ThemePreference.dark,
      showThumbnails: false,
      showExtensions: false,
      biometricLock: true,
    );

    await repository.save(original);
    final loaded = await repository.load();

    expect(loaded.languageCode, 'vi');
    expect(loaded.theme, ThemePreference.dark);
    expect(loaded.showThumbnails, isFalse);
    expect(loaded.showExtensions, isFalse);
    expect(loaded.biometricLock, isTrue);
  });

  test('preserves an explicitly enabled thumbnail preference', () async {
    final repository = SecureSettingsRepository(InMemorySecureValueStore());
    await repository.save(const SettingsSnapshot(showThumbnails: true));

    expect((await repository.load()).showThumbnails, isTrue);
  });

  test('missing preferences default thumbnails to off', () async {
    final repository = SecureSettingsRepository(InMemorySecureValueStore());

    expect(const SettingsSnapshot().showThumbnails, isFalse);
    expect((await repository.load()).showThumbnails, isFalse);
  });

  test(
    'recovers invalid fields without discarding valid preferences',
    () async {
      final store = InMemorySecureValueStore();
      const encoded =
          '{"languageCode":"fr","theme":"dark","showThumbnails":"yes",'
          '"showExtensions":false,"biometricLock":true,"futureField":42}';
      await store.write('document_app.settings', encoded);
      final repository = SecureSettingsRepository(store);
      final loaded = await repository.load();

      expect(loaded.languageCode, 'en');
      expect(loaded.theme, ThemePreference.dark);
      expect(loaded.showThumbnails, isFalse);
      expect(loaded.showExtensions, isFalse);
      expect(loaded.biometricLock, isTrue);
      // Loading a recovered snapshot must not overwrite the malformed source.
      expect(await store.read('document_app.settings'), encoded);
    },
  );

  test(
    'null, missing and wrong-type fields use only their own defaults',
    () async {
      final store = InMemorySecureValueStore();
      await store.write(
        'document_app.settings',
        '{"languageCode":"vi","theme":null,"showThumbnails":null,'
            '"showExtensions":0}',
      );

      final loaded = await SecureSettingsRepository(store).load();

      expect(loaded.languageCode, 'vi');
      expect(loaded.theme, ThemePreference.system);
      expect(loaded.showThumbnails, isFalse);
      expect(loaded.showExtensions, isTrue);
      expect(loaded.biometricLock, isFalse);
    },
  );

  test(
    'malformed JSON and unsupported root values return safe defaults',
    () async {
      for (final encoded in ['{broken', 'null', '[]', '"legacy"']) {
        final store = InMemorySecureValueStore();
        await store.write('document_app.settings', encoded);

        expect(
          await SecureSettingsRepository(store).load(),
          const SettingsSnapshot(),
          reason: 'Stored value: $encoded',
        );
      }
    },
  );
}
