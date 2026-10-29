import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:document_app/src/widgets/app_viewport_background.dart';

void main() {
  testWidgets('shared background preserves the image and child hit testing', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AppViewportBackground(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(
              child: FilledButton(
                onPressed: () => taps++,
                child: const Text('Open document'),
              ),
            ),
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
    expect(
      (image.image as AssetImage).assetName,
      AppViewportBackground.assetPath,
    );
    expect(image.fit, BoxFit.cover);

    await tester.tap(find.text('Open document'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme selects supplied wallpaper without an overlay', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: AppViewportBackground(child: const SizedBox.expand()),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      AppViewportBackground.darkAssetPath,
    );
    final stack = tester.widget<Stack>(find.byType(Stack));
    expect(stack.children, hasLength(2));
    expect(stack.children.last, isA<SizedBox>());
  });

  testWidgets('implicit Material back button uses the Settings chevron', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          appBar: AppBar(leading: const BackButton()),
          body: const SizedBox.expand(),
        ),
      ),
    );

    expect(find.byType(AppBackIcon), findsOneWidget);
    expect(
      tester.getSize(find.byType(BackButton)).width,
      greaterThanOrEqualTo(48),
    );
  });
}
