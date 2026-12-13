import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format.dart';
import '../../../../shared/widgets/error_view.dart';
import '../providers/notes_providers.dart';

class NoteDetailPage extends StatelessWidget {
  const NoteDetailPage({super.key, required this.noteId});

  final int noteId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detail Catatan')),
      body: _NoteDetailBody(noteId: noteId),
    );
  }
}

class _NoteDetailBody extends ConsumerWidget {
  const _NoteDetailBody({required this.noteId});

  final int noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedNote = ref.watch(noteDetailProvider(noteId));
    return selectedNote.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(
        message: messageOf(e),
        onRetry: () => ref.invalidate(notesProvider),
      ),
      data: (match) {
        if (match == null) {
          return const Center(child: Text('Catatan tidak ditemukan.'));
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                match.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Diperbarui: ${formatDateTime(match.updatedAt)}',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const Divider(height: 24),
              Text(
                match.body.isEmpty ? '(Tanpa isi catatan)' : match.body,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
        );
      },
    );
  }
}
