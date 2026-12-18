import 'package:go_router/go_router.dart';

import 'features/announcements/presentation/pages/announcement_detail_page.dart';
import 'features/announcements/presentation/pages/announcements_page.dart';
import 'features/auth/security_session_page.dart';
import 'features/chat_screen.dart';
import 'features/notes/presentation/pages/note_detail_page.dart';
import 'features/notes/presentation/pages/notes_page.dart';

class Routes {
  static const notes = '/';
  static const noteDetail = '/notes/:id';
  static const announcements = '/announcements';
  static const announcementDetail = '/announcements/:id';
  static const chat = '/chat';
  static const securitySession = '/security-session';
}

final appRouter = GoRouter(
  routes: [
    GoRoute(path: Routes.notes, builder: (_, _) => const NotesPage()),
    GoRoute(
      path: Routes.noteDetail,
      builder: (_, state) {
        final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
        return NoteDetailPage(noteId: id);
      },
    ),
    GoRoute(
      path: Routes.announcements,
      builder: (_, _) => const AnnouncementsPage(),
    ),
    GoRoute(
      path: Routes.announcementDetail,
      builder: (_, state) {
        final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
        return AnnouncementDetailPage(announcementId: id);
      },
    ),
    GoRoute(path: Routes.chat, builder: (_, _) => const ChatScreen()),
    GoRoute(
      path: Routes.securitySession,
      builder: (_, _) => const SecuritySessionPage(),
    ),
  ],
);
