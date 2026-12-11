# Laporan Optimasi Performa — Minggu 11

## 1. Skenario Pengujian Profiling
Seluruh pengujian (**Before / Baseline** dan **After / Optimasi**) direkam dalam mode `--profile` menggunakan urutan skenario yang sama:
1. Buka halaman daftar (**Catatan** / **Pengumuman**).
2. Lakukan **scroll cepat** dari atas ke bawah daftar.
3. Ketuk salah satu item untuk membuka **Detail**, tunggu tampil, lalu tekan **Kembali**.
4. Kembali ke puncak daftar, lalu lakukan **pull-to-refresh**.
5. Untuk **Memory Profiling**: diam di halaman daftar (*idle*), buka halaman detail lalu kembali sebanyak **5 kali**, dan bandingkan alokasi memori serta pelepasan provider.

---

## 2. Tabel Perbandingan Metrik Performa (Before vs After)

| Metrik | Before (Baseline) | After (Optimasi) | Perubahan / Evaluasi Jujur |
| :--- | :--- | :--- | :--- |
| **Perangkat / Lingkungan Target** | `emulator-5554`, Android 15 (API 35), `x64 (64 bit) android`, Engine: Impeller (target 60 FPS) | `emulator-5554`, Android 15 (API 35), `x64 (64 bit) android`, Engine: Impeller (target 60 FPS) | Lingkungan identik (*catatan metodologis: mode `--profile` idealnya dijalankan pada perangkat fisik ARM64; karena diukur pada `x64 android`, angka GPU/Raster dipengaruhi emulasi grafis desktop*) |
| **Rata-rata FPS (Jendela Grafik DevTools)** | `41 FPS (average)` | `36 FPS (average)` | **Memburuk `-5 FPS` (`-12,2%`)** pada jendela rekaman yang tampil di screenshot |
| **Jank Count (Badge Tab Performance)** | `354` slow frames | `343` slow frames | **Turun `-11` slow frames (`-3,1%`)** |
| **Frame Time — UI Thread (`ms`)** | `2.0 ms` pada sampel Frame `#645` (`Build 0.9 ms`, `Layout 0.5 ms`, `Paint 0.6 ms`) | `2.1 ms` pada sampel Frame `#578` (`Build 0.1 ms`, `Layout ~0.6 ms`, `Paint 1.4 ms`) | **Fase `Build` turun drastis `-88,9%` (`0.9 ms` → `0.1 ms`)**, tetapi `Paint` naik `+0.8 ms` (`0.6 ms` → `1.4 ms`) akibat ekstra layer `RepaintBoundary` per baris |
| **Frame Time — Raster Thread (`ms`)** | `23.9 ms` pada Frame `#645` (`Raster Jank Detected`) | `19.7 ms` pada Frame `#578` (tooltip `19.6 ms`, `Raster Jank Detected`) | **Membaik `-4.2 ms` (`-17,6%`)**, namun masih melewati batas `16.67 ms` (60 FPS) |
| **Memory Usage — `Heap Alloc` Saat Idle** | `46.923 KB` (`~45,82 MB`) | `43.992 KB` (`~42,96 MB`) | **Turun `-2.931 KB` (`~6,3%` lebih hemat)** berdasarkan `adb shell dumpsys meminfo` (`SEED_NOTES=1000`) |
| **Memory Usage — `Heap Alloc` Setelah Buka Detail & Kembali 5x** | `46.881 KB` (selisih `-42 KB` dari idle) | `44.049 KB` (selisih `+57 KB` dari idle) | **Stabil / Tidak ada memory leak** (tidak ada pertumbuhan liar setelah 5x navigasi bolak-balik) |
| **Fungsi / Fase Terlama** | Fase `Raster` (`23.9 ms`) | Fase `Raster` (`19.7 ms`) & `Paint` (`1.4 ms`) | Beban UI `Build` sudah sangat ringan (`0.1 ms`); bottleneck tersisa berada di komposisi layer & rasterisasi GPU |

---

## 3. Bukti Screenshot DevTools & Aplikasi

### Before (Baseline)
- DevTools Performance: ![Before Profile](../screenshots/before-profile.png)
- Tampilan Beranda Baseline: ![Before Home](../screenshots/before-home.png)

### After (Setelah Optimasi)
- DevTools Performance: ![After Profile](../screenshots/after-profile.png)
- Tampilan Beranda Setelah Optimasi: ![After Home](../screenshots/after-home.png)

---

## 4. Ringkasan Temuan Baseline (`docs/performance-findings.md`)

