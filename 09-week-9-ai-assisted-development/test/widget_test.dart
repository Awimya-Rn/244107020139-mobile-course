import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week7_clean_notes/features/notes/domain/entities/note.dart';
import 'package:week7_clean_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week7_clean_notes/features/notes/presentation/providers/notes_providers.dart';

import 'fakes.dart';

Widget _app(FakeNoteRepository repo) => ProviderScope(
  overrides: [noteRepositoryProvider.overrideWithValue(repo)],
  child: const MaterialApp(home: NotesPage()),
);

void main() {
  testWidgets('NotesPage menampilkan catatan dari repository', (tester) async {
    final repo = FakeNoteRepository(
      items: [Note(title: 'Belanja', updatedAt: DateTime(2026, 9, 27))],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.text('Belanja'), findsOneWidget);
  });

  testWidgets('NotesPage menampilkan pesan bila kosong', (tester) async {
    await tester.pumpWidget(_app(FakeNoteRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada catatan.'), findsOneWidget);
  });

  testWidgets('NotesPage menampilkan pesan error dari Failure', (tester) async {
    await tester.pumpWidget(_app(FakeNoteRepository(fail: true)));
    await tester.pumpAndSettle();

    expect(find.text('db locked (simulasi)'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets(
    'NotesPage memfilter judul dan menampilkan empty state saat query tidak cocok',
    (tester) async {
      final repo = FakeNoteRepository(
        items: [
          Note(title: 'Belanja Mingguan', updatedAt: DateTime(2026, 10, 1)),
          Note(title: 'Rapat Flutter', updatedAt: DateTime(2026, 10, 2)),
        ],
      );
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();

      final searchField = find.byKey(const Key('notes_search_field'));

      await tester.enterText(searchField, 'bElAnJa');
      await tester.pump();
      expect(find.text('Belanja Mingguan'), findsOneWidget);
      expect(find.text('Rapat Flutter'), findsNothing);

      await tester.enterText(searchField, 'algoritma');
      await tester.pump();
      expect(find.text('Tidak ada catatan yang cocok.'), findsOneWidget);
      expect(find.text('Belum ada catatan.'), findsNothing);

      await tester.enterText(searchField, '   ');
      await tester.pump();
      expect(find.text('Belanja Mingguan'), findsOneWidget);
      expect(find.text('Rapat Flutter'), findsOneWidget);
    },
  );

  testWidgets(
    'NotesPage menjaga sinkronisasi TextField dan searchQueryProvider saat reset dan remount',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          noteRepositoryProvider.overrideWithValue(
            FakeNoteRepository(
              items: [Note(title: 'Belanja', updatedAt: DateTime(2026, 9, 27))],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: NotesPage()),
        ),
      );
      await tester.pumpAndSettle();

      final searchField = find.byKey(const Key('notes_search_field'));
      await tester.enterText(searchField, 'algoritma');
      await tester.pump();
      expect(find.text('Tidak ada catatan yang cocok.'), findsOneWidget);

      // Reset terprogram pada notifier ikut mengosongkan TextField
      container.read(searchQueryProvider.notifier).setQuery('');
      await tester.pump();
      final textField = tester.widget<TextField>(searchField);
      expect(textField.controller!.text, '');
      expect(find.text('Belanja'), findsOneWidget);

      // Unmount lalu remount me-reset state autoDispose sehingga tidak split-brain
      await tester.enterText(searchField, 'algoritma');
      await tester.pump();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox.shrink(),
        ),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: NotesPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Belanja'), findsOneWidget);
      expect(find.text('Tidak ada catatan yang cocok.'), findsNothing);
    },
  );
}
