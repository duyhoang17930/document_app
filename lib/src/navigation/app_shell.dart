import 'dart:io';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import '../l10n/app_localizations.dart';
import 'tab_scroll_coordinator.dart';
import '../services/local_document_library.dart';

final homeSelectionMode = ValueNotifier<bool>(false);

class AppShell extends StatefulWidget {
  const AppShell({
    required this.location,
    required this.child,
    this.navigationShell,
    super.key,
  });

  final String location;
  final Widget child;
  final StatefulNavigationShell? navigationShell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final TabScrollCoordinator _scrollCoordinator = TabScrollCoordinator();

  @override
  void dispose() {
    _scrollCoordinator.dispose();
    super.dispose();
  }

  int get _selectedIndex =>
      widget.navigationShell?.currentIndex ??
      (widget.location.startsWith('/templates')
          ? 3
          : switch (widget.location) {
              '/files' => 1,
              '/tools' => 2,
              '/templates' => 3,
              _ => 0,
            });

  void _goToIndex(BuildContext context, int index) {
    AppMotion.selectionFeedback();
    final shell = widget.navigationShell;
    if (shell != null) {
      const paths = ['/home', '/files', '/tools', '/templates'];
      final reselectingRoot =
          index == shell.currentIndex && widget.location == paths[index];
      shell.goBranch(index, initialLocation: index == shell.currentIndex);
      if (reselectingRoot) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || shell.currentIndex != index) return;
          _scrollCoordinator.scrollRootToTop(
            index,
            reduceMotion:
                AppMotion.resolve(context, AppMotion.press) == Duration.zero,
          );
        });
      }
      return;
    }
    const paths = ['/home', '/files', '/tools', '/templates'];
    context.go(paths[index]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isHome = widget.location == '/home';
    final isFiles = widget.location == '/files';
    final isTools = widget.location == '/tools';
    final isSettings = widget.location == '/settings';
    final isTemplates = widget.location.startsWith('/templates');
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppLayout.tabletBreakpoint;
        Widget shellContent({required bool includeBottomSafeArea}) {
          return NavigationScrollScope(
            coordinator: _scrollCoordinator,
            child: SafeArea(
              top: true,
              bottom: includeBottomSafeArea,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppLayout.maxContentWidth,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          );
        }

        final content = shellContent(includeBottomSafeArea: true);
        if (wide) {
          final wideScaffold = Scaffold(
            backgroundColor: isSettings
                ? Theme.of(context).colorScheme.surface
                : Colors.transparent,
            body: Row(
              children: [
                NavigationRail(
                  scrollable: true,
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (index) => _goToIndex(context, index),
                  labelType: NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                    ),
                    child: IconButton(
                      tooltip: l10n.create,
                      onPressed: () => _showCreateSheet(context),
                      icon: const AppIconifyMaterial(Icons.add_circle_outline),
                    ),
                  ),
                  destinations: _destinations(l10n)
                      .map(
                        (item) => NavigationRailDestination(
                          icon: AppIconifyMaterial(
                            item.icon,
                            assetPath: item.assetPath,
                            assetColor: scheme.onSurfaceVariant,
                            color: scheme.onSurfaceVariant,
                          ),
                          selectedIcon: AppIconifyMaterial(
                            item.selectedIcon,
                            assetPath: item.assetPath,
                            assetColor: scheme.primary,
                            color: scheme.primary,
                          ),
                          label: Text(item.label),
                        ),
                      )
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Column(
                    children: [
                      if (!isHome &&
                          !isFiles &&
                          !isTools &&
                          !isSettings &&
                          !isTemplates)
                        _AppHeader(title: _title(l10n), l10n: l10n),
                      Expanded(child: content),
                    ],
                  ),
                ),
              ],
            ),
          );
          return wideScaffold;
        }
        return ValueListenableBuilder<bool>(
          valueListenable: homeSelectionMode,
          builder: (context, selectingHomeFiles, _) {
            final showBottomNav =
                !isSettings && !keyboardOpen && !(isHome && selectingHomeFiles);
            final scaffold = Scaffold(
              backgroundColor: Colors.transparent,
              extendBody: true,
              extendBodyBehindAppBar: true,
              appBar: isHome || isFiles || isTools || isSettings || isTemplates
                  ? null
                  : _AppHeader(title: _title(l10n), l10n: l10n),
              body: isSettings
                  ? content
                  : shellContent(includeBottomSafeArea: !showBottomNav),
              floatingActionButtonLocation:
                  FloatingActionButtonLocation.centerDocked,
              floatingActionButton: showBottomNav
                  ? SizedBox(
                      width: 60,
                      height: 60,
                      child: FloatingActionButton(
                        heroTag: 'main-create-button',
                        onPressed: () => _showCreateSheet(context),
                        backgroundColor: const Color(0xFF278BFA),
                        foregroundColor: Colors.white,
                        elevation: 6,
                        shape: const CircleBorder(),
                        child: const _CreatePlusIcon(),
                      ),
                    )
                  : null,
              bottomNavigationBar: showBottomNav
                  ? _MobileBottomNavigation(
                      selectedIndex: _selectedIndex,
                      items: _destinations(l10n),
                      createLabel: l10n.create,
                      onDestinationSelected: (index) =>
                          _goToIndex(context, index),
                    )
                  : null,
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: scheme.brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
                statusBarBrightness: scheme.brightness == Brightness.dark
                    ? Brightness.dark
                    : Brightness.light,
                systemNavigationBarColor: showBottomNav
                    ? Colors.transparent
                    : scheme.surface,
                systemNavigationBarIconBrightness:
                    scheme.brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
                systemNavigationBarDividerColor: Colors.transparent,
                systemNavigationBarContrastEnforced: false,
              ),
              child: scaffold,
            );
          },
        );
      },
    );
  }

  String _title(AppLocalizations l10n) => switch (_selectedIndex) {
    2 => l10n.tools,
    _ => '',
  };

  List<_NavItem> _destinations(AppLocalizations l10n) => [
    _NavItem(
      l10n.home,
      Icons.home_outlined,
      AppIcons.home,
      assetPath: 'assets/icons/home/home-active.svg',
    ),
    _NavItem(
      l10n.files,
      Icons.folder_outlined,
      AppIcons.files,
      assetPath: 'assets/icons/home/folder.svg',
    ),
    _NavItem(
      l10n.tools,
      Icons.handyman_outlined,
      AppIcons.tools,
      assetPath: 'assets/icons/home/toolbox.svg',
    ),
    _NavItem(
      l10n.templates,
      Icons.dashboard_outlined,
      AppIcons.templates,
      assetPath: 'assets/icons/home/templates.svg',
    ),
  ];

  Future<void> _showCreateSheet(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .12),
      builder: (sheetContext) => _CreateActionSheet(
        l10n: l10n,
        onOpen: () async {
          Navigator.pop(sheetContext);
          final item = await context.push<Object>('/pick-file');
          if (context.mounted && item != null) {
            context.push('/editor', extra: item);
          }
        },
        onImport: () async {
          Navigator.pop(sheetContext);
          await _importFile(context);
        },
        onCreateDocument: () {
          Navigator.pop(sheetContext);
          context.go('/templates');
        },
        onCreateSpreadsheet: () {
          Navigator.pop(sheetContext);
          context.go('/templates');
        },
        onCreatePresentation: () {
          Navigator.pop(sheetContext);
          context.go('/templates');
        },
        onScan: () async {
          Navigator.pop(sheetContext);
          try {
            final pages = await const CunningScannerService().scan();
            if (context.mounted && pages.isNotEmpty) {
              context.push('/scan-review', extra: pages);
            }
          } catch (error) {
            if (context.mounted) {
              AppAnnouncementBar.show(
                context,
                message: l10n.scanFailed,
                kind: AppAnnouncementKind.error,
              );
            }
          }
        },
        onPdfTools: () {
          Navigator.pop(sheetContext);
          context.go('/tools');
        },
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
      if (context.mounted) context.go('/home');
    } catch (error) {
      if (context.mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).importFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }
}

