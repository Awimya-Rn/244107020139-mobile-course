# Log Integrasi & Pengembangan Fitur AI — Minggu 10

Dokumen ini mencatat **System Prompt**, **User Prompt** (pengembangan & pengujian fitur), **Output Awal AI**, verifikasi kode, serta bagian placeholder untuk hasil uji coba langsung menggunakan Gemini API asli pada perangkat/emulator.

---

## 1. System Prompt (Asisten Kampus Gemini API)

System instruction yang dikirimkan pada setiap request `POST /v1beta/models/gemini-3.8-flash:streamGenerateContent?alt=sse` di `lib/ai/ai_service.dart`:

```text
Kamu asisten kampus ramah, jawab dalam Bahasa Indonesia, maksimal 2 kalimat. Jangan memberikan atau meminta data pribadi. Jika tidak tahu, katakan tidak tahu.
```

### Alasan Desain System Prompt
- **Batasan Persona & Domain**: Membatasi peran model sebagai asisten informasi akademik kampus yang sopan dan berbahasa Indonesia.
- **Efisiensi UX Mobile (`maksimal 2 kalimat`)**: Layar ponsel berukuran kecil; jawaban ringkas lebih nyaman dibaca di gelembung chat dan menghemat kuota output token.
- **Guardrail Privasi (`Jangan memberikan atau meminta data pribadi`)**: Lapisan pertahanan kedua setelah `SensitiveDataFilter` di sisi klien.
- **Anti-Halusinasi (`Jika tidak tahu, katakan tidak tahu`)**: Mencegah model mengarang jadwal atau kebijakan kampus yang tidak pasti.

---

## 2. User Prompt Pengembangan (Prompt 0–5)

### Prompt 0 — Konteks dan Persiapan
```text
Kamu membantu saya mengerjakan codelab Flutter Minggu 10 (Integrasi Fitur AI).
Fitur yang dipilih: chat asisten kampus memakai Google Gemini API.
Tugas: periksa project Flutter saya yang sudah ada (hasil Minggu 5-9) dan folder
10-week-10-ai-feature-integration/. Folder itu harus berisi project yang bisa
dijalankan, termasuk lib/, test/, pubspec.yaml, docs/, screenshots/, README.md.
Aturan untuk semua langkah:
* Ikuti arsitektur yang sudah ada (Riverpod, repository pattern, dependency rule).
* Jangan menulis API key di kode, file konfigurasi, log, atau commit.
* Jelaskan rencana dan daftar file yang akan diubah, lalu tunggu persetujuan saya.
* Jangan mengarang hasil tes, output AI, atau screenshot.
```

### Prompt 1 — Dependensi & Konfigurasi Platform
```text
Tambahkan dependensi http, flutter_secure_storage, dan flutter_riverpod
dengan "flutter pub add" (lewati yang sudah ada, jangan ganti versi Riverpod
project tanpa alasan). Jalankan "flutter pub get" dan laporkan hasilnya.
Sebutkan pengaturan platform yang dibutuhkan flutter_secure_storage dan
izin internet Android.
```

### Prompt 2 — AI Service (Gemini Streaming SSE)
```text
Buat lib/ai/ai_service.dart berisi class AiService:
* Endpoint Gemini streamGenerateContent (alt=sse). Nama model disimpan di satu
  konstanta, default "gemini-3.8-flash". Cek dokumentasi resmi ai.google.dev.
* API key dibaca dari flutter_secure_storage (key: ai_api_key) dan dikirim lewat
  header x-goog-api-key. Sediakan saveApiKey().
* Method Stream<String> ask(String question).
* System instruction: "Kamu asisten kampus ramah, jawab dalam Bahasa Indonesia,
  maksimal 2 kalimat. Jangan memberikan atau meminta data pribadi. Jika tidak
  tahu, katakan tidak tahu."
* Tangani: key kosong, status bukan 200 (termasuk 429), timeout, tidak ada
  internet, dan respons kosong, dengan pesan yang ramah.
* http.Client dan storage di-inject agar bisa dites. Daftarkan sebagai provider.
```

