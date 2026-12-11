# Temuan Profiling Performa (Performance Findings) — Minggu 11

Dokumen ini merangkum hasil pencocokan bukti rekaman baseline Flutter DevTools (`screenshots/before-profile.png`) dengan kode sumber aplikasi pada `11-week-11-performance-optimization/lib/`.

## Ringkasan Bukti Baseline (`screenshots/before-profile.png`)
- **Lingkungan / Target**: Android (`x64 (64 bit) android`, Engine: **Impeller**), target **60 FPS** (budget `16.67 ms/frame`).
- **Rata-rata FPS**: **41 FPS (average)**.
- **Total Jank Count**: **354 slow frames** (badge merah pada tab `Performance 354`; pada jendela rekaman frame `#623`–`#680` tampak 32 batang merah *Jank (slow frame)* dengan puncak > `27 ms`).
- **Detail Frame Sampel (Flutter frame `#645`)**:
  - Diagnosis DevTools: **`Raster Jank Detected`**
  - **UI phases**: `Build - 0.9 ms`, `Layout - 0.5 ms`, `Paint - 0.6 ms` (Total UI = `2.0 ms`).
  - **Raster phase**: **`Raster - 23.9 ms`** (melewati batas `16.67 ms` untuk 60 FPS).
  - **Widget Rebuild Stats**: Opsi *Count widget builds* belum diaktifkan saat rekaman baseline (`Rebuild information not available for this frame`), sehingga temuan terkait frekuensi rebuild widget ditandai secara jujur sebagai **DUGAAN** dari analisis kode statis hingga diverifikasi.

---

## Daftar Temuan Masalah Performa

### Temuan 1 — Gambar Jaringan Resolusi Besar (`1200x800`) Didekode Penuh Tanpa Batas Memori & Disk Cache
- **Status**: **TERBUKTI**
- **Prioritas**: **Tinggi (P1)**
- **Gejala**: Saat membuka dan melakukan *scroll* cepat pada daftar Pengumuman serta membuka halaman Detail Pengumuman, laju frame turun ke rata-rata **41 FPS** dengan lonjakan waktu rasterisasi per frame melewati `23–27+ ms`.
- **Bukti**:
  - DevTools `screenshots/before-profile.png` pada frame `#645` menunjukkan **`Raster Jank Detected`** dengan **`Raster - 23.9 ms`** sementara UI thread hanya `2.0 ms` (`Build 0.9 ms`, `Layout 0.5 ms`, `Paint 0.6 ms`).
  - Pada kode sumber, setiap pengumuman memuat gambar `1200x800` piksel tetapi ditampilkan dalam thumbnail `56x56` dp tanpa `cacheWidth`/`cacheHeight` (atau `memCacheWidth`/`memCacheHeight`) dan tanpa caching disk, memaksa GPU/Impeller mendekode dan mengunggah tekstur ukuran penuh berulang kali.
- **Lokasi File**:
  - `lib/features/announcements/data/models/announcement_model.dart` (baris 19–25: URL gambar `1200/800`)
  - `lib/features/announcements/presentation/pages/announcements_page.dart` (baris 39–45: `Image.network` `56x56` tanpa batas ukuran decode cache)
  - `lib/features/announcements/presentation/pages/announcement_detail_page.dart` (baris 31–36: `Image.network` tinggi `200` tanpa batas ukuran decode cache)
- **Rencana Perbaikan**:
  - Membatasi dimensi decode gambar di memori sesuai ukuran tampil dikalikan `devicePixelRatio` (`cacheWidth` / `cacheHeight`, atau `CachedNetworkImage` dengan `memCacheWidth`/`memCacheHeight` bila paket tersedia/digunakan, atau memanfaatkan cache yang kompatibel dengan paket proyek) serta membungkus thumbnail dengan `RepaintBoundary` bila relevan.

---

