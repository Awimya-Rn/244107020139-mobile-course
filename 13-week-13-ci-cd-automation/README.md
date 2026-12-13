# Campus Assistant & Clean Notes — Minggu 13: CI/CD Automation (GitHub Actions)

Proyek ini merupakan hasil pengerjaan codelab **Minggu 13 (CI/CD dengan GitHub Actions)** pada aplikasi Flutter berarsitektur *Clean Architecture* + **Riverpod v3**. Detail teknis, audit keamanan, perbedaan APK/AAB, dan template laporan lengkap tersedia di [docs/cicd-report.md](docs/cicd-report.md).

![Ringkasan Pipeline CI/CD & Verifikasi Lokal](docs/cicd-pipeline-summary.png)

---

## Ringkasan Pipeline (`.github/workflows/flutter-ci.yml`)

Workflow **Flutter CI** berada di root repository (`.github/workflows/flutter-ci.yml`) karena proyek berada di subfolder `13-week-13-ci-cd-automation/`:

- **Trigger**: `push` dan `pull_request` ke branch `main`, serta `workflow_dispatch`.
- **Permissions**: `contents: read`.
- **Concurrency**: `group: ${{ github.workflow }}-${{ github.ref }}`, `cancel-in-progress: true`.
- **Runner & Working Directory**: `ubuntu-latest` dengan `defaults.run.working-directory: 13-week-13-ci-cd-automation`.
- **Tahapan Job (`build_and_test`)**:
  1. `actions/checkout@v7`
  2. `subosito/flutter-action@v2` (`channel: stable`, `cache: true`)
  3. `flutter pub get`
  4. `dart format --output=none --set-exit-if-changed .`
  5. `flutter analyze --fatal-infos`
  6. `flutter test --coverage`
  7. `flutter build apk --release`
  8. `flutter build appbundle --release`
  9. `actions/upload-artifact@v7` (`name: android-builds`, mengunggah `app-release.apk` & `app-release.aab`, `if-no-files-found: error`, `retention-days: 7`)

---

## Perintah Pemeriksaan Lokal

```bash
cd 13-week-13-ci-cd-automation
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --coverage
```

### Hasil Pemeriksaan Lokal Terakhir (Sebelum Push)
- `flutter pub get --offline`: **Lulus (`ExitCode: 0`)**
- `dart format --output=none --set-exit-if-changed .`: **Lulus (`ExitCode: 0`)** — `Formatted 44 files (0 changed) in 0.40 seconds`
- `flutter analyze --no-pub --fatal-infos`: **Lulus (`ExitCode: 0`)** — `No issues found! (ran in 7.8s)`
- `flutter test --no-pub --coverage`: **Lulus (`ExitCode: 0`)** — `00:20 +43: All tests passed!`, Line Coverage `827 / 1.289` (`64,16%`)
- **Uji Perusakan Fitur Sementara**: 8 mutasi pada 7 file test (`notes_validation_and_rules_test.dart`, `notes_repository_and_notifier_test.dart`, `notes_widget_test.dart`, `ai_service_test.dart`, `widget_test.dart`, `pagination_and_cache_test.dart`, `provider_disposal_test.dart`) seluruhnya **gagal (`ExitCode: 1`)** saat fitur dirusak, lalu dipulihkan kembali.

---

## Versioning & Catatan Build Release

- **Versi di `pubspec.yaml` saat ini**: `1.0.0+1` *(belum diubah sebelum persetujuan Anda)*.
- **Usulan versi berikutnya**: **`1.1.0+2`** (penambahan fitur, optimasi performa, suite QA, dan otomatisasi CI menaikkan `MINOR` ke `1.1.0` dan `build number` ke `+2`; alternatif `1.0.1+2` bila rilis hanya dianggap pemeliharaan/CI).
- **Status Tanda Tangan Release**: Build APK & AAB saat ini masih menggunakan debug signing (`signingConfigs.getByName("debug")`) sehingga **belum siap untuk Google Play Store**, dan workflow ini **tidak mengunggah ke Play Store**.

---

## Pemeriksaan Keamanan & Risiko yang Belum Ditangani

