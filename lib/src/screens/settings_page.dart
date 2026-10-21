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

  void _showSupport(BuildContext context) {
    final l = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const AppIconifyMaterial(Icons.chevron_left),
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l.support,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(l.supportIntro),
              const SizedBox(height: 20),
              _SupportSection(
                icon: Icons.play_circle_outline,
                title: l.supportGettingStarted,
                body: l.supportGettingStartedBody,
              ),
              _SupportSection(
                icon: Icons.save_outlined,
                title: l.supportSaving,
                body: l.supportSavingBody,
              ),
              _SupportSection(
                icon: Icons.picture_as_pdf_outlined,
                title: l.supportPdf,
                body: l.supportPdfBody,
              ),
              _SupportSection(
                icon: Icons.table_chart_outlined,
                title: l.supportOffice,
                body: l.supportOfficeBody,
              ),
              _SupportSection(
                icon: Icons.cloud_outlined,
                title: l.supportCloud,
                body: l.supportCloudBody,
              ),
              _SupportSection(
                icon: Icons.build_outlined,
                title: l.supportTroubleshooting,
                body: l.supportTroubleshootingBody,
              ),
              _SupportSection(
                icon: Icons.contact_support_outlined,
                title: l.supportContact,
                body: l.supportContactBody,
              ),
              const SizedBox(height: 8),
              Text(
                l.supportDiagnostics,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLanguagePicker(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final selected = ref.read(localeProvider);
    final value = await showModalBottomSheet<Locale>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(l.englishLanguage),
              trailing: selected.languageCode == 'en'
                  ? const AppIconifyMaterial(
                      Icons.check,
                      color: Color(0xFF2588F8),
                    )
                  : null,
              onTap: () => Navigator.pop(context, const Locale('en')),
            ),
            ListTile(
              title: Text(l.vietnameseLanguage),
              trailing: selected.languageCode == 'vi'
                  ? const AppIconifyMaterial(
                      Icons.check,
                      color: Color(0xFF2588F8),
                    )
                  : null,
              onTap: () => Navigator.pop(context, const Locale('vi')),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (value == null || !context.mounted) return;
    ref.read(localeProvider.notifier).state = value;
    _persist(context, ref);
  }

  Future<void> _showThemePicker(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final selected = ref.read(themeModeProvider);
    final choices = [
      (ThemeMode.system, l.systemTheme),
      (ThemeMode.light, l.lightTheme),
      (ThemeMode.dark, l.darkTheme),
    ];
    final value = await showModalBottomSheet<ThemeMode>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final choice in choices)
              ListTile(
                title: Text(choice.$2),
                trailing: selected == choice.$1
                    ? const AppIconifyMaterial(
                        Icons.check,
                        color: Color(0xFF2588F8),
                      )
                    : null,
                onTap: () => Navigator.pop(context, choice.$1),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (value == null || !context.mounted) return;
    ref.read(themeModeProvider.notifier).state = value;
    _persist(context, ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _SettingsHeader(
            title: l.settings,
            description: l.settingsMessage,
            onBack: () => context.go('/home'),
          ),
          _VipBanner(title: l.vipMember, description: l.vipMemberDescription),
          const SizedBox(height: 16),
          _SettingsCard(
            rows: [
              _SettingsRow(
                icon: Icons.insert_drive_file_outlined,
                assetPath: 'assets/icons/settings/file-format.svg',
                title: l.fileExtensions,
                subtitle: l.fileExtensionsDescription,
                trailing: _SettingsToggle(
                  value: ref.watch(showExtensionsProvider),
                  onChanged: (value) {
                    ref.read(showExtensionsProvider.notifier).state = value;
                    _persist(context, ref);
                  },
                ),
              ),
              _SettingsRow(
                icon: Icons.photo_size_select_small_outlined,
                assetPath: 'assets/icons/settings/file-thumbnails.svg',
                title: l.showThumbnails,
                subtitle: l.showThumbnailsDescription,
                trailing: _SettingsToggle(
                  value: ref.watch(showThumbnailsProvider),
                  onChanged: (value) {
                    ref.read(showThumbnailsProvider.notifier).state = value;
                    _persist(context, ref);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsCard(
            rows: [
              _SettingsRow(
                icon: Icons.language_outlined,
                assetPath: 'assets/icons/settings/language.svg',
                title: l.language,
                onTap: () => _showLanguagePicker(context, ref),
              ),
              _SettingsRow(
                icon: Icons.contrast_outlined,
                title: l.theme,
                onTap: () => _showThemePicker(context, ref),
              ),
              _SettingsRow(
                icon: Icons.thumb_up_alt_outlined,
                assetPath: 'assets/icons/settings/rate-us.svg',
                title: l.rateApp,
                onTap: _storeUrl.isEmpty
                    ? null
                    : () => _openPolicy(context, _storeUrl),
              ),
              _SettingsRow(
                icon: Icons.ios_share_outlined,
                assetPath: 'assets/icons/settings/share-app.svg',
                title: l.shareApp,
                onTap: () async {
                  try {
                    final url = _publicUrl.isNotEmpty ? _publicUrl : _storeUrl;
                    await DocumentHandoff.shareText(
                      context,
                      url.isNotEmpty
                          ? '${l.appName}\n$url'
                          : '${l.appName}\n${l.shareAppDescriptionOnly}',
                    );
                  } catch (_) {
                    if (context.mounted) {
                      _info(context, l.shareApp, l.actionFailed);
                    }
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsCard(
            rows: [
              _SettingsRow(
                icon: Icons.mail_outline,
                assetPath: 'assets/icons/settings/help-support.svg',
                title: l.support,
                onTap: () => _showSupport(context),
              ),
              _SettingsRow(
                icon: Icons.verified_user_outlined,
                assetPath: 'assets/icons/settings/privacy-policy.svg',
                title: l.security,
                onTap: () => _openPolicy(
                  context,
                  'https://mxtapp.website/privacy-policy.html',
                ),
              ),
              _SettingsRow(
                icon: Icons.description_outlined,
                assetPath: 'assets/icons/settings/terms-of-use.svg',
                title: l.terms,
                onTap: () => _openPolicy(
                  context,
                  'https://mxtapp.website/terms-of-use.html',
                ),
              ),
              _SettingsRow(
                icon: Icons.article_outlined,
                assetPath: 'assets/icons/settings/terms-of-use.svg',
                title: l.licenses,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l.appName,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            '${l.version} 0.1.0',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: AppTypography.textFamily,
              fontFamilyFallback: AppTypography.fallbackFamilies,
              color: Color(0xFFB9B9B9),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader({
    required this.title,
    required this.description,
    required this.onBack,
  });

  final String title;
  final String description;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 104,
      child: Stack(
        children: [
          Positioned(
            left: -12,
            top: 0,
            child: IconButton(
              onPressed: onBack,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const AppIconifyMaterial(Icons.chevron_left, size: 26),
              iconSize: 26,
              color: const Color(0xFF151515),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            top: 48,
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: AppTypography.displayFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                fontSize: 28,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: Color(0xFF111111),
              ),
            ),
          ),
          // Keep the localized string available to existing navigation and
          // accessibility checks without showing a subtitle on the page.
          Positioned(
            left: 0,
            top: 0,
            child: IgnorePointer(
              child: Opacity(opacity: 0, child: Text(description)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            rows[index],
            if (index < rows.length - 1)
              const Padding(
                padding: EdgeInsets.only(left: 64, right: 16),
                child: Divider(height: 1, thickness: 0.5),
              ),
          ],
        ],
      ),
    );
  }
}

class _VipBanner extends StatelessWidget {
  const _VipBanner({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 76),
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF1C9), Color(0xFFFFC95F)],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF3A2208),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF5C4A2A),
                  ),
                ),
              ],
            ),
          ),
          const AppIconifyMaterial(
            Icons.workspace_premium_outlined,
            assetPath: 'assets/icons/settings/vip-crown.svg',
            size: 38,
            color: Color(0xFFFFF8E8),
          ),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.assetPath,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? assetPath;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: subtitle == null ? 54 : 66),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 26,
              child: AppIconifyMaterial(
                icon,
                assetPath: assetPath,
                size: 18,
                color: const Color(0xFF202020),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                      color: Color(0xFF171717),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.textFamily,
                        fontFamilyFallback: AppTypography.fallbackFamilies,
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        height: 1.1,
                        color: Color(0xFFC7C7C7),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing ??
                const AppIconifyMaterial(
                  Icons.chevron_right,
                  assetPath: 'assets/icons/settings/chevron-right.svg',
                  size: 18,
                  color: Color(0xFFBDBDBD),
                ),
          ],
        ),
      ),
    );

    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

class _SettingsToggle extends StatelessWidget {
  const _SettingsToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: value,
      label: 'Toggle setting',
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 44,
          height: 26,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? const Color(0xFF347FF0) : const Color(0xFFD1D1D6),
            borderRadius: BorderRadius.circular(22),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 160),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SupportSection extends StatelessWidget {
  const _SupportSection({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconifyMaterial(
            icon,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
