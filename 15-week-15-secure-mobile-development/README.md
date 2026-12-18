# Campus Assistant & Clean Notes — Minggu 15: Secure Mobile Development

Proyek ini merupakan hasil pengerjaan Codelab Flutter Minggu 15 (**Secure Mobile Development**) pada aplikasi **`aplikasi_pertama`** (*Clean Architecture* + **Riverpod v3**). Tahap ini memperkeras keamanan penyimpanan kredensial, siklus hidup sesi/token, komunikasi jaringan HTTPS/TLS, konfigurasi build rilis Android, rantai pasok dependensi, serta pelindungan privasi pengguna (UU No. 27 Tahun 2022 tentang Pelindungan Data Pribadi).

---

## 1. Tujuan & Ruang Lingkup

### Tujuan
1. Menyusun inventaris permukaan serangan dan **Threat Model** berbasis aset yang dipetakan ke **OWASP Mobile Top 10 (2024) M1–M10**.
2. Mengamankan penyimpanan kredensial kecil dan siklus hidup sesi melalui satu abstraksi `TokenStore` di atas `flutter_secure_storage` v11.2.0 (`AndroidKeyStore` RSA-OAEP + AES-GCM & iOS Keychain `first_unlock_this_device`, `synchronizable: false`).
3. Menegakkan komunikasi HTTPS murni tanpa kredensial di URL/log, menyiapkan dan menguji jalur gagal *certificate pinning* untuk backend milik sendiri, serta mengeraskan artefak rilis (`--obfuscate --split-debug-info`, R8/ProGuard, `allowBackup="false"`, `isDebuggable = false`).
4. Menerapkan prinsip *data minimization*, perlindungan layar `FLAG_SECURE`, pembatasan clipboard, retensi TTL cache AI 24 jam, serta verifikasi kritis atas review keamanan berbantuan AI.

### Ruang Lingkup & Batasan Etika
- Seluruh pengujian keamanan hanya dilakukan pada kode aplikasi sendiri, `FakeTokenStore`, `SimulatedCampusAuthGateway`, serta server TLS *loopback* (`127.0.0.1`) sementara yang memakai sertifikat *ephemeral* saat runtime test (**tidak** memindai layanan pihak ketiga dan **tidak** menyimpan private key, keystore, atau kredensial asli di repository).
- Aplikasi saat ini berkomunikasi dengan API publik pihak ketiga (`jsonplaceholder.typicode.com`, `generativelanguage.googleapis.com`, `picsum.photos`) dan **belum memiliki backend autentikasi milik sendiri**; oleh sebab itu batasan pencabutan sesi sisi server dan ketidakberlakuan *certificate pinning* pada domain pihak ketiga didokumentasikan secara jujur tanpa mengada-ada.

---

## 2. Daftar Dokumentasi Keamanan

- **Threat Model & Inventaris Aset**: [docs/threat-model.md](docs/threat-model.md) — Inventaris endpoint, storage, permission, dependensi, analisis 6 ancaman berbasis aset (`TM-01` s.d. `TM-06`), urutan prioritas, dan pemetaan lengkap **OWASP Mobile Top 10 (2024) M1–M10**.
- **Security Review, Privasi (UU PDP), & Verifikasi AI**: [docs/security-review.md](docs/security-review.md) — Tabel temuan `SEC-001` s.d. `SEC-007`, panduan & template `adb shell run-as` di build debug, variabel `--dart-define`, keamanan jaringan & kontrol server (anti-IDOR, rate limiting, audit log), audit artefak rilis, audit dependensi & lisensi + panduan MobSF, tinjauan privasi UU No. 27 Tahun 2022 (PDP), *AI Prompt Challenge* + *AI Verification Checklist* (beserta saran AI yang ditolak), dan bukti perbaikan nyata.
- **Risk Register (Risiko Sisa)**: [docs/risk-register.md](docs/risk-register.md) — Daftar risiko sisa (`RISK-001` s.d. `RISK-007`), tingkat risiko sisa, keputusan penerimaan risiko (*risk acceptance*), dan pemicu peninjauan ulang.

---

## 3. Ringkasan Hasil Verifikasi Asli

