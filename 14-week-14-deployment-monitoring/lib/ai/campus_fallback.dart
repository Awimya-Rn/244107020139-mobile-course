import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Basis pengetahuan kampus lokal (offline FAQ) sebagai fallback ketika
/// Gemini API sedang sibuk (429/5xx), timeout, atau perangkat tidak terhubung internet.
class CampusLocalFallback {
  const CampusLocalFallback();

  static const List<({List<String> keywords, String answer})> _faqEntries = [
    (
      keywords: ['krs', 'kartu rencana studi', 'pengisian krs'],
      answer: 'Pengisian KRS dilakukan melalui portal SIAKAD sesuai jadwal kalender akademik sebelum perkuliahan dimulai. Pastikan status pembayaran UKT sudah terverifikasi dan konsultasikan mata kuliah dengan Dosen Pembimbing Akademik.',
    ),
    (
      keywords: ['ukt', 'pembayaran', 'spp', 'biaya kuliah'],
      answer: 'Pembayaran UKT dilakukan melalui bank mitra kampus menggunakan nomor Virtual Account mahasiswa pada masa registrasi semester. Informasi keringanan atau angsuran UKT dapat diakses di bagian Keuangan/Kemahasiswaan.',
    ),
    (
      keywords: ['perpustakaan', 'perpus', 'pinjam buku', 'jam buka'],
      answer: 'Perpustakaan kampus beroperasi hari Senin–Jumat pukul 08.00–16.00 WIB dengan membawa Kartu Tanda Mahasiswa (KTM). Katalog buku dan repositori tugas akhir juga dapat diakses secara daring.',
    ),
    (
      keywords: ['beasiswa', 'bantuan biaya', 'kip'],
      answer: 'Informasi pembukaan beasiswa diumumkan secara resmi melalui portal Kemahasiswaan dan menu Pengumuman kampus. Siapkan transkrip nilai terbaru dan berkas persyaratan sesuai panduan masing-masing program.',
    ),
    (
      keywords: ['jadwal', 'kalender akademik', 'uts', 'uas', 'libur'],
      answer: 'Jadwal kuliah mingguan, UTS, dan UAS dapat dilihat langsung pada akun SIAKAD masing-masing mahasiswa. Perubahan jadwal insidental akan diinformasikan melalui Pengumuman jurusan atau dosen pengampu.',
    ),
    (
      keywords: ['cuti', 'cuti akademik', 'berhenti sementara'],
      answer: 'Pengajuan cuti akademik diajukan maksimal sebelum batas masa registrasi berakhir dengan persetujuan Ketua Program Studi dan Bagian Akademik. Mahasiswa cuti tetap wajib melakukan daftar ulang administrasi sesuai ketentuan.',
    ),
    (
      keywords: ['skkm', 'poin kegiatan', 'organisasi', 'sertifikat'],
      answer: 'Sertifikat kegiatan kemahasiswaan dapat diunggah ke sistem SKKM/Kemahasiswaan untuk divalidasi sebelum pendaftaran sidang akhir. Pastikan kategori dan tingkat kegiatan sesuai buku pedoman.',
    ),
    (
      keywords: ['wifi', 'internet kampus', 'siakad', 'akun', 'lupa password'],
      answer: 'Kendala akses akun SIAKAD, email kampus, atau Wi-Fi kampus dapat dilaporkan ke Helpdesk UPT TIK dengan menunjukkan KTM aktif. Jangan pernah membagikan kata sandi akun kampus Anda kepada siapa pun.',
    ),
  ];

  /// Mencari jawaban lokal berdasarkan pencocokan kata kunci pertanyaan.
  String? findFallbackAnswer(String question) {
    final lower = question.toLowerCase();
    for (final entry in _faqEntries) {
      for (final keyword in entry.keywords) {
        if (lower.contains(keyword)) {
          return entry.answer;
        }
      }
    }
    return null;
  }
}

final campusLocalFallbackProvider = Provider<CampusLocalFallback>((ref) {
  return const CampusLocalFallback();
});
