import 'package:aplikasi_pertama/features/announcements/domain/entities/announcement.dart';
import 'package:aplikasi_pertama/features/announcements/presentation/providers/announcements_providers.dart';
import 'package:aplikasi_pertama/features/notes/domain/entities/note.dart';
import 'package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test('announcementDetailProvider (autoDispose) melepaskan state saat listener halaman detail ditutup 5x', () async {
    final fakeRepo = FakeAnnouncementRepository(
      items: List<Announcement>.generate(
        5,
        (i) => Announcement(
          id: i + 1,
          title: 'Pengumuman ${i + 1}',
          body: 'Isi ${i + 1}',
        ),
      ),
    );

    var disposedCount = 0;
    final container = ProviderContainer(
      overrides: [announcementRepositoryProvider.overrideWithValue(fakeRepo)],
      observers: [_DisposalCounterObserver((name) => disposedCount++)],
    );
    addTearDown(container.dispose);

    // Simulasikan buka halaman detail -> kembali sebanyak 5 kali.
    for (var id = 1; id <= 5; id++) {
      final sub = container.listen(announcementDetailProvider(id), (_, _) {});
      await container.read(announcementDetailProvider(id).future);
      sub.close();
      // Beri kesempatan microtask autoDispose Riverpod berjalan.
      await Future<void>.delayed(Duration.zero);
    }

    expect(disposedCount, greaterThanOrEqualTo(5));
  });

  test('noteDetailProvider (autoDispose) dilepas kembali setelah listener detail ditutup 5x', () async {
    final fakeNotes = FakeNoteRepository(
      items: List<Note>.generate(
        5,
        (i) => Note(
          id: i + 1,
          title: 'Catatan ${i + 1}',
          body: 'Isi catatan ${i + 1}',
          updatedAt: DateTime(2026, 11, 11),
        ),
      ),
    );

    var disposedCount = 0;
    final container = ProviderContainer(
      overrides: [noteRepositoryProvider.overrideWithValue(fakeNotes)],
      observers: [_DisposalCounterObserver((_) => disposedCount++)],
    );
    addTearDown(container.dispose);

    await container.read(notesProvider.future);

    for (var id = 1; id <= 5; id++) {
      final sub = container.listen(noteDetailProvider(id), (_, _) {});
      expect(container.read(noteDetailProvider(id)).value?.id, id);
      sub.close();
      await Future<void>.delayed(Duration.zero);
    }

    expect(disposedCount, greaterThanOrEqualTo(5));
  });
}

base class _DisposalCounterObserver extends ProviderObserver {
  _DisposalCounterObserver(this.onDidDispose);

  final void Function(String? providerName) onDidDispose;

  @override
  void didDisposeProvider(ProviderObserverContext context) {
    onDidDispose(context.provider.name);
  }
}
