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
  FakeNoteRepository({
    List<Note> items = const [],
    bool fail = false,
    bool? failFetch,
    bool? failAdd,
    this.errorMessage = 'db locked (simulasi)',
    this.fetchCompleter,
  }) : _items = List<Note>.from(items),
       failFetch = failFetch ?? fail,
       failAdd = failAdd ?? fail {
    for (final item in _items) {
      if (item.id != null && item.id! >= _nextId) {
        _nextId = item.id! + 1;
      }
    }
  }

  final List<Note> _items;
  bool failFetch;
  bool failAdd;
  String errorMessage;
  Completer<({List<Note> notes, Failure? failure})>? fetchCompleter;

  int _nextId = 1;
  int fetchCallCount = 0;
  int addCallCount = 0;
  String? lastAddedTitle;
  String? lastAddedBody;

  List<Note> get currentItems => List<Note>.unmodifiable(_items);

  @override
  Future<({List<Note> notes, Failure? failure})> fetchNotes() async {
    fetchCallCount++;
    if (fetchCompleter != null) {
      return fetchCompleter!.future;
    }
    if (failFetch) {
      return (notes: const <Note>[], failure: LocalFailure(errorMessage));
    }
    return (notes: List<Note>.unmodifiable(_items), failure: null);
  }

  @override
  Future<({Note? note, Failure? failure})> addNote({
    required String title,
    String body = '',
  }) async {
    addCallCount++;
    lastAddedTitle = title;
    lastAddedBody = body;
    if (failAdd) {
      return (note: null, failure: LocalFailure(errorMessage));
    }
    final created = Note(
      id: _nextId++,
      title: title,
      body: body,
      updatedAt: DateTime(2026, 12, 11, 9, 0),
      dirty: true,
    );
    _items.insert(0, created);
    return (note: created, failure: null);
  }
}

class FakeAnnouncementRepository implements AnnouncementRepository {
  FakeAnnouncementRepository({
    this.items = const [],
    this.cachedItems = const [],
    this.fail = false,
    this.pageDelay = Duration.zero,
  });

  final List<Announcement> items;
  final List<Announcement> cachedItems;
  bool fail;
  final Duration pageDelay;
  final List<int> requestedPages = <int>[];

  List<Announcement> _slicePage(
    List<Announcement> source,
    int page,
    int limit,
  ) {
    final start = (page - 1) * limit;
    if (start >= source.length) return const <Announcement>[];
    final end = (start + limit).clamp(0, source.length);
    return source.sublist(start, end);
  }

  @override
  Future<({List<Announcement> items, Failure? failure})>
  fetchAnnouncements() async {
    final res = await fetchAnnouncementsPage(page: 1);
    return (items: res.items, failure: res.failure);
  }

  @override
  Future<AnnouncementsPageResult> fetchAnnouncementsPage({
    required int page,
    int limit = AnnouncementRepository.defaultPageSize,
  }) async {
    requestedPages.add(page);
    if (pageDelay > Duration.zero) {
      await Future<void>.delayed(pageDelay);
    }
    if (fail) {
      return const AnnouncementsPageResult(
        items: <Announcement>[],
        failure: NetworkFailure('offline (simulasi)'),
        hasMore: true,
      );
    }
    final slice = _slicePage(items, page, limit);
    return AnnouncementsPageResult(
      items: slice,
      isFromCache: false,
      hasMore: slice.length >= limit,
    );
  }

  @override
  Stream<AnnouncementsPageResult> watchAnnouncementsPage({
    int page = 1,
    int limit = AnnouncementRepository.defaultPageSize,
  }) async* {
    final cachedSlice = _slicePage(cachedItems, page, limit);
    if (cachedSlice.isNotEmpty) {
      yield AnnouncementsPageResult(
        items: cachedSlice,
        isFromCache: true,
        hasMore: cachedSlice.length >= limit,
      );
    }

    requestedPages.add(page);
    if (pageDelay > Duration.zero) {
      await Future<void>.delayed(pageDelay);
    }

    if (fail) {
      if (cachedSlice.isNotEmpty) {
        yield AnnouncementsPageResult(
          items: cachedSlice,
          failure: const NetworkFailure('offline (simulasi)'),
          isFromCache: true,
          hasMore: cachedSlice.length >= limit,
        );
      } else {
        yield const AnnouncementsPageResult(
          items: <Announcement>[],
          failure: NetworkFailure('offline (simulasi)'),
          isFromCache: false,
          hasMore: false,
        );
      }
      return;
    }

    final freshSlice = _slicePage(items, page, limit);
    yield AnnouncementsPageResult(
      items: freshSlice,
      isFromCache: false,
      hasMore: freshSlice.length >= limit,
    );
  }

  @override
  Future<({Announcement? item, Failure? failure})> fetchAnnouncementById(
    int id,
  ) async {
    if (fail) {
      final fromCache = cachedItems.where((a) => a.id == id).firstOrNull;
      if (fromCache != null) return (item: fromCache, failure: null);
      return (item: null, failure: const NetworkFailure('offline (simulasi)'));
    }
    final found = items.where((a) => a.id == id).firstOrNull;
    if (found == null) {
      return (
        item: null,
        failure: const NetworkFailure('Detail tidak ditemukan'),
      );
    }
    return (item: found, failure: null);
  }
}
