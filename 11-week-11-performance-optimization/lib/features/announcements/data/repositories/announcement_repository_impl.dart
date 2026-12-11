import 'package:dio/dio.dart';

import '../../../../core/failures.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/repositories/announcement_repository.dart';
import '../datasources/announcements_cache_datasource.dart';
import '../models/announcement_model.dart';

class AnnouncementRepositoryImpl implements AnnouncementRepository {
  AnnouncementRepositoryImpl(
    this._client, {
    AnnouncementsCacheDataSource? cache,
  }) : _cache = cache ?? SqfliteAnnouncementsCacheDataSource();

  final Dio _client;
  final AnnouncementsCacheDataSource _cache;

  NetworkFailure _mapDioFailure(DioException e) {
    final msg = switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError =>
        'Tidak dapat terhubung ke server. Periksa koneksi internet.',
      _ => 'Server bermasalah (${e.response?.statusCode ?? 'tanpa status'}).',
    };
    return NetworkFailure(msg);
  }

  Future<({List<AnnouncementModel> models, Failure? failure})>
  _fetchRemoteModels({required int page, required int limit}) async {
    try {
      final res = await _client.get<List<dynamic>>(
        '/posts',
        queryParameters: {'_page': page, '_limit': limit},
      );
      final models = (res.data ?? [])
          .cast<Map<String, dynamic>>()
          .map(AnnouncementModel.fromJson)
          .toList();
      return (models: models, failure: null);
    } on DioException catch (e) {
      return (models: const <AnnouncementModel>[], failure: _mapDioFailure(e));
    } catch (_) {
      return (
        models: const <AnnouncementModel>[],
        failure: const NetworkFailure('Data pengumuman tidak valid.'),
      );
    }
  }

  @override
  Future<({List<Announcement> items, Failure? failure})>
  fetchAnnouncements() async {
    final pageResult = await fetchAnnouncementsPage(
      page: 1,
      limit: AnnouncementRepository.defaultPageSize,
    );
    return (items: pageResult.items, failure: pageResult.failure);
  }

  @override
  Future<AnnouncementsPageResult> fetchAnnouncementsPage({
    required int page,
    int limit = AnnouncementRepository.defaultPageSize,
  }) async {
    final remote = await _fetchRemoteModels(page: page, limit: limit);
    if (remote.failure == null) {
      await _cache.writePage(page: page, items: remote.models);
      final entities = remote.models.map((m) => m.toEntity()).toList();
      return AnnouncementsPageResult(
        items: entities,
        isFromCache: false,
        hasMore: entities.length >= limit,
      );
    }

    // Fallback ke cache lokal jika halaman ini sudah pernah disimpan sebelumnya.
    final cachedModels = await _cache.readPage(page: page, limit: limit);
    if (cachedModels.isNotEmpty) {
      final cachedEntities = cachedModels.map((m) => m.toEntity()).toList();
      return AnnouncementsPageResult(
        items: cachedEntities,
        failure: remote.failure,
        isFromCache: true,
        hasMore: cachedEntities.length >= limit,
      );
    }

    return AnnouncementsPageResult(
      items: const <Announcement>[],
      failure: remote.failure,
      isFromCache: false,
      hasMore: true,
    );
  }

  @override
  Stream<AnnouncementsPageResult> watchAnnouncementsPage({
    int page = 1,
    int limit = AnnouncementRepository.defaultPageSize,
  }) async* {
    // 1. Stale (Cache-first): kirim data cache lokal segera jika ada.
    final cachedModels = await _cache.readPage(page: page, limit: limit);
    final cachedEntities = cachedModels.map((m) => m.toEntity()).toList();
    if (cachedEntities.isNotEmpty) {
      yield AnnouncementsPageResult(
        items: cachedEntities,
        isFromCache: true,
        hasMore: cachedEntities.length >= limit,
      );
    }

    // 2. Revalidate: ambil data terbaru dari jaringan.
    final remote = await _fetchRemoteModels(page: page, limit: limit);
    if (remote.failure == null) {
      await _cache.writePage(page: page, items: remote.models);
      final freshEntities = remote.models.map((m) => m.toEntity()).toList();
      yield AnnouncementsPageResult(
        items: freshEntities,
        isFromCache: false,
        hasMore: freshEntities.length >= limit,
      );
      return;
    }

    // 3. Fallback: jika jaringan gagal tapi cache sudah ada, pertahankan cache.
    if (cachedEntities.isNotEmpty) {
      yield AnnouncementsPageResult(
        items: cachedEntities,
        failure: remote.failure,
        isFromCache: true,
        hasMore: cachedEntities.length >= limit,
      );
      return;
    }

    // Cache kosong dan jaringan gagal: kirim failure ke UI.
    yield AnnouncementsPageResult(
      items: const <Announcement>[],
      failure: remote.failure,
      isFromCache: false,
      hasMore: false,
    );
  }

  @override
  Future<({Announcement? item, Failure? failure})> fetchAnnouncementById(
    int id,
  ) async {
    // Cek cache lokal lebih dulu untuk menghindari request jaringan berulang saat buka detail.
    final cached = await _cache.readById(id);
    if (cached != null) {
      return (item: cached.toEntity(), failure: null);
    }

    try {
      final res = await _client.get<Map<String, dynamic>>('/posts/$id');
      final data = res.data;
      if (data == null) {
        return (
          item: null,
          failure: const NetworkFailure('Detail pengumuman tidak ditemukan.'),
        );
      }
      return (item: AnnouncementModel.fromJson(data).toEntity(), failure: null);
    } on DioException catch (e) {
      return (item: null, failure: _mapDioFailure(e));
    } catch (_) {
      return (
        item: null,
        failure: const NetworkFailure('Data detail pengumuman tidak valid.'),
      );
    }
  }
}
