# Campus Assistant & Clean Notes — Minggu 11: Optimasi Performa

Proyek ini merupakan hasil pengerjaan codelab **Minggu 11 (Optimasi Performa)** di atas arsitektur *feature-first Clean Architecture* + **Riverpod v3** dari proyek Minggu 7–10. Seluruh optimasi didasarkan pada temuan profiling Flutter DevTools dan pengukuran memori aktual, tanpa mengubah perilaku fungsional aplikasi.

## Dokumentasi Profiling
- Temuan masalah performa (bukti vs dugaan): [docs/performance-findings.md](docs/performance-findings.md)
- Laporan lengkap baseline, optimasi, memory profiling, & evaluasi jujur: [docs/performance-report.md](docs/performance-report.md)
- Bukti screenshot DevTools: `screenshots/before-profile.png` dan `screenshots/after-profile.png`

---

## Ringkasan Optimasi yang Diterapkan

1. **Optimasi Rebuild Widget (`lib/features/notes/` & `lib/features/chat_screen.dart`)**:
   - Memecah helper method menjadi class widget kecil ber-`const` constructor (`_NotesSearchBar`, `_NotesResultView`, `NoteListItem`, `_QuotaChip`, `_ChatStreamingBar`, `_ChatMessageList`, `_ChatInputBar`).
   - Mempersempit cakupan rebuild memakai `ref.watch(provider.select(...))`.
   - Memasang `RepaintBoundary` secara selektif hanya pada indikator animasi loading/streaming dan hero image.
2. **Lazy List, Infinite Scroll, Image Cache Sizing, & Stale-While-Revalidate (`lib/features/announcements/` & `lib/shared/widgets/app_cached_network_image.dart`)**:
   - Mengganti `SingleChildScrollView` + `Column` menjadi `ListView.builder` dengan pagination bertahap (`_page`, `_limit: 15`, state `isLoadingMore`, `loadMoreError`, `hasMore`, guard anti-request ganda, dan `ScrollController.dispose()`).
   - Membatasi ukuran decode gambar di memori (`memCacheWidth` & `memCacheHeight`) sesuai ukuran tampil dikali `devicePixelRatio` dengan cache memori LRU + disk temp menggunakan paket yang sudah ada di proyek (`dio` & `path`).
   - Menerapkan pola *Stale-While-Revalidate* berbasis `Stream` di `AnnouncementRepositoryImpl` dengan penyimpanan cache SQLite (`sqflite`) & in-memory: emit cache dulu, perbarui dari jaringan, dan fallback ke cache bila gagal.
3. **Manajemen Memori & Lifecycle Provider**:
   - Menggunakan `.autoDispose` pada provider detail (`announcementDetailProvider` & `noteDetailProvider`), membatalkan `StreamSubscription` dan menutup instance HTTP client (`Dio` / `http.Client`) pada `ref.onDispose`, serta memverifikasinya lewat `test/provider_disposal_test.dart`.

---

## Cara Menjalankan

Pastikan berada di direktori `11-week-11-performance-optimization`:

```bash
cd 11-week-11-performance-optimization
flutter pub get
flutter analyze
flutter test
```

Menjalankan aplikasi dalam mode **profile** (disarankan pada perangkat fisik untuk pengukuran performa akurat):

```bash
flutter run --profile
```

---

## Hasil Asli `flutter analyze` dan `flutter test`

### 1. Hasil Asli `dart format` & `flutter analyze`
```text
$ dart format --set-exit-if-changed lib test
Formatted 40 files (0 changed) in 0.32 seconds.

$ flutter analyze --no-pub
Analyzing 11-week-11-performance-optimization...
No issues found! (ran in 6.7s)
```

### 2. Hasil Asli `flutter test`
Seluruh **22 pengujian** (`ai_service_test.dart`, `pagination_and_cache_test.dart`, `provider_disposal_test.dart`, dan `widget_test.dart`) lulus bersih:

```text
$ flutter test --no-pub
00:00 +0: loading .../11-week-11-performance-optimization/test/ai_service_test.dart
00:00 +1: ... AiService unit tests mengirim header x-goog-api-key, system instruction, dan mem-parse stream SSE
00:00 +2: ... AiService unit tests menolak panggilan ketika API key kosong tanpa memanggil HTTP
00:00 +3: ... AiService unit tests memetakan status HTTP 429 menjadi rateLimited yang ramah
00:00 +4: ... AiService unit tests memetakan status HTTP 500 menjadi serverError yang ramah
00:00 +5: ... AiService unit tests menangani TimeoutException, SocketException, dan respons kosong
00:00 +6: ... SensitiveDataFilter, Cache, & DailyQuota unit tests menyamarkan NIK 16 digit, nomor telepon, dan alamat email
00:00 +7: ... SensitiveDataFilter, Cache, & DailyQuota unit tests menolak pesan yang melebihi batas panjang karakter
00:00 +8: ... SensitiveDataFilter, Cache, & DailyQuota unit tests AiResponseCache menyimpan dan menormalisasi pertanyaan serupa
00:00 +9: ... SensitiveDataFilter, Cache, & DailyQuota unit tests DailyQuotaTracker membatasi kuota harian dan reset di hari baru
00:00 +10: ... Stale-While-Revalidate Cache Repository Tests mengirim data cache lokal terlebih dahulu lalu memperbarui dengan data baru dari server
00:00 +11: ... Stale-While-Revalidate Cache Repository Tests fallback ke data cache lokal ketika request jaringan gagal
00:00 +12: ... Stale-While-Revalidate Cache Repository Tests mengirim failure ketika cache kosong dan jaringan gagal
00:00 +13: ... Stale-While-Revalidate Cache Repository Tests fetchAnnouncementById membaca dari cache tanpa memukul endpoint jaringan lagi
00:00 +14: ... Pagination & Infinite Scroll Notifier Tests memuat halaman bertahap, mencegah request ganda saat loading, dan berhenti ketika hasMore false
00:00 +15: ... announcementDetailProvider (autoDispose) melepaskan state saat listener halaman detail ditutup 5x
00:00 +16: ... Pagination & Infinite Scroll Notifier Tests menyimpan loadMoreError saat halaman berikutnya gagal dan dapat di-retry hingga sukses
00:00 +17: ... noteDetailProvider (autoDispose) dilepas kembali setelah listener detail ditutup 5x
00:01 +18: ... tombol kirim nonaktif saat kosong/streaming dan menampilkan jawaban bertahap
00:03 +19: ... dialog pengaturan API key menyembunyikan teks dan menyimpan ke storage
00:03 +20: ... filter data sensitif menyamarkan NIK dan email serta memberi tahu user
00:04 +21: ... error 429/500 memunculkan dialog Layanan AI Sibuk, fallback lokal, dan Coba lagi
00:04 +22: All tests passed!
```

---

## Pertanyaan Refleksi

> *(Silakan isi jawaban refleksi pribadi Anda pada keempat pertanyaan di bawah ini)*

### 1. Optimasi mana yang dampaknya terbesar dan mengapa?
[Tulis jawaban Anda di sini]

### 2. Bagaimana memverifikasi optimasi benar-benar bekerja?
[Tulis jawaban Anda di sini]

### 3. Trade-off apa yang dihadapi?
[Tulis jawaban Anda di sini]

### 4. Kapan optimasi prematur sebaiknya dihindari?
[Tulis jawaban Anda di sini]
