import 'package:aplikasi_pertama/ai/ai_cache.dart';
import 'package:aplikasi_pertama/ai/ai_service.dart';
import 'package:aplikasi_pertama/core/security/token_store.dart';
import 'package:aplikasi_pertama/features/auth/auth_session_controller.dart';
import 'package:aplikasi_pertama/features/auth/security_session_page.dart';
import 'package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart';
import 'package:aplikasi_pertama/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Widget _buildSecurityTestApp({
  required FakeTokenStore tokenStore,
  required SimulatedCampusAuthGateway gateway,
  DateTime Function()? clock,
  FakeAiStorage? aiStorage,
}) {
  return ProviderScope(
    overrides: [
      tokenStoreProvider.overrideWithValue(tokenStore),
      if (clock != null) authClockProvider.overrideWithValue(clock),
      authGatewayProvider.overrideWithValue(gateway),
      if (aiStorage != null) aiStorageProvider.overrideWithValue(aiStorage),
    ],
    child: const MaterialApp(home: SecuritySessionPage()),
  );
}

void main() {
  group('SecuritySessionPage Widget Tests', () {
    testWidgets(
      'menampilkan status belum masuk, menolak input negatif, lalu login dan logout menghapus token',
      (tester) async {
        final tokenStore = FakeTokenStore();
        final gateway = SimulatedCampusAuthGateway();

        await tester.pumpWidget(
          _buildSecurityTestApp(tokenStore: tokenStore, gateway: gateway),
        );
        await tester.pumpAndSettle();

        expect(find.text('Status: Belum Masuk'), findsOneWidget);

        // Uji negatif 1: ID kosong
        await tester.tap(find.byKey(const Key('auth_login_button')));
        await tester.pumpAndSettle();
        expect(find.text('Identitas akun tidak boleh kosong.'), findsOneWidget);

        // Uji negatif 2: password < 8 karakter
        await tester.enterText(
          find.byKey(const Key('auth_identifier_field')),
          'mahasiswa_uji',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          '12345',
        );
        await tester.tap(find.byKey(const Key('auth_login_button')));
        await tester.pumpAndSettle();
        expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);

        // Login valid
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'ValidPass!2026',
        );
        await tester.tap(find.byKey(const Key('auth_login_button')));
        await tester.pumpAndSettle();

        expect(find.text('Status: Sesi Aktif (Terenkripsi)'), findsOneWidget);
        expect(await tokenStore.readTokens(), isNotNull);

        // Logout menghapus token dari TokenStore
        await tester.tap(find.byKey(const Key('auth_logout_button')));
        await tester.pumpAndSettle();

        expect(find.text('Status: Belum Masuk'), findsOneWidget);
        expect(await tokenStore.readTokens(), isNull);
      },
    );

    testWidgets(
      'menampilkan status sesi kedaluwarsa (401) ketika refresh token dicabut',
      (tester) async {
        var now = DateTime.utc(2026, 12, 14, 9, 0);
        final gateway = SimulatedCampusAuthGateway(clock: () => now);
        final tokenStore = FakeTokenStore();

        await tester.pumpWidget(
          _buildSecurityTestApp(
            tokenStore: tokenStore,
            gateway: gateway,
            clock: () => now,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('auth_identifier_field')),
          'mhs_expired',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'ValidPass!2026',
        );
        await tester.tap(find.byKey(const Key('auth_login_button')));
        await tester.pumpAndSettle();

        final tokens = await tokenStore.readTokens();
        gateway.revokeRefreshToken(tokens!.refreshToken);
        now = now.add(const Duration(minutes: 30));

        await tester.tap(find.byKey(const Key('auth_access_resource_button')));
        await tester.pumpAndSettle();

        expect(find.text('Status: Sesi Kedaluwarsa (401)'), findsOneWidget);
        expect(await tokenStore.readTokens(), isNull);
      },
    );

    testWidgets(
      'menampilkan status akses ditolak (403) ketika akun tidak memiliki otorisasi',
      (tester) async {
        final gateway = SimulatedCampusAuthGateway();
        final tokenStore = FakeTokenStore();

        await tester.pumpWidget(
          _buildSecurityTestApp(tokenStore: tokenStore, gateway: gateway),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('auth_identifier_field')),
          'mhs_forbidden',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'ValidPass!2026',
        );
        await tester.tap(find.byKey(const Key('auth_login_button')));
        await tester.pumpAndSettle();

        final tokens = await tokenStore.readTokens();
        gateway.markAccessForbidden(tokens!.accessToken);

        await tester.tap(find.byKey(const Key('auth_access_resource_button')));
        await tester.pumpAndSettle();

        expect(find.text('Status: Akses Ditolak (403)'), findsOneWidget);
        expect(await tokenStore.readTokens(), isNull);
      },
    );

    testWidgets(
      'tombol Hapus Cache AI & Gambar Lokal membersihkan cache dan navigasi dari beranda tetap lancar',
      (tester) async {
        final aiStorage = FakeAiStorage();
        final tempCache = AiResponseCache(storage: aiStorage);
        await tempCache.put('Jadwal KRS?', 'Minggu depan.');
        expect(await tempCache.getExact('Jadwal KRS?'), isNotNull);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              noteRepositoryProvider.overrideWithValue(FakeNoteRepository()),
              tokenStoreProvider.overrideWithValue(FakeTokenStore()),
              authGatewayProvider.overrideWithValue(
                SimulatedCampusAuthGateway(),
              ),
              aiStorageProvider.overrideWithValue(aiStorage),
              aiHttpClientProvider.overrideWithValue(FakeSseHttpClient()),
            ],
            child: const MyApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Navigasi dari beranda Catatan ke layar Keamanan Sesi & Privasi
        await tester.tap(find.byKey(const Key('open_security_session_button')));
        await tester.pumpAndSettle();

        expect(find.text('Keamanan Sesi & Privasi'), findsOneWidget);

        await tester.tap(find.byKey(const Key('purge_local_cache_button')));
        await tester.pumpAndSettle();

        expect(await tempCache.getExact('Jadwal KRS?'), isNull);
      },
    );
  });
}
