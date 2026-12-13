import 'package:aplikasi_pertama/ai/ai_service.dart';
import 'package:aplikasi_pertama/features/announcements/presentation/providers/announcements_providers.dart';
import 'package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart';
import 'package:aplikasi_pertama/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'alur utama Catatan: cek kosong, validasi judul kosong, tambah catatan, cari, buka detail, dan kembali',
    (tester) async {
      final fakeNotesRepo = FakeNoteRepository(items: const []);
      final fakeAnnouncementsRepo = FakeAnnouncementRepository(items: const []);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            noteRepositoryProvider.overrideWithValue(fakeNotesRepo),
            announcementRepositoryProvider.overrideWithValue(
              fakeAnnouncementsRepo,
            ),
            aiStorageProvider.overrideWithValue(FakeAiStorage()),
            aiHttpClientProvider.overrideWithValue(FakeSseHttpClient()),
          ],
          child: const MyApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Kondisi awal halaman Catatan kosong
      expect(find.text('Catatan'), findsOneWidget);
      expect(find.text('Belum ada catatan.'), findsOneWidget);

      // 2. Ketuk tombol tambah & verifikasi validasi input kosong
      await tester.tap(find.byKey(const Key('notes_add_fab')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_note_button')));
      await tester.pumpAndSettle();
      expect(find.text('Judul tidak boleh kosong.'), findsOneWidget);

      // 3. Isi data valid dan simpan
      await tester.enterText(
        find.byKey(const Key('note_title_field')),
        'Catatan Integrasi QA',
      );
      await tester.enterText(
        find.byKey(const Key('note_body_field')),
        'Isi lengkap diverifikasi dari halaman detail.',
      );
      await tester.tap(find.byKey(const Key('save_note_button')));
      await tester.pumpAndSettle();

      expect(find.text('Catatan Integrasi QA'), findsOneWidget);

      // 4. Cari catatan melalui kolom pencarian
      await tester.enterText(
        find.byKey(const Key('notes_search_field')),
        'integrasi',
      );
      await tester.pumpAndSettle();
      expect(find.text('Catatan Integrasi QA'), findsOneWidget);

      // 5. Buka halaman detail catatan dan verifikasi konten lengkap
      await tester.tap(find.text('Catatan Integrasi QA'));
      await tester.pumpAndSettle();

      expect(find.text('Detail Catatan'), findsOneWidget);
      expect(find.text('Catatan Integrasi QA'), findsOneWidget);
      expect(
        find.text('Isi lengkap diverifikasi dari halaman detail.'),
        findsOneWidget,
      );

      // 6. Kembali ke halaman daftar catatan
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Catatan'), findsOneWidget);
      expect(find.text('Catatan Integrasi QA'), findsOneWidget);
    },
  );
}
