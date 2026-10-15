part of 'app_pages.dart';

class ErrorPage extends StatelessWidget {
  const ErrorPage({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: AppStatusView(
            status: UiLoadStatus.error,
            title: l10n.errorTitle,
            message: message,
            action: FilledButton(
              onPressed: () => context.go('/home'),
              child: Text(l10n.home),
            ),
          ),
        ),
      ),
    );
  }
}
