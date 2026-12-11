# Campus Assistant & Clean Notes — Minggu 12: Testing & Quality Assurance

Proyek ini merupakan hasil pengerjaan codelab **Minggu 12 (Testing & QA)** di atas proyek Minggu 11 (*feature-first Clean Architecture* + **Riverpod v3**). Seluruh pengujian memakai *fake repository* dan *fake client* terkendali tanpa jaringan asli, tanpa `Future.delayed`, dan tidak bergantung pada urutan eksekusi.

![Ringkasan QA & Coverage Minggu 12](docs/qa-coverage-summary.png)

---

## Cara Menjalankan

Pastikan berada pada direktori `12-week-12-testing-quality-assurance/`:

```bash
cd 12-week-12-testing-quality-assurance
flutter pub get
flutter analyze
flutter test
flutter test --coverage
```

Untuk menjalankan **Integration Test** pada perangkat Android fisik atau emulator yang sedang menyala:

```bash
flutter devices
flutter test integration_test/app_test.dart -d <device_id>
```

---

## Daftar Skenario Pengujian

Rancangan lengkap tersedia di [docs/test-scenarios.md](docs/test-scenarios.md):

| ID              | Skenario                                                                                        | Jenis           | File Pengujian                                   |
| :-------------- | :---------------------------------------------------------------------------------------------- | :-------------- | :----------------------------------------------- |
| **TC-01** | Validasi judul kosong & berisi spasi/tab/newline saja (`AddNote`)                             | Unit            | `test/notes_validation_and_rules_test.dart`    |
| **TC-02** | Kasus tepi batas panjang judul: `1`, `100` (+ trim spasi), & `101` karakter (`AddNote`) | Unit            | `test/notes_validation_and_rules_test.dart`    |
| **TC-03** | Aturan filter `SearchNotes` (*case-insensitive*, spasi tepi, kosong, tidak cocok)           | Unit            | `test/notes_validation_and_rules_test.dart`    |
| **TC-04** | Isolasi `FakeNoteRepository` (sukses, kosong, error → `AsyncError`) pada `NotesNotifier` | Unit / Provider | `test/notes_repository_and_notifier_test.dart` |
| **TC-05** | Tampilan awal, *loading* (`Completer`), data kosong, & filter kosong di `NotesPage`       | Widget          | `test/notes_widget_test.dart`                  |
| **TC-06** | Pesan error `ErrorView` saat repository gagal & pemulihan lewat tombol `Coba lagi`          | Widget          | `test/notes_widget_test.dart`                  |
| **TC-07** | Penolakan input tidak valid pada dialog & penambahan catatan valid hingga tampil di daftar      | Widget          | `test/notes_widget_test.dart`                  |
| **TC-08** | Alur utama *end-to-end*: beranda kosong → validasi → tambah → cari → detail → kembali    | Integrasi       | `integration_test/app_test.dart`               |

*(Ditambah pengujian fitur AI, pagination/cache repository SWR, dan pelepasan provider `autoDispose` pada `test/ai_service_test.dart`, `test/pagination_and_cache_test.dart`, `test/provider_disposal_test.dart`, dan `test/widget_test.dart`.)*

---

## Hasil Asli Verifikasi

### 1. `flutter analyze`

```text
$ flutter analyze --no-pub
Analyzing 12-week-12-testing-quality-assurance...
No issues found! (ran in 8.8s)
```

### 2. `flutter test --coverage`

Seluruh **43 unit & widget test** lulus tanpa skip atau pelemahan assertion:

```text
$ flutter test --coverage --no-pub --reporter expanded
00:00 +0: loading .../test/ai_service_test.dart
...
00:28 +43: All tests passed!
```

### 3. `integration_test/app_test.dart` (Kendala Eksekusi di Host)

- **Status**: Tidak dapat menyelesaikan eksekusi di host kerja saat ini karena **tidak ada perangkat fisik atau emulator Android yang terhubung** (`flutter devices` hanya mendeteksi `Windows`, `Chrome`, `Edge`).
- Saat dicoba dijalankan pada target desktop Windows:

  ```text
  $ flutter test integration_test/app_test.dart -d windows --no-pub
  Building Windows application...
  windows\flutter\generated_plugin_registrant.cc(9,10): error C1083:
  Cannot open include file: 'flutter_secure_storage_windows/flutter_secure_storage_windows_plugin.h': No such file or directory
  Building Windows application... 138.8s
  ```

  *(Plugin `flutter_secure_storage` untuk Windows memerlukan komponen C++ ATL pada Visual Studio Build Tools yang belum terpasang).*
- Analisis statis file integrasi bersih (`flutter analyze --no-pub` → `No issues found!`). Untuk menjalankannya di komputer Anda dengan emulator/HP Android:

  ```bash
  flutter test integration_test/app_test.dart -d <device_id>
  ```

---

