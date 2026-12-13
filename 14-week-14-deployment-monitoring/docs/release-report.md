# Laporan Rilis Beta, Verifikasi Telemetry, & Triage (`release-report.md`)

![Ringkasan Deployment & Monitoring Minggu 14](deployment-monitoring-summary.png)

---

## 1. Panduan Verifikasi Telemetry (Untuk Dijalankan di Build Uji Anda)

Setelah Anda menghubungkan Firebase via `flutterfire configure` dan membangun build uji (`flutter run --profile` atau `--release` pada perangkat uji):

1. **Picu Event Analytics**:
   - Buka halaman beranda **Catatan** → ketuk ikon **Kirim Sinyal Beta** (`feedback_outlined`) di kanan atas AppBar.
   - Pastikan muncul snackbar `'Sinyal beta tercatat (tanpa data pribadi).'`.
   - Event yang terkirim: `beta_feedback_sent` dengan parameter `screen_name: 'home'` dan `app_version`.
2. **Kirim Error Non-Fatal Buatan untuk Crashlytics**:
   - Panggil `AppErrorMonitoring.recordNonFatalDiagnostic(crashReporter, label: 'beta_smoke_test')` (atau `FirebaseCrashlytics.instance.recordError(StateError('Non-fatal test'), StackTrace.current, fatal: false)`) pada build uji terpisah.
   - Pastikan aplikasi tetap berjalan normal dan error tercatat sebagai *Non-fatal* di Crashlytics.
3. **Uji Crash Fatal (Hanya di Perangkat/Build Uji)**:
   - Panggil `FirebaseCrashlytics.instance.crash()` (hanya dari tombol uji sementara, **jangan** sertakan di kandidat rilis beta yang dikirim ke tester) pada mode `--release` atau `--profile`.
   - Buka kembali aplikasi sekali lagi agar log crash yang tersimpan di perangkat diunggah ke server Firebase.
4. **Tunggu Pemrosesan & Audit Dashboard**:
   - Tunggu 5–15 menit (DebugView Analytics bisa dilihat lebih cepat dengan `adb shell setprop debug.firebase.analytics.app com.example.aplikasi_pertama`).
   - Periksa di **Firebase Console → Analytics (Events / DebugView)** dan **Crashlytics**:
     - Event `beta_feedback_sent` muncul dengan `screen_name: home`.
     - Versi aplikasi (`versionName` + `versionCode`) dan tipe perangkat/OS tampil akurat.
     - Stack trace crash terbaca jelas (ter-deobfuscate bila simbol diunggah).
     - **Audit wajib**: pastikan **tidak ada** email, API key, token, NIK, nomor telepon, user ID, atau isi catatan pada parameter event maupun custom keys/logs Crashlytics.

---

## 2. Template Triage & Keputusan Rilis Beta

Gunakan tabel berikut saat meninjau metrik dari **Play Console (Android vitals)** / **Firebase Crashlytics** serta laporan tester:

| Kolom Triage | Nilai Pemantauan (Isi dari Dashboard Asli) |
| :--- | :--- |
| **Versi / Build Kandidat** | `[TODO: mis. 1.1.0+2]` |
| **Crash-Free Users (%)** | `[TODO: mis. 99.5%]` |
| **Crash-Free Sessions (%)** | `[TODO: mis. 99.7%]` |
| **Issue Baru Terdeteksi** | `[TODO: jumlah & judul singkat issue]` |
| **Pengguna Terdampak** | `[TODO: jumlah user & persentase]` |
| **Ringkasan Laporan Tester** | `[TODO: rujuk nomor laporan anonim]` |
| **Keputusan (Lanjut / Tahan / Rollback)** | `[TODO: Lanjut / Tahan / Rollback]` |
| **Alasan Keputusan** | `[TODO: jelaskan berbasis metrik]` |
| **Penanggung Jawab** | `[TODO: nama PIC]` |
| **Target Versi Perbaikan** | `[TODO: mis. 1.1.1+3]` |

### Kebijakan Kapan Distribusi Harus Ditahan (*Hold*) atau Di-Rollback
1. **Tahan Perluasan Distribusi (*Hold*)** jika:
   - *Crash-free sessions* atau *crash-free users* turun di bawah **99,0%** pada populasi tester beta.
   - Ditemukan issue fatal baru pada alur utama (gagal membuka daftar catatan, gagal menyimpan data lokal, crash saat navigasi detail, atau UI membeku).
   - Terdeteksi **kebocoran data pribadi/kredensial** di log Analytics, Crashlytics, atau request jaringan.
2. **Lakukan *Rollback* / Nonaktifkan Rilis** jika:
   - Crash fatal berdampak > **5%** pengguna uji atau menyebabkan kehilangan data lokal SQLite/secure storage.
   - Terjadi *crash on launch* di versi OS target (`minSdk >= 23`) sehingga pengguna tidak bisa masuk ke aplikasi sama sekali; segera hentikan rollout di Play Console (*Halt rollout*) atau nonaktifkan distribusi di Firebase App Distribution dan dorong versi perbaikan dengan `versionCode` lebih tinggi.

