# Kandidat Rilis Beta — Minggu 14 (`release-candidate.md`)

Dokumen ini mencatat kesiapan kandidat rilis beta terbatas (*Internal Testing* / *Firebase App Distribution*) untuk proyek `14-week-14-deployment-monitoring/`.

---

## 1. Identitas Rilis & Usulan Versioning (`pubspec.yaml`)

- **Versi Saat Ini di `pubspec.yaml`**: `version: 1.0.0+1` *(belum diubah sebelum persetujuan Anda)*.
- **Commit Base**: `02b1dc7` (branch `main`, *sebelum commit Minggu 14*).
- **Usulan Versi Berikutnya**: **`1.1.0+2`** *(atau `1.0.0+2` bila rilis hanya menaikkan build beta tanpa penanda fitur minor)*.
  - **Alasan `1.1.0` (*Semantic Versioning*)**: menambahkan lapisan monitoring error global (`AppErrorMonitoring`), penjaga privasi telemetry (`TelemetrySanitizer`), dan event non-sensitif `beta_feedback_sent` secara *backward-compatible*.
  - **Alasan `+2` (*Build Number / Android `versionCode`*)**: Google Play Console dan Firebase App Distribution **menolak** unggahan AAB/APK jika `versionCode` sama atau lebih rendah dari artefak sebelumnya (`+1`), sehingga `build number` wajib dinaikkan menjadi `+2`.

---

## 2. Konfigurasi Release & Signing Android (`android/app/build.gradle.kts`)

File `android/app/build.gradle.kts` telah disesuaikan dengan dokumentasi resmi Flutter Kotlin DSL:
- Membaca file `android/key.properties` **secara kondisional** jika tersedia (`rootProject.file("key.properties")`).
- Jika `key.properties` tersedia, `buildTypes.release` memakai `signingConfigs.getByName("release")`; jika belum tersedia (lingkungan sandbox/CI tanpa secret keystore), fallback aman ke `signingConfigs.getByName("debug")` agar pemeriksaan build rilis tetap terverifikasi.
- Baik `key.properties` maupun `*.jks` / `*.keystore` diabaikan di `.gitignore` dan `android/.gitignore`.

### Cara Menyimpan Keystore di Luar Repository
1. Buat folder khusus di luar workspace Git (misalnya `C:\Users\<NAMA_ANDA>\keystores\` di Windows atau `~/keystores/` di macOS/Linux):
   ```bash
   keytool -genkey -v -keystore C:\Users\<NAMA_ANDA>\keystores\upload-keystore.jks ^
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Buat file `14-week-14-deployment-monitoring/android/key.properties` (yang **tidak pernah di-commit** karena masuk `.gitignore`):
   ```properties
   storePassword=<password-keystore-anda>
   keyPassword=<password-key-anda>
   keyAlias=upload
   storeFile=C:\\Users\\<NAMA_ANDA>\\keystores\\upload-keystore.jks
   ```
3. Simpan cadangan file `.jks` dan passwordnya di *password manager* / brankas aman (bukan di GitHub, chat, atau email).

---

## 3. Hasil Pemeriksaan Pra-Rilis Lokal

Seluruh pemeriksaan dijalankan di direktori `14-week-14-deployment-monitoring/`:

| Pemeriksaan | Perintah | Hasil Asli |
| :--- | :--- | :--- |
| **Pub Dependencies** | `flutter pub get` *(sandbox: `--offline`)* | **Lulus (`ExitCode: 0`)** |
| **Format Check** | `dart format --output=none --set-exit-if-changed .` | **Lulus (`ExitCode: 0`)** — `Formatted 46 files (0 changed)` |
| **Static Analysis** | `flutter analyze --fatal-infos` | **Lulus (`ExitCode: 0`)** — `No issues found! (ran in 9.6s)` |
| **Automated Tests & Coverage** | `flutter test --coverage` | **Lulus (`ExitCode: 0`)** — `00:27 +48: All tests passed!` (`891/1367` = `65,18%`) |
| **Release Bundle Build** | `flutter build appbundle --release` | **Lulus (`ExitCode: 0`)** — `build/app/outputs/bundle/release/app-release.aab` (`49.8 MB`) |

> **Catatan Teknis Build**: Saat pertama kali mencoba `flutter build appbundle --release --no-pub`, kompilasi Java gagal karena `GeneratedPluginRegistrant.java` masih mereferensikan `dev_dependency` `integration_test`. Menjalankan `flutter build appbundle --release` tanpa `--no-pub` meregenerasi `GeneratedPluginRegistrant.java` secara bersih dan menghasilkan AAB rilis.

---

## 4. Lokasi Artefak & Catatan Rilis Beta

- **Lokasi Artefak AAB**: `14-week-14-deployment-monitoring/build/app/outputs/bundle/release/app-release.aab` (`49.8 MB`)
- **Catatan Rilis (Perubahan & Batasan)**:
  - **Perubahan**: Penambahan `AppErrorMonitoring` (`FlutterError.onError` & `PlatformDispatcher.instance.onError`), penjaga privasi `TelemetrySanitizer`, event analytics non-sensitif `beta_feedback_sent`, serta konfigurasi signing kondisional via `android/key.properties`.
  - **Batasan**:
    1. Build AAB lokal di atas dibangun sebelum `android/key.properties` diisi keystore rilis Anda (masih *debug-signed*). Untuk unggahan **Google Play Console**, bangun ulang AAB setelah menyiapkan `upload-keystore.jks` di luar repository.
    2. Koneksi live ke proyek Firebase Console belum aktif di sandbox karena `firebase_crashlytics` / `firebase_analytics` dan `flutterfire_cli` belum tersedia offline; implementasi saat ini menggunakan demonstrasi lokal `InMemoryAnalyticsTracker` & `InMemoryCrashReporter` yang siap dihubungkan ke FlutterFire.
