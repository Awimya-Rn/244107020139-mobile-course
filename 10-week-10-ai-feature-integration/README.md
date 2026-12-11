# Campus Assistant & Clean Notes — Minggu 10: Integrasi Fitur AI

Proyek ini mengintegrasikan fitur **Chat Asisten Kampus berbasis Google Gemini API (`streamGenerateContent` SSE)** ke dalam aplikasi Flutter berarsitektur *feature-first Clean Architecture* + **Riverpod v3** hasil Minggu 5–9.

Log pengembangan berbantuan AI (System Prompt, User Prompt, Output Awal AI, dan template uji API asli) terdokumentasi di [docs/ai-log.md](docs/ai-log.md).

---

## Fitur Utama

1. **Streaming Chat Asisten Kampus (`lib/ai/ai_service.dart` & `lib/features/chat_screen.dart`)**:
   - Menggunakan endpoint resmi `POST https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:streamGenerateContent?alt=sse` dengan autentikasi header `x-goog-api-key` (bukan parameter URL).
   - Jawaban ditampilkan secara bertahap (*progressive streaming*) lengkap dengan indikator *loading* dan penonaktifan tombol kirim saat input kosong atau saat menunggu respons.
   - Terhubung ke navigasi utama `GoRouter` (`/` Catatan, `/announcements` Pengumuman, dan `/chat` Asisten Kampus AI).
2. **Penyimpanan API Key Aman (`flutter_secure_storage`)**:
   - Pengguna memasukkan Gemini API key melalui dialog pengaturan dengan teks tersembunyi (`obscureText: true`).
   - API key disimpan terenkripsi di perangkat pada key `ai_api_key` dan **tidak pernah** ditulis di kode sumber, file konfigurasi, log, atau commit Git.
3. **Perlindungan Privasi, Pengendalian Biaya, & Fallback Lokal**:
   - **Filter PII Sebelum Kirim (`lib/ai/sensitive_filter.dart`)**: Mendeteksi dan menyamarkan NIK (16 digit), nomor telepon, serta alamat email sebelum dikirim ke jaringan, disertai banner pemberitahuan ke pengguna.
   - **Batas Input & Kuota Harian (`lib/ai/daily_quota.dart`)**: Membatasi panjang pertanyaan maksimal `300` karakter dan maksimal `20` request API per hari.
   - **Cache Lokal (`lib/ai/ai_cache.dart`)**: Pertanyaan yang sama dijawab instan dari cache lokal tanpa memotong kuota harian atau biaya token API.
   - **Dialog `"Layanan AI Sibuk"` & Fallback (`lib/ai/campus_fallback.dart`)**: Ketika API gagal (429, 5xx, timeout, tidak ada internet, atau respons kosong), aplikasi menampilkan dialog **"Layanan AI Sibuk"** dengan tombol **"Coba lagi"** serta menyediakan jawaban darurat dari cache serupa atau basis data FAQ kampus lokal jika tersedia.

---

## Pengaturan Platform (`flutter_secure_storage` & Izin Internet)

1. **Izin Internet Android (`android/app/src/main/AndroidManifest.xml`)**:
   - Wajib menambahkan `<uses-permission android:name="android.permission.INTERNET"/>` sebelum blok `<application>` agar rilis APK dapat membuka koneksi HTTPS ke `generativelanguage.googleapis.com`.
2. **Konfigurasi `flutter_secure_storage` (`^11.2.0`) per Platform**:
   - **Android**:
     - Membutuhkan `minSdk >= 23` (Android 6.0+) di `android/app/build.gradle.kts` untuk enkripsi default `RSA/ECB/OAEPWithSHA-256AndMGF1Padding` + `AES/GCM/NoPadding` (catatan: `encryptedSharedPreferences` dari Jetpack Security sudah *deprecated* sejak v10).
     - Disarankan menonaktifkan Auto Backup (`android:allowBackup="false"` pada `<application>` di `AndroidManifest.xml`) atau mengecualikan SharedPreferences plugin agar tidak memicu `InvalidKeyException` ketika data dipulihkan ke perangkat baru tanpa kunci Keystore asal.
   - **iOS & macOS**:
     - Menggunakan Apple Keychain; membutuhkan capability *Keychain Sharing* (`keychain-access-groups` pada `DebugProfile.entitlements` dan `Release.entitlements`), atau `MacOsOptions(usesDataProtectionKeychain: false)` pada macOS tanpa *provisioning profile*.
   - **Linux**: Membutuhkan paket sistem `libsecret-1-0` dan `libsecret-1-dev`.
   - **Windows**: Membutuhkan komponen *C++ ATL* pada Visual Studio Build Tools.
   - **Web**: Menggunakan WebCrypto dan hanya bekerja pada konteks aman (`HTTPS` atau `localhost`).

