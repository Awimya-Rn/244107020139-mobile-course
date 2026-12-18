import 'package:flutter/foundation.dart';

/// Logger aman yang hanya aktif pada `kDebugMode` (mati total di release/profile)
/// dan otomatis menyamarkan token, API key, password, URL bertanda tangan,
/// alamat email, serta NIK 16 digit.
class SafeLogger {
  const SafeLogger._();

  static final RegExp _bearerRegex = RegExp(
    r'Bearer\s+[A-Za-z0-9._~+/-]+=*',
    caseSensitive: false,
  );
  static final RegExp _querySecretRegex = RegExp(
    r'([?&](?:token|access_token|refresh_token|api_key|key|signature|sig)=)[^&\s]+',
    caseSensitive: false,
  );
  static final RegExp _googleKeyRegex = RegExp(r'AIza[0-9A-Za-z_-]{20,}');
  static final RegExp _kvSecretRegex = RegExp(
    r'((?:password|passwd|secret|token|api_key|apikey|authorization)\s*[:=]\s*)(?!\[REDACTED_|Bearer\s+\[REDACTED_)[^\s,;&]+',
    caseSensitive: false,
  );
  static final RegExp _emailRegex = RegExp(
    r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
  );
  static final RegExp _nikRegex = RegExp(r'(?<!\d)\d{16}(?!\d)');

  /// Menyamarkan seluruh pola rahasia/PII pada pesan teks.
  static String redact(String message) {
    var clean = message;
    clean = clean.replaceAll(_bearerRegex, 'Bearer [REDACTED_TOKEN]');
    clean = clean.replaceAllMapped(
      _querySecretRegex,
      (m) => '${m.group(1)}[REDACTED_PARAM]',
    );
    clean = clean.replaceAll(_googleKeyRegex, '[REDACTED_API_KEY]');
    clean = clean.replaceAllMapped(
      _kvSecretRegex,
      (m) => '${m.group(1)}[REDACTED_SECRET]',
    );
    clean = clean.replaceAll(_emailRegex, '[REDACTED_EMAIL]');
    clean = clean.replaceAll(_nikRegex, '[REDACTED_NIK]');
    return clean;
  }

  /// Mencatat pesan yang sudah disanitasi hanya jika `kDebugMode == true`.
  static void debug(
    String message, {
    void Function(String sanitized)? debugSink,
  }) {
    if (!kDebugMode && debugSink == null) return;
    final sanitized = redact(message);
    if (debugSink != null) {
      debugSink(sanitized);
      return;
    }
    if (kDebugMode) {
      debugPrint(sanitized);
    }
  }
}
