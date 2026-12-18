import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Base URL non-rahasia melalui `--dart-define=ANNOUNCEMENTS_BASE_URL=...`.
/// PENTING: Nilai `--dart-define` ikut terkompilasi ke dalam binary aplikasi
/// dan dapat diekstrak dengan reverse engineering, sehingga HANYA boleh dipakai
/// untuk konfigurasi publik/non-rahasia (JANGAN pernah menaruh secret/API key).
const String kAnnouncementsBaseUrl = String.fromEnvironment(
  'ANNOUNCEMENTS_BASE_URL',
  defaultValue: 'https://jsonplaceholder.typicode.com',
);

class InsecureEndpointException implements Exception {
  const InsecureEndpointException(this.message);
  final String message;

  @override
  String toString() => 'InsecureEndpointException: $message';
}

/// Memastikan seluruh komunikasi jaringan menggunakan HTTPS murni tanpa
/// kredensial atau token pada URL / query string.
class NetworkSecurityPolicy {
  const NetworkSecurityPolicy._();

  static const Set<String> _forbiddenQueryKeys = <String>{
    'token',
    'access_token',
    'refresh_token',
    'api_key',
    'apikey',
    'key',
    'password',
    'secret',
  };

  static Uri validateHttpsUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const InsecureEndpointException('Format URL endpoint tidak valid.');
    }
    if (uri.scheme.toLowerCase() != 'https') {
      throw InsecureEndpointException(
        'Komunikasi cleartext ditolak (wajib HTTPS, ditemukan skema "${uri.scheme}").',
      );
    }
    if (uri.userInfo.isNotEmpty) {
      throw const InsecureEndpointException(
        'Kredensial tidak boleh disematkan pada userInfo URL.',
      );
    }
    for (final param in uri.queryParameters.keys) {
      if (_forbiddenQueryKeys.contains(param.toLowerCase())) {
        throw InsecureEndpointException(
          'Token/kredensial tidak boleh dikirim melalui query parameter "$param".',
        );
      }
    }
    return uri;
  }

  /// Membangun Dio client dengan Certificate Pinning ketat (`withTrustedRoots: false`)
  /// HANYA untuk backend milik sendiri yang rotasi sertifikatnya dikendalikan tim.
  /// Tidak ada `badCertificateCallback` yang mengembalikan `true`.
  static Dio buildPinnedDioClient({
    required String baseUrl,
    required List<int> primaryTrustedPemBytes,
    List<int>? backupTrustedPemBytes,
    Duration timeout = const Duration(seconds: 8),
  }) {
    final validated = validateHttpsUrl(baseUrl);
    if (primaryTrustedPemBytes.isEmpty) {
      throw ArgumentError('Primary PEM certificate bytes tidak boleh kosong.');
    }

    final dio = Dio(
      BaseOptions(
        baseUrl: validated.toString(),
        connectTimeout: timeout,
        receiveTimeout: timeout,
      ),
    );

    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final context = SecurityContext(withTrustedRoots: false);
        context.setTrustedCertificatesBytes(primaryTrustedPemBytes);
        if (backupTrustedPemBytes != null && backupTrustedPemBytes.isNotEmpty) {
          context.setTrustedCertificatesBytes(backupTrustedPemBytes);
        }
        final client = HttpClient(context: context);
        // Tolak eksplisit seluruh sertifikat yang gagal validasi trust context.
        client.badCertificateCallback = (_, _, _) => false;
        return client;
      },
    );

    return dio;
  }
}
