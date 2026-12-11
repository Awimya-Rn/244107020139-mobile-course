import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failures.dart';
import '../../data/datasources/announcements_cache_datasource.dart';
import '../../data/datasources/http_client.dart';
import '../../data/repositories/announcement_repository_impl.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/repositories/announcement_repository.dart';
import '../../domain/usecases/get_announcements.dart';

final announcementDioProvider = Provider<Dio>((ref) {
  final dio = buildHttpClient();
  ref.onDispose(() => dio.close());
  return dio;
});

final announcementsCacheDataSourceProvider =
    Provider<AnnouncementsCacheDataSource>((ref) {
      return SqfliteAnnouncementsCacheDataSource();
    });

final announcementRepositoryProvider = Provider<AnnouncementRepository>((ref) {
  return AnnouncementRepositoryImpl(
    ref.watch(announcementDioProvider),
    cache: ref.watch(announcementsCacheDataSourceProvider),
  );
});

final getAnnouncementsProvider = Provider<GetAnnouncements>((ref) {
  return GetAnnouncements(ref.watch(announcementRepositoryProvider));
});

final announcementsProvider = FutureProvider<List<Announcement>>((ref) async {
  final result = await ref.watch(getAnnouncementsProvider).call();
  if (result.failure != null) throw result.failure!;
  return result.items;
});

class PagedAnnouncementsState {
  const PagedAnnouncementsState({
    this.items = const <Announcement>[],
    this.isInitialLoading = false,
    this.initialError,
    this.isLoadingMore = false,
    this.loadMoreError,
    this.currentPage = 0,
    this.hasMore = true,
    this.isFromCache = false,
    this.refreshWarning,
  });

  final List<Announcement> items;
  final bool isInitialLoading;
  final Failure? initialError;
  final bool isLoadingMore;
  final Failure? loadMoreError;
  final int currentPage;
  final bool hasMore;
  final bool isFromCache;
  final String? refreshWarning;

  PagedAnnouncementsState copyWith({
    List<Announcement>? items,
    bool? isInitialLoading,
    Failure? initialError,
    bool clearInitialError = false,
    bool? isLoadingMore,
    Failure? loadMoreError,
    bool clearLoadMoreError = false,
    int? currentPage,
    bool? hasMore,
    bool? isFromCache,
    String? refreshWarning,
    bool clearRefreshWarning = false,
  }) {
    return PagedAnnouncementsState(
      items: items ?? this.items,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      initialError: clearInitialError
          ? null
          : (initialError ?? this.initialError),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
      currentPage: currentPage ?? this.currentPage,
      hasMore: hasMore ?? this.hasMore,
      isFromCache: isFromCache ?? this.isFromCache,
      refreshWarning: clearRefreshWarning
          ? null
          : (refreshWarning ?? this.refreshWarning),
    );
  }
}

final announcementPageSizeProvider = Provider<int>((_) {
  return AnnouncementRepository.defaultPageSize;
});

class PagedAnnouncementsNotifier extends Notifier<PagedAnnouncementsState> {
  StreamSubscription<AnnouncementsPageResult>? _firstPageSubscription;
  int _pageSize = AnnouncementRepository.defaultPageSize;
  int _requestGeneration = 0;

  @override
  PagedAnnouncementsState build() {
    _pageSize = ref.watch(announcementPageSizeProvider);
    ref.onDispose(() {
      _requestGeneration++;
      _firstPageSubscription?.cancel();
      _firstPageSubscription = null;
    });
    final initialGen = ++_requestGeneration;
    Future.microtask(() {
      if (_requestGeneration == initialGen) {
        loadInitial(pageSize: _pageSize);
      }
    });
    return const PagedAnnouncementsState(isInitialLoading: true);
  }

