import 'package:document_app/src/services/word_keyboard.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('document_app/word_keyboard');
  final calls = <String>[];

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      null,
    );
  });

  test(
    'native snap runs before standard hide can start an animation',
    () async {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        return true;
      });
      await hideWordKeyboardImmediately();
      expect(calls, ['hideImmediately', 'TextInput.hide']);
    },
  );

  test('falls back when Android cannot grant keyboard control', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return false;
    });
    await hideWordKeyboardImmediately();
    expect(calls, ['hideImmediately', 'TextInput.hide']);
  });

  test('falls back when native channel fails', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    await hideWordKeyboardImmediately();
    expect(calls, ['TextInput.hide']);
  });

  test('other platforms use standard keyboard dismissal', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async {
      fail('Android-only keyboard channel invoked on iOS');
    });
    await hideWordKeyboardImmediately();
    expect(calls, ['TextInput.hide']);
  });
}