class _CreateActionSheet extends StatelessWidget {
  const _CreateActionSheet({
    required this.l10n,
    required this.onOpen,
    required this.onImport,
    required this.onCreateDocument,
    required this.onCreateSpreadsheet,
    required this.onCreatePresentation,
    required this.onScan,
    required this.onPdfTools,
  });

  final AppLocalizations l10n;
  final VoidCallback onOpen;
  final VoidCallback onImport;
  final VoidCallback onCreateDocument;
  final VoidCallback onCreateSpreadsheet;
  final VoidCallback onCreatePresentation;
  final VoidCallback onScan;
  final VoidCallback onPdfTools;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, AppSpacing.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: _SheetHandle()),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _CreateLargeAction(
                          icon: const _FolderActionIcon(),
                          title: l10n.openFileAction,
                          subtitle: l10n.editDirectly,
                          onTap: onOpen,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            _CreateCompactAction(
                              icon: const _OfficeLetterIcon(
                                letter: 'W',
                                color: Color(0xFF2D6CDF),
                              ),
                              label: l10n.newDocument,
                              onTap: onCreateDocument,
                            ),
                            const SizedBox(height: 8),
                            _CreateCompactAction(
                              icon: const _OfficeLetterIcon(
                                letter: 'X',
                                color: Color(0xFF16B364),
                              ),
                              label: l10n.newSpreadsheet,
                              onTap: onCreateSpreadsheet,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _CreateLargeAction(
                          icon: const _FolderActionIcon(download: true),
                          title: l10n.importFile,
                          subtitle: l10n.editInApp,
                          onTap: onImport,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            _CreateCompactAction(
                              icon: const _OfficeLetterIcon(
                                letter: 'P',
                                color: Color(0xFFFF6B1A),
                              ),
                              label: l10n.newPresentation,
                              onTap: onCreatePresentation,
                            ),
                            const SizedBox(height: 8),
                            _CreateCompactAction(
                              icon: const AppIconifyMaterial(
                                Icons.document_scanner_rounded,
                                size: 35,
                                color: Color(0xFFE64755),
                              ),
                              label: l10n.scanDocument,
                              onTap: onScan,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _SheetActionText(
                    text: l10n.pdfTools,
                    fontSize: 18,
                    family: AppTypography.displayFamily,
                    textAlign: TextAlign.left,
                    fontWeight: FontWeight.w600,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _CreatePdfToolAction(
                          icon: const AppIconifyMaterial(
                            Icons.photo_library_rounded,
                            size: 38,
                            color: Color(0xFFF4B400),
                          ),
                          label: l10n.imageToPdf,
                          onTap: onPdfTools,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _CreatePdfToolAction(
                          icon: const _OfficeLetterIcon(
                            letter: 'W',
                            color: Color(0xFF2D6CDF),
                            compact: true,
                          ),
                          label: l10n.wordToPdf,
                          onTap: onPdfTools,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _CreatePdfToolAction(
                          icon: const _AddToolIcon(),
                          label: l10n.allTools,
                          onTap: onPdfTools,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 4,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.outlineVariant,
      borderRadius: BorderRadius.circular(99),
    ),
  );
}

class _CreateLargeAction extends StatelessWidget {
  const _CreateLargeAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _SheetActionCard(
    height: 108,
    onTap: onTap,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(height: 12),
        _SheetActionText(
          text: title,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        const SizedBox(height: 3),
        _SheetActionText(
          text: subtitle,
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ],
    ),
  );
}

class _CreateCompactAction extends StatelessWidget {
  const _CreateCompactAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _SheetActionCard(
    height: 50,
    onTap: onTap,
    child: Row(
      children: [
        const SizedBox(width: 16),
        icon,
        const SizedBox(width: 12),
        Expanded(child: _SheetActionText(text: label, fontSize: 12)),
        const SizedBox(width: 12),
      ],
    ),
  );
}

class _CreatePdfToolAction extends StatelessWidget {
  const _CreatePdfToolAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _SheetActionCard(
    height: 88,
    onTap: onTap,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(height: 12),
        _SheetActionText(text: label, fontSize: 13, maxLines: 2),
      ],
    ),
  );
}

class _SheetActionCard extends StatelessWidget {
  const _SheetActionCard({
    required this.height,
    required this.onTap,
    required this.child,
  });

  final double height;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(height: height, child: child),
    ),
  );
}

class _SheetActionText extends StatelessWidget {
  const _SheetActionText({
    required this.text,
    required this.fontSize,
    this.color,
    this.family = AppTypography.textFamily,
    this.maxLines = 1,
    this.textAlign = TextAlign.center,
    this.fontWeight = FontWeight.w400,
  });

  final String text;
  final double fontSize;
  final Color? color;
  final String family;
  final int maxLines;
  final TextAlign textAlign;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Text(
      text,
      maxLines: maxLines,
      softWrap: maxLines > 1,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: TextStyle(
        fontFamily: family,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: color ?? Theme.of(context).colorScheme.onSurface,
        fontSize: fontSize,
        fontWeight: fontWeight,
        height: 1.15,
      ),
    ),
  );
}

