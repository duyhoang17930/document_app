import '../services/pdf_word/pdf_word_publisher.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';

import '../screens/app_pages.dart';
import '../screens/document_editor_page.dart';
import '../screens/conversion_result_page.dart';
import '../screens/scan_review_page.dart';
import '../screens/scan_ocr_page.dart';
import '../screens/tool_output_preview_page.dart';
import '../services/tool_output_store.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'app_shell.dart';
import '../l10n/app_localizations.dart';

Page<void> _motionPage(
  BuildContext context,
  GoRouterState state,
  Widget child, {
  bool editor = false,
}) {
  final enter = AppMotion.resolve(
    context,
    editor ? AppMotion.editorEnter : AppMotion.routeEnter,
  );
  final exit = AppMotion.resolve(
    context,
    editor ? AppMotion.editorExit : AppMotion.routeExit,
  );
  if (enter == Duration.zero || exit == Duration.zero) {
    return NoTransitionPage<void>(key: state.pageKey, child: child);
  }
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    // Keep Flutter's interactive edge-swipe pop gesture on iOS.
    return CupertinoPage<void>(key: state.pageKey, child: child);
  }
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: enter,
    reverseTransitionDuration: exit,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final opacity = FadeTransition(opacity: curved, child: child);
      return SlideTransition(
        position: Tween<Offset>(
          begin: Offset(editor ? .016 : .025, 0),
          end: Offset.zero,
        ).animate(curved),
        child: opacity,
      );
    },
  );
}

GoRouter buildAppRouter() {
  return GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/pick-file',
        pageBuilder: (context, state) => _motionPage(
          context,
          state,
          LibraryPickerPage(
            args: state.extra is LibraryPickerArgs
                ? state.extra as LibraryPickerArgs
                : const LibraryPickerArgs(),
          ),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(
          location: state.matchedLocation,
          navigationShell: navigationShell,
          child: navigationShell,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/files',
                builder: (context, state) => const FilesPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/tools',
                builder: (context, state) => const ToolsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/templates',
                builder: (context, state) => const TemplatesPage(),
              ),
              GoRoute(
                path: '/templates/category/:category',
                pageBuilder: (context, state) => _motionPage(
                  context,
                  state,
                  TemplatesPage(
                    category: state.pathParameters['category'],
                    kind: state.uri.queryParameters['kind'] ?? 'docx',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) =>
            _motionPage(context, state, const SettingsPage()),
      ),
      GoRoute(
        path: '/editor',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final args = extra is DocumentEditorArgs ? extra : null;
          final item =
              args?.item ?? (extra is PdfWordPublished ? extra.item : extra);
          if (item is! FileItem) {
            return _motionPage(
              context,
              state,
              ErrorPage(message: AppLocalizations.of(context).documentRequired),
            );
          }
          return _motionPage(
            context,
            state,
            DocumentEditorPage(
              item: item,
              initialMode: state.uri.queryParameters['mode'],
              initialPdfPassword: args?.pdfPassword,
            ),
            editor: true,
          );
        },
      ),
      GoRoute(
        path: '/result',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final item = extra is PdfWordPublished ? extra.item : extra;
          if (item is! FileItem) {
            return _motionPage(
              context,
              state,
              ErrorPage(message: AppLocalizations.of(context).resultRequired),
            );
          }
          return _motionPage(context, state, ConversionResultPage(item: item));
        },
      ),
      GoRoute(
        path: '/tool-input',
        pageBuilder: (context, state) {
          final args = state.extra;
          if (args is! ToolInputArgs) {
            return _motionPage(
              context,
              state,
              ErrorPage(
                message: AppLocalizations.of(context).toolInputRequired,
              ),
            );
          }
          return _motionPage(context, state, ToolInputPage(args: args));
        },
      ),
      GoRoute(
        path: '/scan-review',
        pageBuilder: (context, state) {
          final pages = state.extra;
          if (pages is! List<ScanPage>) {
            return _motionPage(
              context,
              state,
              ErrorPage(
                message: AppLocalizations.of(context).scanPagesRequired,
              ),
            );
          }
          return _motionPage(context, state, ScanReviewPage(pages: pages));
        },
      ),
      GoRoute(
        path: '/ocr-review',
        pageBuilder: (context, state) {
          final args = state.extra;
          if (args is! OcrReviewArgs) {
            return _motionPage(
              context,
              state,
              ErrorPage(message: AppLocalizations.of(context).ocrPagesRequired),
            );
          }
          return _motionPage(context, state, ScanOcrPage(args: args));
        },
      ),
      GoRoute(
        path: '/tool-preview',
        pageBuilder: (context, state) {
          final draft = state.extra;
          if (draft is! ToolOutputDraft) {
            return _motionPage(
              context,
              state,
              ErrorPage(
                message: AppLocalizations.of(context).toolOutputRequired,
              ),
            );
          }
          return _motionPage(
            context,
            state,
            ToolOutputPreviewPage(draft: draft),
          );
        },
      ),
    ],
    errorBuilder: (context, state) =>
        ErrorPage(message: AppLocalizations.of(context).pageNotFound),
  );
}
