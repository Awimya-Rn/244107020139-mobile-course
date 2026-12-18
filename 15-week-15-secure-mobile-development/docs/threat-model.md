# Threat Model & Inventaris Keamanan — Minggu 15 (Secure Mobile Development)

## 1. Inventaris Aplikasi (Prompt 0)

Sebelum memodelkan ancaman, dilakukan audit menyeluruh pada kode sumber project Flutter (`aplikasi_pertama` versi `1.0.1+2` dari Minggu 14 yang diperkeras di Minggu 15).

### 1.1 Endpoint API & Komunikasi Jaringan
Aplikasi **belum memiliki backend kustom milik sendiri**, melainkan berkomunikasi dengan tiga layanan pihak ketiga publik melalui HTTPS:

| Fitur | Endpoint / Base URL | Klien HTTP | Konfigurasi & Header |
| :--- | :--- | :--- | :--- |
| Daftar Pengumuman | `https://jsonplaceholder.typicode.com/posts` (dapat diganti lewat `--dart-define=ANNOUNCEMENTS_BASE_URL=...`) | `Dio` (`lib/features/announcements/data/datasources/http_client.dart`) | Timeout 10 detik, `Accept: application/json`, validasi `NetworkSecurityPolicy.validateHttpsUrl` |
| Asisten AI Kampus (Gemini) | `https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent` | `http.Client` (`lib/ai/ai_service.dart`) | Header `x-goog-api-key: <REDACTED_API_KEY>` (tidak di query URL), timeout 25 detik |
| Gambar Thumbnail Pengumuman | `https://picsum.photos/seed/announcement-{id}/112/112` | `HttpClient` (`lib/shared/widgets/app_cached_network_image.dart`) | Validasi HTTPS wajib + cache memori LRU terukur |
| Demo Siklus Hidup Token & Pinning | In-memory / Loopback TLS lokal (`127.0.0.1`) untuk verifikasi otomatis | `Dio` + `BearerAuthRefreshInterceptor` (`lib/features/auth/auth_session_controller.dart`) | Header `Authorization: Bearer <REDACTED_ACCESS_TOKEN>`, auto-refresh 1x saat HTTP `401`, penolakan query token |

### 1.2 Mekanisme Autentikasi & Siklus Hidup Token
- **Kunci API AI BYOK (Bring Your Own Key)**: Pengguna memasukkan kunci Gemini sendiri di perangkat (`ChatScreen` / `SecuritySessionPage`). Kunci disimpan melalui abstraksi `TokenStore` (`SecureTokenStore` berbasis `flutter_secure_storage` v11.2.0).
- **Siklus Hidup Sesi (`AuthTokens` & `AuthSessionNotifier`)**:
  - *Access token* berumur pendek (TTL 15 menit) dikirim hanya melalui header `Authorization: Bearer <REDACTED>`.
  - Ketika menerima respons `401 Unauthorized` atau token kedaluwarsa, `BearerAuthRefreshInterceptor` melakukan *refresh* satu kali memakai *refresh token*.
  - Token lokal dihapus (`TokenStore.clearSessionTokens()`) saat **logout**, **ganti password**, **refresh gagal permanen (`401`)**, atau **akses ditolak (`403`)**.
  - **Batasan arsitektur**: Karena aplikasi belum memiliki backend autentikasi milik sendiri, penghapusan token di klien hanya menghapus kredensial lokal di perangkat dan **tidak mencabut (*revoke*) sesi di sisi server**.

### 1.3 Data yang Disimpan di Perangkat & Lokasinya

