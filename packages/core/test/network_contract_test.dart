import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:document_app_core/document_app_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('conversion requires explicit network consent', () async {
    final consent = InMemoryConsentStore();
    final service = ConsentAwareConversionService(
      consentStore: consent,
      delegate: _FakeConversionService(),
    );
    final request = ConversionRequest(
      bytes: Uint8List.fromList(<int>[1]),
      fileName: 'source.docx',
      target: ConversionTarget.pdf,
    );

    expect(
      () => service.convert(request),
      throwsA(isA<NetworkConsentRequiredFailure>()),
    );
    await consent.setGranted(ConsentScope.networkConversion, true);
    final result = await service.convert(request);
    expect(result.provenance, 'test-service');
  });

  test('template bytes must match their declared SHA-256', () {
    final bytes = Uint8List.fromList(<int>[1, 2, 3]);
    final cache = ValidatedTemplateCache(_FakeTemplateCache());
    final digest = crypto.sha256.convert(bytes).toString();

    expect(cache.acceptsBytes(bytes: bytes, sha256: digest), isTrue);
    expect(cache.acceptsBytes(bytes: bytes, sha256: 'wrong'), isFalse);
  });
}

final class _FakeConversionService implements ConversionService {
  @override
  Future<ConversionResult> convert(ConversionRequest request) async {
    return ConversionResult(
      bytes: request.bytes,
      fileName: 'converted.pdf',
      mimeType: 'application/pdf',
      provenance: 'test-service',
    );
  }
}

final class _FakeTemplateCache implements TemplateCache {
  TemplateManifest? value;

  @override
  Future<TemplateManifest?> read() async => value;

  @override
  Future<void> write(TemplateManifest manifest) async => value = manifest;
}