---

## Keterbatasan Filter Sisi-Klien & Kuota Harian Aplikasi

- **Keterbatasan Filter PII (`RegExp`) di Sisi Aplikasi**:
  - Pola regex efektif menangkap format terstruktur (NIK 16 digit, nomor telepon standar, dan format email), tetapi **tidak memahami konteks semantik**. Pengguna masih dapat menulis angka dengan ejaan huruf (*"nol delapan satu dua..."*), format tidak lazim, atau jenis data sensitif bebas seperti alamat rumah lengkap, nama ibu kandung, atau kata sandi.
  - Oleh karena itu, filter klien harus dipadukan dengan peringatan UI, instruksi sistem (*system prompt*), dan kebijakan tanpa penyimpanan log sensitif di server.
- **Keterbatasan Batas Harian & Penyimpanan Key di Sisi Aplikasi**:
  - Kuota harian (`DailyQuotaTracker`) disimpan di penyimpanan lokal perangkat, sehingga pengguna dapat me-reset hitungan dengan menghapus data aplikasi (*clear storage*), menginstal ulang aplikasi, atau memodifikasi jam sistem perangkat.
  - Untuk aplikasi produksi komersial, API key dan penegakan *rate-limit* / kuota biaya wajib ditempatkan pada **backend proxy / gateway** milik pengembang yang memverifikasi identitas akun pengguna, bukan semata-mata di sisi klien.

---

## Tabel Risiko dan Mitigasi (Privasi & Biaya)

| Kategori | Risiko | Dampak | Mitigasi yang Diterapkan |
| :--- | :--- | :--- | :--- |
| **Privasi** | Pengguna mengetik data identitas pribadi (NIK, nomor HP, email) di kolom chat | Data pribadi terkirim ke server pihak ketiga (LLM eksternal) | `SensitiveDataFilter` memindai & menyamarkan NIK 16 digit, nomor telepon, dan email menjadi placeholder (`[NIK DISAMARKAN]`, dll.) sebelum request HTTP dibuat + menampilkan banner notifikasi ke pengguna. |
| **Privasi** | Kebocoran API key di repositori Git, URL log, atau layar | Penyalahgunaan kredensial oleh pihak tidak berwenang | Key diinput pengguna lewat `TextField(obscureText: true)`, disimpan terenkripsi di `flutter_secure_storage` (`ai_api_key`), dikirim via header `x-goog-api-key` (bukan query URL), dan diuji bebas rahasia sebelum commit. |
| **Privasi** | Model meminta data pribadi atau mengarang informasi kampus palsu | Pengguna tertipu memberikan data sensitif atau salah jadwal | `system_instruction` melarang model meminta/memberi data pribadi dan mewajibkan menjawab *"tidak tahu"* bila informasi tidak diketahui. |
| **Biaya** | Pengiriman prompt sangat panjang atau spam klik berulang | Pembengkakan konsumsi input/output token dan error `429` | Batas input maksimal `300` karakter, `maxOutputTokens: 256`, instruksi maksimal 2 kalimat, penonaktifan tombol kirim saat `isLoading`, serta batas kuota `20` request/hari. |
| **Biaya & Ketersediaan** | Pertanyaan populer ditanyakan berulang kali atau layanan AI sedang gangguan (`429`/`5xx`/offline) | Pemborosan kuota API dan pengalaman pengguna terputus | `AiResponseCache` melayani pertanyaan identik langsung dari cache lokal tanpa request jaringan, ditambah dialog **"Layanan AI Sibuk"** dengan tombol **"Coba lagi"** dan fallback FAQ kampus lokal (`CampusLocalFallback`). |

