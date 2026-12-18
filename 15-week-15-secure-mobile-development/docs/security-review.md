# Security Review, Privasi, & Verifikasi AI — Minggu 15

Dokumen ini merangkum audit keamanan menyeluruh, bukti pengerasan (*hardening*), panduan pembuktian penyimpanan debug (`adb shell run-as`), higiene secret, keamanan jaringan, audit rantai pasok dependensi, tinjauan privasi (UU No. 27 Tahun 2022 PDP), serta verifikasi kritis atas review keamanan berbantuan AI pada proyek **`aplikasi_pertama`**.

> **Aturan Kerahasiaan**: Seluruh contoh bukti, konfigurasi, dan log di dokumen ini menggunakan placeholder (`<REDACTED_TOKEN>`, `<REDACTED_API_KEY>`) — tidak ada token, password, kunci privat, atau data pribadi asli.

---

## 1. Ringkasan Temuan Security Review (Prompt 9.2)

| ID | Temuan | Bukti (Disamarkan) | Dampak | Kemungkinan | Severity | Mitigasi yang Diterapkan | Status |
| :--- | :--- | :--- | :--- | :---: | :---: | :--- | :---: |
| **SEC-001** | Penyimpanan kredensial AI sebelumnya berdiri sendiri dan belum memiliki abstraksi siklus hidup sesi (`AuthTokens` pendek, pembersihan saat 401/403/ganti password/logout) serta opsi iOS Keychain belum mengunci `synchronizable: false`. | `lib/ai/ai_service.dart` (sebelumnya memanggil `FlutterSecureStorage()` default tanpa `IOSOptions(synchronizable: false)` dan tanpa `storageNamespace` terisolasi). | Token/kunci API berisiko ikut tersinkron ke cadangan cloud Keychain atau tertinggal di perangkat setelah sesi ditolak (`401`/`403`) atau ganti password. | Sedang | **High** | Membuat satu abstraksi `TokenStore` (`SecureTokenStore` di `flutter_secure_storage 11.2.0` dengan `AndroidOptions` AES-GCM + `IOSOptions(first_unlock_this_device, synchronizable: false)` + `FakeTokenStore`) dan `AuthSessionNotifier` yang menghapus token saat logout, ganti password, `401` permanen, dan `403`. | **Mitigated & Verified** |
| **SEC-002** | Base URL HTTP di-hardcode tanpa validasi skema HTTPS dan tanpa pencegahan pengiriman token/API key melalui query parameter URL atau kebocoran header `Authorization` pada `DioException`. | `lib/features/announcements/data/datasources/http_client.dart` & klien gambar belum menolak `http://` atau `?token=<REDACTED>` secara terpusat. | Penurunan skema ke HTTP (*cleartext*) atau bocornya token ke URL log proxy, riwayat router, dan laporan exception klien. | Sedang | **High** | Memindahkan base URL non-rahasia ke `--dart-define=ANNOUNCEMENTS_BASE_URL`, menambahkan `NetworkSecurityPolicy.validateHttpsUrl`, `network_security_config.xml`, `usesCleartextTraffic="false"`, serta `BearerAuthRefreshInterceptor` yang menyapu query token & menyensor header `Authorization`/`x-goog-api-key` saat error. | **Mitigated & Verified** |
| **SEC-003** | Manifest Android belum menonaktifkan `android:allowBackup` secara eksplisit dan layar input kredensial/chat sensitif belum dilindungi dari tangkapan layar (*screenshot*) serta salin-tempel clipboard. | `android/app/src/main/AndroidManifest.xml` belum memuat `android:allowBackup="false"`; `TextField` kunci API belum mengatur `enableInteractiveSelection: false` dan belum mengaktifkan `FLAG_SECURE`. | Ekstraksi file sandbox (`campus_notes.db`) melalui `adb backup` dan kebocoran visual di *recent apps switcher* atau clipboard manager pihak ketiga. | Sedang | **Medium** | Menambahkan `android:allowBackup="false"`, mengaktifkan `WindowManager.LayoutParams.FLAG_SECURE` lewat `ScreenProtector` di `ChatScreen` & `SecuritySessionPage`, serta mematikan `enableInteractiveSelection` pada input password/API key. | **Mitigated & Verified** |
| **SEC-004** | Cache jawaban AI di memori (`AiResponseCache`) belum memiliki batas masa retensi waktu (TTL) dan belum menyediakan kontrol penghapusan mandiri bagi pengguna. | `lib/ai/ai_cache.dart` menyimpan 30 entri LRU tanpa stempel kedaluwarsa waktu. | Jawaban atas pertanyaan sensitif bertahan lebih lama dari kebutuhan pengguna (*over-retention*). | Rendah | **Medium** | Menambahkan TTL retensi maksimal **24 jam** (`maxAge: Duration(hours: 24)`) pada tiap entri `AiResponseCache` serta tombol **Hapus Cache AI & Gambar Lokal** (`purgeLocalCaches()`). | **Mitigated & Verified** |
| **SEC-005** | Build release Android dengan ProGuard/R8 gagal pada `:app:minifyReleaseWithR8` apabila aturan `-keep class io.flutter.**` menahan referensi kelas opsional Play Core *deferred components*. | Output Gradle R8: `Missing class com.google.android.play.core.splitcompat.SplitCompatApplication` saat kompilasi `--release --obfuscate`. | Kegagalan pembuatan artefak rilis terobfuskasi atau pemaksaan mematikan R8 minification (yang melemahkan perlindungan binary). | Tinggi (saat build) | **Medium** | Merampingkan `android/app/proguard-rules.pro` agar hanya mempertahankan entrypoint JNI & `com.it_nomads.fluttersecurestorage.**`, serta menambahkan aturan `-dontwarn com.google.android.play.core.**` resmi sesuai `missing_rules.txt`. | **Mitigated & Verified** |
| **SEC-006** | Regex sanitasi log kunci-nilai (`_kvSecretRegex`) pada rancangan awal dapat menelan parameter query berikutnya (`&page=1`) dan menimpa token yang sudah disamarkan. | Kegagalan awal unit test `SafeLogger.redact`: `?token=abc999&page=1` berubah menjadi `?token=[REDACTED_SECRET]` (kehilangan `&page=1`). | Mengaburkan konteks parameter non-sensitif (`page=1`) saat investigasi bug di `kDebugMode`. | Rendah | **Low** | Memperketat batas pemisah `&` dan *negative lookahead* `(?!\[REDACTED_|Bearer\s+\[REDACTED_)` di `SafeLogger.redact` lalu memverifikasinya dengan unit test & uji mutasi. | **Mitigated & Verified** |
| **SEC-007** | Paket langsung `sqflite` terkunci pada patch `2.4.4+2` sedangkan versi patch `2.4.5` tersedia di cache lokal. | Output `flutter pub deps` / `pubspec.lock`: `sqflite 2.4.4+2 (2.4.5 available)`. | Tertinggal perbaikan bug stabilitas/keamanan tingkat patch pada plugin database lokal. | Rendah | **Low** | Menaikkan `sqflite: ^2.4.5` secara terisolasi (satu paket saja) dan menjalankan seluruh 63 pengujian otomatis hingga hijau. | **Mitigated & Verified** |

