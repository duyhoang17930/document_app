import '../services/pdf_word/pdf_word_publisher.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/core/document_app_core.dart';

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

GoRouter buildAppRouter() {
  return GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/pick-file',
        builder: (context, state) => LibraryPickerPage(
          args: state.extra is LibraryPickerArgs
              ? state.extra as LibraryPickerArgs
              : const LibraryPickerArgs(),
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
                builder: (context, state) => TemplatesPage(
                  category: state.pathParameters['category'],
                  kind: state.uri.queryParameters['kind'] ?? 'docx',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
      GoRoute(
        path: '/editor',
        builder: (context, state) {
          final extra = state.extra;
          final args = extra is DocumentEditorArgs ? extra : null;
          final item =
              args?.item ?? (extra is PdfWordPublished ? extra.item : extra);
          if (item is! FileItem) {
            return ErrorPage(
              message: AppLocalizations.of(context).documentRequired,
            );
          }
          return DocumentEditorPage(
            item: item,
            initialMode: state.uri.queryParameters['mode'],
            initialPdfPassword: args?.pdfPassword,
          );
        },
      ),
      GoRoute(
        path: '/result',
        builder: (context, state) {
          final extra = state.extra;
          final item = extra is PdfWordPublished ? extra.item : extra;
          if (item is! FileItem) {
            return ErrorPage(
              message: AppLocalizations.of(context).resultRequired,
            );
          }
          return ConversionResultPage(
            item: item,
            warnings: extra is PdfWordPublished ? extra.warnings : const [],
          );
        },
      ),
      GoRoute(
        path: '/tool-input',
        builder: (context, state) {
          final args = state.extra;
          if (args is! ToolInputArgs) {
            return ErrorPage(
              message: AppLocalizations.of(context).toolInputRequired,
            );
          }
          return ToolInputPage(args: args);
        },
      ),
      GoRoute(
        path: '/scan-review',
        builder: (context, state) {
          final pages = state.extra;
          if (pages is! List<ScanPage>) {
            return ErrorPage(
              message: AppLocalizations.of(context).scanPagesRequired,
            );
          }
          return ScanReviewPage(pages: pages);
        },
      ),
      GoRoute(
        path: '/ocr-review',
        builder: (context, state) {
          final args = state.extra;
          if (args is! OcrReviewArgs) {
            return ErrorPage(
              message: AppLocalizations.of(context).ocrPagesRequired,
            );
          }
          return ScanOcrPage(args: args);
        },
      ),
      GoRoute(
        path: '/tool-preview',
        builder: (context, state) {
          final draft = state.extra;
          if (draft is! ToolOutputDraft) {
            return ErrorPage(
              message: AppLocalizations.of(context).toolOutputRequired,
            );
          }
          return ToolOutputPreviewPage(draft: draft);
        },
      ),
    ],
    errorBuilder: (context, state) =>
        ErrorPage(message: AppLocalizations.of(context).pageNotFound),
  );
}
