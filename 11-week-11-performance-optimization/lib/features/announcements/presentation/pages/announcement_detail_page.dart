import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_cached_network_image.dart';
import '../../../../shared/widgets/error_view.dart';
import '../providers/announcements_providers.dart';

class AnnouncementDetailPage extends ConsumerWidget {
  const AnnouncementDetailPage({super.key, required this.announcementId});

  final int announcementId;
  static const double _heroHeight = 200;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailState = ref.watch(announcementDetailProvider(announcementId));
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final memWidth = ((screenWidth - 32) * dpr).round().clamp(200, 1080);
    final memHeight = (_heroHeight * dpr).round().clamp(200, 720);

    return Scaffold(
      appBar: AppBar(title: Text('Detail Pengumuman #$announcementId')),
      body: detailState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: messageOf(e),
          onRetry: () =>
              ref.invalidate(announcementDetailProvider(announcementId)),
        ),
        data: (item) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.imageUrl.isNotEmpty)
                RepaintBoundary(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(12)),
                    child: AppCachedNetworkImage(
                      imageUrl: item.imageUrl,
                      width: double.infinity,
                      height: _heroHeight,
                      memCacheWidth: memWidth,
                      memCacheHeight: memHeight,
                      fit: BoxFit.cover,
                      errorWidget: ColoredBox(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: const SizedBox(
                          width: double.infinity,
                          height: _heroHeight,
                          child: Center(
                            child: Icon(Icons.image_not_supported_outlined),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                item.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(item.body, style: Theme.of(context).textTheme.bodyLarge),
            ],
          ),
        ),
      ),
    );
  }
}