---

## 2. Penyimpanan Aman, Siklus Hidup Token, & Demo Debug Storage (Prompt 2 & Prompt 3)

### 2.1 Audit Lokasi Penyimpanan di Kode
Hasil pencarian seluruh mekanisme penyimpanan lokal (`SharedPreferences`, `FlutterSecureStorage`, `sqflite`, file lokal, Hive):
- **SharedPreferences plaintext / Hive / File teks**: **Tidak digunakan** untuk token maupun data pribadi.
- **`SecureTokenStore` (`lib/core/security/token_store.dart`)**: Satu-satunya pintu penyimpanan `AuthTokens` (`accessToken`, `refreshToken`, `expiresAt`) dan `ai_api_key` menggunakan **`flutter_secure_storage` v11.2.0**:
  - **Android**: Berdasarkan kode sumber resmi `flutter_secure_storage-11.2.0` (`android_options.dart`), parameter usang `encryptedSharedPreferences` telah dihapus di v11 dan digantikan secara bawaan oleh `KeyCipherAlgorithm.RSA_ECB_OAEPwithSHA_256andMGF1Padding` (Android Keystore) + `StorageCipherAlgorithm.AES_GCM_NoPadding` (API 23+) dengan namespace terisolasi `storageNamespace: 'campus_secure_store_v1'`.
  - **iOS**: `IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device, synchronizable: false)` sehingga token hanya dapat diakses setelah kunci perangkat dibuka pertama kali dan **tidak disinkronkan ke iCloud**.
- **Batasan Sisi Server**: Menghapus token di perangkat (`TokenStore.clearTokens()`) saat *logout* **tidak mencabut sesi di sisi server** apabila server tidak memiliki endpoint revokasi atau daftar blokir sesi. Karena proyek ini belum memiliki backend autentikasi milik sendiri, aplikasi menggunakan `SimulatedCampusAuthGateway` untuk memodelkan dan menguji siklus hidup klien secara jujur tanpa mengada-ada.

### 2.2 Panduan Demo Pembuktian Penyimpanan di Build Debug (`adb shell run-as`) — Prompt 3
> **Peringatan Penting**:
> 1. Jalankan perintah ini **hanya pada aplikasi (`com.example.aplikasi_pertama`) dan emulator/perangkat milik Anda sendiri**.
> 2. Gunakan **nilai uji buatan** (misalnya `token_uji_demo_12345`), **bukan** API key atau password asli.
> 3. Perintah `run-as` **hanya berfungsi pada build `debug` (`debuggable=true`)**. Pada build `release` (`isDebuggable = false`), sistem operasi Android otomatis menolak `run-as` dengan pesan `Package 'com.example.aplikasi_pertama' is not debuggable`.

**Langkah-langkah Eksekusi Mandiri oleh Mahasiswa:**
1. Jalankan build debug di emulator/perangkat uji:
   ```powershell
   flutter run --debug
   ```
2. Inventaris direktori sandbox aplikasi melalui ADB:
   ```powershell
   adb shell run-as com.example.aplikasi_pertama ls -la
   adb shell run-as com.example.aplikasi_pertama ls -la shared_prefs
   adb shell run-as com.example.aplikasi_pertama ls -la databases
   ```
3. **(Perbandingan Sebelum vs Sesudah)**:
   - Pada penyimpanan `SharedPreferences` biasa (sebelum migrasi ke secure storage), file XML di `shared_prefs/FlutterSharedPreferences.xml` menyimpan teks terbaca langsung (`<string name="flutter.token">nilai_uji_terbaca_jelas</string>`).
   - Setelah menggunakan `SecureTokenStore` (Prompt 2), buka layar **Keamanan Sesi & Privasi** di aplikasi, masuk dengan akun uji (`mhs_demo` / `DemoPass!2026`), lalu periksa isi file XML `shared_prefs`:
     ```powershell
     adb shell run-as com.example.aplikasi_pertama cat shared_prefs/campus_secure_store_v1.xml
     ```
   - Anda akan melihat baik nama maupun nilainya berupa ciphertext Base64 hasil enkripsi AES-GCM yang kuncinya dibungkus oleh Android Keystore perangkat (tidak ada string `opaque_acc_` atau `DemoPass` dalam bentuk plaintext).
4. **Pembersihan Data Uji Sesudah Demo**:
   - Tekan tombol **Keluar (Hapus Token Lokal)** di aplikasi, lalu bersihkan sandbox uji:
     ```powershell
     adb shell pm clear com.example.aplikasi_pertama
     ```