| Data | Klasifikasi | Lokasi Penyimpanan di Perangkat | Persistensi & Enkripsi |
| :--- | :--- | :--- | :--- |
| Access Token, Refresh Token, Expiry (`AuthTokens`) | **Terbatas (Restricted)** | `flutter_secure_storage` (`AndroidKeyStore` RSA-OAEP + AES-GCM di `shared_prefs/aplikasi_pertama_secure_tokens.xml`; iOS Keychain `first_unlock_this_device`, `synchronizable: false`) | Persisten terenkripsi perangkat; dihapus saat logout / ganti password / refresh gagal |
| Gemini API Key (BYOK) | **Terbatas (Restricted)** | `flutter_secure_storage` melalui `TokenStore` (`gemini_api_key_v1`) | Persisten terenkripsi perangkat; dapat dihapus pengguna kapan saja |
| Catatan Kampus (`notes`) | **Konfidensial (Confidential)** | SQLite lokal via `sqflite` (`getDatabasesPath()/campus_notes.db`) | Persisten lokal di sandbox aplikasi (`allowBackup="false"`) |
| Cache Pengumuman SWR | **Publik / Internal** | Memori RAM proses (`AnnouncementsMemoryCache`) | Hanya selama proses berjalan (hilang saat aplikasi ditutup) |
| Cache Respons AI (`AiResponseCache`) | **Internal** | Memori RAM proses (maks 30 entri, TTL 24 jam) | Volatil di RAM; memiliki tombol hapus manual & kedaluwarsa otomatis 24 jam |
| Cache Gambar Thumbnail | **Publik** | `PaintingBinding.instance.imageCache` (RAM) | Volatil di RAM; dibersihkan via tombol pembersih cache |
| Buffer Telemetry Beta | **Internal (Non-PII)** | Memori RAM (`InMemoryTelemetryService`, maks 100 entri, disaring `TelemetrySanitizer`) | Volatil di RAM; menolak email, token, isi form, dan PII |

### 1.4 Permission & Konfigurasi Platform (Android)
- `android.permission.INTERNET`: Satu-satunya permission di `AndroidManifest.xml` (prinsip *least privilege*; tidak meminta akses kamera, lokasi, kontak, atau penyimpanan eksternal).
- `android:allowBackup="false"`: Mencegah ekstraksi database SQLite dan file sandbox via `adb backup` atau pencadangan cloud tidak terkendali.
- `android:usesCleartextTraffic="false"` + `@xml/network_security_config`: Memblokir trafik HTTP tanpa enkripsi (*cleartext*).
- `MainActivity` (`android:exported="true"`): Wajib `true` semata-mata karena memiliki intent-filter `MAIN` / `LAUNCHER`; tidak ada `BroadcastReceiver`, `Service`, atau `ContentProvider` lain yang diekspos.
- `FLAG_SECURE` via `MethodChannel` (`com.example.aplikasi_pertama/screen_security`): Diaktifkan pada layar sensitif (`ChatScreen` dan `SecuritySessionPage`) untuk mencegah screenshot dan perekaman layar di Android.

### 1.5 Dependensi Utama (`pubspec.lock`)
- `flutter_secure_storage: 11.2.0` (BSD-3-Clause)
- `dio: 5.11.1` (MIT)
- `http: 1.6.0` (BSD-3-Clause)
- `sqflite: 2.4.5` (BSD-2-Clause)
- `flutter_riverpod: 3.4.3` (MIT)
- `go_router: 18.1.0` (BSD-3-Clause)
- `path: 1.9.1` (BSD-3-Clause)

---

## 2. Tabel Threat Model Berdasarkan Aset (Prompt 1)

Skala penilaian risiko awal (sebelum seluruh kontrol pengerasan Minggu 15 diverifikasi penuh):
- **Likelihood (Kemungkinan)**: Rendah (1), Sedang (2), Tinggi (3)
- **Impact (Dampak)**: Rendah (1), Sedang (2), Tinggi (3), Kritis (4)
- **Risiko Awal**: `Likelihood × Impact` -> **Kritis (9–12)**, **Tinggi (6–8)**, **Sedang (3–5)**, **Rendah (1–2)**

