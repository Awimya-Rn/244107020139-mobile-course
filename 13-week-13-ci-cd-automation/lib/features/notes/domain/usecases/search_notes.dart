import '../entities/note.dart';

class SearchNotes {
  const SearchNotes();

  bool isQueryActive(String query) => query.trim().isNotEmpty;

  List<Note> call(List<Note> notes, String query) {
    final keyword = query.trim().toLowerCase();
    if (keyword.isEmpty) return List.unmodifiable(notes);
    return notes
        .where((note) => note.title.toLowerCase().contains(keyword))
        .toList(growable: false);
  }
}
