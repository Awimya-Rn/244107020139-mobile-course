import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_service.dart';

const String _kAiCacheStorageKey = 'ai_response_cache_v1';

/// Cache lokal untuk menyimpan jawaban pertanyaan yang sama agar menghemat kuota/biaya
/// sekaligus menjadi sumber fallback saat layanan AI sibuk atau offline.
class AiResponseCache {
  AiResponseCache({required this.storage, this.maxEntries = 50});

  final AiKeyValueStorage storage;
  final int maxEntries;

  static String normalizeKey(String question) {
    return question
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[?!.,;:]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<Map<String, String>> _loadMap() async {
    final raw = await storage.read(_kAiCacheStorageKey);
    if (raw == null || raw.isEmpty) return <String, String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return {
          for (final entry in decoded.entries)
            if (entry.value is String) entry.key: entry.value as String,
        };
      }
    } on FormatException {
      // Abaikan cache korup.
    }
    return <String, String>{};
  }

  /// Mencari jawaban cache untuk pertanyaan yang sama persis (setelah normalisasi).
  Future<String?> getExact(String question) async {
    final key = normalizeKey(question);
    if (key.isEmpty) return null;
    final map = await _loadMap();
    return map[key];
  }

  /// Mencari jawaban cache terdekat berdasarkan kesamaan kata kunci saat fallback.
  Future<String?> findSimilar(String question) async {
    final exact = await getExact(question);
    if (exact != null) return exact;

    final normalized = normalizeKey(question);
    final tokens = normalized
        .split(' ')
        .where((word) => word.length >= 4)
        .toSet();
    if (tokens.isEmpty) return null;

    final map = await _loadMap();
    String? bestAnswer;
    var bestScore = 0;

    for (final entry in map.entries) {
      final entryTokens = entry.key.split(' ').toSet();
      final overlap = tokens.intersection(entryTokens).length;
      if (overlap > bestScore) {
        bestScore = overlap;
        bestAnswer = entry.value;
      }
    }

    return bestScore > 0 ? bestAnswer : null;
  }

  Future<void> put(String question, String answer) async {
    final key = normalizeKey(question);
    final cleanAnswer = answer.trim();
    if (key.isEmpty || cleanAnswer.isEmpty) return;

    final map = await _loadMap();
    map.remove(key);
    map[key] = cleanAnswer;

    while (map.length > maxEntries) {
      map.remove(map.keys.first);
    }

    await storage.write(_kAiCacheStorageKey, jsonEncode(map));
  }
}

final aiResponseCacheProvider = Provider<AiResponseCache>((ref) {
  return AiResponseCache(storage: ref.watch(aiStorageProvider));
});
