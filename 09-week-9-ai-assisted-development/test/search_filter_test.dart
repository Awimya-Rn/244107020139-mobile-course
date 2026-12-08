import 'package:flutter_test/flutter_test.dart';
import 'package:week7_clean_notes/features/notes/domain/entities/note.dart';
import 'package:week7_clean_notes/features/notes/domain/usecases/search_notes.dart';

void main() {
  const searchNotes = SearchNotes();
  final sampleNotes = [
    Note(
      id: 1,
      title: 'Belanja Mingguan',
      body: 'Beli beras dan susu',
      updatedAt: DateTime(2026, 10, 1),
    ),
    Note(
      id: 2,
      title: 'Rapat Proyek Flutter',
      body: 'Bahas belanja server',
      updatedAt: DateTime(2026, 10, 2),
    ),
  ];

  test(
    'query kosong atau spasi mengembalikan seluruh catatan secara immutable',
    () {
      final emptyResult = searchNotes(sampleNotes, '');
      final spacesResult = searchNotes(sampleNotes, '   ');
      expect(emptyResult.length, 2);
      expect(spacesResult.length, 2);
      expect(() => emptyResult.clear(), throwsUnsupportedError);
    },
  );

  test(
    'query cocok mengabaikan besar/kecil huruf dan hanya mencari di judul',
    () {
      final result = searchNotes(sampleNotes, '  bElAnJa ');
      expect(result.length, 1);
      expect(result.first.title, 'Belanja Mingguan');
    },
  );

  test('query tidak cocok mengembalikan daftar kosong', () {
    final result = searchNotes(sampleNotes, 'algoritma');
    expect(result, isEmpty);
  });

  test('isQueryActive mendeteksi query aktif setelah trim', () {
    expect(searchNotes.isQueryActive(''), isFalse);
    expect(searchNotes.isQueryActive('   '), isFalse);
    expect(searchNotes.isQueryActive(' flutter '), isTrue);
  });
}
