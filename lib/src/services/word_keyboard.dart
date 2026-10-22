import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Requests a snap to the hidden IME state on supported Android devices.
/// Flutter's hide also clears its text-input state and serves as the fallback.
Future<void> hideWordKeyboardImmediately() async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      await const MethodChannel(
        'document_app/word_keyboard',
      ).invokeMethod<bool>('hideImmediately');
    } on MissingPluginException {
      // Older app hosts still support the standard text-input channel.
    } on PlatformException {
      // The system may refuse direct IME control (for example in multiwindow).
    }
  }
  await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
}
