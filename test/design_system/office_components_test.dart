import 'dart:convert';
import 'dart:io';

import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: child),
);

void main() {
  test('editor header tokens keep white controls legible in both themes', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final type in DocumentSemanticColor.values) {
        final background = type
            .editorHeader(theme.colorScheme)
            .computeLuminance();
        final foreground = type.onEditorHeader.computeLuminance();
        expect(
          (foreground + .05) / (background + .05),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });

  test(
    'generated locales match every ARB message without malformed text',
    () async {
      final english =
          jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
              as Map<String, dynamic>;
      final vietnamese =
          jsonDecode(File('lib/l10n/app_vi.arb').readAsStringSync())
              as Map<String, dynamic>;
      expect(vietnamese.keys.toSet(), english.keys.toSet());
      for (final locale in AppLocalizations.supportedLocales) {
        final catalog = locale.languageCode == 'en' ? english : vietnamese;
        final strings = await AppLocalizations.delegate.load(locale);
        // Selected runtime checks guard the migration from the handwritten delegate.
        expect(strings.home, catalog['home']);
        expect(strings.settings, catalog['settings']);
        expect(strings.permissionMessage, catalog['permissionMessage']);
        expect(strings.workspaceTitle, 'DocumentApp');
        for (final value in catalog.values) {
          expect(value, isNot(contains('\uFFFD')));
          expect(value, isNot(contains('Ã')));
          expect(value, isNot(contains('áº')));
        }
      }
    },
  );

  testWidgets(
    'action sheet blocks busy and unsupported actions, remains scrollable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var calls = 0;
      await tester.pumpWidget(
        host(
          AppActionSheet(
            title: 'Actions',
            actions: [
              for (final status in UiActionStatus.values)
                AppSheetAction(
                  icon: Icons.save,
                  label: status.name,
                  state: UiActionState(
                    status: status,
                    message: 'Action status',
                  ),
                  onTap: () => calls++,
                ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('enabled'));
      expect(calls, 1);
      await tester.tap(find.text('busy'));
      expect(calls, 1);
      await tester.ensureVisible(find.text('unsupported'));
      await tester.tap(find.text('unsupported'));
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tabs and chips publish new selections', (tester) async {
    var tab = 'a';
    Set<String> selected = {'a'};
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              AppSegmentedTabs<String>(
                choices: const [
                  AppChoice('a', 'Recent'),
                  AppChoice('b', 'Favorites'),
                ],
                selected: tab,
                onSelected: (value) => setState(() => tab = value),
              ),
              AppFilterChips<String>(
                choices: const [AppChoice('a', 'DOCX'), AppChoice('b', 'PDF')],
                selected: selected,
                onChanged: (value) => setState(() => selected = value),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();
    expect(tab, 'b');
    await tester.tap(find.text('PDF'));
    await tester.pumpAndSettle();
    expect(selected, {'a', 'b'});
    await tester.tap(find.text('DOCX'));
    await tester.pumpAndSettle();
    expect(selected, {'b'});
  });

  testWidgets(
    'headers and state messages fit narrow screens at large text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        host(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  AppPageHeader(
                    title: 'Tài liệu gần đây',
                    settingsLabel: 'Cài đặt',
                    onSettings: () {},
                  ),
                  const AppStatusView(
                    status: UiLoadStatus.permission,
                    title: 'Cần quyền truy cập tệp',
                    message: 'Chọn lại tệp để cấp quyền truy cập.',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(AppSettingsButton)),
        const Size(48, 48),
      );
    },
  );
}
