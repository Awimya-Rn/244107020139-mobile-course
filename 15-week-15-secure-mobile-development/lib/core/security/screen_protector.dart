import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Pengendali proteksi tangkapan layar (`FLAG_SECURE` di Android) untuk layar
/// sensitif seperti dialog input API key, layar sesi keamanan, dan percakapan.
class ScreenProtector {
  const ScreenProtector._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.aplikasi_pertama/screen_security',
  );

  static Future<void> setSecureScreen(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>(
        enabled ? 'enableSecureScreen' : 'disableSecureScreen',
      );
    } on MissingPluginException {
      // Aman diabaikan pada lingkungan widget test VM tanpa host Activity Android.
    } on PlatformException {
      // Jangan membocorkan detail internal platform ke UI.
    }
  }
}
