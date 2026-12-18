import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Versi aplikasi saat ini (selaras dengan `pubspec.yaml`) untuk konteks laporan crash.
const String kAppVersion = '1.0.0+1';

class TelemetryEvent {
  const TelemetryEvent({
    required this.name,
    required this.parameters,
    required this.recordedAt,
  });

  final String name;
  final Map<String, Object> parameters;
  final DateTime recordedAt;
}

class CrashReportRecord {
  const CrashReportRecord({
    required this.error,
    required this.stackTrace,
    required this.fatal,
    required this.appVersion,
    required this.recordedAt,
    this.source = 'platform',
  });

  final Object error;
  final StackTrace? stackTrace;
  final bool fatal;
  final String appVersion;
  final DateTime recordedAt;
  final String source;
}

/// Penjaga privasi telemetry: memastikan tidak ada key atau nilai berpola data pribadi
/// (email, token, password, ID pengguna, NIK, nomor telepon, isi form) yang terkirim.
class TelemetrySanitizer {
  const TelemetrySanitizer();

  static const Set<String> _forbiddenKeys = <String>{
    'email',
    'e_mail',
    'token',
    'apikey',
    'api_key',
    'password',
    'secret',
    'userid',
    'user_id',
    'uid',
    'nik',
    'phone',
    'telepon',
    'no_hp',
    'body',
    'content',
    'message',
    'query',
    'note_title',
    'note_body',
    'form_text',
  };

  static final RegExp _emailPattern = RegExp(
    r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
  );
  static final RegExp _nikPattern = RegExp(r'(?<!\d)\d{16}(?!\d)');
  static final RegExp _phonePattern = RegExp(
    r'(?<!\d)(?:\+62|62|0)(?:[\s.-]?\d){8,13}(?!\d)',
  );

  static String _normalizeKey(String key) =>
      key.trim().toLowerCase().replaceAll('-', '_');

  static bool isKeyAllowed(String key) =>
      !_forbiddenKeys.contains(_normalizeKey(key));

  static String sanitizeValue(String raw) {
    var result = raw.trim();
    result = result.replaceAll(_emailPattern, '[REDACTED_EMAIL]');
    result = result.replaceAll(_nikPattern, '[REDACTED_NIK]');
    result = result.replaceAll(_phonePattern, '[REDACTED_PHONE]');
    return result;
  }

  Map<String, Object> sanitizeParameters(Map<String, Object> raw) {
    final clean = <String, Object>{};
    for (final entry in raw.entries) {
      if (!isKeyAllowed(entry.key)) continue;
      final value = entry.value;
      if (value is String) {
        clean[entry.key] = sanitizeValue(value);
      } else if (value is num || value is bool) {
        clean[entry.key] = value;
      }
    }
    return Map<String, Object>.unmodifiable(clean);
  }
}

/// Kontrak Analytics agar mudah disambungkan ke `FirebaseAnalytics.instance.logEvent`
/// setelah `flutterfire configure`, maupun diuji dengan implementasi in-memory.
abstract interface class AppAnalyticsTracker {
  Future<void> logEvent({
    required String name,
    Map<String, Object> parameters = const <String, Object>{},
  });

  Future<void> logBetaFeedbackSent({required String screenName});
}

/// Implementasi in-memory aman untuk pengujian & demonstrasi offline tanpa Firebase Console.
class InMemoryAnalyticsTracker implements AppAnalyticsTracker {
  InMemoryAnalyticsTracker({
    this.sanitizer = const TelemetrySanitizer(),
    this.appVersion = kAppVersion,
  });

  final TelemetrySanitizer sanitizer;
  final String appVersion;
  final List<TelemetryEvent> events = <TelemetryEvent>[];

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object> parameters = const <String, Object>{},
  }) async {
    final safeName = name.trim();
    if (safeName.isEmpty) return;
    final safeParams = sanitizer.sanitizeParameters(<String, Object>{
      ...parameters,
      'app_version': appVersion,
    });
    events.add(
      TelemetryEvent(
        name: safeName,
        parameters: safeParams,
        recordedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> logBetaFeedbackSent({required String screenName}) {
    return logEvent(
      name: 'beta_feedback_sent',
      parameters: <String, Object>{'screen_name': screenName},
    );
  }
}

/// Kontrak Crashlytics agar mudah dihubungkan ke `FirebaseCrashlytics.instance`.
abstract interface class AppCrashReporter {
  Future<void> recordFlutterFatalError(FlutterErrorDetails details);

  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
    String? appVersion,
  });
}

/// Implementasi in-memory untuk pengujian unit & demonstrasi lokal tanpa SDK native Firebase.
class InMemoryCrashReporter implements AppCrashReporter {
  InMemoryCrashReporter({this.appVersion = kAppVersion});

  final String appVersion;
  final List<CrashReportRecord> records = <CrashReportRecord>[];

  @override
  Future<void> recordFlutterFatalError(FlutterErrorDetails details) async {
    records.add(
      CrashReportRecord(
        error: details.exception,
        stackTrace: details.stack,
        fatal: true,
        appVersion: appVersion,
        recordedAt: DateTime.now(),
        source: 'flutter_error',
      ),
    );
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
    String? appVersion,
  }) async {
    records.add(
      CrashReportRecord(
        error: error,
        stackTrace: stack,
        fatal: fatal,
        appVersion: appVersion ?? this.appVersion,
        recordedAt: DateTime.now(),
        source: 'platform_dispatcher',
      ),
    );
  }
}

/// Pemasang global error handler sesuai panduan resmi FlutterFire:
/// - `FlutterError.onError` untuk error sinkron di framework Flutter.
/// - `PlatformDispatcher.instance.onError` (`dart:ui`) untuk error asinkron/platform.
class AppErrorMonitoring {
  AppErrorMonitoring._();

  static void install({
    required AppCrashReporter crashReporter,
    String appVersion = kAppVersion,
  }) {
    FlutterError.onError = (FlutterErrorDetails details) {
      crashReporter.recordFlutterFatalError(details);
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      crashReporter.recordError(
        error,
        stack,
        fatal: true,
        appVersion: appVersion,
      );
      return true;
    };
  }

  /// Helper diagnostik non-fatal aman untuk verifikasi telemetry pada build uji.
  static Future<void> recordNonFatalDiagnostic(
    AppCrashReporter crashReporter, {
    String label = 'beta_diagnostic_probe',
    String appVersion = kAppVersion,
  }) {
    return crashReporter.recordError(
      StateError('Non-fatal diagnostic check: $label'),
      StackTrace.current,
      fatal: false,
      appVersion: appVersion,
    );
  }
}

final appCrashReporterProvider = Provider<AppCrashReporter>((ref) {
  return InMemoryCrashReporter();
});

final analyticsTrackerProvider = Provider<AppAnalyticsTracker>((ref) {
  return InMemoryAnalyticsTracker();
});
