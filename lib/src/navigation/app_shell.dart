import 'dart:async';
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
import '../services/new_document_workflow.dart';
import '../screens/tool_input_args.dart';
part 'app_shell_actions.dart';

final homeSelectionMode = ValueNotifier<bool>(false);

enum _CreateSheetAction {
  open,
  importFile,
  document,
  spreadsheet,
  presentation,
  scan,
  imageToPdf,
  wordToPdf,
  allTools,
}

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
  bool _creatingBlankDocument = false;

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
                        // The shell FAB persists across branch and nested-route
                        // transitions; it must not join route Hero flights.
                        heroTag: null,
                        onPressed: () => _showCreateSheet(context),
                        backgroundColor: AppTheme.actionBlue,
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

  Future<void> _createBlankFromHome(
    BuildContext context,
    String extension,
  ) async {
    if (_creatingBlankDocument) return;
    setState(() => _creatingBlankDocument = true);
    try {
      final item = await createBlankDocument(context, extension: extension);
      if (item != null && context.mounted) {
        await context.push('/editor', extra: item);
      }
    } catch (_) {
      if (context.mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _creatingBlankDocument = false);
    }
  }

  Future<void> _openPdfToolFromHome(
    BuildContext context,
    String action,
    String label,
  ) async {
    try {
      if (!context.mounted) return;
      final navigation = context.push(
        '/tool-input',
        extra: ToolInputArgs(action: action, label: label),
      );
      unawaited(navigation);
      await LocalDocumentLibrary.instance.recordToolUse(action);
    } catch (_) {
      if (context.mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _showCreateSheet(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<_CreateSheetAction>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .12),
      builder: (sheetContext) => _CreateActionSheet(
        l10n: l10n,
        onOpen: () => Navigator.pop(sheetContext, _CreateSheetAction.open),
        onImport: () =>
            Navigator.pop(sheetContext, _CreateSheetAction.importFile),
        onCreateDocument: () =>
            Navigator.pop(sheetContext, _CreateSheetAction.document),
        onCreateSpreadsheet: () =>
            Navigator.pop(sheetContext, _CreateSheetAction.spreadsheet),
        onCreatePresentation: () =>
            Navigator.pop(sheetContext, _CreateSheetAction.presentation),
        onScan: () => Navigator.pop(sheetContext, _CreateSheetAction.scan),
        onImageToPdf: () =>
            Navigator.pop(sheetContext, _CreateSheetAction.imageToPdf),
        onWordToPdf: () =>
            Navigator.pop(sheetContext, _CreateSheetAction.wordToPdf),
        onAllTools: () =>
            Navigator.pop(sheetContext, _CreateSheetAction.allTools),
      ),
    );

    if (!context.mounted || action == null) return;
    final reverseDuration = AppMotion.sheet(context).reverseDuration;
    if (reverseDuration != null && reverseDuration > Duration.zero) {
      await Future<void>.delayed(reverseDuration);
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;
    switch (action) {
      case _CreateSheetAction.open:
        final item = await context.push<Object>('/pick-file');
        if (context.mounted && item != null) {
          await context.push('/editor', extra: item);
        }
      case _CreateSheetAction.importFile:
        await _importFile(context);
      case _CreateSheetAction.document:
        await _createBlankFromHome(context, 'docx');
      case _CreateSheetAction.spreadsheet:
        await _createBlankFromHome(context, 'xlsx');
      case _CreateSheetAction.presentation:
        await _createBlankFromHome(context, 'pptx');
      case _CreateSheetAction.scan:
        try {
          final pages = await const CunningScannerService().scan();
          if (context.mounted && pages.isNotEmpty) {
            await context.push('/scan-review', extra: pages);
          } else if (pages.isNotEmpty) {
            await CunningScannerService.disposePages(pages);
          }
        } catch (_) {
          if (context.mounted) {
            AppAnnouncementBar.show(
              context,
              message: l10n.scanFailed,
              kind: AppAnnouncementKind.error,
            );
          }
        }
      case _CreateSheetAction.imageToPdf:
        await _openPdfToolFromHome(context, 'imageToPdf', l10n.imageToPdf);
      case _CreateSheetAction.wordToPdf:
        await _openPdfToolFromHome(context, 'wordToPdf', l10n.wordToPdf);
      case _CreateSheetAction.allTools:
        context.go('/tools');
    }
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

class _NavItem {
  const _NavItem(this.label, this.icon, this.selectedIcon, {this.assetPath});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String? assetPath;
}
