import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('SFProText')..addFont(
          rootBundle.load('assets/fonts/sf_pro/SF-Pro-Text-Regular.otf'),
        ))
        .load();
    await (FontLoader(
      'NotoSans',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
          rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
        ))
        .load();
  });
  for (final entry in [
    ('phone-view-vi', const Size(390, 844), 'vi', false, Brightness.light, 1.0),
    (
      'phone-edit-vi-large',
      const Size(320, 640),
      'vi',
      true,
      Brightness.light,
      2.0,
    ),
    (
      'landscape-edit-en',
      const Size(740, 360),
      'en',
      true,
      Brightness.dark,
      1.4,
    ),
    (
      'tablet-view-en',
      const Size(834, 1194),
      'en',
      false,
      Brightness.dark,
      1.0,
    ),
  ]) {
    testWidgets('Word chrome ${entry.$1}', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = entry.$2;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      void noop() {}
      final base = entry.$5 == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark();
      await t.pumpWidget(
        MaterialApp(
          locale: Locale(entry.$3),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: base.copyWith(
            textTheme: base.textTheme.apply(fontFamily: 'NotoSans'),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(entry.$6),
              padding: const EdgeInsets.only(top: 24, bottom: 24),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: RepaintBoundary(
            key: const ValueKey('word-chrome'),
            child: Scaffold(
              appBar: WordAppBar(
                mode: 'Edit',
                readOnly: !entry.$4,
                onBack: noop,
                canUndo: true,
                canRedo: false,
                onUndo: noop,
                onRedo: null,
                onToggleFit: noop,
                onMore: noop,
                documentName: 'Báo cáo tổng hợp Computer Vision.docx',
                hasUnsavedChanges: entry.$4,
                onDone: noop,
                onSave: noop,
                onSearch: noop,
              ),
              body: Column(
                children: [
                  if (entry.$4) ...[
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: entry.$2.height * .25,
                      ),
                      child: SingleChildScrollView(
                        child: WordEditToolbar(
                          selectedFont: 'Times New Roman',
                          fontSize: 14,
                          alignment: 'left',
                          isBold: true,
                          isItalic: false,
                          isUnderlined: false,
                          isStrikethrough: false,
                          fontColor: Colors.blue,
                          highlightColor: Colors.yellow,
                          onFontFamilyTap: noop,
                          onFontSizeChanged: (_) {},
                          onAlignmentChanged: (_) {},
                          onToggleBold: noop,
                          onToggleItalic: noop,
                          onToggleUnderline: noop,
                          onToggleStrikethrough: noop,
                          onFontColorTap: noop,
                          onHighlightColorTap: noop,
                          onCut: noop,
                          onCopy: noop,
                          onPaste: noop,
                          onDelete: noop,
                          onBulletList: noop,
                          onNumberedList: noop,
                          onIndentDecrease: noop,
                          onIndentIncrease: noop,
                        ),
                      ),
                    ),
                  ],
                  const Expanded(
                    child: ColoredBox(
                      color: Color(0xFFF3F2F1),
                      child: Center(
                        child: Text('DOCX', style: TextStyle(fontSize: 32)),
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: entry.$4
                  ? null
                  : WordActionBar(
                      readOnly: !entry.$4,
                      enabled: true,
                      onView: noop,
                      onEdit: noop,
                      onPrint: noop,
                      onShare: noop,
                      onMore: noop,
                    ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      if (entry.$4) {
        final marker = find.text(' *');
        expect(marker, findsOneWidget);
        final markerRect = t.getRect(marker);
        expect(markerRect.left, greaterThanOrEqualTo(0));
        expect(markerRect.right, lessThanOrEqualTo(entry.$2.width));
        expect(markerRect.top, greaterThanOrEqualTo(0));
        expect(markerRect.bottom, lessThanOrEqualTo(entry.$2.height));
      }
      await expectLater(
        find.byKey(const ValueKey('word-chrome')),
        matchesGoldenFile('goldens/${entry.$1}.png'),
      );
    });
  }
}
