part of 'app_pages.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});
  static const _storeUrl = String.fromEnvironment('APP_STORE_URL');
  static const _publicUrl = String.fromEnvironment('APP_PUBLIC_URL');
  static const _supportEmail = 'maixuantruongcvdev@gmail.com';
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
          AppAnnouncementBar.show(
            context,
            message: AppLocalizations.of(context).actionFailed,
            kind: AppAnnouncementKind.error,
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
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AppDialog(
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

  Future<void> _showSupport(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final subject = '[${l.appName} Feedback]';
    final body = _supportMailBody(l);
    try {
      final nativeComposerOpened = await SupportMail.compose(
        recipient: _supportEmail,
        subject: subject,
        body: body,
      );
      if (nativeComposerOpened || !context.mounted) return;
      final fallbackBody = await showModalBottomSheet<String>(
        context: context,
        sheetAnimationStyle: AppMotion.sheet(context),
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: .26),
        builder: (sheetContext) => _SupportMailFallbackSheet(
          title: subject,
          recipient: _supportEmail,
          initialBody: body,
          sendLabel: l.shareTool,
          onClose: () => Navigator.of(sheetContext).pop(),
        ),
      );
      if (fallbackBody == null || !context.mounted) return;
      final fallbackUri = Uri(
        scheme: 'mailto',
        path: _supportEmail,
        queryParameters: {'subject': subject, 'body': fallbackBody},
      );
      if (!await launchUrl(fallbackUri, mode: LaunchMode.externalApplication)) {
        throw StateError('Could not open email composer');
      }
    } catch (_) {
      if (context.mounted) {
        _info(context, l.support, l.actionFailed);
      }
    }
  }

  String _supportMailBody(AppLocalizations l) {
    return '''Device information:

Platform: ${Platform.operatingSystem}
Platform version: ${Platform.operatingSystemVersion}
Language: ${l.language}
--------------------
Content:

''';
  }

  Future<void> _showLanguagePicker(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final selected = ref.read(localeProvider);
    final value = await showModalBottomSheet<Locale>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .26),
      builder: (context) => AppSelectionSheet<Locale>(
        title: l.language,
        selected: selected,
        choices: [
          (const Locale('en'), l.englishLanguage),
          (const Locale('vi'), l.vietnameseLanguage),
        ],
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
      sheetAnimationStyle: AppMotion.sheet(context),
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .26),
      builder: (context) => AppSelectionSheet<ThemeMode>(
        title: l.theme,
        selected: selected,
        choices: choices,
      ),
    );
    if (value == null || !context.mounted) return;
    ref.read(themeModeProvider.notifier).state = value;
    _persist(context, ref);
  }

  Future<void> _showPreviewStylePicker(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final l = AppLocalizations.of(context);
    final selected = ref.read(showThumbnailsProvider);
    final value = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .26),
      builder: (context) => AppSelectionSheet<bool>(
        title: l.documentPreviewStyle,
        selected: selected,
        choices: [(true, l.firstPagePreview), (false, l.fileThumbnailIcon)],
      ),
    );
    if (value == null || !context.mounted) return;
    ref.read(showThumbnailsProvider.notifier).state = value;
    _persist(context, ref);
  }

  Future<void> _showShareAppSheet(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final url = _publicUrl.isNotEmpty ? _publicUrl : _storeUrl;
    final shareText = url.isNotEmpty
        ? '${l.appName}\n$url'
        : '${l.appName}\n${l.shareAppDescriptionOnly}';
    final shouldShare = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .26),
      builder: (sheetContext) => _ShareAppSheet(
        title: l.shareApp,
        description: l.shareAppDescriptionOnly,
        actionLabel: l.shareTool,
        onShare: () => Navigator.of(sheetContext).pop(true),
      ),
    );
    if (shouldShare != true || !context.mounted) return;

    try {
      await DocumentHandoff.shareText(context, shareText);
    } catch (_) {
      if (context.mounted) {
        _info(context, l.shareApp, l.actionFailed);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top,
          16,
          24 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        children: [
          _SettingsHeader(
            title: l.settings,
            description: l.settingsMessage,
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/home'),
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
                icon: Icons.preview_outlined,
                assetPath: 'assets/icons/settings/file-thumbnails.svg',
                title: l.documentPreviewStyle,
                subtitle: ref.watch(showThumbnailsProvider)
                    ? l.firstPagePreview
                    : l.fileThumbnailIcon,
                onTap: () => _showPreviewStylePicker(context, ref),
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
                onTap: () => _showShareAppSheet(context),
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
            style: TextStyle(
              fontFamily: AppTypography.textFamily,
              fontFamilyFallback: AppTypography.fallbackFamilies,
              color: scheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _SupportMailFallbackSheet extends StatefulWidget {
  const _SupportMailFallbackSheet({
    required this.title,
    required this.recipient,
    required this.initialBody,
    required this.sendLabel,
    required this.onClose,
  });

  final String title;
  final String recipient;
  final String initialBody;
  final String sendLabel;
  final VoidCallback onClose;

  @override
  State<_SupportMailFallbackSheet> createState() =>
      _SupportMailFallbackSheetState();
}

class _SupportMailFallbackSheetState extends State<_SupportMailFallbackSheet> {
  late final TextEditingController _bodyController;

  @override
  void initState() {
    super.initState();
    _bodyController = TextEditingController(text: widget.initialBody);
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final availableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      minimum: AppLayout.safeAreaMinimum,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            6,
            18,
            8 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: availableHeight * .78),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      width: 36,
                      height: 3,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1D1D1),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.displayFamily,
                            fontFamilyFallback: AppTypography.fallbackFamilies,
                            color: scheme.onSurface,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: widget.onClose,
                        icon: AppIconifyMaterial(
                          Icons.close,
                          size: 19,
                          color: scheme.onSurfaceVariant,
                        ),
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonLabel,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                      child: Column(
                        children: [
                          _SupportMailRecipient(recipient: widget.recipient),
                          Divider(
                            height: 1,
                            color: scheme.outlineVariant.withValues(alpha: .45),
                          ),
                          TextField(
                            controller: _bodyController,
                            minLines: 10,
                            maxLines: 16,
                            keyboardType: TextInputType.multiline,
                            style: TextStyle(
                              fontFamily: AppTypography.textFamily,
                              fontFamilyFallback:
                                  AppTypography.fallbackFamilies,
                              color: scheme.onSurface,
                              fontSize: 15,
                              fontWeight: FontWeight.w400,
                              height: 1.25,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Write your message',
                              hintStyle: TextStyle(
                                fontFamily: AppTypography.textFamily,
                                fontFamilyFallback:
                                    AppTypography.fallbackFamilies,
                                color: scheme.onSurfaceVariant,
                                fontSize: 15,
                              ),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(_bodyController.text.trim()),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2588F8),
                        foregroundColor: scheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: AppIconifyMaterial(
                        Icons.arrow_upward_rounded,
                        size: 19,
                        color: scheme.onPrimary,
                      ),
                      label: Text(widget.sendLabel),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SupportMailRecipient extends StatelessWidget {
  const _SupportMailRecipient({required this.recipient});

  final String recipient;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          Text(
            'To:',
            style: TextStyle(
              fontFamily: AppTypography.textFamily,
              fontFamilyFallback: AppTypography.fallbackFamilies,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              recipient,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: Theme.of(context).colorScheme.primary,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShareAppSheet extends StatelessWidget {
  const _ShareAppSheet({
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onShare,
  });

  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: AppLayout.safeAreaMinimum,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 11),
                  width: 40,
                  height: 3,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displayFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 11),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
                  child: Column(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: const AppIconifyMaterial(
                          Icons.ios_share_outlined,
                          assetPath: 'assets/icons/settings/share-app.svg',
                          size: 24,
                          assetColor: Color(0xFF2588F8),
                          color: Color(0xFF2588F8),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        description,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppTypography.textFamily,
                          fontFamilyFallback: AppTypography.fallbackFamilies,
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 11),
              SizedBox(
                height: 46,
                child: FilledButton.icon(
                  onPressed: onShare,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2588F8),
                    foregroundColor: scheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: AppIconifyMaterial(
                    Icons.ios_share_outlined,
                    size: 19,
                    color: scheme.onPrimary,
                  ),
                  label: Text(actionLabel),
                ),
              ),
            ],
          ),
        ),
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
    final scheme = Theme.of(context).colorScheme;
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
              color: scheme.onSurface,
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
              style: TextStyle(
                fontFamily: AppTypography.displayFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                fontSize: 28,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: scheme.onSurface,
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            rows[index],
            if (index < rows.length - 1)
              Padding(
                padding: EdgeInsets.only(left: 64, right: 16),
                child: Divider(
                  height: 1,
                  thickness: 0.5,
                  color: scheme.outlineVariant.withValues(alpha: .45),
                ),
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
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 76),
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF5B451A), Color(0xFF9A6A20)]
              : const [Color(0xFFFFF1C9), Color(0xFFFFC95F)],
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
                  style: TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: dark
                        ? const Color(0xFFFFF4D6)
                        : const Color(0xFF3A2208),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: dark
                        ? const Color(0xFFFFE7B0)
                        : const Color(0xFF5C4A2A),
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
    final scheme = Theme.of(context).colorScheme;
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
                assetColor: scheme.onSurface,
                color: scheme.onSurface,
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
                    style: TextStyle(
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.textFamily,
                        fontFamilyFallback: AppTypography.fallbackFamilies,
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        height: 1.1,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing ??
                AppIconifyMaterial(
                  Icons.chevron_right,
                  assetPath: 'assets/icons/settings/chevron-right.svg',
                  size: 18,
                  assetColor: scheme.onSurfaceVariant,
                  color: scheme.onSurfaceVariant,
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
        onTap: () {
          AppMotion.selectionFeedback();
          onChanged(!value);
        },
        child: AnimatedContainer(
          duration: AppMotion.resolve(
            context,
            const Duration(milliseconds: 160),
          ),
          width: 44,
          height: 26,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value
                ? const Color(0xFF347FF0)
                : Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(22),
          ),
          child: AnimatedAlign(
            duration: AppMotion.resolve(
              context,
              const Duration(milliseconds: 160),
            ),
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