| Pemeriksaan | Perintah | Hasil Asli |
| :--- | :--- | :--- |
| Format Kode | `dart format --output=none --set-exit-if-changed .` | **Lulus (`ExitCode: 0`)** — 54 file rapi, 0 perubahan tertunda |
| Analisis Statis Ketat | `flutter analyze --fatal-infos` | **Lulus (`ExitCode: 0`)** — `No issues found!` |
| Unit, Negatif, & Widget Test | `flutter test --coverage` | **Lulus (`ExitCode: 0`)** — **63 / 63 test lulus** pada 10 file test |
| Line Coverage (LCOV) | `coverage/lcov.info` | **66,99% total** (`1.230 / 1.836` baris); modul keamanan & fitur inti **73,6% – 100,0%** |
| Verifikasi Uji Mutasi | Script mutasi 13 fitur lintas 10 file test | **13 / 13 Killed (`100%`)** — setiap suite gagal (`exit=1`) saat fiturnya dirusak |
| Audit Secret Git & `lib/` | `git ls-files` + grep kata kunci sensitif di `lib/` | **0 kebocoran secret/keystore/file `.env`** (seluruh temuan grep terverifikasi aman) |
| Build Release APK Obfuscated | `flutter build apk --release --obfuscate --split-debug-info="$env:TEMP\week15-symbols"` | **Berhasil (`ExitCode: 0`)** — `app-release.apk` (**48,4 MB**), 72 entri, **0 file terlarang** |
| Build Release AAB Obfuscated | `flutter build appbundle --release --obfuscate --split-debug-info="$env:TEMP\week15-symbols"` | **Berhasil (`ExitCode: 0`)** — `app-release.aab` (**46,9 MB**) + file `.symbols` terpisah |

---

## 4. Bukti Screenshot Verifikasi (`screenshots/`)

### 4.1 Hardening Konfigurasi Android & Network Security Config
Konfigurasi `AndroidManifest.xml` menonaktifkan backup (`android:allowBackup="false"`), memblokir trafik HTTP tanpa enkripsi (`android:usesCleartextTraffic="false"`), dan mengikat kebijakan jaringan ke `@xml/network_security_config` yang hanya mengizinkan HTTPS/TLS dengan *system trust anchors*:

![Hardening Konfigurasi Android dan Network Security Config](screenshots/manifest-hardening.png)

### 4.2 Audit Secrets pada Repository Git, Kode Sumber, & Artefak Rilis
Pemeriksaan indeks Git (`git ls-files`), pencarian pola kata kunci sensitif di `lib/`, serta inspeksi daftar isi paket rilis (`unzip -l`) membuktikan tidak ada file secret, keystore, `.env`, atau kredensial hardcoded yang bocor:

![Audit Secrets dan Artefak Rilis](screenshots/secrets-audit.png)

### 4.3 Build Release Ter-obfuscate & Pemisahan Debug Symbols
Kompilasi kandidat rilis dengan `--release --obfuscate --split-debug-info` berhasil membangun paket `app-release.aab` dan memisahkan file simbol (`app.android-arm.symbols`, `app.android-arm64.symbols`, `app.android-x64.symbols`) untuk kebutuhan *crash symbolication* tanpa menyertakannya di dalam artefak distribusi:

![Build Release Ter-obfuscate dan Split Debug Info](screenshots/obfuscation.png)

> **Catatan**: Simbol debug wajib disimpan di luar repository Git (diabaikan melalui `.gitignore` pada pola `/symbols/` dan `*.symbols`).

### 4.4 Pengujian Keamanan Otomatis & Analisis Statis
Hasil eksekusi pengujian otomatis (`flutter test` -> `All tests passed!`) dan pemeriksaan analisis statis ketat (`flutter analyze --fatal-infos`):

![Hasil Test Keamanan dan Analisis Statis](screenshots/test_security.png)

---

## 5. Cara Menjalankan

### 5.1 Pemeriksaan Kualitas & Pengujian Otomatis
```powershell
cd 15-week-15-secure-mobile-development

flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --coverage
```

### 5.2 Menjalankan Aplikasi dengan `--dart-define` (Hanya Nilai Non-Rahasia)
```powershell
flutter run --dart-define=ANNOUNCEMENTS_BASE_URL=https://jsonplaceholder.typicode.com
```
> **Penting**: Jangan pernah menaruh API key atau secret pada `--dart-define` karena nilainya ikut terkompilasi ke dalam binary aplikasi dan dapat diekstrak melalui *reverse engineering*.

### 5.3 Menjalankan Integration Test pada Perangkat / Emulator
```powershell
flutter test integration_test/app_test.dart -d <device_id>
```
*(Menguji alur penuh tanpa kredensial produksi: tambah catatan -> navigasi ke halaman **Keamanan Sesi & Privasi** -> login akun uji -> akses data terproteksi -> logout menghapus token lokal).*

