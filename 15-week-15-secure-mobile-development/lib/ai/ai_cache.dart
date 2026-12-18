import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_service.dart';

const String _kAiCacheStorageKey = 'ai_response_cache_v2';
const String _kLegacyAiCacheStorageKey = 'ai_response_cache_v1';

/// Cache lokal untuk menyimpan jawaban pertanyaan yang sama dengan kebijakan
/// retensi (TTL default 24 jam) dan penghapusan eksplisit (Data Minimization).
class AiResponseCache {
  AiResponseCache({
    required this.storage,
    this.maxEntries = 50,
    this.maxAge = const Duration(hours: 24),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AiKeyValueStorage storage;
  final int maxEntries;
  final Duration maxAge;
  final DateTime Function() _clock;

  static String normalizeKey(String question) {
    return question
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[?!.,;:]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<Map<String, ({String answer, DateTime savedAt})>>
  _loadEntries() async {
    final now = _clock().toUtc();
    final raw = await storage.read(_kAiCacheStorageKey);
    if (raw == null || raw.isEmpty) {
      // Bersihkan kunci legacy tanpa TTL bila pernah tersimpan sebelumnya.
      await storage.delete(_kLegacyAiCacheStorageKey);
      return <String, ({String answer, DateTime savedAt})>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final valid = <String, ({String answer, DateTime savedAt})>{};
        var expiredFound = false;
        for (final entry in decoded.entries) {
          final val = entry.value;
          if (val is Map<String, dynamic>) {
            final answer = val['answer'];
            final ts = DateTime.tryParse(val['savedAt'] as String? ?? '');
            if (answer is String && ts != null) {
              if (now.difference(ts.toUtc()) <= maxAge) {
                valid[entry.key] = (answer: answer, savedAt: ts.toUtc());
              } else {
                expiredFound = true;
              }
            }
          }
        }
        if (expiredFound) {
          await _persistEntries(valid);
        }
        return valid;
      }
    } on FormatException {
      await clear();
    }
    return <String, ({String answer, DateTime savedAt})>{};
  }

  Future<void> _persistEntries(
    Map<String, ({String answer, DateTime savedAt})> entries,
  ) async {
    final encoded = <String, Map<String, String>>{
      for (final e in entries.entries)
        e.key: <String, String>{
          'answer': e.value.answer,
          'savedAt': e.value.savedAt.toUtc().toIso8601String(),
        },
    };
    await storage.write(_kAiCacheStorageKey, jsonEncode(encoded));
  }

  /// Mencari jawaban cache yang masih dalam batas retensi TTL.
  Future<String?> getExact(String question) async {
    final key = normalizeKey(question);
    if (key.isEmpty) return null;
    final map = await _loadEntries();
    return map[key]?.answer;
  }

  /// Mencari jawaban cache terdekat yang belum kedaluwarsa saat fallback.
  Future<String?> findSimilar(String question) async {
    final exact = await getExact(question);
    if (exact != null) return exact;

    final normalized = normalizeKey(question);
    final tokens = normalized
        .split(' ')
        .where((word) => word.length >= 4)
        .toSet();
    if (tokens.isEmpty) return null;

    final map = await _loadEntries();
    String? bestAnswer;
    var bestScore = 0;

    for (final entry in map.entries) {
      final entryTokens = entry.key.split(' ').toSet();
      final overlap = tokens.intersection(entryTokens).length;
      if (overlap > bestScore) {
        bestScore = overlap;
        bestAnswer = entry.value.answer;
      }
    }

    return bestScore > 0 ? bestAnswer : null;
  }

  Future<void> put(String question, String answer) async {
    final key = normalizeKey(question);
    final cleanAnswer = answer.trim();
    if (key.isEmpty || cleanAnswer.isEmpty) return;

    final map = await _loadEntries();
    map.remove(key);
    map[key] = (answer: cleanAnswer, savedAt: _clock().toUtc());

    while (map.length > maxEntries) {
      map.remove(map.keys.first);
    }

    await _persistEntries(map);
  }

  /// Menghapus seluruh cache jawaban AI secara eksplisit (hak hapus data pengguna).
  Future<void> clear() async {
    await storage.delete(_kAiCacheStorageKey);
    await storage.delete(_kLegacyAiCacheStorageKey);
  }
}

final aiResponseCacheProvider = Provider<AiResponseCache>((ref) {
  return AiResponseCache(storage: ref.watch(aiStorageProvider));
});