  /// Memuat halaman pertama menggunakan Stream Stale-While-Revalidate.
  Future<void> loadInitial({int? pageSize}) async {
    _pageSize = pageSize ?? _pageSize;
    final gen = ++_requestGeneration;
    await _firstPageSubscription?.cancel();
    _firstPageSubscription = null;
    if (_requestGeneration != gen) return;

    if (state.items.isEmpty) {
      state = state.copyWith(
        isInitialLoading: true,
        clearInitialError: true,
        clearLoadMoreError: true,
        clearRefreshWarning: true,
      );
    } else {
      state = state.copyWith(
        clearInitialError: true,
        clearLoadMoreError: true,
        clearRefreshWarning: true,
      );
    }

    final completer = Completer<void>();
    final repo = ref.read(announcementRepositoryProvider);

    _firstPageSubscription = repo
        .watchAnnouncementsPage(page: 1, limit: _pageSize)
        .listen(
          (result) {
            if (_requestGeneration != gen) return;
            if (result.items.isNotEmpty) {
              state = state.copyWith(
                items: result.items,
                isInitialLoading: false,
                clearInitialError: true,
                clearLoadMoreError: true,
                currentPage: 1,
                hasMore: result.hasMore,
                isFromCache: result.isFromCache,
                refreshWarning: result.failure?.message,
                clearRefreshWarning: result.failure == null,
              );
            } else if (result.failure != null) {
              state = state.copyWith(
                isInitialLoading: false,
                initialError: result.failure,
                hasMore: false,
              );
            } else {
              state = state.copyWith(
                items: const <Announcement>[],
                isInitialLoading: false,
                clearInitialError: true,
                currentPage: 1,
                hasMore: false,
                isFromCache: result.isFromCache,
              );
            }
          },
          onError: (Object error) {
            final failure = error is Failure
                ? error
                : NetworkFailure(error.toString());
            state = state.copyWith(
              isInitialLoading: false,
              initialError: failure,
            );
            if (!completer.isCompleted) completer.complete();
          },
          onDone: () {
            if (!completer.isCompleted) completer.complete();
          },
        );

    return completer.future;
  }

  Future<void> refresh() => loadInitial(pageSize: _pageSize);

  /// Memuat halaman berikutnya untuk infinite scroll dengan guard anti-request ganda.
  Future<void> loadNextPage() async {
    if (state.isInitialLoading ||
        state.isLoadingMore ||
        !state.hasMore ||
        state.initialError != null) {
      return;
    }

    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true, clearLoadMoreError: true);

    final result = await ref
        .read(announcementRepositoryProvider)
        .fetchAnnouncementsPage(page: nextPage, limit: _pageSize);

    if (result.failure != null && result.items.isEmpty) {
      state = state.copyWith(
        isLoadingMore: false,
        loadMoreError: result.failure,
      );
      return;
    }

    // Gabungkan tanpa duplikat ID agar aman saat terjadi perubahan data server.
    final existingIds = <int>{for (final item in state.items) item.id};
    final merged = <Announcement>[
      ...state.items,
      for (final item in result.items)
        if (existingIds.add(item.id)) item,
    ];

    state = state.copyWith(
      items: merged,
      isLoadingMore: false,
      clearLoadMoreError: true,
      currentPage: nextPage,
      hasMore: result.hasMore,
      isFromCache: state.isFromCache && result.isFromCache,
    );
  }
}

final pagedAnnouncementsProvider =
    NotifierProvider<PagedAnnouncementsNotifier, PagedAnnouncementsState>(
      PagedAnnouncementsNotifier.new,
    );

final announcementDetailProvider = FutureProvider.autoDispose
    .family<Announcement, int>((ref, id) async {
      // Gunakan item yang sudah ada di state list jika tersedia tanpa hit API baru.
      final inList = ref
          .read(pagedAnnouncementsProvider)
          .items
          .where((a) => a.id == id)
          .firstOrNull;
      if (inList != null) return inList;

      final result = await ref
          .watch(announcementRepositoryProvider)
          .fetchAnnouncementById(id);
      if (result.failure != null) throw result.failure!;
      return result.item!;
    });
