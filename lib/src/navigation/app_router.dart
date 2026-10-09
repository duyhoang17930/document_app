import 'package:go_router/go_router.dart';

import 'package:document_app/core/document_app_core.dart';

import '../screens/app_pages.dart';
import '../screens/document_editor_page.dart';
import '../screens/conversion_result_page.dart';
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
    ],
    errorBuilder: (context, state) =>
        ErrorPage(message: state.error.toString()),
  );
}
