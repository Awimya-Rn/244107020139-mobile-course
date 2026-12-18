import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/security/token_store.dart';

/// Konstanta tunggal nama model Gemini sesuai dokumentasi resmi ai.google.dev.
const String kGeminiModel = 'gemini-3.8-flash';

/// Key penyimpanan API key pada flutter_secure_storage.
const String kAiApiKeyStorageKey = 'ai_api_key';

/// System instruction resmi untuk asisten kampus.
const String kCampusSystemInstruction =
    'Kamu asisten kampus ramah, jawab dalam Bahasa Indonesia, maksimal 2 kalimat. '
    'Jangan memberikan atau meminta data pribadi. Jika tidak tahu, katakan tidak tahu.';

/// Jenis kegagalan yang dapat terjadi saat berkomunikasi dengan layanan AI.
enum AiErrorType {
  missingApiKey,
  unauthorized,
  rateLimited,
  badRequest,
  serverError,
  timeout,
  noInternet,
  emptyResponse,
}

/// Exception terstruktur dengan pesan ramah pengguna tanpa membocorkan rahasia.
class AiServiceException implements Exception {
  const AiServiceException({
    required this.type,
    required this.message,
    this.statusCode,
  });

  final AiErrorType type;
  final String message;
  final int? statusCode;

  /// Menentukan apakah error layak ditawarkan dialog "Layanan AI Sibuk" & fallback.
  bool get isServiceBusyOrUnavailable => switch (type) {
    AiErrorType.rateLimited ||
    AiErrorType.serverError ||
    AiErrorType.timeout ||
    AiErrorType.noInternet ||
    AiErrorType.emptyResponse => true,
    AiErrorType.missingApiKey ||
    AiErrorType.unauthorized ||
    AiErrorType.badRequest => false,
  };

  @override
  String toString() => message;
}

/// Kontrak penyimpanan key-value aman agar mudah di-mock/fake pada pengujian.
abstract interface class AiKeyValueStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Implementasi default yang mendelegasikan penyimpanan ke [TokenStore] terpusat
/// (Android Keystore RSA-OAEP + AES-GCM / iOS Keychain `first_unlock_this_device`).
class SecureAiStorage implements AiKeyValueStorage {
  SecureAiStorage([TokenStore? tokenStore])
    : _tokenStore = tokenStore ?? SecureTokenStore();

  final TokenStore _tokenStore;

  @override
  Future<String?> read(String key) => _tokenStore.readSecret(key);

  @override
  Future<void> write(String key, String value) =>
      _tokenStore.writeSecret(key, value);

  @override
  Future<void> delete(String key) => _tokenStore.deleteSecret(key);
}

/// Service komunikasi streaming SSE dengan Google Gemini API.
class AiService {
  AiService({
    http.Client? client,
    AiKeyValueStorage? storage,
    this.model = kGeminiModel,
    this.timeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client(),
       _storage = storage ?? SecureAiStorage();

  final http.Client _client;
  final AiKeyValueStorage _storage;
  final String model;
  final Duration timeout;

  /// Menyimpan atau menghapus (jika kosong) API key di secure storage.
  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await _storage.delete(kAiApiKeyStorageKey);
      return;
    }
    await _storage.write(kAiApiKeyStorageKey, trimmed);
  }

  /// Memeriksa apakah API key sudah tersimpan tanpa mengekspos nilainya ke UI.
  Future<bool> hasApiKey() async {
    final key = await _storage.read(kAiApiKeyStorageKey);
    return key != null && key.trim().isNotEmpty;
  }

  /// Mengirim pertanyaan ke endpoint `streamGenerateContent?alt=sse` dan
  /// menghasilkan potongan jawaban secara bertahap (streaming).
  Stream<String> ask(String question) async* {
    final trimmedQuestion = question.trim();
    if (trimmedQuestion.isEmpty) {
      throw const AiServiceException(
        type: AiErrorType.badRequest,
        message: 'Pertanyaan tidak boleh kosong.',
      );
    }

    final apiKey = (await _storage.read(kAiApiKeyStorageKey))?.trim();
    if (apiKey == null || apiKey.isEmpty) {
      throw const AiServiceException(
        type: AiErrorType.missingApiKey,
        message: 'API key belum diatur. Ketuk ikon kunci di pojok kanan atas untuk menyimpan Gemini API key Anda.',
      );
    }

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$model:streamGenerateContent',
      const {'alt': 'sse'},
    );

