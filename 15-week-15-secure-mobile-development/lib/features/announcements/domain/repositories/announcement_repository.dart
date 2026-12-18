import '../../../../core/failures.dart';
import '../entities/announcement.dart';

class AnnouncementsPageResult {
  const AnnouncementsPageResult({
    required this.items,
    this.failure,
    this.isFromCache = false,
    this.hasMore = true,
  });

  final List<Announcement> items;
  final Failure? failure;
  final bool isFromCache;
  final bool hasMore;
}

abstract class AnnouncementRepository {
  static const int defaultPageSize = 15;

  Future<({List<Announcement> items, Failure? failure})> fetchAnnouncements();

  /// Memuat satu halaman pengumuman dengan pagination (`page` berbasis 1).
  Future<AnnouncementsPageResult> fetchAnnouncementsPage({
    required int page,
    int limit = defaultPageSize,
  });

  /// Pola Stale-While-Revalidate menggunakan Stream:
  /// 1. Emit data cache lokal lebih dulu bila tersedia (`isFromCache: true`).
  /// 2. Ambil data segar dari API, perbarui cache, lalu emit data baru.
  /// 3. Fallback ke data cache bila jaringan gagal; emit failure hanya jika cache kosong.
  Stream<AnnouncementsPageResult> watchAnnouncementsPage({
    int page = 1,
    int limit = defaultPageSize,
  });

  Future<({Announcement? item, Failure? failure})> fetchAnnouncementById(
    int id,
  );
}