class _FolderActionIcon extends StatelessWidget {
  const _FolderActionIcon({this.download = false});

  final bool download;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 42,
    height: 42,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const AppIconifyMaterial(
          Icons.folder_rounded,
          size: 42,
          color: Color(0xFF1597F4),
        ),
        if (download)
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: AppIconifyMaterial(
              Icons.arrow_downward_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
      ],
    ),
  );
}

class _OfficeLetterIcon extends StatelessWidget {
  const _OfficeLetterIcon({
    required this.letter,
    required this.color,
    this.compact = false,
  });

  final String letter;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 36.0 : 39.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(compact ? 8 : 9),
      ),
      child: Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 22 : 23,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}

class _AddToolIcon extends StatelessWidget {
  const _AddToolIcon();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 38,
    height: 38,
    child: GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        for (var i = 0; i < 4; i++)
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF248CF1),
              borderRadius: BorderRadius.circular(5),
            ),
          ),
      ],
    ),
  );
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
          ? Theme.of(context).colorScheme.surface.withValues(alpha: .92)
          : Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: toolsHeader
          ? Border(
              bottom: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            )
          : null,
      title: Text(
        title,
        style: toolsHeader
            ? TextStyle(
                fontFamily: AppTypography.displayFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: Theme.of(context).colorScheme.onSurface,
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
            onPressed: () => context.push('/settings'),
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
  });

  final int selectedIndex;
  final List<_NavItem> items;
  final String createLabel;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      elevation: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Container(
            height: 70,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1E293B).withValues(alpha: 0.94)
                  : Colors.white.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.white,
                width: 1.5,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x180B2447),
                  offset: Offset(0, 6),
                  blurRadius: 24,
                  spreadRadius: 0,
                ),
                BoxShadow(
                  color: Color(0x0A0B2447),
                  offset: Offset(0, 2),
                  blurRadius: 8,
                  spreadRadius: 0,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Row(
                  children: [
                    Expanded(child: _item(context, 0)),
                    Expanded(child: _item(context, 1)),
                    const SizedBox(width: 68),
                    Expanded(child: _item(context, 2)),
                    Expanded(child: _item(context, 3)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int index) {
    final item = items[index];
    final active = index == selectedIndex;
    final scheme = Theme.of(context).colorScheme;
    final color = active ? scheme.primary : scheme.onSurfaceVariant;
    final duration = AppMotion.resolve(
      context,
      const Duration(milliseconds: 220),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = (constraints.maxWidth - 14).clamp(48.0, 68.0);
        return Semantics(
          selected: active,
          button: true,
          label: item.label,
          child: AppPressable(
            onTap: () => onDestinationSelected(index),
            borderRadius: BorderRadius.circular(16),
            splashFactory: NoSplash.splashFactory,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            child: SizedBox(
              height: 56,
              child: Center(
                child: AnimatedContainer(
                  width: tileWidth,
                  height: 54,
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? scheme.primary.withValues(alpha: .055)
                        : null,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 22,
                        child: AnimatedSwitcher(
                          duration: duration,
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: .72, end: 1)
                                      .animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOutCubic,
                                        ),
                                      ),
                                  child: child,
                                ),
                              ),
                          child: active
                              ? Icon(
                                  item.selectedIcon,
                                  key: ValueKey('${item.label}-active'),
                                  size: 20,
                                  color: color,
                                )
                              : AppIconifyMaterial(
                                  item.icon,
                                  key: ValueKey('${item.label}-inactive'),
                                  assetPath: item.assetPath,
                                  assetColor: color,
                                  size: 20,
                                  color: color,
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        height: 14,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedDefaultTextStyle(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            style: TextStyle(
                              color: color,
                              fontSize: 12,
                              height: 14 / 12,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                            child: Text(item.label, maxLines: 1),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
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
    final page = Paint()..color = Colors.white;
    final pageRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(3, 1, 17, 21),
      const Radius.circular(3),
    );
    canvas.drawRRect(pageRect, page);
    final lines = Paint()
      ..color = const Color(0xFF278BFA)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final y in [8.0, 12.0, 16.0]) {
      canvas.drawLine(Offset(7, y), Offset(16, y), lines);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NavItem {
  const _NavItem(this.label, this.icon, this.selectedIcon, {this.assetPath});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String? assetPath;
}