### 2.3 Template Bukti Demo Penyimpanan (Siap Diisi dari Hasil Asli Perangkat Uji)

```markdown
### Bukti Verifikasi Penyimpanan Lokal (Build Debug)
- **Perangkat / Emulator**: [Isi mis. Pixel_7_API_35 / Android 15]
- **Package ID**: `com.example.aplikasi_pertama` (debuggable build)
- **Perintah Inventaris**:
  `adb shell run-as com.example.aplikasi_pertama ls shared_prefs`
- **Hasil Sebelum (Simulasi SharedPreferences Biasa - Disamarkan)**:
  `<string name="flutter.demo_token">demo_plaintext_<REDACTED></string>` -> **TERBACA PLAINTEXT**
- **Hasil Sesudah (`SecureTokenStore` / `flutter_secure_storage 11.2.0` - Disamarkan)**:
  `<string name="VGhpcyBpcyB0aGUgcHJlZml4..."><CIPHERTEXT_AES_GCM_REDACTED></string>` -> **TERENKRIPSI KEYSTORE**
- **Verifikasi Setelah Logout & `pm clear`**:
  Entri `auth_session_tokens_v1` terhapus dari XML setelah tombol Logout ditekan, dan sandbox bersih setelah `adb shell pm clear`.
- **Screenshot Asli**: `screenshots/debug-storage-comparison.png`
```

---

## 3. Audit Secret, `--dart-define`, & Higiene Repository (Prompt 4)

### 3.1 Audit Riwayat Git dan Kode Sumber
Dilakukan pemindaian pada riwayat commit Git dan seluruh file `lib/`:
1. **Riwayat Git** (`key.properties`, `*.jks`, `*.keystore`, `.env`, pola `AIza...`, `sk-...`, `PRIVATE KEY`): **0 kebocoran ditemukan**.
2. **Verifikasi Manual Hasil Grep `lib/`** (`Select-String -Pattern "api_key|apikey|secret|password|token"`):
   - Ditemukan pencocokan kata kunci di 8 file (`ai_cache.dart`, `ai_service.dart`, `campus_fallback.dart`, `network_security.dart`, `safe_logger.dart`, `token_store.dart`, `app_telemetry.dart`, `chat_controller.dart`/`chat_screen.dart`, `auth_session_controller.dart`/`security_session_page.dart`).
   - **Hasil verifikasi manual 100% baris**: Seluruhnya merupakan **false positive** berupa nama identifier Dart (`accessToken`, `TokenStore`, `tokens` tokenisasi kata di `ai_cache.dart`), daftar blokir parameter (`_forbiddenKeys`, `_forbiddenQueryKeys`), regex penyamaran (`SafeLogger`), kata kunci FAQ kampus (`'lupa password'`), dan password uji negatif (`'wrongpass123'`). **Tidak ada satu pun API key, token, atau secret asli di kode.**

### 3.2 Daftar Variabel Konfigurasi `--dart-define` (Tanpa Nilai Rahasia)

| Nama Variabel | Lokasi Pembacaan | Jenis Nilai | Nilai Default | Cara Memperoleh / Mengisi |
| :--- | :--- | :--- | :--- | :--- |
| `ANNOUNCEMENTS_BASE_URL` | `lib/core/security/network_security.dart` (`String.fromEnvironment`) | **Non-rahasia** (Base URL HTTPS endpoint pengumuman) | `https://jsonplaceholder.typicode.com` | Diisi lewat argumen CLI saat build/run: `flutter run --dart-define=ANNOUNCEMENTS_BASE_URL=https://api-publik-kampus.example.ac.id`. Wajib berskema `https://`. |

> **Mengapa Secret Dilarang Ditaruh di `--dart-define`?**
> Nilai `String.fromEnvironment` dikompilasi langsung sebagai konstanta string di dalam binary AOT (`libapp.so`) dan dapat diekstrak dengan mudah memakai `strings libapp.so` atau disassembler meskipun memakai `--obfuscate`. Untuk API key berbayar/rahasia produksi, wajib menggunakan **backend perantara (*proxy*)** yang menyimpan secret di server dan hanya menerbitkan *access token* berumur pendek ke aplikasi mobile.

### 3.3 Pembaruan `.gitignore` & Prosedur Rotasi Jika Secret Terlanjur Ter-commit
- File `.gitignore` telah memblokir: `.env`, `.env.*`, `*.jks`, `*.keystore`, `*.p12`, `*.pfx`, `*.pem`, `**/android/key.properties`, `key.properties`, `/symbols/`, dan `*.symbols`.
- **Prosedur Tanggap Insiden Jika Secret Pernah Ter-commit**:
  1. **Anggap secret sudah bocor sepenuhnya** begitu menyentuh Git (menghapusnya di commit baru *tidak* menghapusnya dari riwayat `git log`).
  2. **Cabut dan rotasi (*revoke & rotate*) secret seketika** di konsol penyedia layanan (mis. Google AI Studio / Cloud Console / Keystore baru).
  3. **Audit log pemakaian** untuk mendeteksi penyalahgunaan kuota atau akses tidak sah selama jendela kebocoran.
  4. Bersihkan riwayat Git dengan `git filter-repo` bila diperlukan, lalu perketat pencegahan pra-commit.
- **Rekomendasi Secret Scanning di CI**:
  Tambahkan job `gitleaks` (`gitleaks detect --source . --redact --no-banner`) pada GitHub Actions dengan flag `--redact` wajib aktif agar apabila scanner mendeteksi secret, nilai aslinya **tidak ikut tercetak ke log publik pipeline CI**.

---

## 4. Keamanan Jaringan, Certificate Pinning, & Kontrol Server (Prompt 5)

