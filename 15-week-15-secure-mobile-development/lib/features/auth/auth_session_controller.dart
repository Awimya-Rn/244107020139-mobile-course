import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai/ai_cache.dart';
import '../../core/security/safe_logger.dart';
import '../../core/security/token_store.dart';
import '../../shared/widgets/app_cached_network_image.dart';

enum SessionStatus { unauthenticated, authenticated, expired, accessDenied }

class AuthGatewayException implements Exception {
  const AuthGatewayException({
    required this.statusCode,
    required this.userMessage,
  });

  final int statusCode;
  final String userMessage;

  @override
  String toString() => userMessage;
}

/// Kontrak komunikasi autentikasi agar siklus hidup token di klien dapat diuji
/// secara deterministik (mengingat aplikasi utama belum memiliki server auth milik sendiri).
abstract interface class AuthGateway {
  Future<AuthTokens> login({
    required String identifier,
    required String password,
  });

  Future<AuthTokens> refresh({required String refreshToken});

  Future<String> fetchProtectedResource({required String accessToken});

  Future<void> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  });
}

/// Gateway simulasi terkendali tanpa menyimpan kredensial produksi atau PII di token.
class SimulatedCampusAuthGateway implements AuthGateway {
  SimulatedCampusAuthGateway({
    DateTime Function()? clock,
    this.accessTokenTtl = const Duration(minutes: 15),
  }) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Duration accessTokenTtl;

  int _counter = 0;
  final Set<String> _revokedRefreshTokens = <String>{};
  final Set<String> _forbiddenAccessTokens = <String>{};

  void revokeRefreshToken(String refreshToken) {
    _revokedRefreshTokens.add(refreshToken);
  }

  void markAccessForbidden(String accessToken) {
    _forbiddenAccessTokens.add(accessToken);
  }

  @override
  Future<AuthTokens> login({
    required String identifier,
    required String password,
  }) async {
    final cleanId = identifier.trim();
    if (cleanId.isEmpty || password.length < 8) {
      throw const AuthGatewayException(
        statusCode: 400,
        userMessage: 'Identitas atau kata sandi tidak memenuhi syarat.',
      );
    }
    if (password == 'wrongpass123') {
      throw const AuthGatewayException(
        statusCode: 401,
        userMessage: 'Kredensial tidak valid.',
      );
    }
    final id = ++_counter;
    final now = _clock().toUtc();
    // Token acak opak tanpa menyematkan email/NIM pengguna di dalamnya.
    return AuthTokens(
      accessToken: ' opaque_acc_${id}_${now.millisecondsSinceEpoch}'.trim(),
      refreshToken: 'opaque_ref_${id}_${now.millisecondsSinceEpoch}',
      expiresAt: now.add(accessTokenTtl),
    );
  }

  @override
  Future<AuthTokens> refresh({required String refreshToken}) async {
    if (refreshToken.trim().isEmpty ||
        _revokedRefreshTokens.contains(refreshToken) ||
        !refreshToken.startsWith('opaque_ref_')) {
      throw const AuthGatewayException(
        statusCode: 401,
        userMessage: 'Sesi telah berakhir atau dicabut. Silakan masuk kembali.',
      );
    }
    final id = ++_counter;
    final now = _clock().toUtc();
    return AuthTokens(
      accessToken: 'opaque_acc_renewed_${id}_${now.millisecondsSinceEpoch}',
      refreshToken: 'opaque_ref_rotated_${id}_${now.millisecondsSinceEpoch}',
      expiresAt: now.add(accessTokenTtl),
    );
  }

  @override
  Future<String> fetchProtectedResource({required String accessToken}) async {
    if (_forbiddenAccessTokens.contains(accessToken)) {
      throw const AuthGatewayException(
        statusCode: 403,
        userMessage: 'Akses ditolak (403): akun tidak memiliki izin.',
      );
    }
    if (!accessToken.startsWith('opaque_acc_')) {
      throw const AuthGatewayException(
        statusCode: 401,
        userMessage: 'Access token tidak sah atau kedaluwarsa (401).',
      );
    }
    return 'Data akademik terproteksi berhasil diakses.';
  }