---

## Cara Menjalankan

Pastikan berada pada folder `10-week-10-ai-feature-integration/`:

```bash
cd 10-week-10-ai-feature-integration
flutter pub get
flutter analyze
flutter test
flutter run
```

Langkah penggunaan fitur AI di aplikasi:
1. Buka aplikasi, lalu ketuk ikon robot (**Asisten Kampus AI**) di kanan atas halaman **Catatan** atau **Pengumuman**.
2. Ketuk ikon kunci (**Pengaturan API Key**) di pojok kanan atas layar chat, masukkan Gemini API key dari Google AI Studio, lalu tekan **Simpan**.
3. Ketik pertanyaan seputar kampus dan tekan tombol **Kirim**.

---

## Hasil Asli `flutter analyze` dan `flutter test`

### 1. Hasil Asli `dart format` & `flutter analyze`
```text
$ dart format --set-exit-if-changed lib test
Formatted 34 files (0 changed) in 0.23 seconds.

$ flutter analyze --no-pub
Analyzing 10-week-10-ai-feature-integration...
No issues found! (ran in 8.8s)
```

### 2. Hasil Asli `flutter test`
Pada terminal di dalam lingkungan sandbox AI assistant, runner `flutter_tester.exe` membuka koneksi WebSocket loopback `http://127.0.0.1:<port>` yang ditolak oleh proxy lingkungan (`HTTP 403`), dicatat apa adanya sesuai aturan kejujuran verifikasi:

```text
$ flutter test
00:00 +0: loading .../10-week-10-ai-feature-integration/test/ai_service_test.dart
Shell: Exception: WebSocketException: Connection to 'http://127.0.0.1:61557#' was not upgraded to websocket, HTTP status code: 403
00:00 +0 -2: Some tests failed.
```

> **`[TODO: Jalankan "flutter test" pada terminal lokal Anda (VS Code / PowerShell biasa di luar sandbox AI), lalu ganti blok di bawah dengan output kelulusan asli Anda]`**
> ```text
> [TODO: Tempel hasil asli "flutter test" dari terminal lokal Anda di sini]
> ```

---

## Screenshot Aplikasi

### 1. Beranda, Chat Offline, dan Pengaturan Privasi
<table>
  <tr>
    <th>Beranda</th>
    <th>Chat Offline</th>
    <th>Jawaban Offline / Fallback</th>
  </tr>
  <tr>
    <td><img src="screenshots/01_home.png" width="220" alt="Beranda aplikasi"></td>
    <td><img src="screenshots/02_chat_offline.png" width="220" alt="Layar chat kondisi offline"></td>
    <td><img src="screenshots/03_offline_answer.png" width="220" alt="Jawaban offline atau fallback"></td>
  </tr>
  <tr>
    <th>Pengaturan API Key</th>
    <th>Validasi Privasi (PII)</th>
    <th>Sumber Gambar</th>
  </tr>
  <tr>
    <td><img src="screenshots/04_api_settings.png" width="220" alt="Dialog pengaturan API key"></td>
    <td><img src="screenshots/05_privacy_validation.png" width="220" alt="Validasi dan filter data sensitif"></td>
    <td><img src="screenshots/06_image_sources.png" width="220" alt="Pilihan sumber gambar"></td>
  </tr>
</table>

### 2. Voice, Persetujuan Media, dan Uji Fixture (Loading, Streaming, Cache, Kuota)
<table>
  <tr>
    <th>Voice Siap</th>
    <th>Merekam Suara</th>
    <th>Persetujuan Media</th>
  </tr>
  <tr>
    <td><img src="screenshots/07_voice_ready.png" width="220" alt="Input suara siap"></td>
    <td><img src="screenshots/08_recording.png" width="220" alt="Proses merekam suara"></td>
    <td><img src="screenshots/09_media_consent.png" width="220" alt="Dialog persetujuan media"></td>
  </tr>
  <tr>
    <th>Loading (Fixture)</th>
    <th>Streaming (Fixture)</th>
    <th>Cache Lokal (Fixture)</th>
  </tr>
  <tr>
    <td><img src="screenshots/10_loading_fixture.png" width="220" alt="Indikator loading fixture"></td>
    <td><img src="screenshots/11_streaming_fixture.png" width="220" alt="Jawaban streaming fixture"></td>
    <td><img src="screenshots/12_cache_fixture.png" width="220" alt="Jawaban dari cache lokal"></td>
  </tr>
  <tr>
    <th>Kuota & Fallback (Fixture)</th>
    <th colspan="2"></th>
  </tr>
  <tr>
    <td><img src="screenshots/13_quota_fallback_fixture.png" width="220" alt="Kuota habis dan fallback lokal"></td>
    <td colspan="2"></td>
  </tr>