### Temuan 2 — Daftar Panjang Dirender Sekaligus Tanpa Lazy Builder (`SingleChildScrollView` + `Column`) dan Tanpa Pagination
- **Status**: **TERBUKTI**
- **Prioritas**: **Tinggi (P1)**
- **Gejala**: Pembukaan awal daftar Pengumuman dan *scroll* cepat memicu deretan frame merah beruntun (> `27 ms`) dan mengakumulasi total **354 jank frames**.
- **Bukti**:
  - Pada `screenshots/before-profile.png`, deretan batang merah *Jank (slow frame)* muncul rapat sepanjang rentang frame `#623`–`#680` selama interaksi daftar.
  - Pada `announcements_page.dart`, seluruh daftar (100 item dari `/posts`) dibangun sekaligus di dalam `SingleChildScrollView` + `Column(children: [for (final item in items) ...])`, sehingga 100 `ListTile` + 100 `Image.network` langsung di-mount dan meminta decode gambar bersamaan tanpa *viewport virtualization*.
- **Lokasi File**:
  - `lib/features/announcements/presentation/pages/announcements_page.dart` (baris 33–66: `SingleChildScrollView` + `Column`)
  - `lib/features/announcements/data/repositories/announcement_repository_impl.dart` (baris 14–19: mengambil seluruh `/posts` sekaligus tanpa parameter halaman `_page` dan `_limit`)
- **Rencana Perbaikan**:
  - Mengganti `SingleChildScrollView` + `Column` dengan `ListView.builder` agar hanya item yang tampak di layar yang dibangun.
  - Menambahkan mekanisme *infinite scroll* / pagination bertahap (`_page`, `_limit`, state `isLoadingMore`, `loadMoreError`, `hasMore`, penjaga anti-request ganda, serta `ScrollController.dispose()`).

---

### Temuan 3 — Request API Berulang Tanpa Cache *Stale-While-Revalidate*
- **Status**: **TERBUKTI (Perilaku Kode) / DUGAAN (Kontribusi Latensi UI karena Tab Network Belum Direkam)**
- **Prioritas**: **Sedang (P2)**
- **Gejala**: Setiap kali pengguna membuka ulang halaman Pengumuman, melakukan *pull-to-refresh*, atau membuka Detail Pengumuman, aplikasi selalu melakukan request HTTP baru dari nol tanpa menampilkan data lokal terlebih dahulu dan langsung gagal menampilkan isi jika jaringan terputus.
- **Bukti**:
  - Inspeksi kode memastikan `AnnouncementRepositoryImpl.fetchAnnouncements()` dan `fetchAnnouncementById()` langsung memanggil `_client.get(...)` tanpa lapisan penyimpanan lokal, serta `buildHttpClient()` dipanggil membuat instance tanpa penyimpanan cache respons.
  - Dampak waktu tunggu jaringan belum tampak terpisah di `before-profile.png` karena screenshot hanya menampilkan tab `Performance` (bukan tab `Network`), sehingga besaran latensinya ditandai sebagai **dugaan**.
- **Lokasi File**:
  - `lib/features/announcements/data/repositories/announcement_repository_impl.dart` (baris 12–72)
  - `lib/features/announcements/domain/repositories/announcement_repository.dart` (baris 4–10)
  - `lib/features/announcements/presentation/providers/announcements_providers.dart` (baris 9–29)
- **Rencana Perbaikan**:
  - Menerapkan pola *stale-while-revalidate* memakai `Stream` pada repository (memanfaatkan paket `sqflite` yang sudah ada di `pubspec.yaml`): kirim data cache lokal lebih dulu bila tersedia, lanjutkan mengambil data segar dari jaringan untuk memperbarui cache & stream, serta *fallback* ke data cache jika jaringan gagal.

---

