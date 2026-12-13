import 'package:aplikasi_pertama/core/failures.dart';
import 'package:aplikasi_pertama/features/notes/domain/entities/note.dart';
import 'package:aplikasi_pertama/features/notes/domain/usecases/add_note.dart';
import 'package:aplikasi_pertama/features/notes/domain/usecases/get_notes.dart';
import 'package:aplikasi_pertama/features/notes/domain/usecases/search_notes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  group('AddNote - validasi input dan aturan bisnis', () {
    test('menolak judul kosong dan tidak memanggil repository', () async {
      // Arrange
      final repo = FakeNoteRepository();
      final addNote = AddNote(repo);

      // Act
      final result = await addNote(title: '', body: 'Isi tetap ada');

      // Assert
      expect(result.note, isNull);
      expect(result.failure, isA<ValidationFailure>());
      expect(result.failure?.message, 'Judul tidak boleh kosong.');
      expect(repo.addCallCount, 0);
    });

    test('menolak judul berisi spasi/tab/newline saja', () async {
      // Arrange
      final repo = FakeNoteRepository();
      final addNote = AddNote(repo);

      // Act
      final result = await addNote(title: '   \t\n  ', body: 'Catatan kosong');

      // Assert
      expect(result.note, isNull);
      expect(result.failure, isA<ValidationFailure>());
      expect(result.failure?.message, 'Judul tidak boleh kosong.');
      expect(repo.addCallCount, 0);
    });

    test('menerima nilai batas minimum 1 karakter', () async {
      // Arrange
      final repo = FakeNoteRepository();
      final addNote = AddNote(repo);

      // Act
      final result = await addNote(title: 'A', body: '');

      // Assert
      expect(result.failure, isNull);
      expect(result.note, isNotNull);
      expect(result.note?.title, 'A');
      expect(repo.addCallCount, 1);
    });

    test('menerima nilai batas tepat 100 karakter termasuk setelah trim spasi tepi', () async {
      // Arrange
      final repo = FakeNoteRepository();
      final addNote = AddNote(repo);
      final exact100 = 'a' * 100;

      // Act
      final result = await addNote(title: '  $exact100  ', body: '  isi  ');

      // Assert
      expect(result.failure, isNull);
      expect(result.note, isNotNull);
      expect(result.note?.title.length, 100);
      expect(repo.lastAddedTitle, exact100);
      expect(repo.lastAddedBody, 'isi');
      expect(repo.addCallCount, 1);
    });

    test('menolak judul 101 karakter (melebihi batas 100) tanpa memanggil repository', () async {
      // Arrange
      final repo = FakeNoteRepository();
      final addNote = AddNote(repo);
      final overLimit = 'a' * 101;

      // Act
      final result = await addNote(title: overLimit, body: 'Catatan panjang');

      // Assert
      expect(result.note, isNull);
      expect(result.failure, isA<ValidationFailure>());
      expect(result.failure?.message, 'Judul maksimal 100 karakter.');
      expect(repo.addCallCount, 0);
    });

    test(
      'meneruskan kegagalan repository saat gagal menyimpan catatan valid',
      () async {
        // Arrange
        final repo = FakeNoteRepository(
          failAdd: true,
          errorMessage: 'Disk penuh',
        );
        final addNote = AddNote(repo);

        // Act
        final result = await addNote(title: 'Judul Valid', body: 'Isi');

        // Assert
        expect(repo.addCallCount, 1);
        expect(result.note, isNull);
        expect(result.failure, isA<LocalFailure>());
        expect(result.failure?.message, 'Disk penuh');
      },
    );
  });

  group('SearchNotes - filter judul dan kasus tepi', () {
    final sampleNotes = <Note>[
      Note(id: 1, title: 'Catatan Kuliah', updatedAt: DateTime(2026, 12, 1)),
      Note(id: 2, title: 'Belanja Kampus', updatedAt: DateTime(2026, 12, 2)),
      Note(id: 3, title: 'Jadwal UTS', updatedAt: DateTime(2026, 12, 3)),
    ];

    test(
      'isQueryActive bernilai false untuk string kosong atau spasi saja',
      () {
        // Arrange
        const search = SearchNotes();

        // Act & Assert
        expect(search.isQueryActive(''), isFalse);
        expect(search.isQueryActive('   \t '), isFalse);
        expect(search.isQueryActive('uts'), isTrue);
      },
    );

    test('query spasi saja mengembalikan seluruh daftar secara utuh', () {
      // Arrange
      const search = SearchNotes();

      // Act
      final filtered = search(sampleNotes, '   ');

      // Assert
      expect(filtered.length, 3);
      expect(() => filtered.add(sampleNotes.first), throwsUnsupportedError);
    });

    test('pencarian bersifat case-insensitive dan mengabaikan spasi tepi', () {
      // Arrange
      const search = SearchNotes();

      // Act
      final filtered = search(sampleNotes, '  uTs  ');

      // Assert
      expect(filtered.length, 1);
      expect(filtered.single.id, 3);
      expect(filtered.single.title, 'Jadwal UTS');
    });

    test('mengembalikan daftar kosong ketika tidak ada judul yang cocok', () {
      // Arrange
      const search = SearchNotes();

      // Act
      final filtered = search(sampleNotes, 'skripsi');

      // Assert
      expect(filtered, isEmpty);
    });
  });

  group('GetNotes - propagasi hasil repository', () {
    test(
      'meneruskan kegagalan repository tanpa mengubahnya menjadi daftar kosong',
      () async {
        // Arrange
        final repo = FakeNoteRepository(
          failFetch: true,
          errorMessage: 'Koneksi SQLite gagal',
        );
        final getNotes = GetNotes(repo);

        // Act
        final result = await getNotes();

        // Assert
        expect(repo.fetchCallCount, 1);
        expect(result.failure, isA<LocalFailure>());
        expect(result.failure?.message, 'Koneksi SQLite gagal');
      },
    );
  });
}