  @override
  Future<void> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!accessToken.startsWith('opaque_acc_')) {
      throw const AuthGatewayException(
        statusCode: 401,
        userMessage: 'Sesi tidak valid untuk mengganti kata sandi.',
      );
    }
    if (newPassword.length < 8 || newPassword == currentPassword) {
      throw const AuthGatewayException(
        statusCode: 400,
        userMessage: 'Kata sandi baru minimal 8 karakter dan harus berbeda dari kata sandi lama.',
      );
    }
  }
}

/// Interceptor Dio yang menyisipkan `Authorization: Bearer` hanya di header
/// (menolak token di query URL), me-refresh otomatis satu kali saat 401,
/// dan membersihkan TokenStore bila refresh gagal permanen.
class BearerAuthRefreshInterceptor extends Interceptor {
  BearerAuthRefreshInterceptor({
    required this.tokenStore,
    required this.authGateway,
    this.onSessionInvalidated,
  });

  final TokenStore tokenStore;
  final AuthGateway authGateway;
  final void Function(int statusCode)? onSessionInvalidated;

  bool _isRefreshing = false;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // Pastikan token tidak pernah bocor lewat query parameter.
    options.queryParameters.removeWhere(
      (key, _) => const {
        'token',
        'access_token',
        'refresh_token',
      }.contains(key.toLowerCase()),
    );

    final tokens = await tokenStore.readTokens();
    if (tokens != null) {
      options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final alreadyRetried = err.requestOptions.extra['auth_retried'] == true;

    if (statusCode == 401 && !alreadyRetried && !_isRefreshing) {
      _isRefreshing = true;
      try {
        final current = await tokenStore.readTokens();
        if (current == null) {
          onSessionInvalidated?.call(401);
          return handler.next(_scrubException(err));
        }
        final refreshed = await authGateway.refresh(
          refreshToken: current.refreshToken,
        );
        await tokenStore.saveTokens(refreshed);

        final retryOptions = err.requestOptions
          ..headers['Authorization'] = 'Bearer ${refreshed.accessToken}'
          ..extra['auth_retried'] = true;

        final dio = Dio(
          BaseOptions(
            baseUrl: retryOptions.baseUrl,
            connectTimeout: retryOptions.connectTimeout,
            receiveTimeout: retryOptions.receiveTimeout,
          ),
        );
        final response = await dio.fetch<dynamic>(retryOptions);
        return handler.resolve(response);
      } catch (_) {
        await tokenStore.clearTokens();
        onSessionInvalidated?.call(401);
        return handler.next(_scrubException(err));
      } finally {
        _isRefreshing = false;
      }
    }

    if (statusCode == 403) {
      onSessionInvalidated?.call(403);
    }

    handler.next(_scrubException(err));
  }

  DioException _scrubException(DioException err) {
    final cleanHeaders = Map<String, dynamic>.from(err.requestOptions.headers)
      ..remove('Authorization')
      ..remove('authorization')
      ..remove('x-goog-api-key');
    final scrubbedRequest = err.requestOptions.copyWith(headers: cleanHeaders);
    return DioException(
      requestOptions: scrubbedRequest,
      response: err.response,
      type: err.type,
      message: err.message == null ? null : SafeLogger.redact(err.message!),
    );
  }
}

class AuthSessionState {
  const AuthSessionState({
    this.status = SessionStatus.unauthenticated,
    this.expiresAt,
    this.statusMessage,
    this.errorMessage,
    this.isBusy = false,
  });

  final SessionStatus status;
  final DateTime? expiresAt;
  final String? statusMessage;
  final String? errorMessage;
  final bool isBusy;

  bool get isAuthenticated => status == SessionStatus.authenticated;