### Temuan 4 — Cakupan Rebuild Widget Terlalu Lebar & Kurangnya `const` Widget Kecil / `.select(...)`
- **Status**: **DUGAAN** *(karena `Count widget builds` belum aktif pada `before-profile.png`, sedangkan UI Build di frame `#645` tercatat `0.9 ms`)*
- **Prioritas**: **Sedang (P2)**
- **Gejala**: Perubahan state kecil (seperti mengetik 1 huruf di pencarian Catatan, mengetik di kolom input Chat AI, atau masuknya 1 chunk streaming SSE) berpotensi memicu rebuild seluruh `Scaffold` halaman beserta `AppBar` dan subtree yang tidak berubah.
- **Bukti (Inspeksi Kode Statis)**:
  1. `lib/features/notes/presentation/pages/notes_page.dart` (baris 26–92): menggunakan helper method `_buildSearchField()` dan `_buildResultView()` di dalam `_NotesPageState`. Karena `_buildResultView()` memanggil `ref.watch(searchQueryProvider)` dan `ref.watch(filteredNotesProvider)` dalam konteks `NotesPage`, setiap ketikan huruf me-rebuild seluruh `Scaffold`, `AppBar`, `TextField`, dan `FloatingActionButton`.
  2. `lib/features/chat_screen.dart` (baris 25–30 & 129): `_onInputChanged` memanggil `setState` pada seluruh `ChatScreen`, dan `final chatState = ref.watch(chatProvider);` di baris 129 mem-watch keseluruhan `ChatState` sehingga setiap chunk token streaming me-rebuild `AppBar` (chip kuota), `TextField` input, dan seluruh daftar pesan sekaligus.
  3. `lib/features/notes/presentation/pages/note_detail_page.dart` (baris 15): `ref.watch(notesProvider)` memantau seluruh daftar catatan, bukan memilih satu item spesifik dengan `notesProvider.select(...)`.
  4. `lib/features/announcements/presentation/pages/announcements_page.dart` (baris 35–63): item pengumuman ditulis inline tanpa diekstrak menjadi class widget kecil ber-`const` constructor dan tanpa `RepaintBoundary` pada area thumbnail/item.
- **Lokasi File**:
  - `lib/features/notes/presentation/pages/notes_page.dart`
  - `lib/features/notes/presentation/pages/note_detail_page.dart`
  - `lib/features/announcements/presentation/pages/announcements_page.dart`
  - `lib/features/chat_screen.dart`
- **Rencana Perbaikan**:
  - Memecah helper method menjadi class widget kecil terpisah dengan `const` constructor.
  - Memakai `ref.watch(provider.select(...))` agar widget hanya rebuild saat slice state yang dibutuhkan benar-benar berubah.
  - Menambahkan `RepaintBoundary` secara terukur pada item/area yang sering mengalami repaint (mis. thumbnail/tile pada scroll atau indikator streaming).

---

### Temuan 5 — Potensi Retensi Memori pada Provider Detail Tanpa `autoDispose` & Pemeriksaan Controller
- **Status**: **DUGAAN** *(akan dibuktikan melalui Heap Snapshot pada Prompt 6: Memory Profiling)*
- **Prioritas**: **Rendah–Sedang (P3)**
- **Gejala**: Membuka halaman detail pengumuman berkali-kali untuk ID berbeda menahan hasil `FutureProvider.family` dan cache gambar besar di memori sepanjang sesi aplikasi.
- **Bukti (Inspeksi Kode Statis)**:
  - `TextEditingController` di `NotesPage`, `_AddNoteDialog`, `ChatScreen`, `_ApiKeySettingsDialog`, serta `ScrollController` di `ChatScreen` **sudah** di-`dispose()` dengan benar.
  - Namun `announcementDetailProvider` pada `lib/features/announcements/presentation/providers/announcements_providers.dart` (baris 23–29) dideklarasikan sebagai `FutureProvider.family<Announcement, int>` **tanpa `.autoDispose`**, sehingga setiap ID detail yang dibuka tetap tersimpan di memori provider container.
  - Selain itu, saat menambahkan `ScrollController` baru untuk *infinite scroll* dan `Stream` untuk *stale-while-revalidate* di Prompt 4 nanti, wajib dipastikan controller dan `StreamController` / subscription ditutup dengan bersih agar tidak menimbulkan *memory leak* pada pengujian buka-tutup detail 5x di Prompt 6.
- **Lokasi File**:
  - `lib/features/announcements/presentation/providers/announcements_providers.dart` (baris 23–29)
- **Rencana Perbaikan**:
  - Memverifikasi lewat perbandingan 2 *Heap Snapshot* di tab `Memory` pada Prompt 6 (buka detail & kembali 5x), lalu memperbaiki hanya sumber retensi/kebocoran yang benar-benar terbukti bermasalah.
