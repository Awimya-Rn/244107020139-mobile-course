# Laporan CI/CD GitHub Actions — Minggu 13

![Ringkasan Pipeline CI/CD & Verifikasi Lokal](cicd-pipeline-summary.png)

---

## 1. Struktur Repository & Ringkasan Pipeline

Repository ini berstruktur **monorepo berbasis subfolder mingguan**, sehingga proyek Flutter aktif berada di subfolder `13-week-13-ci-cd-automation/` (bukan di root repository), sedangkan branch utama adalah **`main`**.

Karena GitHub Actions hanya membaca file workflow dari `.github/workflows/` di **root repository**, pipeline ditempatkan pada `.github/workflows/flutter-ci.yml` dengan konfigurasi:
- **`defaults.run.working-directory: 13-week-13-ci-cd-automation`** untuk seluruh perintah Flutter/Dart.
- **Path artefak** diarahkan dari root repository ke `13-week-13-ci-cd-automation/build/app/outputs/...`.
- **Trigger**: `push` dan `pull_request` ke branch `main`, serta `workflow_dispatch` (eksekusi manual dari tab Actions).
- **Keamanan & Efisiensi**: `permissions: contents: read` (*least privilege*) dan `concurrency: group: ${{ github.workflow }}-${{ github.ref }}, cancel-in-progress: true` untuk membatalkan run lama pada branch/PR yang sama ketika commit baru masuk.

### Pilihan Versi Resmi GitHub Actions
1. **`actions/checkout@v7`**: rilis mayor resmi terbaru (ESM / Node 24) yang menambahkan proteksi keamanan terhadap eksekusi kode PR dari fork serta pemisahan penyimpanan kredensial sementara.
2. **`subosito/flutter-action@v2`** (`channel: stable`, `cache: true`): tag mayor resmi terbaru (`v2`, seri `v2.23.x`) untuk menyiapkan Flutter SDK channel `stable` beserta cache SDK/pub agar durasi runner `ubuntu-latest` lebih cepat.
3. **`actions/upload-artifact@v7`**: tag mayor resmi terbaru untuk mengunggah artefak build (`name: android-builds`, `if-no-files-found: error`, `retention-days: 7`) dengan ketahanan *retry* terhadap *rate-limit* HTTP 429.

---

## 2. Hasil Pemeriksaan Lokal (Sebelum Push)

Seluruh pemeriksaan dijalankan di dalam folder `13-week-13-ci-cd-automation/`:

| Pemeriksaan | Perintah Lokal | Hasil Asli |
| :--- | :--- | :--- |
| **Resolusi Dependensi** | `flutter pub get` *(lokal sandbox: `--offline`)* | **Lulus (`ExitCode: 0`)** — seluruh dependensi terselesaikan |
| **Format Kode** | `dart format --output=none --set-exit-if-changed .` | **Lulus (`ExitCode: 0`)** — `Formatted 44 files (0 changed) in 0.40 seconds` |
| **Analisis Statis Ketat** | `flutter analyze --fatal-infos` | **Lulus (`ExitCode: 0`)** — `No issues found! (ran in 7.8s)` |
| **Unit & Widget Test + Coverage** | `flutter test --coverage` | **Lulus (`ExitCode: 0`)** — `00:20 +43: All tests passed!`, Line Coverage `827 / 1.289` (`64,16%`) |

### Uji Perusakan Fitur Sementara (*Mutation Verification*)
Untuk memastikan test tidak bersifat semu dan job CI benar-benar akan **gagal** bila ada regresi kode, dilakukan 8 perusakan sementara pada 7 file test (kemudian langsung dipulihkan ke kondisi asli):
- **M1–M2**: Mematikan cek judul kosong di `AddNote` & `.toLowerCase()` di `SearchNotes` → `test/notes_validation_and_rules_test.dart` **GAGAL (`ExitCode: 1`)**.
- **M3–M4**: Mengubah `throw result.failure!` menjadi `return const <Note>[]` di `NotesNotifier.build()` → `test/notes_repository_and_notifier_test.dart` & `test/notes_widget_test.dart` **GAGAL (`ExitCode: 1`)**.
- **M5–M6**: Menonaktifkan pola regex NIK di `SensitiveDataFilter` → `test/ai_service_test.dart` & `test/widget_test.dart` **GAGAL (`ExitCode: 1`)**.
- **M7**: Mematikan emisi awal cache di `AnnouncementRepositoryImpl.watchAnnouncementsPage` → `test/pagination_and_cache_test.dart` **GAGAL (`ExitCode: 1`)**.
- **M8**: Menghapus `.autoDispose` pada `announcementDetailProvider` → `test/provider_disposal_test.dart` **GAGAL (`ExitCode: 1`)**.

---

## 3. Build Android Release & Artefak (`APK` vs `AAB`)

Job `build_and_test` menjalankan dua build rilis Android setelah seluruh test lulus:
1. `flutter build apk --release` → menghasilkan `build/app/outputs/flutter-apk/app-release.apk`
2. `flutter build appbundle --release` → menghasilkan `build/app/outputs/bundle/release/app-release.aab`

| Aspek | APK (`app-release.apk`) | Android App Bundle / AAB (`app-release.aab`) |
| :--- | :--- | :--- |
| **Fungsi Utama** | Paket instalasi langsung (*sideloading* di HP Android, QA internal, distribusi manual) | Format unggahan resmi **Google Play Store** (*Dynamic Delivery*) |
| **Ukuran Unduhan Pengguna** | Berisi semua ABI/resolusi dalam satu file sehingga ukuran unduhan lebih besar | Google Play menghasilkan *split APK* per arsitektur & kepadatan layar pengguna sehingga lebih hemat |
| **Status Tanda Tangan Saat Ini** | Menggunakan `signingConfigs.getByName("debug")` pada `android/app/build.gradle.kts` | Menggunakan `signingConfigs.getByName("debug")` pada `android/app/build.gradle.kts` |

