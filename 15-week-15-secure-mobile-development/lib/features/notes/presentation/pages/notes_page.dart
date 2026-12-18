import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/telemetry/app_telemetry.dart';
import '../../../../shared/widgets/error_view.dart';
import '../providers/notes_providers.dart';
import '../widgets/notes_list.dart';

class NotesPage extends ConsumerWidget {
  const NotesPage({super.key});

  Future<void> _sendBetaFeedbackEvent(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await ref
        .read(analyticsTrackerProvider)
        .logBetaFeedbackSent(screenName: 'home');
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sinyal beta tercatat (tanpa data pribadi).'),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catatan'),
        actions: [
          IconButton(
            key: const Key('open_security_session_button'),
            tooltip: 'Keamanan Sesi & Privasi',
            icon: const Icon(Icons.shield_outlined),
            onPressed: () => context.push('/security-session'),
          ),
          IconButton(
            key: const Key('beta_feedback_button'),
            tooltip: 'Kirim Sinyal Beta',
            icon: const Icon(Icons.feedback_outlined),
            onPressed: () => _sendBetaFeedbackEvent(context, ref),
          ),
          IconButton(
            key: const Key('open_ai_chat_button'),
            tooltip: 'Asisten Kampus AI',
            icon: const Icon(Icons.smart_toy_outlined),
            onPressed: () => context.push('/chat'),
          ),
          IconButton(
            tooltip: 'Pengumuman',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => context.push('/announcements'),
          ),
        ],
      ),
      body: const Column(
        children: [
          _NotesSearchBar(),
          Expanded(child: _NotesResultView()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('notes_add_fab'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => const _AddNoteDialog(),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _NotesSearchBar extends ConsumerStatefulWidget {
  const _NotesSearchBar();

  @override
  ConsumerState<_NotesSearchBar> createState() => _NotesSearchBarState();
}

class _NotesSearchBarState extends ConsumerState<_NotesSearchBar> {
  late final _search = TextEditingController(
    text: ref.read(searchQueryProvider),
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(searchQueryProvider, (_, next) {
      if (_search.text != next) _search.text = next;
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: TextField(
        key: const Key('notes_search_field'),
        controller: _search,
        decoration: const InputDecoration(
          hintText: 'Cari judul catatan...',
          prefixIcon: Icon(Icons.search),
          border: OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: ref.read(searchQueryProvider.notifier).setQuery,
      ),
    );
  }
}

class _NotesResultView extends ConsumerWidget {
  const _NotesResultView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(searchNotesProvider);
    final hasQuery = ref.watch(
      searchQueryProvider.select(search.isQueryActive),
    );
    return ref
        .watch(filteredNotesProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(
            message: messageOf(e),
            onRetry: () => ref.invalidate(notesProvider),
          ),
          data: (notes) => RefreshIndicator(
            onRefresh: () => ref.refresh(notesProvider.future),
            child: notes.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 160),
                      Center(
                        child: Text(
                          hasQuery
                              ? 'Tidak ada catatan yang cocok.'
                              : 'Belum ada catatan.',
                        ),
                      ),
                    ],
                  )
                : NotesList(notes),
          ),
        );
  }
}

class _AddNoteDialog extends ConsumerStatefulWidget {
  const _AddNoteDialog();

  @override
  ConsumerState<_AddNoteDialog> createState() => _AddNoteDialogState();
}

class _AddNoteDialogState extends ConsumerState<_AddNoteDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = await ref
        .read(notesProvider.notifier)
        .add(_title.text, _body.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Catatan baru'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('note_title_field'),
            controller: _title,
            decoration: InputDecoration(labelText: 'Judul', errorText: _error),
          ),
          TextField(
            key: const Key('note_body_field'),
            controller: _body,
            decoration: const InputDecoration(labelText: 'Isi'),
            maxLines: 3,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('cancel_note_button'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('save_note_button'),
          onPressed: _save,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
