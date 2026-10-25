import 'package:document_app/src/widgets/app_viewport_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
