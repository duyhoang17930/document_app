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
    final isHome = location == '/home';
    final isFiles = location == '/files';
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
                        if (!isHome && !isFiles && !isTools)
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
          appBar: isHome || isFiles || isTools
              ? null
              : _AppHeader(title: _title(l10n), l10n: l10n),
          body: AppGradientBackground(child: content),
          bottomNavigationBar: _MobileBottomNavigation(
            selectedIndex: _selectedIndex,
            items: _destinations(l10n),
            createLabel: l10n.create,
            onDestinationSelected: (index) => _goToIndex(context, index),
            onCreate: () => _showCreateSheet(context),
          ),
        );
      },
    );
  }

  String _title(AppLocalizations l10n) => switch (_selectedIndex) {
    2 => l10n.tools,
    _ => '',
  };

  List<_NavItem> _destinations(AppLocalizations l10n) => [
    _NavItem(l10n.home, Icons.home_outlined, AppIcons.home),
    _NavItem(l10n.files, Icons.folder_outlined, AppIcons.files),
    _NavItem(l10n.tools, Icons.handyman_outlined, AppIcons.tools),
    _NavItem(l10n.templates, Icons.dashboard_outlined, AppIcons.templates),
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

class _MobileBottomNavigation extends StatelessWidget {
  const _MobileBottomNavigation({
    required this.selectedIndex,
    required this.items,
    required this.createLabel,
    required this.onDestinationSelected,
    required this.onCreate,
  });

  final int selectedIndex;
  final List<_NavItem> items;
  final String createLabel;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 79,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Row(
                  children: [
                    _item(context, 0),
                    const SizedBox(width: 12),
                    _item(context, 1),
                    const Spacer(),
                    _item(context, 2),
                    const SizedBox(width: 12),
                    _item(context, 3),
                  ],
                ),
              ),
              Positioned(
                top: -18,
                left: 0,
                right: 0,
                child: Center(
                  child: Semantics(
                    button: true,
                    label: createLabel,
                    child: Material(
                      color: const Color(0xFF278BFA),
                      elevation: 6,
                      shadowColor: const Color(0x2B2E92F7),
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: onCreate,
                        customBorder: const CircleBorder(),
                        child: const SizedBox(
                          width: 60,
                          height: 59,
                          child: Center(child: _CreatePlusIcon()),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int index) {
    final item = items[index];
    final active = index == selectedIndex;
    final color = active ? const Color(0xFF278BFA) : const Color(0xFFC3C3C3);
    return SizedBox(
      width: 70,
      height: 43,
      child: Semantics(
        selected: active,
        button: true,
        label: item.label,
        child: InkWell(
          onTap: () => onDestinationSelected(index),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? item.selectedIcon : item.icon,
                size: 18,
                color: color,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: 70,
                height: 14,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      height: 14 / 12,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreatePlusIcon extends StatelessWidget {
  const _CreatePlusIcon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(23),
      painter: _CreatePlusPainter(),
    );
  }
}

class _CreatePlusPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.square;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawLine(
      Offset(center.dx, 0),
      Offset(center.dx, size.height),
      paint,
    );
    canvas.drawLine(Offset(0, center.dy), Offset(size.width, center.dy), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
