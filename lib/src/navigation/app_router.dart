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

GoRouter buildAppRouter() {
  return GoRouter(
    initialLocation: '/home',
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/home', builder: (context, state) => const HomePage()),
          GoRoute(
            path: '/files',
            builder: (context, state) => const FilesPage(),
          ),
          GoRoute(
            path: '/tools',
            builder: (context, state) => const ToolsPage(),
          ),
          GoRoute(
            path: '/templates',
            builder: (context, state) => const TemplatesPage(),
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
          final item = state.extra;
          if (item is! FileItem) {
            return const ErrorPage(message: 'A document is required.');
          }
          return DocumentEditorPage(item: item);
        },
      ),
      GoRoute(
        path: '/result',
        builder: (context, state) {
          final item = state.extra;
          if (item is! FileItem) {
            return const ErrorPage(message: 'A conversion result is required.');
          }
          return ConversionResultPage(item: item);
        },
      ),
      GoRoute(
        path: '/tool-input',
        builder: (context, state) {
          final args = state.extra;
          if (args is! ToolInputArgs) {
            return const ErrorPage(
              message: 'A tool input selection is required.',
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
            return const ErrorPage(message: 'Scan pages are required.');
          }
          return ScanReviewPage(pages: pages);
        },
      ),
      GoRoute(
        path: '/ocr-review',
        builder: (context, state) {
          final args = state.extra;
          if (args is! OcrReviewArgs) {
            return const ErrorPage(message: 'OCR pages are required.');
          }
          return ScanOcrPage(args: args);
        },
      ),
      GoRoute(
        path: '/tool-preview',
        builder: (context, state) {
          final draft = state.extra;
          if (draft is! ToolOutputDraft) {
            return const ErrorPage(message: 'A tool output is required.');
          }
          return ToolOutputPreviewPage(draft: draft);
        },
      ),
    ],
    errorBuilder: (context, state) =>
        ErrorPage(message: state.error.toString()),
  );
}
