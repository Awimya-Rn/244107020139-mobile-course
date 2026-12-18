import 'dart:convert';
import 'dart:io';

import 'package:aplikasi_pertama/ai/ai_cache.dart';
import 'package:aplikasi_pertama/core/security/network_security.dart';
import 'package:aplikasi_pertama/core/security/safe_logger.dart';
import 'package:aplikasi_pertama/core/security/token_store.dart';
import 'package:aplikasi_pertama/features/announcements/data/datasources/http_client.dart';
import 'package:aplikasi_pertama/features/auth/auth_session_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

class _FakeDioAdapter implements HttpClientAdapter {
  _FakeDioAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler(options);

  @override
  void close({bool force = false}) {}
}

/// Menghasilkan Root CA + sertifikat leaf server bertanda tangan CA secara sementara
/// di direktori temp OS saat runtime menggunakan `keytool` bawaan JDK agar TIDAK ADA
/// private key yang pernah disimpan di dalam kode sumber atau repository Git.
Future<({List<int> serverP12Bytes, List<int> caPemBytes})?>
_generateEphemeralCaAndLeaf(Directory tempDir, String prefix) async {
  final caP12 = '${tempDir.path}${Platform.pathSeparator}${prefix}_ca.p12';
  final caPem = '${tempDir.path}${Platform.pathSeparator}${prefix}_ca.pem';
  final leafP12 = '${tempDir.path}${Platform.pathSeparator}${prefix}_leaf.p12';
  final leafCsr = '${tempDir.path}${Platform.pathSeparator}${prefix}_leaf.csr';
  final leafPem = '${tempDir.path}${Platform.pathSeparator}${prefix}_leaf.pem';
  const pass = 'ephemeral_test_only_pwd';

  try {
    // 1. Buat Root CA sementara
    final r1 = await Process.run('keytool', [
      '-genkeypair',
      '-alias',
      'ca',
      '-keyalg',
      'RSA',
      '-keysize',
      '2048',
      '-storetype',
      'PKCS12',
      '-keystore',
      caP12,
      '-storepass',
      pass,
      '-keypass',
      pass,
      '-dname',
      'CN=${prefix}_RootCA, O=TestOnly, C=ID',
      '-ext',
      'bc:c=ca:true',
      '-ext',
      'ku:c=keyCertSign,cRLSign',
      '-validity',
      '2',
    ]);
    if (r1.exitCode != 0) return null;

    final r2 = await Process.run('keytool', [
      '-exportcert',
      '-alias',
      'ca',
      '-keystore',
      caP12,
      '-storepass',
      pass,
      '-rfc',
      '-file',
      caPem,
    ]);
    if (r2.exitCode != 0) return null;

    // 2. Buat keypair server leaf + CSR
    final r3 = await Process.run('keytool', [
      '-genkeypair',
      '-alias',
      'leaf',
      '-keyalg',
      'RSA',
      '-keysize',
      '2048',
      '-storetype',
      'PKCS12',
      '-keystore',
      leafP12,
      '-storepass',
      pass,
      '-keypass',
      pass,
      '-dname',
      'CN=127.0.0.1, O=TestOnly, C=ID',
      '-validity',
      '2',
    ]);
    if (r3.exitCode != 0) return null;

    final r4 = await Process.run('keytool', [
      '-certreq',
      '-alias',
      'leaf',
      '-keystore',
      leafP12,
      '-storepass',
      pass,
      '-file',
      leafCsr,
    ]);
    if (r4.exitCode != 0) return null;

    // 3. Tanda tangani CSR leaf dengan Root CA (sertakan SAN IP 127.0.0.1 & serverAuth)
    final r5 = await Process.run('keytool', [
      '-gencert',
      '-alias',
      'ca',
      '-keystore',
      caP12,
      '-storepass',
      pass,
      '-infile',
      leafCsr,
      '-outfile',
      leafPem,
      '-rfc',
      '-ext',
      'SAN=ip:127.0.0.1',
      '-ext',
      'ku:c=digitalSignature,keyEncipherment',
      '-ext',
      'eku=serverAuth',
      '-validity',
      '2',
    ]);
    if (r5.exitCode != 0) return null;

    // 4. Impor CA + leaf cert ke keystore server PKCS12
    final r6 = await Process.run('keytool', [
      '-importcert',
      '-noprompt',
      '-alias',
      'ca',
      '-keystore',
      leafP12,
      '-storepass',
      pass,
      '-file',
      caPem,
    ]);
    if (r6.exitCode != 0) return null;

    final r7 = await Process.run('keytool', [
      '-importcert',
      '-noprompt',
      '-alias',
      'leaf',
      '-keystore',
      leafP12,
      '-storepass',
      pass,
      '-file',
      leafPem,
    ]);
    if (r7.exitCode != 0) return null;

    return (
      serverP12Bytes: await File(leafP12).readAsBytes(),
      caPemBytes: await File(caPem).readAsBytes(),
    );
  } on ProcessException {
    return null;
  }
}

