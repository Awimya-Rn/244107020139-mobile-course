# Campus Assistant & Clean Notes — Minggu 14: Deployment & Monitoring

Proyek ini merupakan hasil pengerjaan codelab **Minggu 14 (Deployment & Monitoring)** di atas proyek Minggu 13 (*Clean Architecture* + **Riverpod v3**). Fokus utama tahap ini adalah persiapan kandidat rilis beta terbatas, konfigurasi signing di luar repository, penanganan error global + telemetry bebas data pribadi, panduan distribusi beta, dan proses triage berbasis bukti.

![Ringkasan Deployment & Monitoring Minggu 14](docs/deployment-monitoring-summary.png)

---

## Daftar Dokumentasi

- **Kandidat Rilis & Signing**: [docs/release-candidate.md](docs/release-candidate.md)
- **Panduan Distribusi Beta & Template Tester**: [docs/distribution-guide.md](docs/distribution-guide.md)
- **Rencana Telemetry, FlutterFire, & Privasi**: [docs/telemetry-plan.md](docs/telemetry-plan.md)
- **Laporan Rilis, Verifikasi Telemetry, & Triage**: [docs/release-report.md](docs/release-report.md)

---

## Perintah Lokal & Verifikasi Terakhir

Pastikan berada di direktori `14-week-14-deployment-monitoring/`:

```bash
cd 14-week-14-deployment-monitoring
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --coverage
flutter build appbundle --release
```

### Hasil Pemeriksaan Asli
- `dart format --output=none --set-exit-if-changed .` → **Lulus** (`Formatted 46 files (0 changed)`)
- `flutter analyze --no-pub --fatal-infos` → **Lulus** (`No issues found!`, `9.6s`)
- `flutter test --no-pub --coverage` → **Lulus** (`00:27 +48: All tests passed!`, Line Coverage **`891 / 1.367` = `65,18%`**)
- `flutter build appbundle --release` → **Lulus** (`build/app/outputs/bundle/release/app-release.aab`, `49.8 MB`)
- **Uji Perusakan Fitur (11 Mutasi pada 8 File Test)** → **11/11 Gagal (`ExitCode: 1`)** saat fitur dirusak (termasuk `TelemetrySanitizer`, `PlatformDispatcher.instance.onError` return `true`, event `beta_feedback_sent`, tombol `beta_feedback_button`, validasi `AddNote`, error handling `NotesNotifier` & `NotesPage`, `SensitiveDataFilter`, cache SWR, dan `autoDispose`), lalu dipulihkan kembali.

---

## Ringkasan Implementasi Deployment & Monitoring

1. **Versioning & Signing Aman (`android/app/build.gradle.kts`, `pubspec.yaml`)**:
   - Versi di `pubspec.yaml` saat ini masih `1.0.0+1` (usulan versi rilis beta berikutnya: **`1.1.0+2`**, menunggu persetujuan Anda).
   - `android/app/build.gradle.kts` mendukung pemuatan `android/key.properties` dengan `upload-keystore.jks` yang disimpan **di luar repository**, serta fallback ke `debug` signing bila `key.properties` belum tersedia.
2. **Global Error Guard & Telemetry Bebas PII (`lib/core/telemetry/app_telemetry.dart`, `lib/main.dart`)**:
   - `AppErrorMonitoring.install(...)` memasang `FlutterError.onError` dan `PlatformDispatcher.instance.onError` (mengembalikan `true`) pada startup di `main.dart`, lengkap dengan konteks `kAppVersion`.
   - `TelemetrySanitizer` membuang key sensitif (`email`, `token`, `api_key`, `user_id`, `nik`, `phone`, `body`, `password`) dan menyamarkan pola PII sebelum dicatat.
   - Tombol **Kirim Sinyal Beta** (`Key('beta_feedback_button')`) di `NotesPage` mengirim event non-sensitif `beta_feedback_sent` dengan parameter `{'screen_name': 'home', 'app_version': '1.0.0+1'}`.
3. **Demonstrasi Alternatif & Keterbatasan**:
   - Karena paket `firebase_crashlytics` / `firebase_analytics`, CLI `flutterfire`, akses `pub.dev`, dan proyek Firebase Console/Play Console tidak tersedia di lingkungan sandbox, kode berjalan memakai demonstrasi lokal `InMemoryCrashReporter` & `InMemoryAnalyticsTracker` dan siap disambungkan ke FlutterFire dengan panduan resmi di [docs/telemetry-plan.md](docs/telemetry-plan.md).
4. **Panduan Analisis Log Berbantuan AI**:
   - Seluruh API key, token, email, NIK, ID pengguna, URL privat, dan isi form wajib disamarkan sebelum menempelkan log ke AI, diikuti hipotesis berbasis stack trace, langkah reproduksi, dan verifikasi lewat test/kode (detail di [docs/release-report.md](docs/release-report.md)).