- **Audit Repository**: Tidak ada API key, password, keystore (`.jks`/`.keystore`), `key.properties`, atau file `.env` berisi rahasia yang tersimpan di kode atau commit. `.gitignore` di folder ini telah diperbaiki agar file proyek (`pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `android/`) ikut ter-push ke CI sementara file rahasia & build artifact tetap diabaikan.
- **Batasan PR dari Fork**: GitHub tidak meneruskan `Secrets` ke workflow `pull_request` dari repository fork; oleh karena itu keystore produksi tidak boleh digunakan di workflow `pull_request`.
- **Risiko Keamanan yang Belum Ditangani**:
  1. Signing produksi (keystore + `key.properties` via protected Environment Secrets) belum disiapkan.
  2. Pemindaian kerentanan dependensi (`Dependabot` / `osv-scanner`) dan pemindaian secret otomatis di CI belum ditambahkan.
  3. `integration_test/app_test.dart` belum dijalankan di emulator Android pada pipeline CI.

---

## Hasil Run GitHub Actions (Isi Setelah Push Asli)

- **Link Run Actions (Lolos CI)**: `[TODO: tempel URL run GitHub Actions setelah push]`
- **Commit Hash**: `[TODO: tempel commit SHA]`
- **Screenshot Tab Actions & Artefak**: `[TODO: lampirkan screenshots/actions-success.png dan actions-failed.png]`

---

## Pertanyaan Refleksi

### 1. Masalah apa yang ditemukan otomatis sebelum merge?
Melalui workflow `.github/workflows/flutter-ci.yml`, beberapa jenis masalah langsung tertangkap sebelum kode masuk ke branch `main`:
- **Ketidakkonsistenan gaya penulisan kode** lewat `dart format --output=none --set-exit-if-changed .`.
- **Warning, unused import, dead code, hingga lint level `info`** lewat `flutter analyze --fatal-infos` yang langsung menggagalkan job meski tidak menyebabkan compile error.
- **Regresi logika bisnis, error handling, privasi/keamanan, dan tampilan UI** lewat `flutter test --coverage` (seperti hilangnya validasi judul kosong di `AddNote`, error repository yang diam-diam berubah jadi `[]`, atau matinya filter NIK di `SensitiveDataFilter`).
- **Kegagalan kompilasi & packaging Android** (misal kesalahan konfigurasi `build.gradle.kts`, `AndroidManifest.xml`, atau file proyek seperti `pubspec.yaml`/`android/` yang terlewat di `.gitignore`) melalui `flutter build apk --release` dan `flutter build appbundle --release`.

### 2. Informasi apa yang dibutuhkan untuk menyelidiki build gagal?
Untuk melacak penyebab kegagalan CI secara cepat dan akurat, diperlukan:
- **Commit SHA, nama branch/PR, dan URL run GitHub Actions** untuk mengetahui perubahan persis yang memicu kegagalan.
- **Nama step yang gagal & exit code-nya** (misal gagal di step `Verify formatting`, `Static analysis`, `Run unit & widget tests`, atau `Build Android APK`) beserta **log output error lengkap** (baris stack trace, pesan `Expected` vs `Actual`, atau error Gradle/SDK).
- **Versi lingkungan runner**: versi Flutter SDK (`channel: stable`), versi Dart, OS runner (`ubuntu-latest`), serta apakah dependensi berasal dari `pubspec.lock` atau cache.
- **Perintah reproduksi lokal** yang identik dengan step di `working-directory: 13-week-13-ci-cd-automation` agar error bisa direproduksi ulang di mesin pengembang.

### 3. Bagian mana yang masih perlu pemeriksaan manual sebelum rilis?
Meskipun seluruh pemeriksaan CI hijau, hal-hal berikut tetap wajib diverifikasi secara manual sebelum rilis produksi:
- **Penandatanganan keystore produksi (`release signing`)**: build CI saat ini masih memakai `debug` signing (`signingConfigs.getByName("debug")`), sehingga pembuatan keystore rilis, konfigurasi `key.properties` via secret terproteksi, dan verifikasi SHA-1/SHA-256 sertifikat tetap perlu dikelola di luar workflow PR biasa.
- **Pengujian langsung di perangkat fisik Android** (berbagai ukuran layar, versi Android, performa nyata, izin internet/penyimpanan, dan integrasi `flutter_secure_storage` / `sqflite` dengan data nyata, bukan *fake*).
- **Uji integrasi end-to-end dengan API Gemini & endpoint pengumuman yang sebenarnya** (validasi kuota, streaming SSE nyata, serta perilaku saat koneksi lambat/putus di lapangan).
- **Kepatuhan rilis Google Play Store**: kelayakan `versionName`/`versionCode` di `pubspec.yaml`, aset ikon/splash, kebijakan privasi penggunaan AI/data pengguna, dan catatan rilis sebelum mengunggah `app-release.aab` secara manual ke Play Console.