1. **Penegakan HTTPS Berlapis**:
   - **Level OS Android**: `android:usesCleartextTraffic="false"` di `AndroidManifest.xml` dan `android/app/src/main/res/xml/network_security_config.xml` dengan `cleartextTrafficPermitted="false"` serta `<certificates src="system" />` pada `base-config` maupun `domain-config` (`jsonplaceholder.typicode.com`, `generativelanguage.googleapis.com`, `picsum.photos`).
   - **Level Kode Dart**: `NetworkSecurityPolicy.validateHttpsUrl` menolak semua URL non-HTTPS, menolak `userInfo` (`https://user:pass@host`), dan menolak pengiriman kredensial di query parameter (`?token=`, `?api_key=`, `?secret=`). Tidak ada satu pun `badCertificateCallback` yang mengembalikan `true`.
2. **Keputusan Certificate Pinning**:
   - **Status pada Endpoint Pihak Ketiga Saat Ini**: **Tidak berlaku (*Not Applicable*)** untuk `jsonplaceholder.typicode.com`, `generativelanguage.googleapis.com`, dan `picsum.photos` karena ketiganya dikelola pihak ketiga (Cloudflare / Google Trust Services) yang merotasi sertifikat secara berkala tanpa pemberitahuan ke tim aplikasi. Memaksakan pinning pada domain pihak ketiga justru berisiko melumpuhkan aplikasi pengguna (*self-inflicted outage*).
   - **Kesiapan untuk Backend Milik Sendiri & Verifikasi Jalur Gagal**: Untuk backend milik sendiri kelak, tersedia `NetworkSecurityPolicy.buildPinnedDioClient` yang memakai `SecurityContext(withTrustedRoots: false)`, memuat `primaryTrustedPemBytes` + `backupTrustedPemBytes` (backup pin wajib untuk rotasi tanpa downtime), dan mengunci `badCertificateCallback = (_, _, _) => false`. Jalur gagal telah diuji otomatis di `test/security_token_and_network_test.dart`: server TLS dengan sertifikat di luar pin **ditolak dengan `HandshakeException`/`DioException`**, sedangkan rotasi ke *backup pin* berhasil (`200 OK`).
3. **Dokumentasi Kontrol Keamanan Sisi Server (Wajib Saat Backend Tersedia)**:
   - **Otorisasi per Objek (Anti-IDOR)**: Setiap endpoint (`GET/PUT/DELETE /notes/{id}`) wajib memeriksa kepemilikan `note.owner_user_id == token.sub` di database server, bukan hanya memeriksa token valid.
   - **Validasi Input Server**: Validasi panjang, tipe data, skema JSON, dan parameterisasi query SQL wajib diulang di server (validasi Flutter di klien hanya untuk UX, dapat dilewati penyerang dengan `curl`).
   - **Rate Limiting**: Batasi percobaan `/auth/login`, `/auth/refresh`, dan `/ai/chat` per IP serta per akun (mis. algoritma *token bucket* + HTTP `429 Too Many Requests`).
   - **Audit Log Terstruktur**: Catat kejadian login gagal, refresh token ditolak, ganti password, dan pelanggaran `403` lengkap dengan *timestamp*, `user_id` internal, dan `request_id` (tanpa mencatat password/token).
   - **Respons Error Aman**: Kembalikan kode error generik (`400`/`401`/`403`/`500`) + `correlation_id` tanpa membocorkan stack trace, versi database, atau struktur tabel internal.

---

## 5. Hardening Build Release & Audit Isi APK (Prompt 6 & Prompt 9.1)

### 5.1 Hasil Nyata Build Release Terobfuskasi
Simbol debug disimpan **di luar repository** (`C:\Users\HAMM\AppData\Local\Temp\week15-symbols`) dan pola `/symbols/` serta `*.symbols` telah diblokir di `.gitignore`:

- `flutter build apk --release --obfuscate --split-debug-info="$env:TEMP\week15-symbols"` -> **Berhasil (`ExitCode: 0`)**, menghasilkan `build/app/outputs/flutter-apk/app-release.apk` (**48,4 MB** / `50.715.730` byte).
- `flutter build appbundle --release --obfuscate --split-debug-info="$env:TEMP\week15-symbols"` -> **Berhasil (`ExitCode: 0`)**, menghasilkan `build/app/outputs/bundle/release/app-release.aab` (**46,9 MB** / `49.181.642` byte).

> **Catatan Kritis**:
> - **Mengapa simbol disimpan di luar repository?** File simbol pemetaan nama kelas/fungsi diperlukan oleh pengembang untuk mendekode (*de-obfuscate*) stack trace Crashlytics, tetapi jika ikut ter-commit ke repo atau masuk ke APK, penyerang dapat memulihkan seluruh nama fungsi asli dengan seketika.
> - **Obfuscation BUKAN Enkripsi**: `--obfuscate` hanya mengganti nama simbol Dart (kelas/metode) menjadi identifier pendek acak di `libapp.so`. String literal dan logika alur mesin tetap dapat dianalisis oleh *reverse engineer*, sehingga **jangan pernah menyimpan secret di kode klien**.

### 5.2 Audit Konfigurasi Android & Isi Paket APK (`unzip -l`)
- **`build.gradle.kts`**: `isDebuggable = false` eksplisit pada `buildTypes.release`, `minSdk = 23` (mendukung Android Keystore AES-GCM penuh), R8 aktif dengan `proguard-android-optimize.txt` + `proguard-rules.pro`. Catatan penandatanganan: untuk distribusi nyata, wajib menyediakan `android/key.properties` yang menunjuk keystore produksi di luar repo (**jangan** mendistribusikan artefak bertanda tangan kunci uji/debug).
- **`AndroidManifest.xml`**: Hanya 1 permission (`INTERNET`), `allowBackup="false"`, `usesCleartextTraffic="false"`, `networkSecurityConfig="@xml/network_security_config"`, dan hanya `MainActivity` yang `exported="true"` (wajib untuk intent `MAIN`/`LAUNCHER`).
- **Hasil Audit Isi `app-release.apk` (Setara `unzip -l`)**:
  - Total entri di dalam APK: **72 file**.
  - Library AOT terkompilasi:
    - `lib/arm64-v8a/libapp.so` (`5.243.784` byte)
    - `lib/armeabi-v7a/libapp.so` (`5.669.448` byte)
    - `lib/x86_64/libapp.so` (`5.440.392` byte)
  - File terlarang (`.env`, `.jks`, `.keystore`, `.p12`, `key.properties`, `.symbols`, `.dart` source): **0 file (`[]`)**.