  AuthSessionState copyWith({
    SessionStatus? status,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
    String? statusMessage,
    bool clearStatusMessage = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    bool? isBusy,
  }) {
    return AuthSessionState(
      status: status ?? this.status,
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
      statusMessage: clearStatusMessage
          ? null
          : (statusMessage ?? this.statusMessage),
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

class AuthSessionNotifier extends Notifier<AuthSessionState> {
  @override
  AuthSessionState build() {
    Future.microtask(restoreSession);
    return const AuthSessionState();
  }

  Future<void> restoreSession() async {
    final store = ref.read(tokenStoreProvider);
    try {
      final stored = await store.readTokens();
      if (stored == null) {
        state = const AuthSessionState(status: SessionStatus.unauthenticated);
        return;
      }
      final now = ref.read(authClockProvider)().toUtc();
      if (stored.isExpired(now: now)) {
        await _attemptRefresh(stored.refreshToken);
        return;
      }
      state = AuthSessionState(
        status: SessionStatus.authenticated,
        expiresAt: stored.expiresAt,
      );
    } on TokenStorageException catch (e) {
      state = AuthSessionState(
        status: SessionStatus.unauthenticated,
        errorMessage: e.message,
      );
    }
  }

  Future<bool> login({
    required String identifier,
    required String password,
  }) async {
    final cleanId = identifier.trim();
    if (cleanId.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Identitas akun tidak boleh kosong.',
        clearStatusMessage: true,
      );
      return false;
    }
    if (password.length < 8) {
      state = state.copyWith(
        errorMessage: 'Kata sandi minimal 8 karakter.',
        clearStatusMessage: true,
      );
      return false;
    }

    state = state.copyWith(
      isBusy: true,
      clearErrorMessage: true,
      clearStatusMessage: true,
    );

    try {
      final tokens = await ref
          .read(authGatewayProvider)
          .login(identifier: cleanId, password: password);
      await ref.read(tokenStoreProvider).saveTokens(tokens);
      SafeLogger.debug('Sesi berhasil dibuat hingga ${tokens.expiresAt}');
      state = AuthSessionState(
        status: SessionStatus.authenticated,
        expiresAt: tokens.expiresAt,
        statusMessage: 'Sesi aktif tersimpan terenkripsi di Secure Storage.',
      );
      return true;
    } on AuthGatewayException catch (e) {
      state = AuthSessionState(
        status: e.statusCode == 403
            ? SessionStatus.accessDenied
            : SessionStatus.unauthenticated,
        errorMessage: SafeLogger.redact(e.userMessage),
      );
      return false;
    } on TokenStorageException catch (e) {
      state = AuthSessionState(
        status: SessionStatus.unauthenticated,
        errorMessage: e.message,
      );
      return false;
    }
  }

  /// Mengakses resource terproteksi: otomatis me-refresh jika access token
  /// kedaluwarsa atau ditolak 401; menghapus token lokal jika refresh gagal permanen.
  Future<void> accessProtectedResource() async {
    final store = ref.read(tokenStoreProvider);
    final gateway = ref.read(authGatewayProvider);
    final current = await store.readTokens();

    if (current == null) {
      state = const AuthSessionState(
        status: SessionStatus.expired,
        errorMessage: 'Sesi tidak ditemukan atau telah berakhir.',
      );
      return;
    }

    state = state.copyWith(isBusy: true, clearErrorMessage: true);

    var activeTokens = current;
    final now = ref.read(authClockProvider)().toUtc();
    if (activeTokens.isExpired(now: now)) {
      final refreshed = await _attemptRefresh(activeTokens.refreshToken);
      if (refreshed == null) return;
      activeTokens = refreshed;
    }

    try {
      final data = await gateway.fetchProtectedResource(
        accessToken: activeTokens.accessToken,
      );
      state = state.copyWith(
        status: SessionStatus.authenticated,
        expiresAt: activeTokens.expiresAt,
        isBusy: false,
        statusMessage: data,
        clearErrorMessage: true,
      );
    } on AuthGatewayException catch (e) {
      if (e.statusCode == 401) {
        final refreshed = await _attemptRefresh(activeTokens.refreshToken);
        if (refreshed == null) return;
        try {
          final retryData = await gateway.fetchProtectedResource(
            accessToken: refreshed.accessToken,
          );
          state = state.copyWith(
            status: SessionStatus.authenticated,
            expiresAt: refreshed.expiresAt,
            isBusy: false,
            statusMessage: retryData,
            clearErrorMessage: true,
          );
        } on AuthGatewayException catch (retryErr) {
          await _handlePermanentAuthFailure(retryErr);
        }
        return;
      }
      await _handlePermanentAuthFailure(e);
    }
  }

  Future<AuthTokens?> _attemptRefresh(String refreshToken) async {
    try {
      final renewed = await ref
          .read(authGatewayProvider)
          .refresh(refreshToken: refreshToken);
      await ref.read(tokenStoreProvider).saveTokens(renewed);
      state = AuthSessionState(
        status: SessionStatus.authenticated,
        expiresAt: renewed.expiresAt,
        statusMessage: 'Access token berhasil diperbarui otomatis.',
      );
      return renewed;
    } on AuthGatewayException catch (e) {
      await ref.read(tokenStoreProvider).clearTokens();
      state = AuthSessionState(
        status: e.statusCode == 403
            ? SessionStatus.accessDenied
            : SessionStatus.expired,
        errorMessage: SafeLogger.redact(e.userMessage),
      );
      return null;
    } on TokenStorageException catch (e) {
      state = AuthSessionState(
        status: SessionStatus.expired,
        errorMessage: e.message,
      );
      return null;
    }
  }

  Future<void> _handlePermanentAuthFailure(AuthGatewayException e) async {
    if (e.statusCode == 401 || e.statusCode == 403) {
      await ref.read(tokenStoreProvider).clearTokens();
    }
    state = AuthSessionState(
      status: e.statusCode == 403
          ? SessionStatus.accessDenied
          : SessionStatus.expired,
      errorMessage: SafeLogger.redact(e.userMessage),
    );
  }

  /// Menghapus token lokal saat ganti password agar semua klien wajib autentikasi ulang.
  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final store = ref.read(tokenStoreProvider);
    final current = await store.readTokens();
    if (current == null) {
      state = const AuthSessionState(
        status: SessionStatus.expired,
        errorMessage: 'Sesi sudah berakhir. Masuk kembali terlebih dahulu.',
      );
      return false;
    }

    try {
      await ref
          .read(authGatewayProvider)
          .changePassword(
            accessToken: current.accessToken,
            currentPassword: currentPassword,
            newPassword: newPassword,
          );
      await store.clearTokens();
      state = const AuthSessionState(
        status: SessionStatus.unauthenticated,
        statusMessage: 'Kata sandi diperbarui. Token lokal telah dihapus, silakan masuk ulang.',
      );
      return true;
    } on AuthGatewayException catch (e) {
      state = state.copyWith(
        errorMessage: SafeLogger.redact(e.userMessage),
        clearStatusMessage: true,
      );
      return false;
    }
  }

  /// Menghapus token dari secure storage lokal saat logout.
  /// Catatan: penghapusan di klien tidak mencabut sesi di server tanpa panggilan endpoint revokasi backend.
  Future<void> logout() async {
    await ref.read(tokenStoreProvider).clearTokens();
    state = const AuthSessionState(
      status: SessionStatus.unauthenticated,
      statusMessage: 'Anda telah keluar dan token lokal telah dihapus.',
    );
  }

  /// Data minimization: memungkinkan pengguna menghapus seluruh cache AI & gambar lokal kapan saja.
  Future<void> purgeLocalCaches() async {
    await ref.read(aiResponseCacheProvider).clear();
    await ImageBytesCache.instance.clearAll();
    state = state.copyWith(
      statusMessage: 'Cache jawaban AI dan gambar lokal berhasil dibersihkan.',
      clearErrorMessage: true,
    );
  }
}

final authClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

final authGatewayProvider = Provider<AuthGateway>((ref) {
  return SimulatedCampusAuthGateway(clock: ref.watch(authClockProvider));
});

final authSessionProvider =
    NotifierProvider<AuthSessionNotifier, AuthSessionState>(
      AuthSessionNotifier.new,
    );