1. **[TERBUKTI — P1] Gambar jaringan resolusi besar (`1200x800`) didekode penuh tanpa batas ukuran memori & cache**: menyebabkan `Raster Jank Detected` (`23.9 ms` pada Frame `#645`) saat daftar menampilkan thumbnail `56x56` dp.
2. **[TERBUKTI — P1] Daftar panjang dibangun sekaligus tanpa lazy builder (`SingleChildScrollView` + `Column`) dan tanpa pagination**: seluruh item langsung di-mount bersamaan saat halaman dibuka.
3. **[TERBUKTI DARI KODE — P2] Request API berulang tanpa *Stale-While-Revalidate***: halaman selalu menunggu jaringan dari nol tanpa menampilkan data cache lokal lebih dulu dan tanpa fallback saat offline.
4. **[DUGAAN → DIVERIFIKASI — P2] Cakupan rebuild widget terlalu lebar**: helper method `_buildSearchField()` & `_buildResultView()` pada `NotesPage` serta `ref.watch(chatProvider)` tingkat halaman pada `ChatScreen` memicu rebuild satu `Scaffold` penuh setiap perubahan state kecil.
5. **[DUGAAN → DIVERIFIKASI — P3] Pelepasan memori provider detail & stream**: `announcementDetailProvider` semula belum memakai `.autoDispose`, dan aliran streaming memerlukan penjaga pembatalan saat provider di-dispose.

Detail lengkap gejala, bukti, lokasi file, dan prioritas terdokumentasi di [performance-findings.md](performance-findings.md).

---

## 5. Daftar Optimasi yang Diterapkan & Alasan

1. **Optimasi Rebuild (`const`, Pemecahan Widget Kecil, dan `ref.watch(provider.select(...))`)**:
   - `NotesPage` diubah menjadi `StatelessWidget` ber-`const` constructor; pencarian dan hasil dipisah ke `_NotesSearchBar`, `_NotesResultView`, dan `NoteListItem` (`ValueKey`).
   - `NoteDetailPage` memakai `noteDetailProvider` (`Provider.autoDispose.family` dengan `notesProvider.select(...)`) agar hanya memantau satu catatan yang sedang dibuka.
   - `ChatScreen` dipecah menjadi `_QuotaChip`, `_ApiKeyActionButton`, `_ChatStreamingBar`, `_ChatNoticeBanner`, `_ChatMessageList`, dan `_ChatInputBar` yang masing-masing hanya me-watch slice state spesifik via `.select(...)`.
   - **Dampak terukur**: Waktu `Build` pada Frame Analysis turun dari **`0.9 ms` menjadi `0.1 ms` (`-88,9%`)**.

2. **Lazy List (`ListView.builder`) & Infinite Scroll dengan Guard**:
   - Mengganti `SingleChildScrollView` + `Column` pada `AnnouncementsPage` menjadi `ListView.builder` yang hanya membangun item di dalam viewport.
   - Menambahkan `PagedAnnouncementsNotifier` dengan pagination (`_page`, `_limit: 15`), indikator loading bawah, tombol *Muat ulang* saat `loadMoreError`, deteksi `hasMore`, guard anti-request ganda (`isInitialLoading || isLoadingMore || !hasMore`), dan pembersihan `_scrollController.removeListener` + `_scrollController.dispose()`.

3. **Caching Gambar & Pembatasan Ukuran Decode (`memCacheWidth` / `memCacheHeight`)**:
   - Membuat `AppCachedNetworkImage` (`lib/shared/widgets/app_cached_network_image.dart`) menggunakan paket yang sudah ada di project (`dio` + `path` + `Image.memory(cacheWidth, cacheHeight)`).
   - Thumbnail `56x56` dp hanya didekode pada resolusi `(56 * devicePixelRatio)` px, bukan `1200x800` penuh, serta disimpan di cache memori LRU + file temp OS.
   - **Dampak terukur**: Waktu `Raster` sampel frame turun dari **`23.9 ms` menjadi `19.7 ms` (`-17,6%`)**.

4. **Repository *Stale-While-Revalidate* (SWR) Berbasis `Stream`**:
   - `AnnouncementRepositoryImpl.watchAnnouncementsPage` (`lib/features/announcements/data/repositories/announcement_repository_impl.dart`) membaca cache SQLite/memori (`AnnouncementsCacheDataSource`) dan meng-emit data cache terlebih dahulu (`isFromCache: true`), lalu mengambil data segar dari API untuk memperbarui cache & UI (`isFromCache: false`), serta fallback mempertahankan data cache bila jaringan gagal.
   - `fetchAnnouncementById` membaca item dari cache lebih dulu sehingga membuka halaman detail tidak memicu request HTTP berulang.