---

## 6. Audit Dependensi, Lisensi, & Rantai Pasok + Panduan MobSF (Prompt 7)

### 6.1 Tabel Audit Dependensi & Lisensi (`pubspec.lock` & `flutter pub deps --style=compact`)
*(Catatan lingkungan: `flutter pub outdated` daring terhalang intersepsi proxy TLS sandbox pada `pub.dev`, sehingga pemeriksaan versi tersedia dilakukan secara akurat terhadap cache paket lokal melalui `flutter pub get --offline` dan inspeksi `LICENSE` langsung pada cache pub.)*

| Paket | Kategori | Versi Terpasang | Versi Lebih Baru (Cache) | Lisensi | Asal / Publisher | Analisis Risiko & Tindakan |
| :--- | :--- | :---: | :---: | :---: | :--- | :--- |
| `flutter_secure_storage` | Keamanan / Keystore | `11.2.0` | Mutakhir (`11.2.0`) | BSD-3-Clause | `juliansteenbakker.dev` (komunitas terverifikasi, aktif) | **Pertahankan**: Versi v11 terbaru; memakai AES-GCM + RSA-OAEP Keystore & Keychain modern tanpa `EncryptedSharedPreferences` yang sudah *deprecated* Google. |
| `dio` | Jaringan HTTP | `5.11.1` | Mutakhir (`5.11.1`) | MIT | `cfug.dev` (Dart/Flutter China Flutter User Group) | **Pertahankan**: Mendukung `IOHttpClientAdapter` & `SecurityContext` murni untuk TLS/pinning dan interceptor auth. |
| `http` | Jaringan AI SSE | `1.6.0` | Mutakhir (`1.6.0`) | BSD-3-Clause | `dart.dev` (Tim resmi Dart) | **Pertahankan**: Paket resmi tim Dart dengan permukaan serangan minimal. |
| `sqflite` | Database Lokal | `2.4.5` *(sebelumnya `2.4.4+2`)* | Mutakhir (`2.4.5`) | BSD-2-Clause | `tekartik.com` | **Diperbarui (2.4.4+2 -> 2.4.5)**: Diperbarui secara terisolasi satu paket saja, lalu diverifikasi dengan 63 unit/widget test hijau. |
| `flutter_riverpod` | State Management | `3.4.3` | Mutakhir (`3.4.3`) | MIT | `dash-overflow.net` (Remi Rousselet) | **Pertahankan**: Stabil, mendukung `autoDispose` untuk mencegah kebocoran state di memori. |
| `go_router` | Navigasi | `18.1.0` | Mutakhir (`18.1.0`) | BSD-3-Clause | `flutter.dev` (Tim resmi Flutter) | **Pertahankan**: Paket resmi tim Flutter. |
| `path` | Utilitas Path DB | `1.9.1` | Mutakhir (`1.9.1`) | BSD-3-Clause | `dart.dev` (Tim resmi Dart) | **Pertahankan**: Paket inti resmi Dart. |
| `meta`, `vector_math`, `code_assets`, `hooks`, `objective_c`, `record_use` | Transitif (Dikunci SDK) | `1.18.3`, `2.4.0`, `1.2.1`, `2.0.2`, `9.5.0`, `0.6.0` | `1.19.0`, `2.4.3`, `2.1.0`, `2.2.0`, `9.6.0`, `1.1.1` | BSD-3 / MIT / Apache-2.0 | `dart.dev` / `flutter.dev` | **Pertahankan sesuai SDK Constraint**: Ditahan oleh constraint internal Flutter SDK `3.47.1` (`flutter_test`). Memaksa `dependency_overrides` berisiko merusak kompatibilitas SDK; akan naik otomatis bersama upgrade Flutter SDK. |

### 6.2 Usulan Audit Dependensi di CI & Panduan Analisis MobSF
- **Pipeline CI**: Tambahkan langkah `flutter pub outdated --json` dan pemindaian kerentanan `google/osv-scanner-action` terhadap `pubspec.lock` pada jadwal mingguan (*scheduled workflow*) serta setiap Pull Request yang mengubah `pubspec.yaml` / `pubspec.lock`.
- **Cara Memakai MobSF (Mobile Security Framework) secara Bijak pada APK Milik Sendiri**:
  1. Jalankan container lokal: `docker run -it --rm -p 8000:8000 opensecurity/mobile-security-framework-mobsf:latest`.
  2. Unggah **hanya APK milik sendiri** (`build/app/outputs/flutter-apk/app-release.apk`) ke `http://127.0.0.1:8000`.
  3. **Cara Membaca Hasil Secara Kritis (Bukan Vonis Otomatis)**:
     - Periksa bagian *Manifest Analysis* (`allowBackup=false`, `usesCleartextTraffic=false`, `debuggable=false`, `network_security_config` harus hijau).
     - Waspadai **false positive khas Flutter**: MobSF sering menandai entropi tinggi di dalam `libflutter.so`/`libapp.so` atau string internal BoringSSL sebagai "hardcoded secret", serta melaporkan ketiadaan root-detection di level Java padahal logika aplikasi berada di AOT Dart. Setiap temuan MobSF wajib ditelusuri balik ke kode sumber sebelum disimpulkan sebagai kerentanan nyata.

---

## 7. Tinjauan Privasi, Data Minimization, & Keselarasan UU PDP (Prompt 8)

### 7.1 Klasifikasi Data & Aturan Penanganan