| Prioritas | ID Ancaman | Aset yang Dilindungi | Pelaku Ancaman | Jalur Serangan | Kontrol yang Sudah Ada / Diterapkan | Likelihood | Impact | Risiko Awal | Pemetaan OWASP Mobile Top 10 (2024) |
| :---: | :--- | :--- | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **P1** | **TM-01** | **Access/Refresh Token & Gemini API Key (BYOK)** | Penyerang dengan akses fisik / malware lokal / ADB pada perangkat | **Storage, Backup, Clipboard, Log**: Membaca file plaintext `SharedPreferences`, `adb backup`, menyalin dari field input, atau membaca `logcat` / error `DioException` | `SecureTokenStore` (`flutter_secure_storage` AES-GCM + Keystore/Keychain), `allowBackup="false"`, `enableInteractiveSelection: false`, `FLAG_SECURE`, `SafeLogger.redact`, pembersihan header di `BearerAuthRefreshInterceptor` | Tinggi (3) | Kritis (4) | **Kritis (12)** | **M1** (Improper Credential Usage), **M9** (Insecure Data Storage) |
| **P2** | **TM-02** | **Kerahasiaan Trafik API & Header Kredensial** | Penyerang jaringan (rogue Wi-Fi / MitM proxy) | **Jaringan & API**: Downgrade ke HTTP *cleartext*, kebocoran token di URL query string (`?token=...` yang tercatat di proxy/log), atau sertifikat TLS palsu | `usesCleartextTraffic="false"`, `network_security_config.xml`, `NetworkSecurityPolicy.validateHttpsUrl` (tolak `http://` & query secret), pengiriman kredensial hanya via header, helper `buildPinnedDioClient` untuk backend milik sendiri | Sedang (2) | Kritis (4) | **Tinggi (8)** | **M5** (Insecure Communication), **M3** (Insecure Authentication/Authorization) |
| **P3** | **TM-03** | **Catatan Pribadi Pengguna (`campus_notes.db`) & Prompt AI** | Akses fisik ke perangkat, pengguna kedua, atau kebocoran ke layanan AI/monitoring eksternal | **Storage, Layar, API AI, Telemetry**: Ekstraksi cadangan aplikasi, mengintip *recent apps switcher*, atau pengiriman NIK/email/password ke prompt AI & Analytics | `SensitiveDataFilter` (blokir NIK, email, kartu, telepon, kredensial sebelum ke AI), `TelemetrySanitizer` (tolak PII/token di Analytics & Crashlytics), `allowBackup="false"`, `FLAG_SECURE`, TTL cache AI 24 jam + tombol hapus cache | Sedang (2) | Tinggi (3) | **Tinggi (6)** | **M6** (Inadequate Privacy Controls), **M9** (Insecure Data Storage) |
| **P4** | **TM-04** | **Aksi Bernilai (Sesi Login, Ganti Password, Pengiriman Prompt Berkuota)** | Penyerang yang mencuri sesi lama atau menyalahgunakan input tidak tervalidasi | **API & UI Input**: Memakai ulang token setelah logout/ganti password, injeksi input kosong/berlebih, atau memicu panggilan API berulang yang menghabiskan kuota | Validasi input ketat (`AddNote`, format token tanpa spasi/kontrol, panjang maks prompt 1.000 karakter), penghapusan token lokal saat logout/ganti password/401/403, pembatasan concurrency & pencatatan batas pencabutan sesi server | Sedang (2) | Tinggi (3) | **Tinggi (6)** | **M3** (Insecure Authentication/Authorization), **M4** (Insufficient Input/Output Validation) |
| **P5** | **TM-05** | **Integritas Artefak Rilis (APK/AAB) & Konfigurasi Build** | Penyerang *reverse engineering* / pembajak aplikasi | **Build & Distribusi**: Dekompilasi simbol Dart dari `libapp.so`, ekstraksi konstanta `--dart-define`, atau pencurian `keystore` dari repository Git | Build rilis memakai `--obfuscate --split-debug-info` (simbol disimpan di luar repo), `isDebuggable = false`, R8 `proguard-rules.pro`, `.gitignore` ketat untuk `key.properties`/`*.jks`/`/symbols/`, `--dart-define` hanya untuk URL non-rahasia | Sedang (2) | Sedang (2) | **Sedang (4)** | **M7** (Insufficient Binary Protections), **M8** (Security Misconfiguration) |
| **P6** | **TM-06** | **Rantai Pasok Paket Pihak Ketiga (`pubspec.lock`) & Pipeline CI** | Pelaku kompromi paket open-source (*supply chain*) | **Build & Rantai Pasok**: Paket usang dengan celah keamanan, perubahan transitif tak terpantau, atau pencurian secret di PR *fork* GitHub Actions | Pin versi `pubspec.lock`, audit `flutter pub deps` & lisensi paket, pembaruan bertahap satu per satu (`sqflite 2.4.5`) diikuti `flutter test`, `permissions: contents: read` di CI tanpa secret pada PR fork | Rendah (1) | Tinggi (3) | **Sedang (3)** | **M2** (Inadequate Supply Chain Security) |

