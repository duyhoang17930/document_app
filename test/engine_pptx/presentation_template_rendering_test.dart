import 'dart:io';
import 'dart:ui' as ui;

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/pptx/src/shape_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PresentationDocument document;
  setUpAll(() async {
    final font = FontLoader('Arial')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/NotoSans-Regular.ttf').readAsBytesSync(),
          ),
        ),
      );
    await font.load();
    document = PresentationDocument(
      OoxmlPackage.open(
        File(
          'assets/templates/raw/pptx/education-research.pptx',
        ).readAsBytesSync(),
      ),
    );
  });

  test('photos inherit the layout cutouts around text cards', () {
    final photo = document
        .visualObjects('ppt/slides/slide2.xml')
        .firstWhere((object) => object.id == '30');
    expect(photo.image, isNotNull);
    expect(photo.customPathData, isNotNull);
    final clip = PresentationPictureClipper(
      customPathData: photo.customPathData,
    ).getClip(const Size(100, 100));
    expect(
      clip.contains(const Offset(25, 50)),
      isFalse,
      reason: 'The left cutout must expose the text card',
    );
    expect(clip.contains(const Offset(90, 50)), isTrue);
    final benefitsPhoto = document
        .visualObjects('ppt/slides/slide6.xml')
        .firstWhere((object) => object.image != null);
    expect(benefitsPhoto.customPathData, isNotNull);
  });

  test('first slide illustration contrasts with its background', () {
    final objects = document.visualObjects('ppt/slides/slide1.xml');
    final illustration = objects.firstWhere(
      (object) => object.id == 'ppt/slideLayouts/slideLayout1.xml:11',
    );
    final background = document.slideFormatFor('ppt/slides/slide1.xml');
    expect('#${illustration.fill}', isNot(background.background));
    expect(illustration.fill, '474E48');
    final card = objects.firstWhere(
      (object) => object.id == 'ppt/slideLayouts/slideLayout1.xml:2254',
    );
    expect(card.borderWidth, 0, reason: 'DrawingML ln/noFill disables stroke');
  });

  for (final slide in [1, 2, 3, 5, 6, 8, 12, 14]) {
    testWidgets('renders template slide $slide with its actual geometry', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: key,
            child: SlideCanvas(
              document: document,
              compact: true,
              readOnly: true,
              selectedSlide: 'ppt/slides/slide$slide.xml',
            ),
          ),
        ),
      );
      // SVG compilation and image codecs use real asynchronous work. Give it
      // time outside the widget test's fake clock before settling animations.
      for (var attempt = 0; attempt < 50; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
      }
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          if (slide == 2) {
            final card = document
                .visualObjects('ppt/slides/slide2.xml')
                .firstWhere(
                  (v) => v.id == 'ppt/slideLayouts/slideLayout2.xml:24',
                );
            final rgb = int.parse(card.fill!, radix: 16);
            final offset = (350 * image.width + 340) * 4;
            expect(pixels.getUint8(offset), (rgb >> 16) & 255);
            expect(pixels.getUint8(offset + 1), (rgb >> 8) & 255);
            expect(pixels.getUint8(offset + 2), rgb & 255);
          }
          if (const bool.fromEnvironment('PPTX_RENDER_ARTIFACTS')) {
            final output = File('build/pptx_visual_review/slide$slide.png');
            await output.parent.create(recursive: true);
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await output.writeAsBytes(png.buffer.asUint8List());
          }
        } finally {
          image.dispose();
        }
      });
    });
  }
}