## Coverage (`coverage/lcov.info`) & Cabang yang Belum Teruji

Ringkasan dari `flutter test --coverage --no-pub`:

- **Total Line Coverage**: **`827 / 1.289` baris (`64,16%`)**

| Modul / File Utama                                                                                                  | Terukur (`LH / LF`) | Persentase |
| :------------------------------------------------------------------------------------------------------------------ | :-------------------: | :---------: |
| `lib/features/notes/domain/usecases/add_note.dart`                                                                |       `6 / 6`       | `100,00%` |
| `lib/features/notes/domain/usecases/get_notes.dart`                                                               |       `3 / 3`       | `100,00%` |
| `lib/features/notes/domain/usecases/search_notes.dart`                                                            |       `7 / 7`       | `100,00%` |
| `lib/features/notes/presentation/widgets/notes_list.dart`                                                         |      `20 / 20`      | `100,00%` |
| `lib/features/notes/presentation/providers/notes_providers.dart`                                                  |      `29 / 30`      | `96,67%` |
| `lib/features/notes/presentation/pages/notes_page.dart`                                                           |      `71 / 74`      | `95,95%` |
| `lib/shared/widgets/error_view.dart`                                                                              |      `11 / 11`      | `100,00%` |
| `lib/features/chat_screen.dart`                                                                                   |     `205 / 214`     | `95,79%` |
| `lib/ai/daily_quota.dart` & `lib/ai/sensitive_filter.dart`                                                      |      `65 / 68`      | `95,59%` |
| `lib/features/announcements/presentation/providers/announcements_providers.dart`                                  |     `79 / 105`     | `75,24%` |
| `lib/features/notes/data/` (`notes_database.dart`, `note_model.dart`, `note_repository_impl.dart`)          |      `0 / 39`      |  `0,00%`  |
| `lib/features/notes/presentation/pages/note_detail_page.dart`                                                     |      `0 / 26`      |  `0,00%`  |
| `lib/features/announcements/presentation/pages/` (`announcements_page.dart`, `announcement_detail_page.dart`) |      `5 / 129`      |  `3,88%`  |
| `lib/shared/widgets/app_cached_network_image.dart`                                                                |      `0 / 71`      |  `0,00%`  |

### Tinjauan Cabang Penting yang Belum Teruji (Tanpa Test Kosong)

1. **Lapisan SQLite nyata (`notes_database.dart`, `note_repository_impl.dart`, `announcements_cache_datasource.dart` bagian SQLite)**: membutuhkan `sqflite_common_ffi` atau platform SQLite native agar bisa diuji terisolasi di VM test.
2. **UI `NoteDetailPage`, `AnnouncementsPage`, `AnnouncementDetailPage`, & `AppCachedNetworkImage`**: `NoteDetailPage` baru tercakup oleh skenario *end-to-end* di `integration_test/app_test.dart` (yang terblokir di host karena belum ada emulator Android), sedangkan widget list/detail pengumuman & cache byte gambar belum memiliki widget test khusus.
3. **Cabang error pada `NotesNotifier.build()` dengan `retry` Riverpod v3**: pada pengujian unit `NotesNotifier`, `ProviderContainer` menonaktifkan *auto-retry* (`retry: (_, _) => null`) agar error langsung terverifikasi tanpa menunggu backoff 30+ detik.

---

## Uji Perusakan Fitur Sementara (*Mutation Verification*)

Untuk membuktikan bahwa setiap test bukan test semu yang selalu hijau, 5 perusakan fitur dilakukan satu per satu (lalu langsung dikembalikan ke kode asli):

|      #      | Perusakan Sementara yang Dilakukan                                                                | Target Test                                      | Hasil Asli                                                                                                   |
| :----------: | :------------------------------------------------------------------------------------------------ | :----------------------------------------------- | :----------------------------------------------------------------------------------------------------------- |
| **M1** | Menonaktifkan cek `cleanTitle.isEmpty` di `AddNote`                                           | `test/notes_validation_and_rules_test.dart`    | **GAGAL (`ExitCode: 1`)** — `+9 -2`: `Expected: null`, `Actual: <Instance of 'Note'>`         |
| **M2** | Mengubah `throw result.failure!` menjadi `return const <Note>[]` di `NotesNotifier.build()` | `test/notes_repository_and_notifier_test.dart` | **GAGAL (`ExitCode: 1`)** — `+4 -1`: `Expected: throws <Instance of 'LocalFailure'>`            |
| **M3** | Sama seperti M2 (efek ke UI `NotesPage`)                                                        | `test/notes_widget_test.dart`                  | **GAGAL (`ExitCode: 1`)** — `+4 -1`: `Found 0 widgets with text "Database terkunci (simulasi)"` |
| **M4** | Membuat `_AddNoteDialog._save()` selalu `Navigator.pop()` walau `error != null`             | `test/notes_widget_test.dart`                  | **GAGAL (`ExitCode: 1`)** — `+4 -1`: `Found 0 widgets with text "Catatan baru"`                 |
| **M5** | Menghapus `.toLowerCase()` di `SearchNotes`                                                   | `test/notes_validation_and_rules_test.dart`    | **GAGAL (`ExitCode: 1`)** — `+10 -1`: `Expected: <1>`, `Actual: <0>`                          |