### 5.4 Membangun Artefak Release Terobfuskasi (Simbol Disimpan di Luar Repo)
```powershell
$symDir = Join-Path $env:TEMP "week15-symbols"
flutter build apk --release --obfuscate --split-debug-info="$symDir"
flutter build appbundle --release --obfuscate --split-debug-info="$symDir"
```

---

## 6. Mini Project — Security Review Skenario Industri 1 Sprint

**Skenario**: Aplikasi *Portal Akademik & Dompet Kantin Kampus* yang akan dirilis ke 5.000 mahasiswa dalam waktu 1 sprint (2 minggu).

1. **3 Aset Kritis**:
   - **Aset 1**: Token sesi pembayaran & otorisasi KRS (`access_token` + `refresh_token`).
   - **Aset 2**: Saldo & mutasi transaksi dompet kantin mahasiswa (integritas nominal & kepemilikan akun).
   - **Aset 3**: Data identitas pribadi mahasiswa (NIK, NIM, nomor telepon darurat, transkrip nilai).
2. **2 Kontrol Wajib (Tidak Boleh Ditawar Sebelum Rilis)**:
   - **Kontrol Wajib 1 (Klien + Jaringan)**: Penyimpanan token di Keystore/Keychain (`flutter_secure_storage` dengan `synchronizable: false`), HTTPS wajib tanpa *cleartext*, `FLAG_SECURE` pada layar PIN/QR pembayaran, dan tanpa secret di binary klien.
   - **Kontrol Wajib 2 (Server Backend)**: Otorisasi kepemilikan per objek (*anti-IDOR*) + *idempotency key* & tanda tangan server pada setiap mutasi transaksi, disertai pencabutan *refresh token* di database server saat logout/ganti PIN.
3. **2 Risiko yang Diterima Sementara (*Accepted Risks*)**:
   - **Risiko Diterima 1**: Belum memasang SDK *commercial RASP / advanced hardware attestation* di Sprint 1 karena keterbatasan lisensi dan jadwal; dikompensasi dengan batas maksimal saldo dompet Rp250.000 dan *rate limiting* transaksi di server.
   - **Risiko Diterima 2**: Cache daftar menu kantin publik disimpan di SQLite tanpa SQLCipher demi performa buka halaman instan di perangkat *low-end*, karena tidak memuat PII maupun token.
4. **Rencana Verifikasi Satu Sprint (10 Hari Kerja)**:
   - *Hari 1–3*: Implementasi `TokenStore`, interceptor 401 refresh + server token revocation, dan `network_security_config.xml`.
   - *Hari 4–6*: Pengujian negatif otorisasi server (uji silang Akun A mengakses transaksi Akun B harus `403`) dan audit redaksi log/Crashlytics.
   - *Hari 7–8*: Build `--release --obfuscate --split-debug-info`, audit `unzip -l` & MobSF manifest, serta *smoke test* perangkat fisik non-debuggable.
   - *Hari 9–10*: Triage akhir *Risk Register* bersama tim akademik dan penandatanganan rilis produksi.
5. **Trade-off Keamanan vs Kegunaan (*Usability*) vs Jadwal**:
   - TTL *access token* 15 menit + *silent refresh* menjaga keamanan tinggi tanpa memaksa mahasiswa login berulang kali setiap jam (*usability* tetap nyaman).
   - Mematikan seleksi clipboard (`enableInteractiveSelection: false`) hanya pada field PIN/password melindungi dari *clipboard snooping*, namun tetap mengizinkan autofill OS yang terukur.
   - Menunda *certificate pinning* sampai sistem otomasi *backup pin* siap mencegah risiko *outage* jadwal rilis, sambil tetap aman dari penyadapan jaringan umum lewat penolakan *cleartext* dan pemblokiran *user-installed CA* di Android 7+.

---

## 7. Pertanyaan Refleksi

### 1. Risiko keamanan apa yang paling berdampak dan mengapa?
Risiko yang paling berdampak pada aplikasi ini adalah **kompromi kredensial sesi dan API key pengguna (`TM-01` — OWASP M1 & M9)** serta **penyadapan/kebocoran token pada jalur komunikasi dan log (`TM-02` — OWASP M3 & M5)**. Apabila Gemini API key (pola BYOK) atau `AuthTokens` disimpan dalam teks biasa (`SharedPreferences` standar), ikut tercadangkan melalui `adb backup`, tercetak di `debugPrint` pada build rilis, atau terkirim lewat query parameter URL (`?token=...`), penyerang dapat menyalahgunakan kuota API berbayar milik pengguna maupun mengambil alih sesi akun tanpa sepengetahuan pemilik perangkat. Oleh karena itu, mitigasi prioritas tertinggi difokuskan pada isolasi `SecureTokenStore` (Keystore AES-GCM / Keychain `synchronizable: false`), pengiriman header-only dengan sanitasi `DioException`, `allowBackup="false"`, `FLAG_SECURE`, dan redaksi otomatis `SafeLogger`.

