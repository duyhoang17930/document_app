import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app_design_system/design_system.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(l10n.welcome, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.welcomeMessage),
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          onPressed: () => context.go('/files'),
          icon: const Icon(Icons.folder_open_outlined),
          label: Text(l10n.openFiles),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.recentDocuments,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.md),
        AppEmptyState(
          icon: Icons.description_outlined,
          title: l10n.recentDocuments,
          message: l10n.noRecentDocuments,
        ),
      ],
    );
  }
}

class FilesPage extends StatelessWidget {
  const FilesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppEmptyState(
      icon: Icons.folder_open_outlined,
      title: l10n.files,
      message: l10n.comingSoon,
      action: FilledButton.icon(
        onPressed: () {},
        icon: const Icon(Icons.file_upload_outlined),
        label: Text(l10n.importFile),
      ),
    );
  }
}

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = [
      (Icons.document_scanner_outlined, l10n.scanDocument),
      (Icons.picture_as_pdf_outlined, l10n.pdfTool),
      (Icons.print_outlined, l10n.printTool),
      (Icons.ios_share_outlined, l10n.shareTool),
    ];
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(l10n.toolsMessage),
        const SizedBox(height: AppSpacing.lg),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisExtent: 120,
            crossAxisSpacing: AppSpacing.md,
            mainAxisSpacing: AppSpacing.md,
          ),
          itemCount: tools.length,
          itemBuilder: (context, index) => Card(
            child: InkWell(
              borderRadius: AppRadius.card,
              onTap: () {},
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [Icon(tools[index].$1), Text(tools[index].$2)],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class TemplatesPage extends StatelessWidget {
  const TemplatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppEmptyState(
      icon: Icons.dashboard_customize_outlined,
      title: l10n.templates,
      message: l10n.templatesMessage,
    );
  }
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
        leading: BackButton(onPressed: () => context.go('/home')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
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
            onSelectionChanged: (value) =>
                ref.read(themeModeProvider.notifier).state = value.first,
          ),
        ],
      ),
    );
  }
}

class ErrorPage extends StatelessWidget {
  const ErrorPage({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Center(child: Text(message)));
  }
}
