import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorageException implements Exception {
  const TokenStorageException(this.message);
  final String message;

  @override
  String toString() => 'TokenStorageException: $message';
}

/// Representasi pasangan token sesi dengan masa berlaku access token pendek.
/// `toString()` sengaja disamarkan agar token tidak pernah bocor ke log/UI.
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool isExpired({DateTime? now}) {
    final reference = now ?? DateTime.now();
    return !reference.isBefore(expiresAt);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
  };

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    final access = (json['accessToken'] as String? ?? '').trim();
    final refresh = (json['refreshToken'] as String? ?? '').trim();
    final expiresRaw = json['expiresAt'] as String? ?? '';
    final expires = DateTime.tryParse(expiresRaw);
    if (access.isEmpty || refresh.isEmpty || expires == null) {
      throw const FormatException('Invalid AuthTokens payload');
    }
    return AuthTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expires.toUtc(),
    );
  }

  @override
  String toString() =>
      'AuthTokens(accessToken: [REDACTED], refreshToken: [REDACTED], expiresAt: ${expiresAt.toIso8601String()})';
}

/// Satu abstraksi penyimpanan token dan kredensial kecil terenkripsi di perangkat.
abstract interface class TokenStore {
  Future<void> saveTokens(AuthTokens tokens);
  Future<AuthTokens?> readTokens();
  Future<void> clearTokens();

  Future<void> writeSecret(String key, String value);
  Future<String?> readSecret(String key);
  Future<void> deleteSecret(String key);
}

/// Implementasi produksi berbasis `flutter_secure_storage` v11.2.0:
/// - Android: RSA-OAEP + AES/GCM/NoPadding (Android Keystore, API 23+) dengan
///   `storageNamespace` terisolasi.
/// - iOS: Keychain `first_unlock_this_device` dengan `synchronizable: false`
///   agar token tidak disinkronkan ke iCloud atau dipulihkan ke perangkat lain.
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? _buildHardenedStorage();

  static const String _kAuthTokensKey = 'auth_session_tokens_v1';

  static FlutterSecureStorage _buildHardenedStorage() {
    return const FlutterSecureStorage(
      aOptions: AndroidOptions(
        resetOnError: true,
        migrateOnAlgorithmChange: true,
        storageNamespace: 'campus_secure_store_v1',
      ),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
        synchronizable: false,
      ),
    );
  }

  final FlutterSecureStorage _storage;

  static void validateTokenFormat(String token, {required String label}) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      throw TokenStorageException('$label tidak boleh kosong.');
    }
    if (RegExp(r'\s').hasMatch(trimmed) ||
        trimmed.contains('?') ||
        trimmed.contains('&')) {
      throw TokenStorageException('$label mengandung karakter tidak valid.');
    }
  }

  @override
  Future<void> saveTokens(AuthTokens tokens) async {
    validateTokenFormat(tokens.accessToken, label: 'Access token');
    validateTokenFormat(tokens.refreshToken, label: 'Refresh token');
    try {
      await _storage.write(
        key: _kAuthTokensKey,
        value: jsonEncode(tokens.toJson()),
      );
    } catch (_) {
      throw const TokenStorageException(
        'Gagal menyimpan sesi secara aman di perangkat.',
      );
    }
  }

  @override
  Future<AuthTokens?> readTokens() async {
    try {
      final raw = await _storage.read(key: _kAuthTokensKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await clearTokens();
        return null;
      }
      return AuthTokens.fromJson(decoded);
    } on FormatException {
      await clearTokens();
      return null;
    } catch (_) {
      throw const TokenStorageException(
        'Gagal membaca sesi aman dari perangkat.',
      );
    }
  }

  @override
  Future<void> clearTokens() async {
    try {
      await _storage.delete(key: _kAuthTokensKey);
    } catch (_) {
      throw const TokenStorageException(
        'Gagal menghapus sesi lokal dari penyimpanan aman.',
      );
    }
  }

  @override
  Future<void> writeSecret(String key, String value) async {
    final cleanKey = key.trim();
    final cleanVal = value.trim();
    if (cleanKey.isEmpty) {
      throw const TokenStorageException('Nama key rahasia tidak valid.');
    }
    if (cleanVal.isEmpty) {
      await deleteSecret(cleanKey);
      return;
    }
    try {
      await _storage.write(key: cleanKey, value: cleanVal);
    } catch (_) {
      throw const TokenStorageException('Gagal menyimpan kredensial aman.');
    }
  }

  @override
  Future<String?> readSecret(String key) async {
    try {
      return await _storage.read(key: key.trim());
    } catch (_) {
      throw const TokenStorageException('Gagal membaca kredensial aman.');
    }
  }

  @override
  Future<void> deleteSecret(String key) async {
    try {
      await _storage.delete(key: key.trim());
    } catch (_) {
      throw const TokenStorageException('Gagal menghapus kredensial aman.');
    }
  }
}

/// Implementasi palsu di memori untuk unit, widget, dan integration test
/// tanpa plugin native maupun kredensial produksi.
class FakeTokenStore implements TokenStore {
  FakeTokenStore({
    AuthTokens? initialTokens,
    Map<String, String>? initialSecrets,
    this.failRead = false,
    this.failWrite = false,
    this.failClear = false,
  }) : _tokens = initialTokens,
       _secrets = Map<String, String>.from(initialSecrets ?? const {});

  AuthTokens? _tokens;
  final Map<String, String> _secrets;

  bool failRead;
  bool failWrite;
  bool failClear;
  int clearTokensCallCount = 0;
  int saveTokensCallCount = 0;

  @override
  Future<void> saveTokens(AuthTokens tokens) async {
    SecureTokenStore.validateTokenFormat(
      tokens.accessToken,
      label: 'Access token',
    );
    SecureTokenStore.validateTokenFormat(
      tokens.refreshToken,
      label: 'Refresh token',
    );
    if (failWrite) {
      throw const TokenStorageException('Simulasi gagal tulis secure storage.');
    }
    saveTokensCallCount++;
    _tokens = tokens;
  }

  @override
  Future<AuthTokens?> readTokens() async {
    if (failRead) {
      throw const TokenStorageException('Simulasi gagal baca secure storage.');
    }
    return _tokens;
  }

  @override
  Future<void> clearTokens() async {
    if (failClear) {
      throw const TokenStorageException('Simulasi gagal hapus secure storage.');
    }
    clearTokensCallCount++;
    _tokens = null;
  }

  @override
  Future<void> writeSecret(String key, String value) async {
    if (failWrite) {
      throw const TokenStorageException('Simulasi gagal tulis secret.');
    }
    final clean = value.trim();
    if (clean.isEmpty) {
      _secrets.remove(key.trim());
      return;
    }
    _secrets[key.trim()] = clean;
  }

  @override
  Future<String?> readSecret(String key) async {
    if (failRead) {
      throw const TokenStorageException('Simulasi gagal baca secret.');
    }
    return _secrets[key.trim()];
  }

  @override
  Future<void> deleteSecret(String key) async {
    if (failClear) {
      throw const TokenStorageException('Simulasi gagal hapus secret.');
    }
    _secrets.remove(key.trim());
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) {
  return SecureTokenStore();
});
