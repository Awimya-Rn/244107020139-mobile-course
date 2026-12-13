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

### 1. Optimasi mana yang dampaknya terbesar dan mengapa?
Berdasarkan hasil profiling DevTools dan pengujian memori, ada dua optimasi dengan dampak paling nyata pada aspek yang berbeda:
- **Pada fase UI `Build`**: pemecahan widget menjadi class kecil ber-`const` constructor dan penggunaan `ref.watch(provider.select(...))` (di `NotesPage`, `NoteDetailPage`, dan `ChatScreen`) memangkas waktu `Build` pada sampel frame dari **`0.9 ms` menjadi `0.1 ms` (`-88,9%`)**. Hal ini terjadi karena perubahan state kecil (mengetik pencarian atau chunk streaming AI) tidak lagi memaksa seluruh `Scaffold` ikut rebuild.
- **Pada fase `Raster` dan memori**: pembatasan ukuran decode gambar (`cacheWidth`/`cacheHeight` sesuai ukuran tampil × `devicePixelRatio`) di `AppCachedNetworkImage` serta penggantian `SingleChildScrollView` + `Column` menjadi `ListView.builder` dengan pagination menurunkan waktu `Raster` sampel frame dari **`23.9 ms` ke `19.7 ms` (`-17,6%`)**, mengurangi slow frame dari `354` ke `343`, dan menurunkan `Heap Alloc` idle sekitar **`6,3%`** (`46.923 KB` → `43.992 KB`). Ini berdampak besar karena sebelumnya gambar `1200x800` didekode penuh berulang kali dan seluruh item list langsung di-mount sekaligus.

### 2. Bagaimana memverifikasi optimasi benar-benar bekerja?
Optimasi diverifikasi dengan membandingkan data **before vs after** pada skenario dan lingkungan yang sama, bukan hanya mengandalkan perasaan lancar:
- **Profiling mode `--profile` di Flutter DevTools**: merekam skenario identik (buka daftar, scroll cepat, buka-tutup detail, pull-to-refresh) lalu membandingkan metrik `Build`, `Layout`, `Paint`, `Raster`, jumlah *jank/slow frames*, dan FPS.
- **Memory profiling dan lifecycle test**: memantau `Heap Alloc` lewat `adb shell dumpsys meminfo` saat idle dan setelah 5× buka-tutup halaman detail (hasilnya stabil: `43.992 KB` → `44.049 KB`, selisih hanya `+57 KB`), serta memverifikasi disposal provider `.autoDispose` secara otomatis lewat `test/provider_disposal_test.dart` (`ProviderObserver.didDisposeProvider`).
- **Pengujian fungsional & evaluasi jujur**: memastikan `flutter analyze` dan `flutter test` (22/22 test) tetap lulus tanpa mengubah perilaku fitur, serta berani mencatat jika ada metrik yang tidak membaik (misalnya `Paint` sempat naik `0.6 ms` → `1.4 ms` karena `RepaintBoundary` per baris, sehingga `RepaintBoundary` berlebih tersebut kemudian dilepas).

### 3. Trade-off apa yang dihadapi?
Setiap optimasi membawa kompromi yang perlu diseimbangkan:
- **Kompleksitas kode vs performa rebuild & arsitektur**: memecah widget kecil, menambah `.select(...)`, pagination bertahap (`_page`, `_limit`, `isLoadingMore`, `loadMoreError`, `hasMore`), serta cache *Stale-While-Revalidate* berbasis `Stream` + SQLite membuat kode lebih modular tetapi menambah jumlah file/class dan state yang harus dikelola serta diuji.
- **Overhead layer `RepaintBoundary`**: memasang `RepaintBoundary` di setiap item daftar justru menaikkan biaya fase `Paint` (`0.6 ms` → `1.4 ms`) karena ekstra komposisi layer saat seluruh daftar bergerak bersamaan. Karena itu, penggunaannya dibatasi hanya pada elemen animasi independen atau hero image.
- **Ruang penyimpanan & kesegaran data**: caching gambar (LRU + disk temp) dan data pengumuman (SQLite) menghemat request jaringan dan mendukung offline fallback, namun membutuhkan ruang penyimpanan tambahan serta strategi agar data stale segera diperbarui dari server.
- **Keterbatasan lingkungan ukur**: pengujian pada emulator `x64 android` membuat angka GPU/`Raster` dipengaruhi emulasi grafis host sehingga tidak sepenuhnya mewakili perangkat fisik ARM64.

### 4. Kapan optimasi prematur sebaiknya dihindari?
Optimasi prematur sebaiknya dihindari ketika:
- **Belum ada bukti bottleneck dari pengukuran/profiling**: misalnya saat fitur masih dalam tahap prototipe atau jumlah data masih sangat kecil, waktu `Build` masih jauh di bawah budget `16.67 ms`, dan tidak ada keluhan jank atau kebocoran memori.
- **Mengorbankan keterbacaan dan kecepatan iterasi tanpa dampak nyata**: menambah abstraksi rumit, layer caching kompleks, atau `RepaintBoundary` di semua tempat berdasarkan tebakan saja justru memperbanyak bug dan memperlambat pemeliharaan (seperti terbukti saat `RepaintBoundary` per baris malah menaikkan fase `Paint`).

Prinsip yang tepat adalah: bangun fitur yang benar, bersih, dan mudah diuji terlebih dahulu (dengan praktik dasar yang memang wajar seperti `ListView.builder` dan `dispose()` controller), lalu **ukur dulu** dengan DevTools sebelum melakukan optimasi spesifik pada titik yang benar-benar terbukti menjadi bottleneck.
