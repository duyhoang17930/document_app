import 'dart:async';
import 'package:document_app/src/services/word_print_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printing/printing.dart';
import '../word_pdf/word_pdf_storage_test.dart' show testPdf;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('net.nfet.printing');
  const codec = StandardMethodCodec();
  Future<dynamic> native(MethodCall call) async {
    final response = Completer<dynamic>();
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(call),
      (data) {
        try {
          response.complete(codec.decodeEnvelope(data!));
        } catch (e, st) {
          response.completeError(e, st);
        }
      },
    );
    return response.future;
  }

  test(
    'real printing plugin receives fixed PDF and reports native cancellation',
    () async {
      final pdf = await testPdf('Nội dung in thật từ snapshot');
      final requested = Completer<Map<dynamic, dynamic>>();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'printPdf');
        requested.complete(call.arguments as Map);
        return 1;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final job = const WordPrintService().print(pdf, 'Current.docx');
      final request = await requested.future;
      expect(request['name'], 'Current.docx');
      expect(request['dynamic'], isFalse);
      for (final width in [595.0, 612.0]) {
        final bytes = await native(
          MethodCall('onLayout', {
            'job': request['job'],
            'width': width,
            'height': 842.0,
            'marginLeft': 18.0,
            'marginRight': 18.0,
            'marginTop': 18.0,
            'marginBottom': 18.0,
          }),
        );
        expect(bytes, pdf);
      }
      await native(
        MethodCall('onCompleted', {'job': request['job'], 'completed': false}),
      );
      expect(await job, isFalse);
    },
  );

  test(
    'chosen printer reaches the native print job without repicking',
    () async {
      final pdf = await testPdf('Selected printer snapshot');
      final requested = Completer<Map<dynamic, dynamic>>();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'printPdf');
        requested.complete(call.arguments as Map);
        return 1;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final job = const WordPrintService().print(
        pdf,
        'Selected.docx',
        printer: const Printer(
          url: 'ipp://printer.local/print',
          name: 'Office Printer',
        ),
      );
      final request = await requested.future;
      expect(request['printer'], 'ipp://printer.local/print');
      expect(request['dynamic'], isFalse);
      await native(
        MethodCall('onCompleted', {'job': request['job'], 'completed': true}),
      );
      expect(await job, isTrue);
    },
  );
}