---

## 3. Pemetaan Lengkap OWASP Mobile Top 10 (2024) M1–M10

Setiap kategori OWASP Mobile Top 10 (2024) dievaluasi terhadap konteks nyata aplikasi agar tidak ada kontrol yang dipaksakan tanpa dasar:

| Kode | Kategori OWASP Mobile Top 10 (2024) | Status Relevansi | Penjelasan & Pemetaan pada Aplikasi |
| :---: | :--- | :---: | :--- |
| **M1** | Improper Credential Usage | **Relevan (Prioritas 1)** | Kredensial (`AuthTokens` & Gemini API key) dilarang di-hardcode di kode sumber maupun dikirim di query URL; semuanya dikelola lewat `TokenStore` (`flutter_secure_storage`) dan `--dart-define` dibatasi hanya untuk URL publik non-rahasia (`ANNOUNCEMENTS_BASE_URL`). |
| **M2** | Inadequate Supply Chain Security | **Relevan (Prioritas 6)** | Aplikasi bergantung pada paket `pub.dev` (`dio`, `flutter_secure_storage`, `sqflite`, `http`, `go_router`, `flutter_riverpod`). Dikendalikan lewat penguncian `pubspec.lock`, audit lisensi/asal publisher terverifikasi, dan CI berizin minimal (`contents: read`). |
| **M3** | Insecure Authentication/Authorization | **Relevan (Prioritas 2 & 4)** | Di sisi klien, siklus hidup token pendek (15 menit), auto-refresh 1x pada `401`, serta penghapusan token pada `401`/`403`/logout/ganti password diterapkan di `AuthSessionNotifier`. Kontrol otorisasi per objek (anti-IDOR) didokumentasikan sebagai kewajiban server saat backend milik sendiri tersedia. |
| **M4** | Insufficient Input/Output Validation | **Relevan (Prioritas 4)** | Input catatan (`AddNote`), format token (`TokenStore`), URL HTTPS (`NetworkSecurityPolicy.validateHttpsUrl`), panjang prompt AI (maks 1.000 karakter), dan respons JSON divalidasi secara eksplisit sebelum diproses. |
| **M5** | Insecure Communication | **Relevan (Prioritas 2)** | Seluruh trafik dipaksa memakai HTTPS (`usesCleartextTraffic="false"`, `network_security_config.xml`, penolakan `http://` di kode Dart, tanpa `badCertificateCallback => true`). *Certificate pinning* disediakan untuk backend milik sendiri (`buildPinnedDioClient`) dan sengaja **tidak** dipasang pada API publik pihak ketiga agar aplikasi tidak rusak saat Google/Cloudflare merotasi sertifikat. |
| **M6** | Inadequate Privacy Controls | **Relevan (Prioritas 3)** | Pencegahan kebocoran PII dilakukan berlapis: `SensitiveDataFilter` sebelum prompt keluar ke Gemini, `TelemetrySanitizer` sebelum event masuk ke Analytics/Crashlytics, `SafeLogger` yang aktif hanya di `kDebugMode` dengan redaksi otomatis, `FLAG_SECURE`, dan pembatasan seleksi clipboard pada input rahasia. |
| **M7** | Insufficient Binary Protections | **Relevan (Prioritas 5)** | Build rilis dikompilasi dengan `--obfuscate --split-debug-info=<folder-luar-repo>` dan aturan ProGuard/R8 (`proguard-rules.pro`). Dokumentasi menegaskan bahwa *obfuscation* hanya menyulitkan pembacaan simbol, **bukan** enkripsi, sehingga secret tetap dilarang ditanam di binary. |
| **M8** | Security Misconfiguration | **Relevan (Prioritas 5)** | Diperkeras melalui `android:allowBackup="false"`, `isDebuggable = false` pada `buildTypes.release`, peninjauan `android:exported`, hanya 1 permission (`INTERNET`), dan `.gitignore` yang memblokir `key.properties`, keystore, `.env`, serta simbol debug. |
| **M9** | Insecure Data Storage | **Relevan (Prioritas 1 & 3)** | Token dan API key tidak pernah disimpan di `SharedPreferences` biasa, file teks, atau SQLite; semuanya memakai `flutter_secure_storage` (Keystore AES-GCM / iOS Keychain). Cache AI dibatasi TTL 24 jam di RAM (bukan disk) dengan fitur pembersihan instan. |
| **M10** | Insufficient Cryptography | **Tidak Relevan Langsung di Kode Kustom (Delegasi Platform)** | Aplikasi **tidak menulis algoritma kriptografi kustom**, tidak melakukan hashing password di klien, dan tidak mengenkripsi payload secara manual dengan kunci statis. Seluruh operasi kriptografi didelegasikan ke standar sistem operasi: TLS 1.2/1.3 bawaan OS serta `AndroidKeyStore` (`RSA_ECB_OAEPwithSHA_256andMGF1Padding` + `AES_GCM_NoPadding`) dan iOS Keychain lewat `flutter_secure_storage 11.2.0`. Risiko M10 hanya akan muncul jika di masa depan pengembang menambahkan enkripsi SQLite manual dengan kunci hardcoded (yang secara eksplisit dilarang pada `docs/risk-register.md`). |