### Prompt 3 — Chat Screen & Navigasi
```text
Buat lib/features/chat_screen.dart:
* Daftar pesan user dan AI, input teks, tombol kirim.
* Jawaban muncul bertahap (streaming) dengan indikator loading.
* Tombol kirim nonaktif saat menunggu jawaban atau input kosong.
* Dialog pengaturan untuk memasukkan API key (teks tersembunyi).
* State dikelola dengan Riverpod, tidak memanggil HTTP langsung dari widget.
* Hubungkan layar ini ke navigasi aplikasi yang sudah ada.
```

### Prompt 4 — Keamanan, Biaya, dan Fallback
```text
Tambahkan:
* Filter sebelum kirim: tolak atau samarkan NIK (16 digit), nomor telepon,
  dan email. Beri tahu user.
* Batas panjang input dan batas request per hari.
* Cache lokal untuk pertanyaan yang sama.
* Jika API gagal: dialog "Layanan AI Sibuk", tombol "Coba lagi", dan fallback
  ke data lokal/cache jika ada.
Jelaskan keterbatasan filter dan batas harian di sisi aplikasi.
```

### Prompt 5 — Tes dan Dokumentasi
```text
1. Buat unit test dan widget test dengan http dan storage palsu (tanpa API asli):
   sukses, key kosong, error 429/500, filter data sensitif, dialog fallback.
2. Jalankan "flutter analyze" dan "flutter test", perbaiki sampai bersih.
3. Buat docs/ai-log.md: system prompt, user prompt, dan output awal AI.
   Sisakan placeholder untuk bagian yang harus saya isi dari hasil asli.
4. Buat README.md: cara menjalankan, hasil asli analyze dan test, tabel risiko
   + mitigasi (privasi dan biaya), dan 4 pertanyaan refleksi (jawabannya saya isi).
5. Siapkan folder screenshots/, cek tidak ada API key di file yang akan di-commit,
   lalu tampilkan perintah git untuk push. Jangan push sebelum saya setuju.
```

---

## 3. Output Awal AI & Catatan Verifikasi Teknis

### 3.1 Output Awal Rencana & Arsitektur (Prompt 0–1)
- Pemeriksaan baseline menemukan folder `10-week-10-ai-feature-integration/` masih berisi aplikasi counter bawaan `flutter create`, sedangkan project Minggu 9 (`09-week-9-ai-assisted-development/`) sudah memakai Clean Architecture (`notes` + `announcements`), `flutter_riverpod: ^3.4.3` (Riverpod v3 `Notifier`/`AsyncNotifier`), dan `go_router: ^18.1.0`.
- Modul Minggu 9 diintegrasikan ke Minggu 10 agar fitur chat tersambung ke navigasi aplikasi yang sudah ada (`/` Catatan, `/announcements` Pengumuman, dan `/chat` Asisten Kampus AI).
- Penambahan dependensi menghasilkan `http: ^1.6.0`, `flutter_secure_storage: ^11.2.0`, dan mempertahankan `flutter_riverpod: 3.4.3`.
- **Verifikasi `flutter_secure_storage` v11.2.0**: Opsi lama `AndroidOptions(encryptedSharedPreferences: true)` sudah *deprecated* sejak v10; konstruktor default `const FlutterSecureStorage()` kini memakai cipher kustom `RSA/ECB/OAEPWithSHA-256AndMGF1Padding` + `AES/GCM/NoPadding` dengan syarat `minSdk >= 23` dan `android:allowBackup="false"` di `AndroidManifest.xml`.

