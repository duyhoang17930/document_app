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

  test('invalid persisted settings fail closed to defaults', () async {
    final store = InMemorySecureValueStore();
    await store.write('document_app.settings', '{"theme":"unknown"}');
    final loaded = await SecureSettingsRepository(store).load();

    expect(loaded.theme, ThemePreference.system);
    expect(loaded.showThumbnails, isFalse);
  });
}
