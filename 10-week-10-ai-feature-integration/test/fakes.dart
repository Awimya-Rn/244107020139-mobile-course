import 'dart:async';
import 'dart:convert';

import 'package:aplikasi_pertama/ai/ai_service.dart';
import 'package:aplikasi_pertama/core/failures.dart';
import 'package:aplikasi_pertama/features/announcements/domain/entities/announcement.dart';
import 'package:aplikasi_pertama/features/announcements/domain/repositories/announcement_repository.dart';
import 'package:aplikasi_pertama/features/notes/domain/entities/note.dart';
import 'package:aplikasi_pertama/features/notes/domain/repositories/note_repository.dart';
import 'package:http/http.dart' as http;

/// Penyimpanan key-value palsu di memori untuk pengujian tanpa plugin native.
class FakeAiStorage implements AiKeyValueStorage {
  FakeAiStorage([Map<String, String>? initial])
    : _store = Map<String, String>.from(initial ?? const {});

  final Map<String, String> _store;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _store.remove(key);
  }
}

typedef FakeRequestHandler = Future<http.StreamedResponse> Function(
  http.BaseRequest request,
);

/// HTTP Client palsu untuk menyimulasikan streaming SSE Gemini maupun error HTTP.
class FakeSseHttpClient extends http.BaseClient {
  FakeSseHttpClient({List<FakeRequestHandler>? handlers})
    : _handlers = List<FakeRequestHandler>.from(handlers ?? const []);

  final List<FakeRequestHandler> _handlers;
  final List<http.BaseRequest> capturedRequests = [];
  final List<String> capturedBodies = [];

  int get sendCount => capturedRequests.length;

  void enqueue(FakeRequestHandler handler) {
    _handlers.add(handler);
  }

  /// Helper untuk membuat respons SSE 200 OK dari daftar teks chunk.
  static http.StreamedResponse sseSuccessResponse(List<String> textChunks) {
    final frames = <List<int>>[
      for (final chunk in textChunks)
        utf8.encode(
          'data: ${jsonEncode({
            'candidates': [
              {
                'content': {
                  'role': 'model',
                  'parts': [
                    {'text': chunk},
                  ],
                },
              },
            ],
          })}\n\n',
        ),
    ];
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable(frames),
      200,
      headers: const {'content-type': 'text/event-stream'},
    );
  }

  /// Helper untuk membuat respons error HTTP (mis. 429 atau 500).
  static http.StreamedResponse statusResponse(
    int statusCode, [
    String body = '',
  ]) {
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      statusCode,
      headers: const {'content-type': 'application/json'},
    );
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    capturedRequests.add(request);
    if (request is http.Request) {
      capturedBodies.add(request.body);
    } else {
      capturedBodies.add('');
    }
    if (_handlers.isEmpty) {
      return statusResponse(500, '{"error":"No fake handler configured"}');
    }
    final handler = _handlers.length > 1
        ? _handlers.removeAt(0)
        : _handlers.first;
    return handler(request);
  }
}

class FakeNoteRepository implements NoteRepository {
  FakeNoteRepository({this.items = const [], this.fail = false});

  final List<Note> items;
  final bool fail;

  @override
  Future<({List<Note> notes, Failure? failure})> fetchNotes() async {
    if (fail) {
      return (
        notes: const <Note>[],
        failure: const LocalFailure('db locked (simulasi)'),
      );
    }
    return (notes: items, failure: null);
  }

  @override
  Future<({Note? note, Failure? failure})> addNote({
    required String title,
    String body = '',
  }) async {
    if (fail) return (note: null, failure: const LocalFailure('db locked'));
    return (
      note: Note(
        id: 1,
        title: title,
        body: body,
        updatedAt: DateTime(2026, 10, 1),
      ),
      failure: null,
    );
  }
}

class FakeAnnouncementRepository implements AnnouncementRepository {
  FakeAnnouncementRepository({this.items = const [], this.fail = false});

  final List<Announcement> items;
  final bool fail;

  @override
  Future<({List<Announcement> items, Failure? failure})>
  fetchAnnouncements() async {
    if (fail) {
      return (
        items: const <Announcement>[],
        failure: const NetworkFailure('offline (simulasi)'),
      );
    }
    return (items: items, failure: null);
  }
}