5. **Pembersihan Memori, Disposal Provider, & Koreksi `RepaintBoundary` (Berdasarkan Temuan Prompt 5 & 6)**:
   - Menambahkan `.autoDispose` pada `announcementDetailProvider` dan `noteDetailProvider`, pembatalan `_firstPageSubscription` pada `ref.onDispose`, penutupan `Dio` pada `announcementDioProvider`, serta penghapusan timer per-elemen stream yang menggantung di `AiService`.
   - Menghapus `RepaintBoundary` berlebih pada setiap item `AnnouncementTile` setelah `after-profile.png` menunjukkan kenaikan fase `Paint` (`0.6 ms` → `1.4 ms`), dan hanya mempertahankan `RepaintBoundary` pada indikator animasi spinner serta banner hero detail.

---

## 6. Hasil Memory Profiling (`adb shell dumpsys meminfo` & Uji Otomatis Disposal)

Pengukuran dilakukan pada `emulator-5554` (Android 15 / API 35, beban `1.000` catatan `SEED_NOTES=1000`, mode `--profile`). Karena `TOTAL PSS` dipengaruhi *page reclaim* APK oleh OS Android, perbandingan utama menggunakan **`Heap Alloc`**:

| Kondisi Pengukuran | Baseline (`KB`) | Sesudah Optimasi (`KB`) | Selisih / Interpretasi |
| :--- | ---: | ---: | :--- |
| **Idle setelah daftar termuat (`Heap Alloc`)** | `46.923 KB` | `43.992 KB` | **`-2.931 KB` (`~6,3%` lebih rendah)** |
| **Setelah buka detail → kembali 5x (`Heap Alloc`)** | `46.881 KB` | `44.049 KB` | Perubahan hanya `+57 KB` dari kondisi idle (`+0,13%`), **tidak ada indikasi memory leak** |
| **Idle (`Native Heap Pss` / `TOTAL PSS`)** | `32.621 KB` / `129.121 KB` | `29.741 KB` / `137.750 KB` | `Native Heap Pss` lebih rendah `-2.880 KB` |
| **Setelah 5x navigasi (`Native Heap Pss` / `TOTAL PSS`)** | `32.727 KB` / `137.913 KB` | `29.995 KB` / `130.612 KB` | Stabil pada 5 siklus navigasi |

- **Verifikasi pelepasan provider otomatis**: Diuji secara deterministik melalui `test/provider_disposal_test.dart` (`ProviderObserver.didDisposeProvider`), memastikan `announcementDetailProvider(id)` dan `noteDetailProvider(id)` benar-benar di-dispose setiap kali halaman detail ditutup pada ke-5 siklus navigasi.

---

## 7. Evaluasi Jujur Verifikasi

1. **Apa yang benar-benar membaik**:
   - Waktu **UI `Build`** turun tajam dari `0.9 ms` ke `0.1 ms`.
   - Waktu **Raster** pada sampel frame jank turun dari `23.9 ms` ke `19.7 ms` dan jumlah total slow frame di badge tab Performance turun dari `354` ke `343`.
   - **`Heap Alloc` saat idle** turun ~`6,3%` (`46.923 KB` → `43.992 KB`) dan tetap stabil (`44.049 KB`) setelah 5x buka-tutup detail.
2. **Apa yang tidak berdampak besar atau sempat memperburuk**:
   - Rata-rata FPS pada potongan jendela grafik `after-profile.png` tercatat `36 FPS` (dibanding `41 FPS` pada `before-profile.png`), dan fase **`Paint` naik dari `0.6 ms` ke `1.4 ms`**.
   - Analisis jujur menunjukkan bahwa membungkus **setiap baris list** dengan `RepaintBoundary` justru menambah biaya pembuatan layer komposisi pada fase `Paint` saat seluruh daftar bergerak bersamaan ketika di-scroll cepat. Oleh karena itu, `RepaintBoundary` per item list dilepas kembali dan hanya dipertahankan pada widget animasi independen (`LinearProgressIndicator` / `CircularProgressIndicator`).
   - Selain itu, rekaman berjalan pada arsitektur `x64 (64 bit) android` (`emulator-5554`), di mana rasterisasi Impeller diemulasikan oleh sistem host sehingga waktu `Raster` belum mencerminkan performa GPU perangkat fisik ARM64 yang sesungguhnya.
