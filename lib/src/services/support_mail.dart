import 'dart:io';

import 'package:flutter/services.dart';

/// Opens the platform mail composer when the platform exposes one.
class SupportMail {
  static const _channel = MethodChannel('document_app/support_mail');

  static Future<bool> compose({
    required String recipient,
    required String subject,
    required String body,
  }) async {
    if (!Platform.isIOS) return false;

    try {
      await _channel.invokeMethod<void>('compose', {
        'recipient': recipient,
        'subject': subject,
        'body': body,
      });
      return true;
    } on PlatformException catch (error) {
      if (error.code == 'mail_unavailable') return false;
      rethrow;
    }
  }
}