---

## 3. Panduan Penggunaan AI untuk Analisis Log / Stack Trace

### Aturan Sebelum Menempelkan Log ke AI
Sebelum membagikan log atau stack trace ke asisten AI:
- **Wajib disamarkan/dihapus**: API key (`AIza...`), bearer/auth token, alamat email, NIK/ID pengguna, URL privat/internal, dan payload form/catatan pribadi.
- **Contoh konteks log yang sudah disamarkan**:
  ```text
  [REDACTED_APP_ID] E/flutter: [ERROR:flutter/runtime/dart_vm_initializer.cc] Unhandled Exception: StateError: Bad state in NotesNotifier.build
  #0 NotesNotifier.build (package:aplikasi_pertama/features/notes/presentation/providers/notes_providers.dart:27)
  #1 ... (user_id=[REDACTED_UID], email=[REDACTED_EMAIL])
  ```
- **Cara Kerja Verifikasi**:
  1. Rumuskan **hipotesis** berdasarkan bukti baris file + line number di stack trace.
  2. Tulis **langkah reproduksi** deterministik.
  3. **Verifikasi nyata** lewat kode: buat unit/widget test yang gagal dulu (*reproduction test*), perbaiki akar masalah, lalu jalankan `flutter analyze --fatal-infos`, `flutter test`, dan uji ulang di perangkat.

---

## 4. Ringkasan Hasil Uji Lokal, Bukti Distribusi, & Keputusan

- **Pemeriksaan Lokal Terakhir (`14-week-14-deployment-monitoring/`)**:
  - `dart format --output=none --set-exit-if-changed .` → **Lulus (`46` file, `0` diubah)**
  - `flutter analyze --fatal-infos` → **Lulus (`No issues found!`)**
  - `flutter test --coverage` → **Lulus (`48/48` test lulus, Line Coverage `891/1367` = `65,18%`)**
  - `flutter build appbundle --release` → **Lulus (`app-release.aab`, `49.8 MB`)**
  - **Uji Perusakan Fitur (11 Mutasi di 8 File Test)** → **11/11 Gagal (`ExitCode: 1`)** saat fitur dirusak dan seluruhnya pulih setelah dikembalikan.
- **Demonstrasi Alternatif & Keterbatasannya**:
  - Karena layanan live **Google Play Console**, **Firebase Console** (`firebase_crashlytics`, `firebase_analytics`, `flutterfire configure`), dan jaringan `pub.dev` tidak tersedia di lingkungan sandbox, pelacakan event `beta_feedback_sent` (`screen_name: home`) dan penangkapan error global (`FlutterError.onError` & `PlatformDispatcher.instance.onError`) didemonstrasikan melalui abstraksi `InMemoryAnalyticsTracker` dan `InMemoryCrashReporter` serta diverifikasi dengan 5 unit/widget test khusus di `test/telemetry_and_crash_test.dart`.
  - **Keterbatasan**: belum mengirimkan paket telemetri jaringan ke dashboard Firebase Console nyata hingga pengguna menjalankan `flutterfire configure` secara lokal, dan AAB lokal masih *debug-signed* sampai `android/key.properties` diisi keystore rilis.
- **Keputusan Saat Ini**: **Tahan distribusi publik** — kandidat siap dilanjutkan ke tahap **konfigurasi keystore rilis luar-repo + `flutterfire configure` + Internal Testing terbatas** setelah pemilik akun memverifikasi telemetry di perangkat fisik.
- **Langkah Berikutnya**:
  1. Setujui kenaikan `version:` di `pubspec.yaml` menjadi `1.1.0+2`.
  2. Siapkan `upload-keystore.jks` di luar repo + `android/key.properties` lokal.
  3. Jalankan `flutter pub add firebase_core firebase_crashlytics firebase_analytics && flutterfire configure` di terminal lokal.
  4. Bangun AAB bertanda tangan rilis, unggah ke Play Console Internal Testing (atau APK ke Firebase App Distribution), lakukan verifikasi Prompt 5, lalu isi placeholder di bawah ini.

---

## 5. Placeholder Bukti Asli (Diisi Setelah Distribusi & Verifikasi Dashboard)

| Bukti | Nilai / Tautan / File Asli |
| :--- | :--- |
| **Link Opt-in Internal Testing / Firebase App Distribution** | `[TODO: tempel link khusus tester internal]` |
| **Screenshot Play Console / App Distribution Release** | `[TODO: simpan screenshots/distribution-release.png]` |
| **Screenshot Firebase Analytics (`beta_feedback_sent`)** | `[TODO: simpan screenshots/analytics-event.png]` |
| **Screenshot Firebase Crashlytics (Non-fatal / Fatal Test)** | `[TODO: simpan screenshots/crashlytics-dashboard.png]` |
| **Hasil Triage Tester Beta** | `[TODO: catat temuan tester dengan template di docs/distribution-guide.md]` |
