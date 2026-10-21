import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import '../l10n/app_localizations.dart';
import '../services/local_document_library.dart';

class AppShell extends StatelessWidget {
  const AppShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  int get _selectedIndex => location.startsWith('/templates')
      ? 3
      : switch (location) {
          '/files' => 1,
          '/tools' => 2,
          '/templates' => 3,
          _ => 0,
        };

  void _goToIndex(BuildContext context, int index) {
    const paths = ['/home', '/files', '/tools', '/templates'];
    context.go(paths[index]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isTools = location == '/tools';
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppLayout.tabletBreakpoint;
        final content = SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.maxContentWidth,
              ),
              child: child,
            ),
          ),
        );
        if (wide) {
          return AppGradientBackground(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: Row(
                children: [
                  NavigationRail(
                    scrollable: true,
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (index) =>
                        _goToIndex(context, index),
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                      child: IconButton(
                        tooltip: l10n.create,
                        onPressed: () => _showCreateSheet(context),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ),
                    destinations: _destinations(l10n)
                        .map(
                          (item) => NavigationRailDestination(
                            icon: Icon(item.icon),
                            selectedIcon: Icon(item.selectedIcon),
                            label: Text(item.label),
                          ),
                        )
                        .toList(),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Column(
                      children: [
                        if (!isTools)
                          _AppHeader(title: _title(l10n), l10n: l10n),
                        Expanded(child: content),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Scaffold(
          backgroundColor: Colors.transparent,
          extendBodyBehindAppBar: true,
          appBar: isTools ? null : _AppHeader(title: _title(l10n), l10n: l10n),
          body: AppGradientBackground(child: content),
          bottomNavigationBar: Material(
            color: OfficeAppColors.of(context).card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (var slot = 0; slot < 5; slot++)
                      if (slot == 2)
                        Expanded(
                          child: Center(
                            heightFactor: 1,
                            child: IconButton.filled(
                              tooltip: l10n.create,
                              style: IconButton.styleFrom(
                                minimumSize: const Size(56, 56),
                              ),
                              onPressed: () => _showCreateSheet(context),
                              icon: const Icon(Icons.add, size: 30),
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: _navigationItem(
                            context,
                            slot < 2 ? slot : slot - 1,
                            l10n,
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _title(AppLocalizations l10n) => switch (_selectedIndex) {
    2 => l10n.tools,
    _ => '',
  };

  Widget _navigationItem(
    BuildContext context,
    int index,
    AppLocalizations l10n,
  ) {
    final item = _destinations(l10n)[index];
    final active = index == _selectedIndex;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: active,
      button: true,
      label: item.label,
      child: InkWell(
        onTap: () => _goToIndex(context, index),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  active ? item.selectedIcon : item.icon,
                  color: active ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(height: 4),
                Text(
                  item.label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: active ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<_NavItem> _destinations(AppLocalizations l10n) => [
    _NavItem(l10n.home, AppIcons.home, Icons.home),
    _NavItem(l10n.files, AppIcons.files, Icons.folder),
    _NavItem(l10n.tools, Icons.build_outlined, Icons.build),
    _NavItem(
      l10n.templates,
      Icons.dashboard_customize_outlined,
      Icons.dashboard_customize,
    ),
  ];

  Future<void> _showCreateSheet(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(l10n.createDocument),
              onTap: () {
                Navigator.pop(context);
                context.go('/templates');
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: Text(l10n.openFiles),
              onTap: () async {
                Navigator.pop(context);
                final item = await context.push<Object>('/pick-file');
                if (context.mounted && item != null) {
                  context.push('/editor', extra: item);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: Text(l10n.scanDocument),
              onTap: () async {
                Navigator.pop(context);
                try {
                  final pages = await const CunningScannerService().scan();
                  if (context.mounted && pages.isNotEmpty) {
                    context.push('/scan-review', extra: pages);
                  }
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(AppLocalizations.of(context).scanFailed),
                      ),
                    );
                  }
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.file_upload_outlined),
              title: Text(l10n.importFile),
              onTap: () async {
                Navigator.pop(context);
                await _importFile(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importFile(BuildContext context) async {
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.custom,
        allowedExtensions: const [
          'docx',
          'xlsx',
          'pptx',
          'pdf',
          'jpg',
          'jpeg',
          'png',
        ],
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final bytes =
          picked.bytes ??
          (picked.path == null ? null : await File(picked.path!).readAsBytes());
      if (bytes == null) return;
      final library = LocalDocumentLibrary.instance;
      final service = await library.initialize();
      if (service == null) throw StateError('Local storage is unavailable.');
      final item = await service.importBytes(bytes: bytes, name: picked.name);
      await library.repository.save(item);
      await library.persistMetadata();
      if (context.mounted) context.go('/files');
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).importFailed)),
        );
      }
    }
  }
}

class _AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const _AppHeader({required this.title, required this.l10n});

  final String title;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final toolsHeader = title.isNotEmpty;
    return AppBar(
      toolbarHeight: toolsHeader ? 92 : kToolbarHeight,
      centerTitle: toolsHeader,
      backgroundColor: toolsHeader
          ? Colors.white.withValues(alpha: .76)
          : Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: toolsHeader
          ? const Border(bottom: BorderSide(color: Color(0xFFC8C8C8)))
          : null,
      title: Text(
        title,
        style: toolsHeader
            ? const TextStyle(
                fontFamily: AppTypography.displayFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: Color(0xFF111111),
                fontSize: 18,
                fontWeight: FontWeight.w600,
                height: 1.333,
                letterSpacing: -0.4,
              )
            : null,
      ),
      actions: [
        Padding(
          padding: EdgeInsets.only(right: toolsHeader ? 13 : 0),
          child: AppSettingsButton(
            label: l10n.settings,
            onPressed: () => context.go('/settings'),
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(title.isNotEmpty ? 92 : kToolbarHeight);
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