> **Status Rilis & Play Store**: Build `--release` yang dihasilkan oleh workflow ini **belum bertanda tangan keystore produksi** (*still debug-signed*), sehingga **belum siap diunggah ke Google Play Store**. Workflow CI ini hanya membangun dan menyimpan artefak di GitHub Actions (`retention-days: 7`) dan **tidak mengunggah aplikasi ke Play Store**.

---

## 4. Versioning, Tagging, & Audit Keamanan

### A. Usulan Versi Berikutnya (`pubspec.yaml`)
- **Versi saat ini di `pubspec.yaml`**: `version: 1.0.0+1` *(belum diubah sebelum persetujuan Anda)*.
- **Usulan versi berikutnya**: **`1.1.0+2`** (atau **`1.0.1+2`** jika rilis hanya dianggap perbaikan QA/CI).
  - **Alasan `1.1.0` (*Semantic Versioning* `MAJOR.MINOR.PATCH`)**: sejak `1.0.0`, proyek telah mendapat tambahan kemampuan fungsional & arsitektural (integrasi fitur AI, optimasi caching/pagination, rangkaian test QA, serta otomatisasi CI/CD) yang kompatibel ke belakang (*backward-compatible*), sehingga lebih tepat menaikkan `MINOR` menjadi `1.1.0` (bila hanya perbaikan bug/konfigurasi CI tanpa penambahan fitur, gunakan `1.0.1`).
  - **Alasan `+2` (*Build Number / Android `versionCode`*)**: Google Play dan installer Android mewajibkan `versionCode` bilangan bulat yang selalu naik (`1 → 2`) untuk setiap build rilis baru agar pembaruan paket dapat diterima.

### B. Cara Membuat Tag `vX.Y.Z` pada Commit yang Lolos CI
Setelah commit pada branch `main` berstatus hijau di tab **Actions**:
```bash
git checkout main
git pull origin main
git tag -a v1.1.0 <commit_sha_lolos_ci> -m "Release v1.1.0 (CI verified)"
git push origin v1.1.0
```

### C. Hasil Audit Keamanan & `.gitignore`
1. **Audit Secret, Keystore, & `.env`**:
   - Pemindaian seluruh file non-build tidak menemukan token API (`AIza...`, `sk-...`), private key, `*.jks`, `*.keystore`, `key.properties`, maupun `.env` berisi rahasia. API key Gemini dikelola secara runtime oleh pengguna melalui `flutter_secure_storage`.
   - File `.env` yang ada di minggu-minggu sebelumnya hanya `ios/Flutter/ephemeral/flutter_native_integration.env` dan `macos/Flutter/ephemeral/flutter_native_integration.env` (file ephemeral bawaan toolchain Flutter).
2. **Perbaikan `.gitignore` pada `13-week-13-ci-cd-automation/.gitignore`**:
   - Sebelumnya `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, dan `/android` ikut di-ignore pada template `.gitignore` minggu sebelumnya—yang akan menyebabkan CI gagal karena file proyek tidak ter-push ke GitHub.
   - Pada `13-week-13-ci-cd-automation/.gitignore`, file sumber proyek (`pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `android/`, dll.) kini **diizinkan ter-commit**, sementara `build/`, `.dart_tool/`, `coverage/`, `ios/Flutter/ephemeral/`, `macos/Flutter/ephemeral/`, `.env`, `.env.*`, `key.properties`, `*.jks`, `*.keystore`, `*.p12`, dan `*.pem` tetap **diabaikan**.

### D. Batasan Keamanan Pull Request dari Fork & Risiko Belum Ditangani
- **Batasan PR dari Fork**: GitHub Actions secara bawaan **tidak mengirimkan Repository Secrets** ke workflow `pull_request` yang berasal dari repository *fork* pihak luar (hanya menerima token `GITHUB_TOKEN` *read-only*) guna mencegah pencurian secret melalui kode PR yang dimodifikasi. Oleh karena itu, **keystore produksi dan credential rilis tidak boleh pernah dipakai pada workflow `pull_request`**.
- **Risiko Keamanan yang Belum Ditangani**:
  1. Penandatanganan rilis produksi (*release keystore* + `key.properties` via GitHub Environment Secrets terproteksi) belum dikonfigurasi.
  2. Pemindaian kerentanan dependensi otomatis (*Dependabot* / `osv-scanner`) dan pemindaian secret otomatis (*Gitleaks* / GitHub Secret Scanning) belum ditambahkan ke workflow.
  3. `integration_test/app_test.dart` belum dijalankan di emulator Android pada CI (baru unit & widget test yang berjalan di `ubuntu-latest`).

---

## 5. Bukti Eksekusi GitHub Actions (Diisi Setelah Push Asli)

| Item | Nilai Asli (Isi Setelah Run Actions) |
| :--- | :--- |
| **Branch / PR yang Diuji** | `[TODO: isi nama branch atau URL PR]` |
| **Commit Hash Lolos CI** | `[TODO: isi commit SHA]` |
| **Link Run GitHub Actions (Hijau)** | `[TODO: tempel URL run https://github.com/Awimya-Rn/244107020139-mobile-course/actions/runs/...]` |
| **Link Run GitHub Actions (Uji Sengaja Gagal)** | `[TODO: tempel URL run gagal dari branch terpisah]` |
| **Screenshot Tab Actions** | `[TODO: simpan screenshots/actions-success.png & actions-failed.png lalu tautkan di sini]` |
