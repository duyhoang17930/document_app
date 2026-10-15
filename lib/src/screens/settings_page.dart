part of 'app_pages.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final showThumbnails = ref.watch(showThumbnailsProvider);
    final showExtensions = ref.watch(showExtensionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const SizedBox.shrink(),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: BackButton(onPressed: () => context.go('/home')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            l10n.settings,
            style: Theme.of(
              context,
            ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(l10n.settingsMessage),
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.language, style: Theme.of(context).textTheme.titleMedium),
          DropdownButton<Locale>(
            value: locale,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: Locale('en'), child: Text('English')),
              DropdownMenuItem(value: Locale('vi'), child: Text('Tiếng Việt')),
            ],
            onChanged: (value) {
              if (value != null) {
                ref.read(localeProvider.notifier).state = value;
                _persist(ref);
              }
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.theme, style: Theme.of(context).textTheme.titleMedium),
          SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l10n.systemTheme),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l10n.lightTheme),
              ),
              ButtonSegment(value: ThemeMode.dark, label: Text(l10n.darkTheme)),
            ],
            selected: {themeMode},
            onSelectionChanged: (value) => _updateTheme(ref, value.first),
          ),
          const SizedBox(height: AppSpacing.xl),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(l10n.fileExtensions),
                  subtitle: Text(l10n.fileExtensionsDescription),
                  value: showExtensions,
                  onChanged: (value) => _updateExtensions(ref, value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: Text(l10n.showThumbnails),
                  subtitle: Text(l10n.showThumbnailsDescription),
                  value: showThumbnails,
                  onChanged: (value) => _updateThumbnails(ref, value),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.star_outline),
                  title: Text(l10n.rateApp),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Thank you for using DocumentApp.'),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.ios_share_outlined),
                  title: Text(l10n.shareApp),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Share sheet is available from a document.',
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.help_outline),
                  title: Text(l10n.support),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _showInfo(context, l10n.support, l10n.settingsMessage),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(l10n.security),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _showInfo(context, l10n.security, l10n.aboutPrivacy),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l10n.terms),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _showInfo(context, l10n.terms, l10n.aboutPrivacy),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.code_outlined),
                  title: Text(l10n.licenses),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: l10n.appName,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '${l10n.version} 0.1.0\n${l10n.aboutPrivacy}',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showInfo(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).close),
          ),
        ],
      ),
    );
  }

  void _updateTheme(WidgetRef ref, ThemeMode value) {
    ref.read(themeModeProvider.notifier).state = value;
    _persist(ref);
  }

  void _updateExtensions(WidgetRef ref, bool value) {
    ref.read(showExtensionsProvider.notifier).state = value;
    _persist(ref);
  }

  void _updateThumbnails(WidgetRef ref, bool value) {
    ref.read(showThumbnailsProvider.notifier).state = value;
    _persist(ref);
  }

  void _persist(WidgetRef ref) {
    final theme = switch (ref.read(themeModeProvider)) {
      ThemeMode.system => ThemePreference.system,
      ThemeMode.light => ThemePreference.light,
      ThemeMode.dark => ThemePreference.dark,
    };
    final snapshot = SettingsSnapshot(
      languageCode: ref.read(localeProvider).languageCode,
      theme: theme,
      showThumbnails: ref.read(showThumbnailsProvider),
      showExtensions: ref.read(showExtensionsProvider),
    );
    ref.read(settingsRepositoryProvider).save(snapshot);
  }
}
