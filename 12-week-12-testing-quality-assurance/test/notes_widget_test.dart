import 'dart:async';

import 'package:aplikasi_pertama/core/failures.dart';
import 'package:aplikasi_pertama/features/notes/domain/entities/note.dart';
import 'package:aplikasi_pertama/features/notes/presentation/pages/notes_page.dart';
import 'package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Widget _buildNotesApp(FakeNoteRepository repo) {
  return ProviderScope(
    overrides: [noteRepositoryProvider.overrideWithValue(repo)],
    child: const MaterialApp(home: NotesPage()),
  );
}

void main() {
  group('NotesPage Widget Tests', () {
    testWidgets(
      'menampilkan indikator loading lalu menampilkan daftar catatan saat data tiba',
      (tester) async {
        // Arrange
        final completer = Completer<({List<Note> notes, Failure? failure})>();
        final repo = FakeNoteRepository(fetchCompleter: completer);

        await tester.pumpWidget(_buildNotesApp(repo));
        await tester.pump();

        // Assert loading state
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Catatan'), findsOneWidget);

        // Act: selesaikan completer tanpa Future.delayed
        completer.complete((
          notes: [
            Note(
              id: 1,
              title: 'Rencana Sprint',
              body: 'Review PR dan unit test',
              updatedAt: DateTime(2026, 12, 11, 8, 30),
            ),
            Note(
              id: 2,
              title: 'Belanja Lab',
              body: '',
              updatedAt: DateTime(2026, 12, 11, 9, 0),
            ),
          ],
          failure: null,
        ));
        await tester.pumpAndSettle();

        // Assert tampilan awal daftar
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Rencana Sprint'), findsOneWidget);
        expect(find.text('Belanja Lab'), findsOneWidget);
      },
    );

    testWidgets(
      'menampilkan pesan data kosong dan pesan tidak ada catatan yang cocok saat pencarian',
      (tester) async {
        // Arrange
        final repo = FakeNoteRepository(items: const []);

        await tester.pumpWidget(_buildNotesApp(repo));
        await tester.pumpAndSettle();

        // Assert kosong awal
        expect(find.text('Belum ada catatan.'), findsOneWidget);

        // Act: ketik query pencarian
        await tester.enterText(
          find.byKey(const Key('notes_search_field')),
          'uas',
        );
        await tester.pump();

        // Assert kosong karena pencarian
        expect(find.text('Tidak ada catatan yang cocok.'), findsOneWidget);
      },
    );

    testWidgets(
      'menampilkan pesan error saat repository gagal dan memulihkan daftar saat Coba lagi ditekan',
      (tester) async {
        // Arrange
        final repo = FakeNoteRepository(
          failFetch: true,
          errorMessage: 'Database terkunci (simulasi)',
        );

        await tester.pumpWidget(_buildNotesApp(repo));
        await tester.pumpAndSettle();

        // Assert pesan error tampil, bukan state kosong
        expect(find.text('Database terkunci (simulasi)'), findsOneWidget);
        expect(find.byKey(const Key('error_retry_button')), findsOneWidget);
        expect(find.text('Belum ada catatan.'), findsNothing);

        // Act: pulihkan repository lalu tekan Coba lagi
        repo.failFetch = false;
        final retryRepo = FakeNoteRepository(
          items: [
            Note(
              id: 1,
              title: 'Catatan Pulih',
              updatedAt: DateTime(2026, 12, 11),
            ),
          ],
        );
        // Gunakan repo yang sama dengan menambahkan item langsung via addNote/kondisi pulih
        await repo.addNote(title: 'Catatan Pulih');
        expect(retryRepo.currentItems.length, 1);

        await tester.tap(find.byKey(const Key('error_retry_button')));
        await tester.pumpAndSettle();

        // Assert daftar pulih
        expect(find.text('Database terkunci (simulasi)'), findsNothing);
        expect(find.text('Catatan Pulih'), findsOneWidget);
      },
    );

    testWidgets(
      'menampilkan pesan validasi pada input tidak valid dan tidak menutup dialog',
      (tester) async {
        // Arrange
        final repo = FakeNoteRepository(items: const []);

        await tester.pumpWidget(_buildNotesApp(repo));
        await tester.pumpAndSettle();

        // Act 1: buka dialog dan simpan dengan spasi saja
        await tester.tap(find.byKey(const Key('notes_add_fab')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('note_title_field')),
          '   ',
        );
        await tester.tap(find.byKey(const Key('save_note_button')));
        await tester.pumpAndSettle();

        // Assert 1: dialog tetap terbuka & error tampil
        expect(find.text('Catatan baru'), findsOneWidget);
        expect(find.text('Judul tidak boleh kosong.'), findsOneWidget);
        expect(repo.addCallCount, 0);

        // Act 2: masukkan judul > 100 karakter
        await tester.enterText(
          find.byKey(const Key('note_title_field')),
          'x' * 101,
        );
        await tester.tap(find.byKey(const Key('save_note_button')));
        await tester.pumpAndSettle();

        // Assert 2: pesan batas panjang tampil & repository tetap tidak dipanggil
        expect(find.text('Judul maksimal 100 karakter.'), findsOneWidget);
        expect(repo.addCallCount, 0);
      },
    );

    testWidgets('menambahkan catatan baru yang valid hingga muncul di daftar', (
      tester,
    ) async {
      // Arrange
      final repo = FakeNoteRepository(items: const []);

      await tester.pumpWidget(_buildNotesApp(repo));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada catatan.'), findsOneWidget);

      // Act
      await tester.tap(find.byKey(const Key('notes_add_fab')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('note_title_field')),
        'Catatan Widget Test',
      );
      await tester.enterText(
        find.byKey(const Key('note_body_field')),
        'Memastikan simpan berhasil menutup dialog dan memperbarui daftar.',
      );
      await tester.tap(find.byKey(const Key('save_note_button')));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('Catatan baru'), findsNothing);
      expect(find.text('Belum ada catatan.'), findsNothing);
      expect(find.text('Catatan Widget Test'), findsOneWidget);
      expect(
        find.textContaining('Memastikan simpan berhasil menutup dialog'),
        findsOneWidget,
      );
      expect(repo.addCallCount, 1);
    });
  });
}
