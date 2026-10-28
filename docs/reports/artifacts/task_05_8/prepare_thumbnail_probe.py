import difflib
from pathlib import Path

ROOT=Path(r'D:\FAU_App\DocumentApp\document_app')
SCRATCH=Path(r'D:\FAU_App\DocumentApp\audit_scratch\task_05_8_app')
OUT=Path(__file__).resolve().parent
original=(ROOT/'integration_test/document_thumbnail_memory_android_test.dart').read_text(encoding='utf-8')
generator=original[original.index('Uint8List _createJpegFixture'):original.index('\nUint8List _solidPng')]
host="""import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as raster;
import 'package:crypto/crypto.dart' as crypto;
void main() async {
 for(final size in [(4000,3000),(6000,4000)]) {
  final bytes=_createJpegFixture(size);
  final pixels=size.$1*size.$2;
  await File('assets/images/reaudit-$pixels.jpg').writeAsBytes(bytes);
  print('pixels=$pixels bytes=${bytes.length} sha256=${crypto.sha256.convert(bytes)}');
 }
}
"""+generator
(SCRATCH/'audit_generate_thumbnail_fixtures.dart').write_text(host,encoding='utf-8')
text=original.replace("import 'package:flutter/material.dart';", "import 'package:flutter/material.dart';\nimport 'package:flutter/services.dart';")
text=text.replace("'thumbnail memory baseline and codec A/B profile'", "'production thumbnail profile using host-generated 12/24 MP fixtures'")
text=text.replace('final bytes = await compute(_createJpegFixture, size);', "final data = await rootBundle.load('assets/images/reaudit-${size.$1 * size.$2}.jpg');\n          final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);")
text=text.replace('fixtureEncodeMs','fixtureAssetLoadMs')
start=text.index('            final legacy = await _sampleRss(')
end=text.index('            final codec = await _sampleRss(',start)
text=text[:start]+text[end:]
start=text.index("              'legacyAlgorithm': {")
end=text.index("              'flutterTargetCodec': {",start)
text=text[:start]+text[end:]
start=text.index("                'pixelDifferenceFromLegacy': _pixelDifference(")
end=text.index('                ),',start)+len('                ),\n')
text=text[:start]+text[end:]
old='            final service = await _sampleRss(() => firstRequest);'
new=old+"""
            expect(service.value, isNotNull);
            final largeSize = _decodedSize(service.value)!;
            expect(largeSize['width'], lessThanOrEqualTo(288));
            expect(largeSize['height'], lessThanOrEqualTo(288));
            expect(listEquals(encoded, Uint8List.fromList(await files.read(item))), isTrue);
"""
text=text.replace(old,new)
assert text.count('expect(')==original.count('expect(')+4
assert 'legacy.value' not in text
(SCRATCH/'audit_thumbnail_production_test.dart').write_text(text,encoding='utf-8')
(OUT/'thumbnail_probe_adaptation.diff').write_text(''.join(difflib.unified_diff(original.splitlines(True),text.splitlines(True),fromfile='original integration test',tofile='scratch production-only probe')),encoding='utf-8')
print('Original assertions retained; four additional large-image assertions added. Legacy measurements removed; JPEG generation moved to host.')