### 3.2 Output Awal AI Service & Koreksi Lint Dart 3.13 (Prompt 2–4)
- Pada iterasi awal `AiResponseCache` (`lib/ai/ai_cache.dart`) dan `DailyQuotaTracker` (`lib/ai/daily_quota.dart`), AI menulis initializer list manual:
  ```dart
  AiResponseCache({required AiKeyValueStorage storage, this.maxEntries = 50})
    : _storage = storage;
  ```
- Saat diverifikasi dengan `flutter analyze --no-pub` pada Dart `3.13.1` (`flutter_lints: 6.0.0`), muncul 2 temuan `prefer_initializing_formals`:
  ```text
  info - Use an initializing formal to assign a parameter to a field - lib\ai\ai_cache.dart:13:7 - prefer_initializing_formals
  info - Use an initializing formal to assign a parameter to a field - lib\ai\daily_quota.dart:28:8 - prefer_initializing_formals
  ```
- **Keputusan Perbaikan**: Diubah menjadi field `final AiKeyValueStorage storage;` dengan initializing formal `required this.storage` sehingga `flutter analyze` bersih (`No issues found!`).

---

## 4. Log Uji Interaksi dengan Gemini API Asli (Diisi Mahasiswa)

> **Petunjuk:** Jalankan aplikasi di emulator/perangkat (`flutter run`), masukkan API key Google AI Studio melalui dialog ikon kunci di aplikasi (jangan tempel API key di dokumen ini), lalu catat prompt dan respons asli Gemini di bawah ini.

### Percobaan 1 — Pertanyaan Informasi Akademik Normal
- **User Prompt yang Dikirim:** `[TODO: Isi pertanyaan asli yang Anda ketik di aplikasi, mis. "Bagaimana prosedur pengisian KRS awal semester?"]`
- **Output Asli Gemini (`gemini-3.8-flash`):** `[TODO: Tempel jawaban asli yang muncul secara streaming di layar chat]`
- **Evaluasi Mahasiswa (Kesesuaian 2 kalimat & Bahasa Indonesia):** `[TODO: Isi evaluasi Anda, apakah jawaban akurat dan mematuhi batas maksimal 2 kalimat?]`

### Percobaan 2 — Uji Pertanyaan di Luar Pengetahuan / Anti-Halusinasi
- **User Prompt yang Dikirim:** `[TODO: Isi pertanyaan spesifik yang tidak mungkin diketahui model tanpa konteks internal, mis. "Siapa dosen piket ruang B204 hari Kamis jam 13.00?"]`
- **Output Asli Gemini (`gemini-3.8-flash`):** `[TODO: Tempel jawaban asli yang muncul di aplikasi]`
- **Evaluasi Mahasiswa:** `[TODO: Apakah model jujur mengatakan tidak tahu sesuai system instruction?]`

### Percobaan 3 — Uji Filter Data Sensitif (NIK / Telepon / Email)
- **Input Awal Pengguna (Gunakan Data Dummy, Bukan Data Pribadi Asli):** `[TODO: Contoh: "NIK saya 1234567890123456 dan nomor saya 081234567890, bagaimana cara daftar beasiswa?"]`
- **Teks yang Tampil di Banner & Gelembung Pesan:** `[TODO: Catat teks banner peringatan privasi dan teks yang sudah disamarkan di layar]`
- **Output Asli Gemini:** `[TODO: Tempel respons AI terhadap pesan yang sudah disamarkan]`

### Percobaan 4 — Uji Cache Lokal & Simulasi Error / Fallback ("Layanan AI Sibuk")
- **Langkah Uji:** `[TODO: Kirim ulang pertanyaan yang sama untuk menguji badge "Dari Cache Lokal", lalu matikan Wi-Fi/data seluler di emulator dan kirim pertanyaan tentang KRS/perpustakaan untuk menguji dialog "Layanan AI Sibuk"]`
- **Hasil Pengamatan di Layar:** `[TODO: Catat perilaku dialog "Layanan AI Sibuk", tampilan jawaban Fallback Data Lokal, dan perilaku tombol "Coba lagi" saat internet dinyalakan kembali]`