    final request = http.Request('POST', uri)
      ..headers.addAll({
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'text/event-stream',
        'x-goog-api-key': apiKey,
      })
      ..body = jsonEncode({
        'system_instruction': {
          'parts': [
            {'text': kCampusSystemInstruction},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': trimmedQuestion},
            ],
          },
        ],
        'generationConfig': {'temperature': 0.4, 'maxOutputTokens': 256},
      });

    http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(timeout);
    } on TimeoutException {
      throw const AiServiceException(
        type: AiErrorType.timeout,
        message: 'Waktu koneksi ke asisten AI habis. Periksa jaringan internet Anda lalu coba lagi.',
      );
    } on SocketException {
      throw const AiServiceException(
        type: AiErrorType.noInternet,
        message: 'Tidak ada koneksi internet. Periksa Wi-Fi atau data seluler Anda lalu coba lagi.',
      );
    } on http.ClientException {
      throw const AiServiceException(
        type: AiErrorType.noInternet,
        message: 'Gagal terhubung ke layanan AI. Periksa koneksi jaringan Anda lalu coba lagi.',
      );
    }

    if (response.statusCode != 200) {
      try {
        await response.stream.drain<void>().timeout(const Duration(seconds: 3));
      } catch (_) {
        // Abaikan error saat menguras body gagal.
      }
      throw _mapHttpStatusError(response.statusCode);
    }

    var hasEmittedText = false;
    var blockedBySafety = false;

    try {
      final bytesBuilder = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        bytesBuilder.add(chunk);
        // Cek apakah sudah ada baris SSE lengkap (\n) yang dapat di-yield segera.
        final currentText = utf8.decode(
          bytesBuilder.toBytes(),
          allowMalformed: true,
        );
        final lastNewline = currentText.lastIndexOf('\n');
        if (lastNewline == -1) continue;

        final completeSection = currentText.substring(0, lastNewline);
        final remainder = currentText.substring(lastNewline + 1);
        bytesBuilder.clear();
        if (remainder.isNotEmpty) {
          bytesBuilder.add(utf8.encode(remainder));
        }

        for (final rawLine in completeSection.split('\n')) {
          final emitted = _extractSseLineText(
            rawLine,
            onBlockedBySafety: () => blockedBySafety = true,
          );
          if (emitted != null) {
            hasEmittedText = true;
            yield emitted;
          }
        }
      }

      if (bytesBuilder.isNotEmpty) {
        final tail = utf8.decode(bytesBuilder.toBytes(), allowMalformed: true);
        for (final rawLine in tail.split('\n')) {
          final emitted = _extractSseLineText(
            rawLine,
            onBlockedBySafety: () => blockedBySafety = true,
          );
          if (emitted != null) {
            hasEmittedText = true;
            yield emitted;
          }
        }
      }
    } on TimeoutException {
      throw const AiServiceException(
        type: AiErrorType.timeout,
        message: 'Aliran jawaban AI terputus karena waktu tunggu habis. Silakan coba lagi.',
      );
    } on SocketException {
      throw const AiServiceException(
        type: AiErrorType.noInternet,
        message: 'Koneksi internet terputus saat menerima jawaban. Periksa jaringan Anda lalu coba lagi.',
      );
    } on http.ClientException {
      throw const AiServiceException(
        type: AiErrorType.noInternet,
        message: 'Koneksi ke server AI terputus. Silakan coba lagi.',
      );
    }

    if (!hasEmittedText) {
      if (blockedBySafety) {
        throw const AiServiceException(
          type: AiErrorType.emptyResponse,
          message: 'Maaf, pertanyaan tidak dapat dijawab karena kebijakan keamanan konten.',
        );
      }
      throw const AiServiceException(
        type: AiErrorType.emptyResponse,
        message: 'Maaf, asisten tidak mengirimkan jawaban (respons kosong). Silakan coba ulangi pertanyaan Anda.',
      );
    }
  }

  String? _extractSseLineText(
    String rawLine, {
    required void Function() onBlockedBySafety,
  }) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith(':') || !line.startsWith('data:')) {
      return null;
    }
    final payload = line.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') {
      return null;
    }

    Map<String, dynamic> decoded;
    try {
      final jsonValue = jsonDecode(payload);
      if (jsonValue is! Map<String, dynamic>) return null;
      decoded = jsonValue;
    } on FormatException {
      return null;
    }

    final promptFeedback = decoded['promptFeedback'];
    if (promptFeedback is Map<String, dynamic> &&
        promptFeedback['blockReason'] != null) {
      onBlockedBySafety();
    }

    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;

    final firstCandidate = candidates.first;
    if (firstCandidate is! Map<String, dynamic>) return null;

    if (firstCandidate['finishReason'] == 'SAFETY') {
      onBlockedBySafety();
    }

    final content = firstCandidate['content'];
    if (content is! Map<String, dynamic>) return null;

    final parts = content['parts'];
    if (parts is! List) return null;

    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map<String, dynamic>) {
        final text = part['text'];
        if (text is String && text.isNotEmpty) {
          buffer.write(text);
        }
      }
    }
    return buffer.isEmpty ? null : buffer.toString();
  }

  AiServiceException _mapHttpStatusError(int statusCode) {
    if (statusCode == 429) {
      return const AiServiceException(
        type: AiErrorType.rateLimited,
        statusCode: 429,
        message: 'Layanan AI sedang sibuk karena batas kuota tercapai (429). Tunggu sebentar lalu coba lagi.',
      );
    }
    if (statusCode == 401 || statusCode == 403) {
      return AiServiceException(
        type: AiErrorType.unauthorized,
        statusCode: statusCode,
        message:
            'API key tidak valid atau akses ditolak ($statusCode). Periksa kembali API key Anda di Pengaturan.',
      );
    }
    if (statusCode == 400 || statusCode == 404) {
      return AiServiceException(
        type: AiErrorType.badRequest,
        statusCode: statusCode,
        message:
            'Permintaan ditolak oleh server AI ($statusCode). Periksa konfigurasi model atau format pesan.',
      );
    }
    return AiServiceException(
      type: AiErrorType.serverError,
      statusCode: statusCode,
      message:
          'Layanan AI sedang mengalami gangguan server ($statusCode). Silakan coba lagi beberapa saat lagi.',
    );
  }
}

/// Provider untuk abstraksi secure storage (dapat di-override saat pengujian).
final aiStorageProvider = Provider<AiKeyValueStorage>((ref) {
  return SecureAiStorage(ref.watch(tokenStoreProvider));
});

/// Provider untuk HTTP client (dapat di-override saat pengujian).
final aiHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Provider utama untuk [AiService].
final aiServiceProvider = Provider<AiService>((ref) {
  return AiService(
    client: ref.watch(aiHttpClientProvider),
    storage: ref.watch(aiStorageProvider),
  );
});