### 2. Kontrol mana yang gagal atau belum ada, bagaimana prioritasnya?
Kontrol yang saat ini belum ada secara penuh di sisi produksi adalah **pencabutan sesi (*token revocation*) di sisi server & *backend AI proxy*** (**Prioritas 1** saat backend kustom dibangun), diikuti **penandatanganan keystore rilis produksi terproteksi di luar fallback debug CI** (**Prioritas 2** sebelum distribusi Play Store), serta **enkripsi database lokal SQLCipher untuk `campus_notes.db`** (**Prioritas 3** apabila kelak menyimpan data kategori spesifik/sensitif). Saat ini penghapusan token ketika logout baru menghapus kredensial lokal di perangkat karena aplikasi masih berupa klien tanpa server autentikasi milik sendiri, sehingga pengadaan backend perantara dan endpoint `/auth/revoke` menjadi prioritas utama sebelum rilis publik.

### 3. Bagian mana dari hasil AI yang saya tolak setelah verifikasi, mengapa?
Ada dua saran AI yang saya tolak setelah memverifikasi langsung dokumentasi/kode sumber paket di `pubspec.lock` dan arsitektur jaringan proyek:
- **Menolak penggunaan `AndroidOptions(encryptedSharedPreferences: true)`**: Setelah memeriksa langsung kode sumber paket `flutter_secure_storage: 11.2.0` yang terpasang, parameter `encryptedSharedPreferences` dan `sharedPreferencesName` ternyata sudah **dihapus** di v11 (seiring di-*deprecated*-nya `EncryptedSharedPreferences` Jetpack oleh Google) dan digantikan secara bawaan oleh cipher `RSA_ECB_OAEPwithSHA_256andMGF1Padding` + `AES_GCM_NoPadding` dengan `storageNamespace`. Menerapkan saran AI tanpa verifikasi versi paket akan menimbulkan *compile error*.
- **Menolak pemasangan *certificate pinning* langsung ke domain publik pihak ketiga (`generativelanguage.googleapis.com` dan `jsonplaceholder.typicode.com`)**: Kami tidak mengendalikan jadwal rotasi sertifikat TLS milik Google maupun Cloudflare. Memaksakan pinning pada domain pihak ketiga justru menciptakan risiko baru berupa lumpuhnya aplikasi secara massal (*self-inflicted outage*) saat penyedia merotasi sertifikat; sebagai gantinya, pinning (`buildPinnedDioClient` dengan *backup pin*) disiapkan dan diuji khusus untuk domain backend yang dikendalikan sendiri.

### 4. Risiko sisa apa yang diterima, dengan justifikasi apa?
Berdasarkan [docs/risk-register.md](docs/risk-register.md), beberapa risiko sisa yang diterima secara sadar beserta justifikasinya meliputi:
- **Penghapusan token lokal belum mencabut sesi di server (`RISK-001`) & pola BYOK Gemini API key di klien (`RISK-004`)**: Diterima sementara khusus untuk ruang lingkup prototipe akademik tanpa server sendiri, dikompensasi dengan TTL *access token* pendek (15 menit), penyimpanan terenkripsi Keystore/Keychain, `FLAG_SECURE`, dan ketiadaan kunci milik developer di dalam APK.
- **Tanpa *certificate pinning* pada API publik pihak ketiga (`RISK-002`)**: Diterima untuk mencegah *outage* saat rotasi sertifikat pihak ketiga, sambil tetap dilindungi penolakan *cleartext* dan `<certificates src="system" />` di `network_security_config.xml` (menolak *user-installed CA* di Android 7+ release).
- **Database catatan lokal `campus_notes.db` belum memakai SQLCipher (`RISK-003`) & peringatan informasi DWARF ELF pada build Flutter tanpa flag `--strip` (`RISK-007`)**: Diterima karena `campus_notes.db` hanya memuat catatan perkuliahan (bukan token/kredensial) yang sudah terisolasi sandbox UID Android dengan `allowBackup="false"`, sementara simbol Dart telah di-*obfuscate* dan dipisahkan ke luar repository melalui `--split-debug-info`.