| Kelas Data | Contoh Data di Aplikasi | Aturan Penyimpanan, Transmisi, & Retensi |
| :--- | :--- | :--- |
| **Publik** | Daftar pengumuman kampus (`jsonplaceholder`), thumbnail ilustrasi (`picsum.photos`), FAQ offline kampus | Hanya melalui HTTPS; di-cache sementara di RAM selama sesi aplikasi untuk efisiensi jaringan. |
| **Internal** | Event telemetry agregat (`beta_feedback_sent` dengan `screen_name`, `app_version`), cache jawaban umum AI (`AiResponseCache`) | Disaring ketat oleh `TelemetrySanitizer` (bebas PII); `AiResponseCache` disimpan di RAM dengan **retensi maksimal 24 jam** dan dapat dihapus kapan saja lewat tombol *Hapus Cache AI & Gambar Lokal*. |
| **Konfidensial** | Judul & isi catatan mahasiswa (`campus_notes.db`), teks pertanyaan chat pengguna | Catatan hanya disimpan lokal di perangkat (`allowBackup="false"`, tidak dikirim ke Analytics/Crashlytics). Pertanyaan chat dipindai oleh `SensitiveDataFilter` untuk menyamarkan/memblokir NIK, email, dan nomor telepon sebelum dikirim ke Gemini API. |
| **Terbatas (*Restricted*)** | `AuthTokens` (`accessToken`, `refreshToken`), Gemini API Key pengguna, kata sandi saat login | Disimpan eksklusif di `SecureTokenStore` (Hardware Keystore/Keychain, `synchronizable: false`); layar dilindungi `FLAG_SECURE`; clipboard dimatikan (`enableInteractiveSelection: false`); `toString()` & `SafeLogger` selalu menyamarkan nilai; dihapus segera saat logout/ganti password/401/403. |

### 7.2 Data yang Dihapus / Sengaja Tidak Dikumpulkan (*Data Minimization*)
- Aplikasi **tidak mengumpulkan** nama lengkap, NIM, email, lokasi GPS, IMEI/Device ID permanen, daftar kontak, ataupun isi teks catatan/chat ke layanan telemetry Minggu 14 (`TelemetrySanitizer` menolak key `email`, `user_id`, `uid`, `nik`, `phone`, `body`, `content`, `message`, `note_title`, `note_body`, `form_text`).
- Logging melalui `SafeLogger.debug(...)` mati total pada build `release`/`profile` (`!kDebugMode`) dan otomatis menyensor Bearer token, parameter URL rahasia, API key, email, serta NIK 16 digit.

### 7.3 Keselarasan Garis Besar dengan UU No. 27 Tahun 2022 tentang Pelindungan Data Pribadi (UU PDP)
- **Pasal 16 ayat (2) huruf c & d (Pembatasan & Tujuan Pemrosesan)**: Aplikasi menerapkan *data minimization* dengan hanya menyimpan catatan di perangkat lokal pengguna dan memblokir pengiriman PII ke layanan telemetry maupun AI.
- **Pasal 35 (Keamanan Pemrosesan Data Pribadi)**: Diterapkan enkripsi penyimpanan kredensial berbasis Keystore/Keychain, transmisi wajib TLS/HTTPS, pencegahan backup tak terenkripsi, dan perlindungan layar `FLAG_SECURE`.
- **Pasal 16 ayat (2) huruf f & Hak Subjek Data (Penghapusan/Retensi)**: Cache AI dibatasi otomatis 24 jam dan pengguna diberi tombol mandiri untuk menghapus token, API key, serta cache lokal kapan saja.
- **Hal yang Perlu Dikonfirmasi ke Dosen / Institusi Kampus**:
  1. Apabila aplikasi kelak dihubungkan ke server kampus dan memakai layanan AI eksternal lintas batas negara (mis. server Google Gemini di luar Indonesia), institusi sebagai *Pengendali Data Pribadi* perlu memastikan dasar pemrosesan (*explicit consent* / pemberitahuan privasi) dan kepatuhan transfer data lintas batas (Pasal 56 UU PDP).
  2. Batas resmi masa retensi log akademik di server kampus serta prosedur pelaporan insiden kebocoran data (3×24 jam menurut Pasal 46 UU PDP) apabila dioperasikan secara resmi oleh institusi.

---

## 8. AI Prompt Challenge & AI Verification Checklist (Prompt 9.4 & 9.5)

> **Pengingat Keamanan Sebelum Menempelkan Kode ke AI**:
> Pastikan seluruh token asli, API key, password, alamat email/NIM pribadi, keystore, dan URL internal privat telah dihapus atau diganti dengan placeholder (`<REDACTED>`) sebelum mengirimkan potongan kode ke asisten AI.

### 8.1 Potongan Kode yang Disamarkan (Konteks Pra-Hardening) & Hasil Review Keamanan Mobile
```dart
// Potongan kode pra-hardening (disamarkan, tanpa kredensial asli):
class LegacyApiService {
  final Dio dio = Dio(BaseOptions(baseUrl: 'http://api.example.org'));
  final storage = const FlutterSecureStorage();

  Future<Response<dynamic>> fetchProfile(String userToken) async {
    debugPrint('Fetching profile with token=$userToken');
    return dio.get('/profile?token=$userToken');
  }
}
```

**Hasil Review Keamanan Berbantuan AI (Dipetakan ke OWASP Mobile Top 10 - 2024):**
1. **OWASP M5 (Insecure Communication) — Severity: High**:
   - *Alasan & Dampak*: `baseUrl` menggunakan `http://` (*cleartext*) sehingga trafik profil dan token dapat disadap atau dimodifikasi oleh penyerang MitM di jaringan Wi-Fi publik.
   - *Bukti & Verifikasi*: Periksa `AndroidManifest.xml` (`usesCleartextTraffic`), `network_security_config.xml`, dan uji pemanggilan `http://` agar ditolak dengan `InsecureEndpointException`.
