import 'dart:async';

import 'package:aplikasi_pertama/features/announcements/data/datasources/announcements_cache_datasource.dart';
import 'package:aplikasi_pertama/features/announcements/data/models/announcement_model.dart';
import 'package:aplikasi_pertama/features/announcements/data/repositories/announcement_repository_impl.dart';
import 'package:aplikasi_pertama/features/announcements/domain/entities/announcement.dart';
import 'package:aplikasi_pertama/features/announcements/presentation/providers/announcements_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// Adapter Dio tiruan di memori untuk menguji AnnouncementRepositoryImpl
/// tanpa akses jaringan eksternal.
class _FakeDioAdapter implements HttpClientAdapter {
  _FakeDioAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  int requestCount = 0;
  final List<Map<String, dynamic>> queryHistory = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    queryHistory.add(Map<String, dynamic>.from(options.queryParameters));
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

List<Announcement> _generateAnnouncements(int count) {
  return List<Announcement>.generate(
    count,
    (index) => Announcement(
      id: index + 1,
      title: 'Pengumuman #${index + 1}',
      body: 'Isi pengumuman nomor ${index + 1}.',
      imageUrl: 'https://example.com/img_${index + 1}.jpg',
    ),
  );
}

void main() {
  group('Stale-While-Revalidate Cache Repository Tests', () {
    test('mengirim data cache lokal terlebih dahulu lalu memperbarui dengan data baru dari server', () async {
      final cache = InMemoryAnnouncementsCacheDataSource();
      await cache.writePage(
        page: 1,
        items: const [
          AnnouncementModel(
            id: 1,
            title: 'Judul Lama (Cache)',
            body: 'Isi lama dari cache',
            imageUrl: 'https://example.com/1.jpg',
          ),
        ],
      );

      final adapter = _FakeDioAdapter((_) async {
        return ResponseBody.fromString(
          '[{"id":1,"title":"Judul Baru (Server)","body":"Isi segar dari API","imageUrl":"https://example.com/1.jpg"},'
          '{"id":2,"title":"Pengumuman Kedua","body":"Isi kedua","imageUrl":"https://example.com/2.jpg"}]',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = adapter;
      final repo = AnnouncementRepositoryImpl(dio, cache: cache);

      final emissions = await repo
          .watchAnnouncementsPage(page: 1, limit: 2)
          .toList();

      expect(emissions.length, 2);
      // Emisi 1: Stale cache
      expect(emissions[0].isFromCache, isTrue);
      expect(emissions[0].failure, isNull);
      expect(emissions[0].items.single.title, 'Judul Lama (Cache)');

      // Emisi 2: Fresh network data
      expect(emissions[1].isFromCache, isFalse);
      expect(emissions[1].failure, isNull);
      expect(emissions[1].items.length, 2);
      expect(emissions[1].items.first.title, 'Judul Baru (Server)');
      expect(emissions[1].hasMore, isTrue);

      // Cache lokal harus ikut terbarui oleh hasil revalidasi
      final updatedCache = await cache.readPage(page: 1, limit: 2);
      expect(updatedCache.first.title, 'Judul Baru (Server)');
    });

    test(
      'fallback ke data cache lokal ketika request jaringan gagal',
      () async {
        final cache = InMemoryAnnouncementsCacheDataSource();
        await cache.writePage(
          page: 1,
          items: const [
            AnnouncementModel(
              id: 10,
              title: 'Pengumuman Tersimpan Offline',
              body: 'Tetap tampil walau jaringan putus',
              imageUrl: 'https://example.com/10.jpg',
            ),
          ],
        );

        final adapter = _FakeDioAdapter((options) async {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'Simulated offline network',
          );
        });

        final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
          ..httpClientAdapter = adapter;
        final repo = AnnouncementRepositoryImpl(dio, cache: cache);

        final emissions = await repo
            .watchAnnouncementsPage(page: 1, limit: 15)
            .toList();

        expect(emissions.length, 2);
        expect(emissions.first.isFromCache, isTrue);
        expect(emissions.last.isFromCache, isTrue);
        expect(
          emissions.last.items.single.title,
          'Pengumuman Tersimpan Offline',
        );
        expect(emissions.last.failure, isNotNull);
      },
    );

    test('mengirim failure ketika cache kosong dan jaringan gagal', () async {
      final cache = InMemoryAnnouncementsCacheDataSource();
      final adapter = _FakeDioAdapter((options) async {
        throw DioException.connectionTimeout(
          timeout: const Duration(seconds: 1),
          requestOptions: options,
        );
      });

      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = adapter;
      final repo = AnnouncementRepositoryImpl(dio, cache: cache);

      final emissions = await repo
          .watchAnnouncementsPage(page: 1, limit: 15)
          .toList();

      expect(emissions.length, 1);
      expect(emissions.single.items, isEmpty);
      expect(emissions.single.isFromCache, isFalse);
      expect(emissions.single.failure, isNotNull);
    });

    test('fetchAnnouncementById membaca dari cache tanpa memukul endpoint jaringan lagi', () async {
      final cache = InMemoryAnnouncementsCacheDataSource();
      await cache.writePage(
        page: 1,
        items: const [
          AnnouncementModel(
            id: 7,
            title: 'Detail Dari Cache',
            body: 'Tidak perlu GET /posts/7 ulang',
            imageUrl: 'https://example.com/7.jpg',
          ),
        ],
      );

      final adapter = _FakeDioAdapter((_) async {
        throw StateError('Jaringan tidak boleh dipanggil saat cache hit');
      });

      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = adapter;
      final repo = AnnouncementRepositoryImpl(dio, cache: cache);

      final result = await repo.fetchAnnouncementById(7);
      expect(result.failure, isNull);
      expect(result.item?.title, 'Detail Dari Cache');
      expect(adapter.requestCount, 0);
    });
  });

  group('Pagination & Infinite Scroll Notifier Tests', () {
    test('memuat halaman bertahap, mencegah request ganda saat loading, dan berhenti ketika hasMore false', () async {
      final fakeRepo = FakeAnnouncementRepository(
        items: _generateAnnouncements(22),
        pageDelay: const Duration(milliseconds: 30),
      );

      final container = ProviderContainer(
        overrides: [announcementRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(pagedAnnouncementsProvider.notifier);
      await notifier.loadInitial(pageSize: 10);

      var state = container.read(pagedAnnouncementsProvider);
      expect(state.items.length, 10);
      expect(state.currentPage, 1);
      expect(state.hasMore, isTrue);

      // Panggil loadNextPage dua kali bersamaan: guard harus mencegah request ganda.
      final firstCall = notifier.loadNextPage();
      final duplicateCall = notifier.loadNextPage();
      await Future.wait([firstCall, duplicateCall]);

      state = container.read(pagedAnnouncementsProvider);
      expect(state.items.length, 20);
      expect(state.currentPage, 2);
      expect(state.hasMore, isTrue);
      // Hanya halaman 1 (initial) dan halaman 2 (sekali) yang diminta.
      expect(fakeRepo.requestedPages.where((p) => p == 2).length, 1);

      // Halaman ke-3 hanya tersisa 2 item (< pageSize 10) -> hasMore menjadi false.
      await notifier.loadNextPage();
      state = container.read(pagedAnnouncementsProvider);
      expect(state.items.length, 22);
      expect(state.currentPage, 3);
      expect(state.hasMore, isFalse);

      // Panggilan berikutnya tidak boleh memicu request jaringan lagi.
      final countBefore = fakeRepo.requestedPages.length;
      await notifier.loadNextPage();
      expect(fakeRepo.requestedPages.length, countBefore);
    });

    test('menyimpan loadMoreError saat halaman berikutnya gagal dan dapat di-retry hingga sukses', () async {
      final fakeRepo = FakeAnnouncementRepository(
        items: _generateAnnouncements(20),
      );

      final container = ProviderContainer(
        overrides: [announcementRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(pagedAnnouncementsProvider.notifier);
      await notifier.loadInitial(pageSize: 10);
      expect(container.read(pagedAnnouncementsProvider).items.length, 10);

      // Simulasikan koneksi putus saat scroll ke halaman 2.
      fakeRepo.fail = true;
      await notifier.loadNextPage();

      var state = container.read(pagedAnnouncementsProvider);
      expect(state.items.length, 10);
      expect(state.currentPage, 1);
      expect(state.isLoadingMore, isFalse);
      expect(state.loadMoreError, isNotNull);

      // Pulihkan koneksi lalu retry loadNextPage.
      fakeRepo.fail = false;
      await notifier.loadNextPage();

      state = container.read(pagedAnnouncementsProvider);
      expect(state.loadMoreError, isNull);
      expect(state.items.length, 20);
      expect(state.currentPage, 2);
    });
  });
}
