# Clean Notes — Minggu 9: AI-Assisted Development

Proyek ini merupakan kelanjutan arsitektur *feature-first Clean Architecture* (`presentation -> domain <- data`) dari Minggu 5–8 yang dikembangkan menggunakan alur kerja terstruktur bersama AI (`prompt -> generate -> verify -> test -> refactor -> explain`).

## Fitur

1. **Daftar & Tambah Catatan Lokal (SQLite)**: Menyimpan catatan secara offline ke database lokal `sqflite` dengan validasi judul di layer `domain`.
2. **Pencarian Judul Catatan (Fitur Baru Minggu 9)**:
   - Pencarian judul catatan secara *real-time* dan *case-insensitive* (`SearchNotes` use case di layer `domain`, murni Dart tanpa ketergantungan Flutter/SQLite/Dio).
   - Sinkronisasi dua arah antara `TextEditingController` dan `NotifierProvider.autoDispose` (`flutter_riverpod` v3) untuk mencegah kebocoran atau desinkronisasi state saat halaman di-*remount* atau di-*reset*.
   - **Empty State Kontekstual**: Membedakan kondisi belum ada catatan sama sekali (`"Belum ada catatan."`) dengan kondisi hasil pencarian kosong (`"Tidak ada catatan yang cocok."`).
3. **Daftar Pengumuman (REST API)**: Mengambil dan mengurutkan pengumuman menggunakan `dio` dengan pemetaan `NetworkFailure`.

## Prompt Inti (5 Slot)

Seluruh daftar prompt Tahap 0–7 tersimpan di [docs/PROMPTS.md](docs/PROMPTS.md), dan log verifikasi/keputusan lengkap tersimpan di [docs/ai-log.md](docs/ai-log.md).

```text
Peran: senior Flutter developer.
Konteks: arsitektur feature-first (presentation -> domain <- data),
Riverpod (flutter_riverpod 3.4.3), SQLite (sqflite 2.4.4+2) + Dio (5.11.1).
Baca kontrak repository/use case notes dan pubspec.yaml sebelum menjawab.
Tugas: tambahkan pencarian judul notes beserta empty state.
Batas: arsitektur tidak diubah, widget tidak boleh memanggil SQLite,
kode fitur maksimal 80 baris (di luar test).
Output: rencana file yang diubah, 3 test case, dan cara uji.
Berikan rencana dulu, tunggu persetujuan saya.
```

## Stack & Versi Terkunci (`pubspec.lock`)

| Komponen | Versi | Peran |
| :--- | :--- | :--- |
| Flutter / Dart SDK | `3.47.1` / `3.13.1` | UI SDK & bahasa pemrograman |
| `flutter_riverpod` (`riverpod`) | `3.4.3` | State management & dependency injection (`Notifier`, `AsyncNotifier`, `Provider`) |
| `go_router` | `18.1.0` | Navigasi deklaratif antarhalaman (`/` dan `/announcements`) |
| `sqflite` + `path` | `2.4.4+2` / `1.9.1` | Penyimpanan lokal SQLite untuk fitur catatan |
| `dio` | `5.11.1` | HTTP client untuk fitur pengumuman |
| `flutter_lints` | `6.0.0` | Aturan analisis statis Dart/Flutter |

## Struktur Direktori

```text
09-week-9-ai-assisted-development/
├── lib/
│   ├── core/
│   ├── features/
│   │   ├── announcements/
│   │   └── notes/
│   │       ├── data/
│   │       ├── domain/
│   │       │   ├── entities/note.dart
│   │       │   ├── repositories/note_repository.dart
│   │       │   └── usecases/ (get_notes.dart, add_note.dart, search_notes.dart)
│   │       └── presentation/
│   │           ├── pages/notes_page.dart
│   │           ├── providers/notes_providers.dart
│   │           └── widgets/notes_list.dart
│   ├── shared/widgets/error_view.dart
│   ├── main.dart
│   └── routes.dart
├── test/
│   ├── search_filter_test.dart
│   ├── widget_test.dart
│   └── ...
├── docs/
│   ├── PROMPTS.md
│   └── ai-log.md
├── screenshots/
└── README.md
```

## Cara Menjalankan

Pastikan berada di direktori `09-week-9-ai-assisted-development/`:

```bash
cd 09-week-9-ai-assisted-development
flutter pub get
flutter analyze
dart format --set-exit-if-changed .
flutter test test/search_filter_test.dart
flutter test
flutter run
```

## Hasil Verifikasi (`flutter analyze` & `flutter test`)

### Hasil Asli `dart format` & `flutter analyze`
```text
$ dart format --set-exit-if-changed .
Formatted 31 files (0 changed) in 0.16 seconds.

$ flutter analyze --no-pub
Analyzing 09-week-9-ai-assisted-development...                  
No issues found! (ran in 10.6s)
```

### Hasil Asli `flutter test`
Di dalam lingkungan sandbox AI coding assistant, runner `flutter_tester.exe` menggunakan WebSocket loopback `http://127.0.0.1:<port>` yang diblokir oleh proxy sandbox dengan status `HTTP 403` (dicatat apa adanya tanpa rekayasa output):
```text
00:00 +0: loading .../09-week-9-ai-assisted-development/test/search_filter_test.dart
Shell: Exception: WebSocketException: Connection to 'http://127.0.0.1:51681#' was not upgraded to websocket, HTTP status code: 403
00:00 +0 -1: Some tests failed.
```
Jalankan `flutter test test/search_filter_test.dart` dan `flutter test` pada terminal lokal Anda (di luar sandbox AI) untuk memperbarui blok hasil terminal lokal sebelum pengumpulan akhir.
