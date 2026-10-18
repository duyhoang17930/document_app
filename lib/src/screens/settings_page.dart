part of 'app_pages.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});
  static const _storeUrl = String.fromEnvironment('APP_STORE_URL');
  static const _publicUrl = String.fromEnvironment('APP_PUBLIC_URL');
  static Future<void> _pendingSave = Future.value();

  void _persist(BuildContext context, WidgetRef ref) {
    final snapshot = SettingsSnapshot(
      languageCode: ref.read(localeProvider).languageCode,
      theme: switch (ref.read(themeModeProvider)) {
        ThemeMode.system => ThemePreference.system,
        ThemeMode.light => ThemePreference.light,
        ThemeMode.dark => ThemePreference.dark,
      },
      showThumbnails: ref.read(showThumbnailsProvider),
      showExtensions: ref.read(showExtensionsProvider),
    );
    final repository = ref.read(settingsRepositoryProvider);
    _pendingSave = _pendingSave.then((_) async {
      try {
        await repository.save(snapshot);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context).actionFailed)),
          );
        }
      }
    });
  }

  Future<void> _openPolicy(BuildContext context, String url) async {
    try {
      if (!await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        throw StateError('Could not open link');
      }
    } catch (_) {
      if (context.mounted) {
        _info(context, AppLocalizations.of(context).actionFailed, url);
      }
    }
  }

  void _info(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/home')),
        title: Text(l.settings),
      ),
      body: AppGradientBackground(
        child: ListView(
          padding: AppLayout.pagePadding,
          children: [
            Text(l.settingsMessage),
            const SizedBox(height: AppSpacing.lg),
            AppSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.language,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  DropdownButton<Locale>(
                    isExpanded: true,
                    value: ref.watch(localeProvider),
                    items: [
                      DropdownMenuItem(
                        value: const Locale('en'),
                        child: Text(l.englishLanguage),
                      ),
                      DropdownMenuItem(
                        value: const Locale('vi'),
                        child: Text(l.vietnameseLanguage),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(localeProvider.notifier).state = v;
                        _persist(context, ref);
                      }
                    },
                  ),
                  Text(l.theme, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  AppSegmentedTabs<ThemeMode>(
                    choices: [
                      AppChoice(ThemeMode.system, l.systemTheme),
                      AppChoice(ThemeMode.light, l.lightTheme),
                      AppChoice(ThemeMode.dark, l.darkTheme),
                    ],
                    selected: ref.watch(themeModeProvider),
                    onSelected: (v) {
                      ref.read(themeModeProvider.notifier).state = v;
                      _persist(context, ref);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppSurface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    title: Text(l.fileExtensions),
                    subtitle: Text(l.fileExtensionsDescription),
                    value: ref.watch(showExtensionsProvider),
                    onChanged: (v) {
                      ref.read(showExtensionsProvider.notifier).state = v;
                      _persist(context, ref);
                    },
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: Text(l.showThumbnails),
                    subtitle: Text(l.showThumbnailsDescription),
                    value: ref.watch(showThumbnailsProvider),
                    onChanged: (v) {
                      ref.read(showThumbnailsProvider.notifier).state = v;
                      _persist(context, ref);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppSurface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.star_outline),
                    title: Text(l.rateApp),
                    subtitle: _storeUrl.isEmpty
                        ? Text(l.storeUnavailable)
                        : null,
                    enabled: _storeUrl.isNotEmpty,
                    onTap: () => _openPolicy(context, _storeUrl),
                  ),
                  ListTile(
                    leading: const Icon(Icons.ios_share),
                    title: Text(l.shareApp),
                    subtitle: _publicUrl.isEmpty && _storeUrl.isEmpty
                        ? Text(l.shareAppUnavailable)
                        : null,
                    enabled: _publicUrl.isNotEmpty || _storeUrl.isNotEmpty,
                    onTap: () async {
                      try {
                        await DocumentHandoff.shareLink(
                          context,
                          _publicUrl.isNotEmpty ? _publicUrl : _storeUrl,
                        );
                      } catch (_) {
                        if (context.mounted) {
                          _info(context, l.shareApp, l.actionFailed);
                        }
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.help_outline),
                    title: Text(l.support),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _info(context, l.support, l.supportMessage),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppSurface(
              padding: EdgeInsets.zero,
              child: ExpansionTile(
                title: Text(l.privacy),
                initiallyExpanded: true,
                children: [
                  ListTile(
                    title: Text(l.security),
                    onTap: () => _openPolicy(
                      context,
                      'https://mxtapp.website/privacy-policy.html',
                    ),
                  ),
                  ListTile(
                    title: Text(l.terms),
                    onTap: () => _openPolicy(
                      context,
                      'https://mxtapp.website/terms-of-use.html',
                    ),
                  ),
                  ListTile(
                    title: Text(l.licenses),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: l.appName,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('${l.version} 0.1.0', textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