---

## Temuan yang Belum Selesai

1. Eksekusi langsung `integration_test/app_test.dart` pada emulator/perangkat fisik Android (terblokir di lingkungan host karena tidak ada emulator Android yang aktif dan toolchain Windows kekurangan C++ ATL untuk `flutter_secure_storage`).
2. Pengujian integrasi SQLite nyata dengan `sqflite_common_ffi` untuk `NoteRepositoryImpl` dan `SqfliteAnnouncementsCacheDataSource` masih belum ditambahkan karena mengikuti paket yang sudah ada di `pubspec.yaml`.
3. Widget test terpisah untuk `AnnouncementsPage` (*infinite scroll* footer & *pull-to-refresh*) serta `NoteDetailPage` di VM test belum ditambahkan.

---

## Pertanyaan Refleksi

### 1. Bug apa yang paling mungkin terlewat tanpa test ini?

Beberapa bug regresi yang sangat mudah lolos bila hanya mengandalkan pengecekan manual:

- **Kegagalan database atau jaringan yang diam-diam berubah menjadi state kosong (`[]`)**: sebagaimana dibuktikan pada uji mutasi M2–M3, jika `NotesNotifier.build()` mengembalikan daftar kosong alih-alih melempar `Failure`, UI menampilkan `'Belum ada catatan.'` seolah-olah data memang tidak ada, bukan menampilkan `ErrorView` beserta tombol `'Coba lagi'`.
- **Kasus tepi validasi dan pencarian**: input hanya spasi/tab/newline (`"   \t\n  "`), batas panjang tepat `100` vs `101` karakter setelah *trim*, dialog `_AddNoteDialog` yang tertutup paksa meski validasi gagal (M4), serta pencarian yang menjadi *case-sensitive* (M5).
- **Perilaku *auto-retry* Riverpod v3 pada kondisi error**: tanpa test unit pada `NotesNotifier`, perilaku retry yang menahan state *loading* atau tidak mempropagandakan `LocalFailure` lebih cepat bisa terlewat.

### 2. Bagian mana yang perlu fake, dan bagaimana fake membuat test konsisten?

Bagian yang berinteraksi langsung dengan I/O perangkat atau jaringan eksternal wajib diganti dengan *fake* melalui abstraksi repository dan provider override:

- **`NoteRepository` → `FakeNoteRepository`**: menggantikan akses SQLite (`sqflite`) di memori dengan kontrol eksplisit atas daftar awal, flag kegagalan terpisah (`failFetch`, `failAdd`), penghitung pemanggilan (`fetchCallCount`, `addCallCount`), dan `Completer` untuk menguji transisi *loading* tanpa memakai `Future.delayed`.
- **`AnnouncementRepository`, `AiKeyValueStorage`, & `http.Client` → `FakeAnnouncementRepository`, `FakeAiStorage`, & `FakeSseHttpClient`**: menggantikan panggilan HTTP ke `jsonplaceholder.typicode.com` / Gemini API dan *secure storage* native.
- **Mengapa membuat test konsisten**: hasil test tidak lagi bergantung pada koneksi internet, kondisi server luar, status database lokal dari sesi sebelumnya, ataupun waktu tunda acak; setiap kasus (sukses, kosong, loading, error) berjalan deterministik, cepat, dan independen dari urutan eksekusi.

### 3. Apa beda nilai widget test dan integration test pada fitur ini?

- **Widget Test (`test/notes_widget_test.dart`)** menguji satu layar/komponen (`NotesPage` + `_AddNoteDialog`) secara terisolasi di VM test (`flutter_tester`) dengan cepat (~detik). Nilai utamanya adalah memverifikasi seluruh cabang UI per state—tampilan *loading*, state kosong, `ErrorView` + *Coba lagi*, pesan validasi di `TextField`, serta penambahan item—dengan biaya eksekusi sangat murah dan umpan balik instan.
- **Integration Test (`integration_test/app_test.dart`)** menjalankan aplikasi penuh (`MyApp()` beserta `GoRouter`, `ProviderScope`, dan seluruh integrasi antar-halaman) di runtime perangkat/emulator nyata. Nilai utamanya adalah memverifikasi alur pengguna *end-to-end* lintas layar—mulai dari beranda Catatan kosong, validasi dialog, simpan catatan, pencarian di `NotesList`, navigasi route `/notes/:id` ke `NoteDetailPage`, hingga kembali ke daftar—yang tidak tertangkap jika tiap layar hanya diuji sendiri-sendiri.
