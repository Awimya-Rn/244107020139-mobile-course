import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Batas maksimal panjang karakter pertanyaan pengguna per pesan.
const int kMaxQuestionLength = 300;

/// Jenis data pribadi sensitif yang dideteksi sebelum dikirim ke server AI.
enum SensitiveDataType {
  nik('NIK (16 digit)'),
  phone('nomor telepon'),
  email('alamat email');

  const SensitiveDataType(this.label);
  final String label;
}

/// Kebijakan penanganan ketika data sensitif ditemukan pada input pengguna.
enum SensitiveFilterPolicy { mask, reject }

class SensitiveFilterResult {
  const SensitiveFilterResult({
    required this.originalText,
    required this.sanitizedText,
    required this.detectedTypes,
    required this.isRejected,
    this.userNotice,
  });

  final String originalText;
  final String sanitizedText;
  final Set<SensitiveDataType> detectedTypes;
  final bool isRejected;
  final String? userNotice;

  bool get hasSensitiveData => detectedTypes.isNotEmpty;
}

/// Filter sisi-klien untuk mendeteksi dan menyamarkan/menolak PII (NIK, telepon, email).
class SensitiveDataFilter {
  const SensitiveDataFilter({
    this.policy = SensitiveFilterPolicy.mask,
    this.maxLength = kMaxQuestionLength,
  });

  final SensitiveFilterPolicy policy;
  final int maxLength;

  // NIK 16 digit berurutan atau dipisah spasi/tanda hubung per 4 digit.
  static final RegExp _nikContinuousRegex = RegExp(r'(?<!\d)\d{16}(?!\d)');
  static final RegExp _nikGroupedRegex = RegExp(
    r'(?<!\d)\d{4}[\s-]\d{4}[\s-]\d{4}[\s-]\d{4}(?!\d)',
  );

  // Alamat email standar.
  static final RegExp _emailRegex = RegExp(
    r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
  );

  // Nomor telepon Indonesia / internasional (9–15 digit, diawali +62, 62, atau 0).
  static final RegExp _phoneRegex = RegExp(
    r'(?<!\d)(?:\+62|62|0)(?:[\s.-]?\d){8,13}(?!\d)',
  );
  static final RegExp _landlineParenRegex = RegExp(
    r'(?<!\d)\(0\d{2,3}\)[\s.-]?\d{5,8}(?!\d)',
  );

  SensitiveFilterResult inspect(String input) {
    final trimmed = input.trim();
    if (trimmed.length > maxLength) {
      return SensitiveFilterResult(
        originalText: trimmed,
        sanitizedText: trimmed,
        detectedTypes: const {},
        isRejected: true,
        userNotice:
            'Pertanyaan terlalu panjang (${trimmed.length}/$maxLength karakter). Ringkas pertanyaan Anda.',
      );
    }

    var working = trimmed;
    final detected = <SensitiveDataType>{};

    // 1. Deteksi NIK terlebih dahulu agar 16 digit tidak tertukar dengan nomor telepon.
    if (_nikContinuousRegex.hasMatch(working) ||
        _nikGroupedRegex.hasMatch(working)) {
      detected.add(SensitiveDataType.nik);
      working = working
          .replaceAll(_nikContinuousRegex, '[NIK DISAMARKAN]')
          .replaceAll(_nikGroupedRegex, '[NIK DISAMARKAN]');
    }

    // 2. Deteksi alamat email.
    if (_emailRegex.hasMatch(working)) {
      detected.add(SensitiveDataType.email);
      working = working.replaceAll(_emailRegex, '[EMAIL DISAMARKAN]');
    }

    // 3. Deteksi nomor telepon.
    if (_phoneRegex.hasMatch(working) ||
        _landlineParenRegex.hasMatch(working)) {
      detected.add(SensitiveDataType.phone);
      working = working
          .replaceAll(_phoneRegex, '[TELEPON DISAMARKAN]')
          .replaceAll(_landlineParenRegex, '[TELEPON DISAMARKAN]');
    }

    if (detected.isEmpty) {
      return SensitiveFilterResult(
        originalText: trimmed,
        sanitizedText: trimmed,
        detectedTypes: const {},
        isRejected: false,
      );
    }

    final labels = detected.map((t) => t.label).join(', ');
    if (policy == SensitiveFilterPolicy.reject) {
      return SensitiveFilterResult(
        originalText: trimmed,
        sanitizedText: working,
        detectedTypes: detected,
        isRejected: true,
        userNotice:
            'Pesan ditolak karena mengandung data pribadi ($labels). Hapus data sensitif sebelum mengirim.',
      );
    }

    return SensitiveFilterResult(
      originalText: trimmed,
      sanitizedText: working,
      detectedTypes: detected,
      isRejected: false,
      userNotice:
          'Demi privasi, data sensitif ($labels) telah disamarkan secara otomatis sebelum dikirim ke AI.',
    );
  }
}

final sensitiveDataFilterProvider = Provider<SensitiveDataFilter>((ref) {
  return const SensitiveDataFilter();
});
