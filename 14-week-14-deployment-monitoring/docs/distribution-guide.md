# Panduan Distribusi Beta Terbatas & Template Laporan Tester (`distribution-guide.md`)

Rilis Minggu 14 ditujukan **hanya untuk distribusi beta terbatas** (bukan rilis publik produksi), menggunakan **Google Play Console Internal Testing** atau alternatif **Firebase App Distribution**.

---

## Opsi A — Google Play Console (Internal Testing)

Langkah-langkah yang dijalankan secara manual oleh pemilik akun developer Play Console:

1. **Siapkan AAB Bertanda Tangan Rilis**:
   - Pastikan `pubspec.yaml` sudah menaikkan `version` + `build number` (mis. `1.1.0+2`).
   - Pastikan `android/key.properties` mengarah ke `upload-keystore.jks` di luar repository, lalu jalankan `flutter build appbundle --release`.
2. **Pilih atau Buat Aplikasi**:
   - Masuk ke [Google Play Console](https://play.google.com/console) → pilih aplikasi Anda (atau klik **Create app** jika baru, isi nama aplikasi, bahasa default, tipe aplikasi, dan deklarasi awal).
3. **Buka Track Internal Testing**:
   - Di menu kiri, buka **Testing → Internal testing**.
4. **Tambah Daftar Tester Terbatas**:
   - Pilih tab **Testers** → buat atau pilih *Email list* (maksimal tester internal terbatas, misalnya dosen/asisten/tim QA) → simpan perubahan.
5. **Unggah AAB & Isi Catatan Rilis**:
   - Buka tab **Releases** → klik **Create new release**.
   - Unggah `build/app/outputs/bundle/release/app-release.aab`.
   - Isi **Release notes** (ringkasan fitur catatan, chat AI dengan API key milik tester, pengumuman, dan tombol sinyal beta).
6. **Tinjau Peringatan & Terbitkan ke Track Internal**:
   - Klik **Next** → periksa semua *Errors* (wajib nol) dan *Warnings* (mis. simbol native/deklarasi izin atau SDK target).
   - Klik **Save** lalu **Rollout to Internal testing**.
7. **Bagikan Link Opt-in Hanya ke Tester**:
   - Kembali ke tab **Testers** → salin **Copy link** (*opt-in URL*) → kirimkan **hanya** kepada anggota daftar tester internal yang sudah didaftarkan.

---

## Opsi B — Alternatif Firebase App Distribution (Jika Tidak Memiliki Akses Play Console)

Jika belum memiliki akun Google Play Developer (\$25), distribusi beta dapat dilakukan lewat **Firebase App Distribution**:

1. Buka **Firebase Console** → pilih proyek → menu **Release & Monitor → App Distribution**.
2. Untuk Firebase App Distribution, distribusi langsung ke perangkat Android memakai **APK** (`flutter build apk --release`) atau AAB (jika proyek Firebase sudah ditautkan ke Play Console).
3. Unggah `build/app/outputs/flutter-apk/app-release.apk` (atau via CLI `firebase appdistribution:distribute`), tambahkan email tester internal ke grup tester, isi catatan rilis, dan bagikan undangan resmi dari Firebase.
4. **Keterbatasan Layanan**:
   - Memerlukan akun Google + proyek Firebase aktif.
   - Tester harus mengaktifkan opsi **Install unknown apps** di Android (untuk APK) dan menerima undangan email dengan akun Google terdaftar.
   - Tidak memvalidasi kebijakan metadata Google Play Store secara penuh sebagaimana Play Console.

---

## Template Laporan Tester (Anonim & Bebas Data Pribadi)

> **PERINGATAN PRIVASI UNTUK TESTER**:
> **DILARANG keras** meminta atau mengirimkan **API key Gemini, password, token, NIK, nomor HP, email pribadi, maupun screenshot layar yang menampilkan data pribadi/kredensial** di dalam laporan bug! Jika ada teks sensitif di screenshot atau log, **sensor/blur lebih dahulu** sebelum dikirim.

Salin dan isi template berikut untuk setiap temuan bug dari tester:

```markdown
### Laporan Uji Beta #___
- **Versi / Build Number**: `contoh: 1.1.0+2`
- **Perangkat & Versi OS**: `contoh: Samsung Galaxy A54 / Android 14 (jangan tulis IMEI/Serial)`
- **Skenario / Layar**: `Catatan / Detail / Pengumuman / Asisten AI`
- **Langkah Reproduksi**:
  1. ...
  2. ...
  3. ...
- **Hasil yang Diharapkan**:
  - ...
- **Hasil Aktual**:
  - ...
- **Bukti yang Sudah Disamarkan**:
  - Screenshot: `[lampirkan gambar setelah sensor data pribadi/API key]`
  - Potongan log (jika ada, bebas token/email/userId): `[tempel di sini]`
```
