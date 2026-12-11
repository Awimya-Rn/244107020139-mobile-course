import 'package:aplikasi_pertama/core/failures.dart';
import 'package:aplikasi_pertama/features/notes/domain/entities/note.dart';
import 'package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  group(
    'NotesNotifier dengan FakeNoteRepository (data sukses, kosong, dan error)',
    () {
      test('memuat data sukses dari repository yang di-inject', () async {
        // Arrange
        final repo = FakeNoteRepository(
          items: [
            Note(
              id: 1,
              title: 'Catatan Pertama',
              body: 'Isi 1',
              updatedAt: DateTime(2026, 12, 10),
            ),
            Note(
              id: 2,
              title: 'Catatan Kedua',
              body: 'Isi 2',
              updatedAt: DateTime(2026, 12, 11),
            ),
          ],
        );
        final container = ProviderContainer(
          overrides: [noteRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        // Act
        final notes = await container.read(notesProvider.future);

        // Assert
        expect(repo.fetchCallCount, 1);
        expect(notes.length, 2);
        expect(notes.first.title, 'Catatan Pertama');
        expect(container.read(notesProvider), isA<AsyncData<List<Note>>>());
      });

      test(
        'mengembalikan daftar kosong saat repository sukses tanpa data',
        () async {
          // Arrange
          final repo = FakeNoteRepository(items: const []);
          final container = ProviderContainer(
            overrides: [noteRepositoryProvider.overrideWithValue(repo)],
          );
          addTearDown(container.dispose);

          // Act
          final notes = await container.read(notesProvider.future);

          // Assert
          expect(notes, isEmpty);
          expect(container.read(notesProvider), isA<AsyncData<List<Note>>>());
        },
      );

      test('error repository tidak diam-diam berubah menjadi daftar kosong melainkan AsyncError', () async {
        // Arrange
        final repo = FakeNoteRepository(
          failFetch: true,
          errorMessage: 'Database korup (simulasi)',
        );
        final container = ProviderContainer(
          retry: (_, _) => null,
          overrides: [noteRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        // Act
        await expectLater(
          container.read(notesProvider.future),
          throwsA(
            isA<LocalFailure>().having(
              (f) => f.message,
              'message',
              'Database korup (simulasi)',
            ),
          ),
        );

        // Assert
        final state = container.read(notesProvider);
        expect(state.hasError, isTrue);
        expect(state, isA<AsyncError<List<Note>>>());
        expect(state.hasValue, isFalse);
      });

      test('add() mengembalikan pesan error ketika validasi gagal atau repository gagal tanpa menghapus daftar lama', () async {
        // Arrange
        final repo = FakeNoteRepository(
          items: [
            Note(
              id: 1,
              title: 'Catatan Awal',
              updatedAt: DateTime(2026, 12, 11),
            ),
          ],
          failAdd: true,
          errorMessage: 'Gagal menulis ke disk',
        );
        final container = ProviderContainer(
          overrides: [noteRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        await container.read(notesProvider.future);

        // Act 1: validasi gagal (judul spasi)
        final validationMsg = await container
            .read(notesProvider.notifier)
            .add('   ', 'Isi');

        // Assert 1
        expect(validationMsg, 'Judul tidak boleh kosong.');
        expect(repo.addCallCount, 0);

        // Act 2: validasi lolos namun repository gagal
        final repoMsg = await container
            .read(notesProvider.notifier)
            .add('Catatan Baru', 'Isi');

        // Assert 2
        expect(repo.addCallCount, 1);
        expect(repoMsg, 'Gagal menulis ke disk');
        expect(container.read(notesProvider).value?.length, 1);
        expect(
          container.read(notesProvider).value?.single.title,
          'Catatan Awal',
        );
      });

      test('add() sukses memperbarui daftar catatan yang teramati lewat notesProvider', () async {
        // Arrange
        final repo = FakeNoteRepository(items: const []);
        final container = ProviderContainer(
          overrides: [noteRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        final initial = await container.read(notesProvider.future);
        expect(initial, isEmpty);

        // Act
        final error = await container
            .read(notesProvider.notifier)
            .add('  Belajar QA  ', '  Unit test & Widget test  ');

        // Assert
        expect(error, isNull);
        final updated = container.read(notesProvider).value;
        expect(updated, isNotNull);
        expect(updated!.length, 1);
        expect(updated.single.title, 'Belajar QA');
        expect(updated.single.body, 'Unit test & Widget test');
      });
    },
  );
}
