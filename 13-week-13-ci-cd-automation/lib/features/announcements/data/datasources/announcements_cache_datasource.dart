import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/announcement_model.dart';

abstract class AnnouncementsCacheDataSource {
  Future<List<AnnouncementModel>> readPage({
    required int page,
    required int limit,
  });

  Future<void> writePage({
    required int page,
    required List<AnnouncementModel> items,
  });

  Future<AnnouncementModel?> readById(int id);
}

/// Implementasi cache pengumuman di memori (untuk unit test & akses cepat)
/// yang juga dapat digunakan sebagai fallback tanpa plugin native.
class InMemoryAnnouncementsCacheDataSource
    implements AnnouncementsCacheDataSource {
  final Map<int, List<AnnouncementModel>> _pages =
      <int, List<AnnouncementModel>>{};
  final Map<int, AnnouncementModel> _byId = <int, AnnouncementModel>{};

  @override
  Future<List<AnnouncementModel>> readPage({
    required int page,
    required int limit,
  }) async {
    final list = _pages[page];
    if (list == null) return const <AnnouncementModel>[];
    return List<AnnouncementModel>.unmodifiable(list.take(limit));
  }

  @override
  Future<void> writePage({
    required int page,
    required List<AnnouncementModel> items,
  }) async {
    _pages[page] = List<AnnouncementModel>.unmodifiable(items);
    for (final item in items) {
      _byId[item.id] = item;
    }
  }

  @override
  Future<AnnouncementModel?> readById(int id) async => _byId[id];
}

Database? _announcementsCacheDb;

Future<Database> openAnnouncementsCacheDb() async {
  if (_announcementsCacheDb != null) return _announcementsCacheDb!;
  final dbPath = p.join(await getDatabasesPath(), 'announcements_cache.db');
  _announcementsCacheDb = await openDatabase(
    dbPath,
    version: 1,
    onCreate: (db, _) => db.execute('''
      CREATE TABLE announcements_cache(
        id INTEGER PRIMARY KEY,
        page INTEGER NOT NULL,
        sort_index INTEGER NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        image_url TEXT NOT NULL,
        cached_at TEXT NOT NULL
      )
    '''),
  );
  return _announcementsCacheDb!;
}

/// Implementasi cache pengumuman terpersistensi di SQLite (`sqflite`)
/// dengan mirror in-memory untuk pembacaan sinkron cepat dalam sesi aktif.
class SqfliteAnnouncementsCacheDataSource
    implements AnnouncementsCacheDataSource {
  SqfliteAnnouncementsCacheDataSource([
    this._openDb = openAnnouncementsCacheDb,
  ]);

  final Future<Database> Function() _openDb;
  final InMemoryAnnouncementsCacheDataSource _memory =
      InMemoryAnnouncementsCacheDataSource();

  @override
  Future<List<AnnouncementModel>> readPage({
    required int page,
    required int limit,
  }) async {
    final mem = await _memory.readPage(page: page, limit: limit);
    if (mem.isNotEmpty) return mem;
    try {
      final db = await _openDb();
      final rows = await db.query(
        'announcements_cache',
        where: 'page = ?',
        whereArgs: [page],
        orderBy: 'sort_index ASC',
        limit: limit,
      );
      final items = rows
          .map(
            (r) => AnnouncementModel(
              id: (r['id'] as num).toInt(),
              title: r['title'] as String? ?? '',
              body: r['body'] as String? ?? '',
              imageUrl: r['image_url'] as String? ?? '',
            ),
          )
          .toList();
      if (items.isNotEmpty) {
        await _memory.writePage(page: page, items: items);
      }
      return items;
    } catch (_) {
      return const <AnnouncementModel>[];
    }
  }

  @override
  Future<void> writePage({
    required int page,
    required List<AnnouncementModel> items,
  }) async {
    await _memory.writePage(page: page, items: items);
    try {
      final db = await _openDb();
      final nowIso = DateTime.now().toIso8601String();
      await db.transaction((txn) async {
        await txn.delete(
          'announcements_cache',
          where: 'page = ?',
          whereArgs: [page],
        );
        for (var i = 0; i < items.length; i++) {
          final item = items[i];
          await txn.insert('announcements_cache', {
            'id': item.id,
            'page': page,
            'sort_index': i,
            'title': item.title,
            'body': item.body,
            'image_url': item.imageUrl,
            'cached_at': nowIso,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });
    } catch (_) {
      // Fallback tetap aman lewat _memory jika SQLite tidak tersedia di lingkungan tertentu.
    }
  }

  @override
  Future<AnnouncementModel?> readById(int id) async {
    final mem = await _memory.readById(id);
    if (mem != null) return mem;
    try {
      final db = await _openDb();
      final rows = await db.query(
        'announcements_cache',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      final r = rows.first;
      return AnnouncementModel(
        id: (r['id'] as num).toInt(),
        title: r['title'] as String? ?? '',
        body: r['body'] as String? ?? '',
        imageUrl: r['image_url'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
