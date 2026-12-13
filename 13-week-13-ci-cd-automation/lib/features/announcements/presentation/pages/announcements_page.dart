import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../shared/widgets/app_cached_network_image.dart';
import '../../../../shared/widgets/error_view.dart';
import '../../domain/entities/announcement.dart';
import '../providers/announcements_providers.dart';

class AnnouncementsPage extends StatelessWidget {
  const AnnouncementsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengumuman'),
        actions: [
          const _CacheSourceBadge(),
          IconButton(
            tooltip: 'Asisten Kampus AI',
            icon: const Icon(Icons.smart_toy_outlined),
            onPressed: () => context.push('/chat'),
          ),
        ],
      ),
      body: const _AnnouncementsBody(),
    );
  }
}

class _CacheSourceBadge extends ConsumerWidget {
  const _CacheSourceBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isFromCache = ref.watch(
      pagedAnnouncementsProvider.select((s) => s.isFromCache),
    );
    if (!isFromCache) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Chip(
        label: Text('Cache', style: Theme.of(context).textTheme.labelSmall),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _AnnouncementsBody extends ConsumerStatefulWidget {
  const _AnnouncementsBody();

  @override
  ConsumerState<_AnnouncementsBody> createState() => _AnnouncementsBodyState();
}

class _AnnouncementsBodyState extends ConsumerState<_AnnouncementsBody> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      ref.read(pagedAnnouncementsProvider.notifier).loadNextPage();
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isInitialLoading = ref.watch(
      pagedAnnouncementsProvider.select(
        (s) => s.isInitialLoading && s.items.isEmpty,
      ),
    );
    final initialError = ref.watch(
      pagedAnnouncementsProvider.select(
        (s) => s.items.isEmpty ? s.initialError : null,
      ),
    );

    if (isInitialLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (initialError != null) {
      return ErrorView(
        message: messageOf(initialError),
        onRetry: () => ref.read(pagedAnnouncementsProvider.notifier).refresh(),
      );
    }

    final items = ref.watch(pagedAnnouncementsProvider.select((s) => s.items));
    final hasFooter = ref.watch(
      pagedAnnouncementsProvider.select(
        (s) => s.isLoadingMore || s.loadMoreError != null || !s.hasMore,
      ),
    );

    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () =>
            ref.read(pagedAnnouncementsProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(child: Text('Belum ada pengumuman.')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(pagedAnnouncementsProvider.notifier).refresh(),
      child: ListView.builder(
        key: const Key('announcements_list_view'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length + (hasFooter ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= items.length) {
            return const _PaginationFooter();
          }
          final item = items[index];
          return AnnouncementTile(key: ValueKey<int>(item.id), item: item);
        },
      ),
    );
  }
}

class _PaginationFooter extends ConsumerWidget {
  const _PaginationFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final footerState = ref.watch(
      pagedAnnouncementsProvider.select(
        (s) => (
          isLoadingMore: s.isLoadingMore,
          loadMoreError: s.loadMoreError,
          hasMore: s.hasMore,
        ),
      ),
    );

    if (footerState.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: RepaintBoundary(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                key: Key('pagination_loading_indicator'),
                strokeWidth: 2.5,
              ),
            ),
          ),
        ),
      );
    }

    if (footerState.loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              footerState.loadMoreError!.message,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('pagination_retry_button'),
              onPressed: () =>
                  ref.read(pagedAnnouncementsProvider.notifier).loadNextPage(),
              icon: const Icon(Icons.refresh),
              label: const Text('Muat ulang'),
            ),
          ],
        ),
      );
    }

    if (!footerState.hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(
            'Semua pengumuman telah ditampilkan.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class AnnouncementTile extends StatelessWidget {
  const AnnouncementTile({super.key, required this.item});

  final Announcement item;

  static const double _thumbSize = 56;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final targetPx = (_thumbSize * dpr).round().clamp(56, 256);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            child: AppCachedNetworkImage(
              imageUrl: item.imageUrl,
              width: _thumbSize,
              height: _thumbSize,
              memCacheWidth: targetPx,
              memCacheHeight: targetPx,
              fit: BoxFit.cover,
              errorWidget: const _AnnouncementImageFallback(),
            ),
          ),
          title: Text(item.title),
          subtitle: Text(
            item.body,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => context.push('/announcements/${item.id}'),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

class _AnnouncementImageFallback extends StatelessWidget {
  const _AnnouncementImageFallback();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const SizedBox(
        width: 56,
        height: 56,
        child: Center(child: Icon(Icons.campaign_outlined, size: 20)),
      ),
    );
  }
}