void main() {
  group('TokenStore & AuthTokens - penyimpanan aman dan sanitasi', () {
    test('simpan, baca, dan samarkan toString() pada AuthTokens', () async {
      // Arrange
      final store = FakeTokenStore();
      final expiry = DateTime.utc(2026, 12, 14, 15, 0);
      final tokens = AuthTokens(
        accessToken: 'opaque_acc_sample_1',
        refreshToken: 'opaque_ref_sample_1',
        expiresAt: expiry,
      );

      // Act
      await store.saveTokens(tokens);
      final loaded = await store.readTokens();

      // Assert
      expect(loaded, isNotNull);
      expect(loaded!.accessToken, 'opaque_acc_sample_1');
      expect(loaded.refreshToken, 'opaque_ref_sample_1');
      expect(loaded.toString(), isNot(contains('opaque_acc_sample_1')));
      expect(loaded.toString(), isNot(contains('opaque_ref_sample_1')));
      expect(loaded.toString(), contains('[REDACTED]'));
    });

    test('clearTokens menghapus seluruh token sesi saat logout', () async {
      // Arrange
      final store = FakeTokenStore(
        initialTokens: AuthTokens(
          accessToken: 'opaque_acc_active',
          refreshToken: 'opaque_ref_active',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
        ),
      );

      // Act
      await store.clearTokens();

      // Assert
      expect(await store.readTokens(), isNull);
      expect(store.clearTokensCallCount, 1);
    });

    test('uji negatif: menolak token kosong, mengandung spasi, atau karakter query URL (?/&)', () async {
      // Arrange
      final store = FakeTokenStore();
      final exp = DateTime.now().toUtc().add(const Duration(minutes: 5));

      // Act & Assert
      await expectLater(
        store.saveTokens(
          AuthTokens(
            accessToken: '   ',
            refreshToken: 'ref_ok',
            expiresAt: exp,
          ),
        ),
        throwsA(isA<TokenStorageException>()),
      );
      await expectLater(
        store.saveTokens(
          AuthTokens(
            accessToken: 'bad?token=1',
            refreshToken: 'ref_ok',
            expiresAt: exp,
          ),
        ),
        throwsA(isA<TokenStorageException>()),
      );
      await expectLater(
        store.saveTokens(
          AuthTokens(
            accessToken: 'acc_ok',
            refreshToken: 'bad&ref',
            expiresAt: exp,
          ),
        ),
        throwsA(isA<TokenStorageException>()),
      );
    });

    test('menangani kegagalan baca/tulis/hapus pada TokenStore', () async {
      // Arrange
      final store = FakeTokenStore(failRead: true, failWrite: true);
      final tokens = AuthTokens(
        accessToken: 'opaque_acc_ok',
        refreshToken: 'opaque_ref_ok',
        expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );

      // Act & Assert
      await expectLater(
        store.saveTokens(tokens),
        throwsA(isA<TokenStorageException>()),
      );
      await expectLater(
        store.readTokens(),
        throwsA(isA<TokenStorageException>()),
      );
    });
  });

  group('AuthSessionNotifier - siklus hidup token, 401/403, dan logout', () {
    test('login sukses, refresh otomatis saat token kedaluwarsa, lalu hapus token saat ganti password & logout', () async {
      // Arrange
      var now = DateTime.utc(2026, 12, 14, 10, 0);
      final gateway = SimulatedCampusAuthGateway(
        clock: () => now,
        accessTokenTtl: const Duration(minutes: 15),
      );
      final tokenStore = FakeTokenStore();
      final container = ProviderContainer(
        overrides: [
          tokenStoreProvider.overrideWithValue(tokenStore),
          authClockProvider.overrideWithValue(() => now),
          authGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authSessionProvider.notifier);

      // Act 1: Login valid
      final ok = await notifier.login(
        identifier: 'mhs_uji_01',
        password: 'ValidTestPass!99',
      );
      expect(ok, isTrue);
      final firstTokens = await tokenStore.readTokens();
      expect(firstTokens, isNotNull);

      // Act 2: Majukan waktu melewati 15 menit (access token kedaluwarsa)
      now = now.add(const Duration(minutes: 20));
      await notifier.accessProtectedResource();

      // Assert 2: Token di-refresh otomatis dan akses tetap berhasil
      final renewedTokens = await tokenStore.readTokens();
      expect(renewedTokens, isNotNull);
      expect(
        renewedTokens!.accessToken,
        isNot(equals(firstTokens!.accessToken)),
      );
      expect(
        container.read(authSessionProvider).status,
        SessionStatus.authenticated,
      );

      // Act 3: Ganti password wajib menghapus token lokal
      final changed = await notifier.changePassword(
        currentPassword: 'ValidTestPass!99',
        newPassword: 'NewStrongTestPass!88',
      );
      expect(changed, isTrue);
      expect(await tokenStore.readTokens(), isNull);
      expect(
        container.read(authSessionProvider).status,
        SessionStatus.unauthenticated,
      );
    });

    test('uji negatif: refresh token dicabut (401 permanen) dan akses ditolak (403) menghapus token lokal', () async {
      // Arrange
      var now = DateTime.utc(2026, 12, 14, 10, 0);
      final gateway = SimulatedCampusAuthGateway(clock: () => now);
      final tokenStore = FakeTokenStore();
      final container = ProviderContainer(
        overrides: [
          tokenStoreProvider.overrideWithValue(tokenStore),
          authClockProvider.overrideWithValue(() => now),
          authGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authSessionProvider.notifier);
      await notifier.login(
        identifier: 'mhs_uji_02',
        password: 'ValidTestPass!99',
      );
      final saved = await tokenStore.readTokens();
      expect(saved, isNotNull);

      // Cabut refresh token dan buat access token kedaluwarsa
      gateway.revokeRefreshToken(saved!.refreshToken);
      now = now.add(const Duration(minutes: 20));

      // Act: akses resource saat refresh token telah dicabut
      await notifier.accessProtectedResource();

      // Assert: token lokal terhapus & status menjadi expired (401)
      expect(await tokenStore.readTokens(), isNull);
      expect(container.read(authSessionProvider).status, SessionStatus.expired);

      // Login lagi lalu uji 403 Forbidden
      await notifier.login(
        identifier: 'mhs_uji_02',
        password: 'ValidTestPass!99',
      );
      final second = await tokenStore.readTokens();
      gateway.markAccessForbidden(second!.accessToken);

      await notifier.accessProtectedResource();
      expect(await tokenStore.readTokens(), isNull);
      expect(
        container.read(authSessionProvider).status,
        SessionStatus.accessDenied,
      );
    });

    test('BearerAuthRefreshInterceptor menghapus token dari query URL dan menyensor header Authorization saat error', () async {
      // Arrange
      final gateway = SimulatedCampusAuthGateway();
      final tokenStore = FakeTokenStore(
        initialTokens: AuthTokens(
          accessToken: 'opaque_acc_secret_header_only',
          refreshToken: 'revoked_refresh_token',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
        ),
      );

      RequestOptions? capturedOptions;
      final dio = Dio(BaseOptions(baseUrl: 'https://api.campus.example'))
        ..interceptors.add(
          BearerAuthRefreshInterceptor(
            tokenStore: tokenStore,
            authGateway: gateway,
          ),
        )
        ..httpClientAdapter = _FakeDioAdapter((options) async {
          capturedOptions = options;
          return ResponseBody.fromString('{"error":"unauthorized"}', 401);
        });

      // Act
      DioException? caught;
      try {
        await dio.get<String>(
          '/records',
          queryParameters: {'token': 'leaky_query_val', 'page': 1},
        );
      } on DioException catch (e) {
        caught = e;
      }

      // Assert
      expect(capturedOptions, isNotNull);
      expect(capturedOptions!.queryParameters.containsKey('token'), isFalse);
      expect(
        capturedOptions!.headers['Authorization'],
        'Bearer opaque_acc_secret_header_only',
      );
      expect(caught, isNotNull);
      expect(
        caught!.requestOptions.headers.containsKey('Authorization'),
        isFalse,
      );
      expect(await tokenStore.readTokens(), isNull);
    });
  });

  group('NetworkSecurityPolicy & Certificate Pinning', () {
    test('menolak skema HTTP cleartext, kredensial di URL, dan token di query parameter', () {
      expect(
        () => NetworkSecurityPolicy.validateHttpsUrl(
          'http://jsonplaceholder.typicode.com/posts',
        ),
        throwsA(isA<InsecureEndpointException>()),
      );
      expect(
        () => NetworkSecurityPolicy.validateHttpsUrl(
          'https://admin:12345@api.campus.example/posts',
        ),
        throwsA(isA<InsecureEndpointException>()),
      );
      expect(
        () => NetworkSecurityPolicy.validateHttpsUrl(
          'https://api.campus.example/posts?api_key=secret123',
        ),
        throwsA(isA<InsecureEndpointException>()),
      );
      expect(
        () => buildHttpClient(baseUrl: 'http://insecure.example.com'),
        throwsA(isA<InsecureEndpointException>()),
      );
    });

    test('jalur gagal Certificate Pinning: menolak sertifikat server yang tidak cocok dengan pin PEM', () async {
      final tempDir = await Directory.systemTemp.createTemp('week15_pin_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final serverPki = await _generateEphemeralCaAndLeaf(tempDir, 'chain_a');
      final otherPki = await _generateEphemeralCaAndLeaf(tempDir, 'chain_b');

      if (serverPki == null || otherPki == null) {
        final rawServer = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(rawServer.close);
        rawServer.listen((socket) {
          socket.add(const [0x15, 0x03, 0x03, 0x00, 0x02, 0x02, 0x28]);
          socket.close();
        });
        expect(
          () => NetworkSecurityPolicy.buildPinnedDioClient(
            baseUrl: 'https://127.0.0.1:${rawServer.port}',
            primaryTrustedPemBytes: const [],
          ),
          throwsArgumentError,
        );
        return;
      }

      const ephemeralPass = 'ephemeral_test_only_pwd';
      final serverCtx = SecurityContext()
        ..useCertificateChainBytes(
          serverPki.serverP12Bytes,
          password: ephemeralPass,
        )
        ..usePrivateKeyBytes(serverPki.serverP12Bytes, password: ephemeralPass);

      final server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        serverCtx,
      );
      addTearDown(() => server.close(force: true));

      server.listen((HttpRequest req) {
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': true}))
          ..close();
      });

      final url = 'https://127.0.0.1:${server.port}';

      // 1. Jalur GAGAL: klien hanya memercayai pin PEM B sedangkan server memakai sertifikat A.
      final mismatchedClient = NetworkSecurityPolicy.buildPinnedDioClient(
        baseUrl: url,
        primaryTrustedPemBytes: otherPki.caPemBytes,
      );
      await expectLater(
        mismatchedClient.get<String>('/health'),
        throwsA(isA<DioException>()),
      );

      // 2. Jalur SUKSES: klien memercayai pin PEM A melalui backup pin saat rotasi sertifikat.
      final matchedClient = NetworkSecurityPolicy.buildPinnedDioClient(
        baseUrl: url,
        primaryTrustedPemBytes: otherPki.caPemBytes,
        backupTrustedPemBytes: serverPki.caPemBytes,
      );
      final okResponse = await matchedClient.get<String>('/health');
      expect(okResponse.statusCode, 200);
    });
  });

  group('SafeLogger & AiResponseCache Data Minimization', () {
    test('SafeLogger.redact menyamarkan Bearer token, query secret, email, dan NIK', () {
      const raw =
          'GET https://api.example/v1?token=abc999&page=1 Authorization: Bearer eyJhbGciOi '
          'email=user@kampus.ac.id nik=3573012345678901';
      final clean = SafeLogger.redact(raw);

      expect(clean, isNot(contains('abc999')));
      expect(clean, isNot(contains('eyJhbGciOi')));
      expect(clean, isNot(contains('user@kampus.ac.id')));
      expect(clean, isNot(contains('3573012345678901')));
      expect(clean, contains('[REDACTED_TOKEN]'));
      expect(clean, contains('[REDACTED_PARAM]'));
      expect(clean, contains('[REDACTED_EMAIL]'));
      expect(clean, contains('[REDACTED_NIK]'));
    });

    test(
      'AiResponseCache menerapkan retensi TTL 24 jam dan mendukung clear()',
      () async {
        var now = DateTime.utc(2026, 12, 14, 8, 0);
        final storage = FakeAiStorage();
        final cache = AiResponseCache(
          storage: storage,
          maxAge: const Duration(hours: 24),
          clock: () => now,
        );

        await cache.put('Jam buka perpustakaan?', 'Pukul 08.00 WIB.');
        expect(
          await cache.getExact('Jam buka perpustakaan?'),
          'Pukul 08.00 WIB.',
        );

        // Setelah 25 jam, data melewati batas retensi dan otomatis dihapus.
        now = now.add(const Duration(hours: 25));
        expect(await cache.getExact('Jam buka perpustakaan?'), isNull);

        // Uji penghapusan manual oleh pengguna.
        await cache.put('Info UKT?', 'Cek portal SIAKAD.');
        expect(await cache.getExact('Info UKT?'), isNotNull);
        await cache.clear();
        expect(await cache.getExact('Info UKT?'), isNull);
      },
    );
  });
}
