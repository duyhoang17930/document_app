import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/features/settings/settings.dart';
import 'package:document_app/engines/docx/src/web/offline_word_webview_pool.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import 'l10n/app_localizations.dart';
import 'navigation/app_router.dart';
import 'services/local_document_library.dart';
import 'services/file_value_store.dart';
import 'services/offline_document_tool_service.dart';
import 'widgets/app_splash_screen.dart';
import 'widgets/app_viewport_background.dart';

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);
final localeProvider = StateProvider<Locale>((ref) => const Locale('en'));
final showThumbnailsProvider = StateProvider<bool>((ref) => false);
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
  bool _showSplash = true;
  bool _splashAnimationFinished = false;
  bool _homeDataReady = false;
  bool _settingsReady = false;

  @override
  void dispose() {
    unawaited(OfflineWordWebViewPool.release());
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_prepareHomeData());
    unawaited(OfflineDocumentToolService.cleanupStalePdfImageStaging());
    unawaited(CunningScannerService.cleanupStaleScans());
    unawaited(OfflineOcrService.cleanupStaleTemporaryFiles());
    _restoreSettings();
  }

  Future<void> _prepareHomeData() async {
    try {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      // Read the reconciled persistent index while the splash is still
      // visible, so Home does not paint a partial first frame while startup
      // recovery or SQLite connection is still in progress.
      await library.repository.list();
    } catch (_) {
      // Keep startup available if storage cannot be read; Home reports its
      // own empty or unavailable state.
    } finally {
      if (mounted) {
        _homeDataReady = true;
        _tryFinishSplash();
      }
    }
  }

  Future<void> _restoreSettings() async {
    try {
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
    } on Object {
      // Provider defaults remain usable if persisted settings cannot be read.
    } finally {
      if (mounted) {
        _settingsReady = true;
        _tryFinishSplash();
      }
    }
  }

  void _finishSplash() {
    _splashAnimationFinished = true;
    _tryFinishSplash();
  }

  void _tryFinishSplash() {
    if (!mounted ||
        !_showSplash ||
        !_splashAnimationFinished ||
        !_homeDataReady ||
        !_settingsReady) {
      return;
    }
    unawaited(OfflineWordWebViewPool.prewarm());
    setState(() => _showSplash = false);
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    if (_showSplash) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        builder: (context, child) =>
            AppViewportBackground(child: child ?? const SizedBox.shrink()),
        home: AppSplashScreen(
          isVietnamese: locale.languageCode == 'vi',
          onFinished: _finishSplash,
        ),
      );
    }
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'DocumentApp',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) =>
          AppViewportBackground(child: child ?? const SizedBox.shrink()),
    );
  }
}
