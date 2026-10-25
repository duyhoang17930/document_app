import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Requests an animated slide down of the IME (keyboard) over 0.1s (100ms) on supported Android devices.
Future<void> hideWordKeyboardAnimated({int durationMs = 100}) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      await const MethodChannel(
        'document_app/word_keyboard',
      ).invokeMethod<bool>('hideAnimated', {'duration': durationMs});
    } on MissingPluginException {
      // Older app hosts still support the standard text-input channel.
    } on PlatformException {
      // The system may refuse direct IME control (for example in multiwindow).
    }
  }
  await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
}

/// Fallback alias for hideWordKeyboardImmediately with default 100ms duration.
Future<void> hideWordKeyboardImmediately() =>
    hideWordKeyboardAnimated(durationMs: 100);

/// Requests an animated slide up of the IME (keyboard) from the bottom over 0.1s (100ms).
Future<void> showWordKeyboardAnimated({int durationMs = 100}) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      await const MethodChannel(
        'document_app/word_keyboard',
      ).invokeMethod<bool>('showAnimated', {'duration': durationMs});
    } on MissingPluginException {
      // Ignored when running without custom native channel.
    } on PlatformException {
      // Ignored if device cannot animate keyboard.
    }
  }
}
