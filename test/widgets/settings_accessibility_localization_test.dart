import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/cloud_files_page.dart';
import 'package:document_app/src/screens/tool_success_widgets.dart';
import 'package:document_app/src/services/cloud_documents.dart';
import 'package:document_app/src/widgets/signature_capture_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _localizedApp({
  required Locale locale,
  required Widget home,
  TextScaler textScaler = TextScaler.noScaling,
  ThemeData? theme,
}) {
  return MaterialApp(
    locale: locale,
    theme: theme ?? ThemeData.light(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: child!,
    ),
    home: home,
  );
}

void main() {
  test(
    'cloud and signature action strings exist in both supported locales',
    () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      final vi = await AppLocalizations.delegate.load(const Locale('vi'));

      expect(en.cloudConnect, 'Connect');
      expect(en.cloudDisconnect, 'Disconnect');
      expect(en.cloudParentFolder, 'Parent folder');
      expect(en.cloudRefresh, 'Refresh');
      expect(en.cloudUploadFile, 'Upload file');
      expect(en.cloudLoadMore, 'Load more');
      expect(en.signatureDrawTitle, 'Draw signature');
      expect(en.signatureClear, 'Clear');
      expect(en.signatureUse, 'Use signature');

      expect(vi.cloudConnect, 'Kết nối');
      expect(vi.cloudDisconnect, 'Ngắt kết nối');
      expect(vi.cloudParentFolder, 'Thư mục cha');
      expect(vi.cloudRefresh, 'Làm mới');
      expect(vi.cloudUploadFile, 'Tải tệp lên');
      expect(vi.cloudLoadMore, 'Tải thêm');
      expect(vi.signatureDrawTitle, 'Vẽ chữ ký');
      expect(vi.signatureClear, 'Xóa');
      expect(vi.signatureUse, 'Dùng chữ ký');
    },
  );

  testWidgets('Cloud Files renders localized copy after locale changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _localizedApp(
        locale: const Locale('en'),
        home: const CloudFilesPage(provider: CloudProvider.googleDrive),
      ),
    );
    expect(find.text('Connect'), findsOneWidget);
    expect(
      find.textContaining('Cloud connection is unavailable'),
      findsOneWidget,
    );

    await tester.pumpWidget(
      _localizedApp(
        locale: const Locale('vi'),
        home: const CloudFilesPage(provider: CloudProvider.googleDrive),
      ),
    );
    expect(find.text('Kết nối'), findsOneWidget);
    expect(find.textContaining('Chưa hỗ trợ kết nối đám mây'), findsOneWidget);
  });

  testWidgets(
    'signature dialog localizes and remains usable on a small display',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _localizedApp(
          locale: const Locale('vi'),
          textScaler: const TextScaler.linear(1.6),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showSignatureCaptureDialog(context);
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Vẽ chữ ký'), findsOneWidget);
      expect(find.text('Xóa'), findsOneWidget);
      expect(find.text('Hủy'), findsOneWidget);
      expect(find.text('Dùng chữ ký'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tool result close target is 48px and keeps close semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var closed = false;

    await tester.pumpWidget(
      _localizedApp(
        locale: const Locale('en'),
        theme: ThemeData.dark(),
        home: ToolSuccessLayout(
          successTitle: 'Completed',
          fileName: 'sample.pdf',
          preview: const SizedBox.shrink(),
          primaryLabel: 'Open',
          primaryAction: () {},
          sectionTitle: 'Other tools',
          actions: const [],
          onClose: () => closed = true,
        ),
      ),
    );

    final close = find.byKey(const ValueKey('tool-success-close'));
    expect(tester.getSize(close), const Size(48, 48));
    expect(
      tester
          .getSemantics(close)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    await tester.tap(close);
    expect(closed, isTrue);
    semantics.dispose();
  });
}