2. **OWASP M1 & M3 (Improper Credential Usage / Insecure Auth) — Severity: High**:
   - *Alasan & Dampak*: `userToken` dikirim melalui query string (`/profile?token=...`) yang lazim tercatat dalam plaintext pada access log proxy, CDN, serta crash report, ditambah pencetakan `debugPrint('... token=$userToken')` tanpa penjaga `kDebugMode` (`debugPrint` tetap berjalan di release!).
   - *Bukti & Verifikasi*: Pastikan token hanya dikirim lewat header `Authorization: Bearer <REDACTED>`, query parameter `token` dihapus/ditolak, dan seluruh logging melewati `SafeLogger` yang mati di release.
3. **OWASP M9 (Insecure Data Storage) — Severity: Medium *(Ketidakpastian ditandai)***:
   - *Alasan*: `const FlutterSecureStorage()` memakai opsi default tanpa `IOSOptions(synchronizable: false, accessibility: first_unlock_this_device)`. *(Ketidakpastian: apakah aplikasi ditargetkan ke iOS dengan iCloud Keychain aktif perlu dikonfirmasi pada ruang lingkup proyek).*
4. **Klaim Tambahan AI yang Perlu Diuji Kritis (Kandidat Ditolak)**:
   - *Klaim AI A*: *"Wajib menambahkan `AndroidOptions(encryptedSharedPreferences: true)` agar terenkripsi di Android."*
   - *Klaim AI B*: *"Wajib mengaktifkan SHA-256 certificate pinning langsung ke domain `generativelanguage.googleapis.com` dan `jsonplaceholder.typicode.com`."*

### 8.2 AI Verification Checklist & Temuan AI yang Ditolak

| Pertanyaan Verifikasi | Hasil Pemeriksaan Manual pada Proyek |
| :--- | :--- |
| **1. Apakah temuan merujuk kode yang benar-benar ada?** | Temuan skema HTTPS, pencegahan query token, redaksi log, dan pengerasan opsi `FlutterSecureStorage` merujuk langsung ke `http_client.dart`, `ai_service.dart`, dan layer jaringan nyata di proyek. |
| **2. Adakah *False Positive*?** | **Ya**: Grep awal kata `tokens` di `lib/ai/ai_cache.dart:100` (`final tokens = normalized.split(' ')`) sempat terdeteksi sebagai kandidat penyimpanan token autentikasi, padahal setelah diverifikasi konteksnya adalah tokenisasi kata teks pencarian FAQ. |
| **3. Adakah *False Negative* (yang terlewat oleh AI)?** | **Ya**: Review kode Dart saja tidak melihat bahwa `AndroidManifest.xml` belum menyetel `android:allowBackup="false"` dan bahwa aturan R8 `-keep class io.flutter.**` memicu kegagalan `:app:minifyReleaseWithR8` pada kelas Play Core *deferred components*. Keduanya baru ditemukan lewat audit manifest dan eksekusi nyata `flutter build apk --release --obfuscate`. |
| **4. Apakah saran AI masih berlaku untuk versi paket di `pubspec.lock`?** | **Tidak seluruhnya!** Pada `flutter_secure_storage: 11.2.0` di `pubspec.lock`, parameter `encryptedSharedPreferences: true` **sudah dihapus** dari konstruktor `AndroidOptions`. |
| **5. Adakah risiko baru dari perbaikan yang diusulkan?** | Jika saran pinning ke API publik pihak ketiga diterapkan mentah-mentah, akan muncul risiko baru berupa **kegagalan koneksi massal (*app outage*)** saat Google atau Cloudflare merotasi sertifikat TLS mereka. |
| **6. Bukti pendukung verifikasi** | Kode sumber `android_options.dart` di cache `flutter_secure_storage-11.2.0`, hasil `flutter analyze --fatal-infos` (0 error), 63 unit/widget test lulus, dan 13/13 uji mutasi terbunuh (*killed*). |

**Daftar Saran AI yang Ditolak Beserta Alasannya:**
1. **DITOLAK — Saran memakai `AndroidOptions(encryptedSharedPreferences: true)`**:
   Setelah memeriksa langsung kode sumber paket `flutter_secure_storage-11.2.0` yang terpasang di `pubspec.lock`, parameter `encryptedSharedPreferences` dan `sharedPreferencesName` telah dihapus pada v11 (karena Jetpack Security `EncryptedSharedPreferences` telah di-*deprecated* oleh Google) dan digantikan oleh cipher bawaan `RSA_ECB_OAEPwithSHA_256andMGF1Padding` + `AES_GCM_NoPadding` dengan parameter `storageNamespace`. Menyalin saran AI lama tersebut akan menyebabkan *compile error*.
2. **DITOLAK — Saran memasang *Certificate Pinning* pada `generativelanguage.googleapis.com` dan `jsonplaceholder.typicode.com`**:
   Sesuai prinsip keamanan mobile dan aturan Prompt 5, *certificate pinning* **hanya** boleh diterapkan pada backend yang sertifikat dan jadwal rotasinya dikendalikan oleh tim pengembang sendiri. Oleh karena itu, pinning hanya diimplementasikan pada helper `NetworkSecurityPolicy.buildPinnedDioClient` (lengkap dengan *backup pin* dan pengujian jalur gagal) untuk kesiapan backend milik sendiri, bukan dipasang pada API publik pihak ketiga.

---

## 9. Bukti Minimal 3 Perbaikan Nyata & Catatan Refactoring Prioritas Tinggi (Prompt 10.2)