---

## Placeholder Bukti Asli (Diisi Setelah Rilis Beta & Dashboard)

- **Link Internal Testing / Firebase App Distribution**: `[TODO: tempel link opt-in khusus tester]`
- **Screenshot Play Console / App Distribution**: `[TODO: lampirkan screenshots/distribution-release.png]`
- **Screenshot Firebase Analytics & Crashlytics**: `[TODO: lampirkan screenshots/analytics-event.png & screenshots/crashlytics-dashboard.png]`
- **Keputusan Triage & Ringkasan Temuan Tester**: `[TODO: isi tabel triage di docs/release-report.md]`

---

## Pertanyaan Refleksi

### 1. Bukti apa yang diperlukan sebelum memperluas distribusi beta?
Sebelum distribusi beta diperluas ke lebih banyak pengguna atau naik ke tahap produksi, diperlukan bukti objektif dari hasil verifikasi lokal maupun pemantauan perangkat nyata:
- **Kualitas build dan pengujian lokal**: kode lulus `dart format`, `flutter analyze --fatal-infos`, `flutter test --coverage` (saat ini 48/48 test lulus dengan coverage `65,18%`), serta build rilis (`app-release.aab`) yang ditandatangani dengan keystore rilis di luar repository (bukan `debug` signing).
- **Verifikasi telemetry end-to-end**: setelah terhubung ke Firebase (`flutterfire configure`), event non-sensitif seperti `beta_feedback_sent` (`screen_name: 'home'`, `app_version`) harus benar-benar muncul di DebugView/Analytics, laporan error *non-fatal* maupun simulasi *fatal* di build uji harus terbaca di Crashlytics dengan stack trace yang jelas (ter-deobfuscate bila diperlukan), dan sudah diaudit agar bebas data pribadi.
- **Metrik stabilitas dan umpan balik tester internal**: *crash-free users* dan *crash-free sessions* berada di atas ambang aman (≥ `99,0%`), tidak ada crash fatal atau bug pemblokir pada alur utama (buka daftar catatan, simpan lokal, navigasi detail), serta catatan temuan tester awal sudah ditinjau di tabel triage.

### 2. Bagaimana memutuskan menahan atau melanjutkan rilis?
Keputusan menahan (*hold*), melakukan *rollback*, atau melanjutkan rilis diambil berbasis metrik dan dampak ke pengguna, bukan perkiraan semata:
- **Lanjutkan distribusi** jika *crash-free users* dan *crash-free sessions* ≥ `99,0%`, tidak ada issue fatal baru pada alur inti, audit log/telemetry bersih dari kebocoran data sensitif, serta seluruh laporan tester internal bersifat minor atau sudah terverifikasi selesai.
- **Tahan perluasan (*hold*)** jika *crash-free users* atau *crash-free sessions* turun di bawah `99,0%`, ditemukan bug/crash fatal pada alur utama, terjadi UI membeku, atau terdeteksi kebocoran kredensial/PII di log Analytics, Crashlytics, maupun request jaringan.
- **Lakukan *rollback* / hentikan rollout** jika crash fatal berdampak pada lebih dari `5%` pengguna uji, terjadi *crash on launch* di OS target (`minSdk >= 23`), atau muncul risiko kehilangan data lokal (SQLite / secure storage). Rilis dihentikan segera di Play Console/App Distribution lalu diikuti perbaikan dengan `versionCode` lebih tinggi.

### 3. Data apa yang tidak perlu dikirim ke layanan monitoring?
Data pribadi, kredensial, dan isi sensitif pengguna tidak boleh dikirim ke layanan monitoring/analytics karena tidak diperlukan untuk mendiagnosis bug dan berisiko melanggar privasi:
- **Kredensial dan rahasia**: API key (misalnya Gemini API key), token autentikasi/bearer, password, dan secret aplikasi.
- **Identitas pribadi pengguna (PII)**: alamat email, NIK, NIM/user ID, dan nomor telepon.
- **Konten pribadi pengguna**: isi catatan (`note_title`, `note_body`, `body`), isi form, maupun pesan/pertanyaan chat AI (`message`, `query`, `content`).
- **Informasi jaringan sensitif**: URL privat/internal atau header otorisasi.

Pada proyek ini hal tersebut dijaga melalui `TelemetrySanitizer` yang membuang key terlarang dan menyamarkan pola email/NIK/telepon menjadi `[REDACTED_EMAIL]`, `[REDACTED_NIK]`, atau `[REDACTED_PHONE]`, sehingga yang dikirim cukup konteks teknis anonim seperti `screen_name`, `app_version`, jenis exception, dan stack trace.
