import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/format.dart';
import '../../domain/entities/note.dart';

class NotesList extends StatelessWidget {
  const NotesList(this.notes, {super.key});
  final List<Note> notes;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: notes.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final n = notes[i];
        return NoteListItem(
          key: n.id != null ? ValueKey<int>(n.id!) : null,
          note: n,
        );
      },
    );
  }
}

class NoteListItem extends StatelessWidget {
  const NoteListItem({super.key, required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(note.title),
      subtitle: Text(
        note.body.isEmpty
            ? formatDateTime(note.updatedAt)
            : '${note.body}\n${formatDateTime(note.updatedAt)}',
      ),
      isThreeLine: note.body.isNotEmpty,
      trailing: note.dirty ? const Icon(Icons.sync, size: 18) : null,
      onTap: note.id == null ? null : () => context.push('/notes/${note.id}'),
    );
  }
}