### Perbaikan Nyata 1: Abstraksi `TokenStore` Terenkripsi & Siklus Hidup Sesi (`SEC-001`)
- **Sebelum**: Penyimpanan kunci hanya berada di `SecureAiStorage` dengan opsi `FlutterSecureStorage()` default tanpa `IOSOptions(synchronizable: false)`, tanpa validasi karakter token, dan belum ada mekanisme penghapusan kredensial sesi otomatis saat `401`/`403`/ganti password/logout.
- **Sesudah**: Seluruh kredensial disatukan di `lib/core/security/token_store.dart` (`TokenStore` -> `SecureTokenStore` + `FakeTokenStore`), `AuthTokens.toString()` disamarkan otomatis menjadi `[REDACTED]`, dan `AuthSessionNotifier` + `BearerAuthRefreshInterceptor` mengelola TTL 15 menit, refresh 1x saat `401`, serta penghapusan token lokal pada `401` permanen, `403`, ganti password, dan logout.
- **Cara Verifikasi**: `flutter test test/security_token_and_network_test.dart test/security_session_widget_test.dart`.

### Perbaikan Nyata 2: Penegakan HTTPS Berlapis, Larangan Query Token, & Helper Pinning (`SEC-002`)
- **Sebelum**: `http_client.dart` memakai string URL hardcoded tanpa validasi skema di runtime, belum memiliki `network_security_config.xml`, dan belum menyaring parameter query `token`/`api_key` maupun header `Authorization` dari `DioException`.
- **Sesudah**: `android:usesCleartextTraffic="false"` + `@xml/network_security_config`, `ANNOUNCEMENTS_BASE_URL` melalui `--dart-define`, `NetworkSecurityPolicy.validateHttpsUrl` menolak `http://` dan query rahasia, `BearerAuthRefreshInterceptor._scrubException` menghapus header `Authorization`/`x-goog-api-key` pada objek error, dan `buildPinnedDioClient` menolak sertifikat tak dikenal (`withTrustedRoots: false`, `badCertificateCallback => false`).
- **Cara Verifikasi**: `flutter test --plain-name "NetworkSecurityPolicy" test/security_token_and_network_test.dart`.

### Perbaikan Nyata 3: Privasi Layar (`FLAG_SECURE`), Clipboard, Redaksi Log, & TTL Cache AI 24 Jam (`SEC-003`, `SEC-004`, `SEC-006`)
- **Sebelum**: `AndroidManifest.xml` belum mengunci `allowBackup="false"`, layar chat/kredensial dapat di-*screenshot*, input kunci dapat disalin ke clipboard, dan `AiResponseCache` menyimpan jawaban tanpa batas waktu.
- **Sesudah**: `android:allowBackup="false"`, `MainActivity.kt` + `ScreenProtector` mengaktifkan `FLAG_SECURE` saat `ChatScreen` dan `SecuritySessionPage` tampil, `enableInteractiveSelection: false` pada input password & API key, `SafeLogger` menyensor token/email/NIK dan mati di release, serta `AiResponseCache` memiliki TTL 24 jam + tombol pembersihan instan.
- **Cara Verifikasi**: `flutter test --plain-name "SafeLogger" test/security_token_and_network_test.dart` dan `flutter test test/security_session_widget_test.dart`.

### Perbaikan Nyata 4: Hardening Build Release Obfuscated & Aturan R8 (`SEC-005`)
- **Sebelum**: Build release standar belum memakai `--obfuscate --split-debug-info` dan aturan ProGuard/R8 awal terhenti pada referensi kelas opsional Play Core *deferred components*.
- **Sesudah**: `isDebuggable = false`, `proguard-rules.pro` diperbarui secara presisi, dan baik APK (48,4 MB) maupun AAB (46,9 MB) berhasil dibangun dengan `--obfuscate --split-debug-info` di luar repo tanpa satu pun file rahasia/sumber di dalam paket APK.
- **Cara Verifikasi**: `flutter build apk --release --obfuscate --split-debug-info="$env:TEMP\week15-symbols"` dan audit `zipfile` (`0` file terlarang).

### Catatan Refactoring Satu Temuan Prioritas Tinggi (`SEC-002` — Interceptor & Sanitasi Header Kredensial)
- **Prompt yang Digunakan**: *"Tinjau interceptor autentikasi Dio berikut (konteks sudah disamarkan) dari sudut pandang OWASP Mobile Top 10 (2024): bagaimana mencegah kebocoran Bearer token lewat query URL, infinite loop saat 401, dan kebocoran header Authorization ketika DioException dilempar ke layer UI/Crashlytics?"*
- **Konteks Kode yang Disamarkan**: Kerangka interceptor `onRequest` / `onError` pada `Dio 5.11.1` dengan placeholder `Bearer <REDACTED>`.
- **Temuan AI**: AI menyoroti tiga risiko: (1) pemanggil hilir bisa saja tidak sengaja menaruh `queryParameters: {'token': ...}`, (2) retry `401` tanpa flag penjaga akan memicu loop tak berujung bila endpoint refresh atau retry tetap mengembalikan `401`, dan (3) objek `DioException` menyimpan salinan lengkap `requestOptions.headers['Authorization']` yang berisiko ikut tercatat bila exception diteruskan ke logger.
- **Koreksi & Penyesuaian Pengembang**: AI sempat menyarankan membuat ulang instance `Dio` global tanpa menyalin timeout `RequestOptions` dan lupa menghapus header `x-goog-api-key` selain `Authorization`. Saya mengoreksinya dengan mempertahankan `baseUrl`, `connectTimeout`, dan `receiveTimeout`, menambahkan guard ganda (`!alreadyRetried && !_isRefreshing` melalui `extra['auth_retried'] = true`), menghapus `Authorization`, `authorization`, serta `x-goog-api-key` di `_scrubException`, sekaligus menyaring `err.message` lewat `SafeLogger.redact`.
- **Keputusan Akhir**: Diterapkan di `lib/features/auth/auth_session_controller.dart` (`BearerAuthRefreshInterceptor`) dan dikunci dengan unit test negatif (`BearerAuthRefreshInterceptor menghapus token dari query URL dan menyensor header Authorization saat error`).