---

## 4. Urutan Prioritas Mitigasi

1. **Prioritas 1 (Segera — Kredensial & Penyimpanan Aman / M1, M9)**: Satukan penyimpanan token sesi dan API key ke dalam abstraksi `TokenStore` di atas `flutter_secure_storage`, larang penyimpanan plaintext, dan bersihkan token saat logout/ganti password/401/403.
2. **Prioritas 2 (Segera — Komunikasi Jaringan & Siklus Hidup Header / M5, M3)**: Paksa HTTPS di level OS (`network_security_config.xml`) dan Dart (`NetworkSecurityPolicy`), tolak kredensial di query URL, hapus header `Authorization` dari objek error `DioException`, dan uji kegagalan *certificate pinning*.
3. **Prioritas 3 (Tinggi — Privasi, Redaksi Log, & Perlindungan Layar / M6)**: Terapkan `SafeLogger` (`kDebugMode` + redaksi PII/token), aktifkan `FLAG_SECURE` di layar sensitif, matikan copy/paste (`enableInteractiveSelection: false`) pada field password/token, dan batasi retensi cache AI (TTL 24 jam).
4. **Prioritas 4 (Sedang — Hardening Build Release & Higiene Repo / M7, M8)**: Pindahkan base URL non-rahasia ke `--dart-define`, set `allowBackup="false"` dan `isDebuggable = false`, kompilasi rilis dengan `--obfuscate --split-debug-info` di luar repo, serta audit isi APK rilis.
5. **Prioritas 5 (Berkelanjutan — Rantai Pasok Dependensi / M2)**: Audit paket usang dan lisensi secara berkala, perbarui paket satu per satu dengan regresi test penuh, dan tambahkan pemeriksaan keamanan otomatis di pipeline CI.
