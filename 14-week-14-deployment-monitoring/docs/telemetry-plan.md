# Rencana Telemetry, Firebase Crashlytics, & Analytics (`telemetry-plan.md`)

Dokumen ini menjelaskan arsitektur monitoring error (*Crashlytics*) dan pelacakan event non-sensitif (*Analytics*) sesuai panduan resmi FlutterFire, sekaligus mendokumentasikan implementasi demonstrasi lokal ketika layanan live Firebase belum terhubung di lingkungan sandbox.

---

## 1. Implementasi Saat Ini & Keterbatasan Sandbox

- Pada lingkungan kerja saat ini, `firebase_crashlytics` dan `firebase_analytics` belum tersedia di pub cache offline (dan koneksi ke `pub.dev` diblokir oleh pemeriksaan SSL proxy lingkungan), serta belum ada proyek Firebase Console yang ditautkan via `flutterfire configure`.
- Oleh karena itu, kode di `lib/core/telemetry/app_telemetry.dart` dan `lib/main.dart` menerapkan kontrak resmi yang **dapat dikompilasi dan diuji penuh secara offline**:
  - `AppErrorMonitoring.install(...)` memasang `FlutterError.onError` dan `PlatformDispatcher.instance.onError` (mengembalikan `true`) pada startup di `main.dart`.
  - `InMemoryCrashReporter` dan `InMemoryAnalyticsTracker` menjadi demonstrasi lokal aman yang mencatat error/event tersanitasi beserta `kAppVersion` (`1.0.0+1`), siap diganti ke `FirebaseCrashlytics.instance` dan `FirebaseAnalytics.instance` pada satu titik tanpa mengubah UI/test lain.

---

## 2. Panduan Resmi Menghubungkan ke Firebase (FlutterFire)

Jalankan langkah berikut di terminal lokal Anda (dengan akses internet & akun Firebase Console):

### Langkah 1 — Tambahkan Paket & Konfigurasi FlutterFire CLI
```bash
cd 14-week-14-deployment-monitoring
flutter pub add firebase_core firebase_crashlytics firebase_analytics
dart pub global activate flutterfire_cli
flutterfire configure
```

### Langkah 2 — Konfigurasi Android Gradle (Kotlin DSL Terbaru)
`flutterfire configure` akan menghasilkan `android/app/google-services.json` dan `lib/firebase_options.dart`. Pastikan plugin Gradle pada project Android sesuai dokumentasi resmi FlutterFire:

1. **`android/settings.gradle.kts`** (blok `plugins { ... }`):
   ```kotlin
   plugins {
       id("dev.flutter.flutter-plugin-loader") version "1.0.0"
       id("com.android.application") version "9.1.0" apply false
       id("org.jetbrains.kotlin.android") version "2.4.0" apply false
       id("com.google.gms.google-services") version "4.4.2" apply false
       id("com.google.firebase.crashlytics") version "3.0.2" apply false
   }
   ```
2. **`android/app/build.gradle.kts`** (blok `plugins { ... }`):
   ```kotlin
   plugins {
       id("com.android.application")
       id("org.jetbrains.kotlin.android")
       id("dev.flutter.flutter-gradle-plugin")
       id("com.google.gms.google-services")
       id("com.google.firebase.crashlytics")
   }
   ```

### Langkah 3 — Pemasangan di `lib/main.dart`
```dart
import 'dart:ui'; // Wajib untuk PlatformDispatcher saat tidak mengimpor foundation.dart

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Opsional: sertakan versi aplikasi sebagai custom key non-sensitif
  await FirebaseCrashlytics.instance.setCustomKey('app_version', '1.0.0+1');

  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  runApp(const MyApp());
}
```

### Evaluasi Keamanan Commit: `google-services.json` & `firebase_options.dart`
- **Apakah aman di-commit untuk repo ini?**
  - Secara desain Firebase, API key publik di dalam `google-services.json` dan `firebase_options.dart` hanyalah pengidentifikasi proyek klien (bukan admin credential), dan secara default FlutterFire menganggapnya aman untuk proyek privat/internal **selama** *Firebase Security Rules* (Firestore/Storage) dan *App Check* aktif serta API key tersebut dibatasi di Google Cloud Console.
  - **Namun untuk repository tugas/publik GitHub ini**, disarankan membatasi/mengecualikan file konfigurasi proyek pribadi (`google-services.json` / `firebase_options.dart`) atau tidak mencampur kredensial proyek Google Cloud pribadi ke repo publik, agar tidak disalahgunakan untuk menembak kuota proyek Firebase milik pribadi. Di `.gitignore` proyek ini, `/lib/firebase_options.dart` sudah di-ignore secara eksplisit.

---

## 3. Spesifikasi Event Analytics Non-Sensitif

Event tunggal yang diimplementasikan pada tombol **Kirim Sinyal Beta** (`Key('beta_feedback_button')`) di `AppBar` halaman utama (`NotesPage`):

| Nama Event | Parameter | Tipe | Arti & Tujuan |
| :--- | :--- | :--- | :--- |
| **`beta_feedback_sent`** | `screen_name` | `String` (`'home'`) | Menandai bahwa pengguna beta menekan sinyal umpan balik pada layar beranda Catatan, untuk mengukur tingkat keterlibatan uji beta per versi. |
| **`beta_feedback_sent`** | `app_version` | `String` (`'1.0.0+1'`) | Mengidentifikasi versi & build kandidat rilis beta yang dipakai tanpa mengumpulkan pengenal perangkat/pengguna. |

---

## 4. Daftar Data yang Sengaja TIDAK Dikirim (Kebijakan Privasi)

Sesuai aturan privasi dan dijamin oleh `TelemetrySanitizer` (`lib/core/telemetry/app_telemetry.dart`):
1. **Alamat email** (`email`, `e_mail`, atau string berpola email).
2. **Token, password, secret, & API key Gemini** (`token`, `apikey`, `api_key`, `password`, `secret`).
3. **ID pengguna / NIM / NIK / nomor telepon** (`userid`, `user_id`, `uid`, `nik`, `phone`, `telepon`, `no_hp`, serta regex 16-digit NIK & nomor telepon).
4. **Isi form / catatan / pertanyaan chat AI** (`body`, `content`, `message`, `query`, `note_title`, `note_body`, `form_text`).
5. **URL privat atau header otorisasi**.

Semua kunci terlarang dibuang oleh `TelemetrySanitizer.sanitizeParameters`, dan string apa pun yang kebetulan memuat pola email/NIK/telepon disamarkan menjadi `[REDACTED_EMAIL]`, `[REDACTED_NIK]`, atau `[REDACTED_PHONE]`.
