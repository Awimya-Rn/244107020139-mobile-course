import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_service.dart';

/// Batas default jumlah request API AI per hari di sisi aplikasi.
const int kDefaultDailyRequestLimit = 20;

const String _kDailyQuotaStorageKey = 'ai_daily_quota_v1';

class DailyQuotaStatus {
  const DailyQuotaStatus({required this.used, required this.limit});

  final int used;
  final int limit;

  int get remaining => (limit - used).clamp(0, limit);
  bool get isExhausted => used >= limit;
}

/// Pengelola kuota request harian berbasis penyimpanan lokal perangkat.
class DailyQuotaTracker {
  DailyQuotaTracker({
    required this.storage,
    this.dailyLimit = kDefaultDailyRequestLimit,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AiKeyValueStorage storage;
  final int dailyLimit;
  final DateTime Function() _clock;

  String _todayKey() {
    final now = _clock();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  Future<DailyQuotaStatus> getStatus() async {
    final today = _todayKey();
    final raw = await storage.read(_kDailyQuotaStorageKey);
    if (raw == null || raw.isEmpty) {
      return DailyQuotaStatus(used: 0, limit: dailyLimit);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['date'] == today) {
        final count = decoded['count'];
        if (count is int && count >= 0) {
          return DailyQuotaStatus(used: count, limit: dailyLimit);
        }
      }
    } on FormatException {
      // Reset bila format korup.
    }
    return DailyQuotaStatus(used: 0, limit: dailyLimit);
  }

  Future<bool> canMakeRequest() async {
    final status = await getStatus();
    return !status.isExhausted;
  }

  Future<DailyQuotaStatus> recordRequest() async {
    final today = _todayKey();
    final current = await getStatus();
    final nextCount = current.used + 1;
    await storage.write(
      _kDailyQuotaStorageKey,
      jsonEncode({'date': today, 'count': nextCount}),
    );
    return DailyQuotaStatus(used: nextCount, limit: dailyLimit);
  }
}

final dailyQuotaTrackerProvider = Provider<DailyQuotaTracker>((ref) {
  return DailyQuotaTracker(storage: ref.watch(aiStorageProvider));
});