</table>

### 3. Uji Live Gemini API (Chat, OCR, dan Pemahaman Gambar)
<table>
  <tr>
    <th>Live Gemini Chat</th>
    <th>Live OCR</th>
    <th>Live Image Understanding</th>
  </tr>
  <tr>
    <td><img src="screenshots/14_live_gemini_chat.png" width="220" alt="Chat langsung dengan Gemini API"></td>
    <td><img src="screenshots/15_live_ocr.png" width="220" alt="Uji langsung OCR Gemini"></td>
    <td><img src="screenshots/16_live_image_understanding.png" width="220" alt="Uji langsung pemahaman gambar Gemini"></td>
  </tr>
</table>

---

## Pertanyaan Refleksi

### 1. Fitur AI mana yang diintegrasikan dan mengapa?
Fitur yang diintegrasikan adalah **Chat Asisten Kampus** berbasis Google Gemini API (`gemini-3.8-flash` dengan endpoint `streamGenerateContent?alt=sse`). Fitur ini dipilih karena mahasiswa sering membutuhkan jawaban cepat seputar informasi akademik umum (seperti KRS, UKT, perpustakaan, jadwal, dan beasiswa) dalam format tanya-jawab Bahasa Indonesia yang ringkas langsung dari aplikasi catatan dan pengumuman kampus.

### 2. Bagaimana melindungi privasi pengguna?
Privasi dilindungi secara berlapis:
- **Filter PII sebelum kirim (`SensitiveDataFilter`)**: Mendeteksi dan menyamarkan NIK (16 digit), nomor telepon, dan alamat email menjadi placeholder (`[NIK DISAMARKAN]`, `[TELEPON DISAMARKAN]`, `[EMAIL DISAMARKAN]`) sebelum pesan dikirim ke server AI, disertai banner pemberitahuan kepada pengguna.
- **Penyimpanan API key aman (`flutter_secure_storage`)**: API key diinput melalui dialog dengan teks tersembunyi (`obscureText: true`), disimpan terenkripsi pada key `ai_api_key`, dikirim via header `x-goog-api-key` (bukan query URL), dan tidak pernah ditulis di kode sumber, log, atau commit Git.
- **Guardrail `system_instruction`**: Menginstruksikan model agar tidak meminta maupun memberikan data pribadi.

### 3. Fallback apa yang disediakan jika AI error?
Ketika terjadi kegagalan API (status `429`, `5xx`, *timeout*, tidak ada internet, atau respons kosong), aplikasi menampilkan dialog **"Layanan AI Sibuk"** dengan tombol **"Coba lagi"**. Secara bersamaan, aplikasi mencari jawaban alternatif secara berurutan dari **cache lokal (`AiResponseCache`)** untuk pertanyaan serupa dan **basis pengetahuan FAQ kampus lokal (`CampusLocalFallback`)** agar pengguna tetap memperoleh informasi relevan meskipun layanan AI sedang tidak tersedia atau kuota harian habis.

### 4. Satu hal yang dipelajari tentang UX fitur AI di mobile?
Pada layar mobile yang terbatas, respons AI harus terasa responsif dan terprediksi: **streaming jawaban bertahap** disertai indikator *loading* dan penonaktifan tombol kirim mencegah pengguna melakukan *double-tap* saat menunggu, sementara pembatasan jawaban (`maksimal 2 kalimat`) serta umpan balik yang ramah saat error atau saat data sensitif disamarkan membuat interaksi terasa aman, ringan, dan mudah dibaca.
