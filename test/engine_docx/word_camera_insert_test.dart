import 'dart:io';
import 'dart:ui' as ui;

import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/word_image_data.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/screens/word_media_actions.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const scanner = MethodChannel('cunning_document_scanner');
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(scanner, null);
    messenger.setMockMethodCallHandler(pathProvider, null);
  });

  testWidgets('camera photo above 16 MP inserts and survives DOCX reopening', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox();
          },
        ),
      ),
    );

    await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('word-camera-');
      messenger.setMockMethodCallHandler(pathProvider, (_) async => root.path);
      try {
        // Native camera-sized PNG; the previous path rejected its dimensions
        // before it could resize, even though the compressed file is small.
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawColor(const Color(0xffff0000), BlendMode.src);
        canvas.drawRect(
          const Rect.fromLTWH(0, 2049, 4097, 2049),
          Paint()..color = const Color(0xff0000ff),
        );
        final picture = recorder.endRecording();
        final raster = await picture.toImage(4097, 4098);
        final data = await raster.toByteData(format: ui.ImageByteFormat.png);
        raster.dispose();
        picture.dispose();
        final bytes = data!.buffer.asUint8List();
        expect(() => prepareWordImage(bytes), throwsFormatException);
        final photo = await File(
          '${root.path}/camera photo.png',
        ).writeAsBytes(bytes);
        messenger.setMockMethodCallHandler(scanner, (call) async {
          expect(call.method, 'getPictures');
          expect(call.arguments['noOfPages'], 1);
          expect(call.arguments['asPdf'], isFalse);
          expect(call.arguments['iosScannerOptions']['imageFormat'], 'jpg');
          return [photo.path];
        });

        final doc = DocxDocument(
          OoxmlPackage.open(LocalDocumentFactory.docx(text: 'Before after')),
        )..selectText(0, 7, 7);
        await WordMediaActions(
          context: context,
          native: doc,
          edit: (change) => change(),
        ).image(camera: true);

        final saved = await File(
          '${root.path}/saved.docx',
        ).writeAsBytes(doc.package.encode());
        final reopened = await const DocxEngine().open(saved.uri);
        expect(reopened.plainText, 'Before after');
        final inserted = reopened.images.single;
        expect(inserted.height, 480);
        final embedded = image.decodePng(inserted.bytes)!;
        expect(embedded.height, 2048);
        expect(embedded.width, closeTo(2048, 1));
        expect(embedded.getPixel(0, 0).r, 255);
        expect(embedded.getPixel(0, embedded.height - 1).b, 255);
      } finally {
        await root.delete(recursive: true);
      }
    });
  });

  test(
    'cancelling camera returns without attempting to decode an image',
    () async {
      messenger.setMockMethodCallHandler(scanner, (_) async => null);
      expect(await pickWordImage(true), isNull);
    },
  );
}
