import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/features/settings/settings.dart';

import 'l10n/app_localizations.dart';
import 'navigation/app_router.dart';
import 'services/file_value_store.dart';

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);
final localeProvider = StateProvider<Locale>((ref) => const Locale('en'));
final showThumbnailsProvider = StateProvider<bool>((ref) => true);
final showExtensionsProvider = StateProvider<bool>((ref) => true);
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SecureSettingsRepository(FileValueStore()),
);
final routerProvider = Provider<GoRouter>((ref) => buildAppRouter());

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProviderScope(child: DocumentApp());
  }
}

class DocumentApp extends ConsumerStatefulWidget {
  const DocumentApp({super.key});

  @override
  ConsumerState<DocumentApp> createState() => _DocumentAppState();
}

class _DocumentAppState extends ConsumerState<DocumentApp> {
  @override
  void initState() {
    super.initState();
    _restoreSettings();
  }

  Future<void> _restoreSettings() async {
    final settings = await ref.read(settingsRepositoryProvider).load();
    if (!mounted) return;
    final languageCode = switch (settings.languageCode) {
      'vi' => 'vi',
      _ => 'en',
    };
    ref.read(localeProvider.notifier).state = Locale(languageCode);
    ref.read(themeModeProvider.notifier).state = switch (settings.theme) {
      ThemePreference.system => ThemeMode.system,
      ThemePreference.light => ThemeMode.light,
      ThemePreference.dark => ThemeMode.dark,
    };
    ref.read(showThumbnailsProvider.notifier).state = settings.showThumbnails;
    ref.read(showExtensionsProvider.notifier).state = settings.showExtensions;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'DocumentApp',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      locale: ref.watch(localeProvider),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
        DefaultCupertinoLocalizations.delegate,
      ],
      routerConfig: ref.watch(routerProvider),
    );
  }
}
