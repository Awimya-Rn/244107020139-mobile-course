# Rancangan Skenario Pengujian (Test Scenarios) — Minggu 12

Dokumen ini merancang skenario pengujian untuk fitur utama aplikasi **Catatan (Notes)** (*Clean Architecture + Riverpod v3*) sebelum penulisan kode test dilakukan. Seluruh skenario memakai data terkendali (*fake repository / in-memory fake*) tanpa jaringan atau server asli, dan tidak bergantung pada urutan eksekusi.

---

## Ringkasan Cakupan Skenario

| ID | Fitur / Alur | Kategori | Jenis Test |
| :--- | :--- | :--- | :--- |
| **TC-01** | Validasi input judul catatan kosong & hanya spasi | Kegagalan / Edge | Unit |
| **TC-02** | Validasi batas panjang judul catatan (1, 100, dan 101 karakter + trim) | Kasus Tepi (*Boundary*) | Unit |
| **TC-03** | Pencarian catatan berdasarkan judul (*case-insensitive* & spasi) | Normal & Kasus Tepi | Unit |
| **TC-04** | Repository sukses, data kosong, dan kegagalan baca/tulis pada `NotesNotifier` | Sukses, Kosong, & Kegagalan | Unit / Provider |
| **TC-05** | Tampilan awal, indikator *loading*, dan kondisi data kosong di `NotesPage` | Normal & Kosong | Widget |
| **TC-06** | Penanganan kegagalan muat data (`ErrorView`) dan aksi *Coba lagi* di `NotesPage` | Kegagalan | Widget |
| **TC-07** | Validasi input tidak valid dan penambahan catatan berhasil lewat dialog UI | Kegagalan & Sukses | Widget |
| **TC-08** | Alur utama end-to-end: muat daftar → validasi kosong → tambah catatan → cari → buka detail → kembali | Alur Utama *End-to-End* | Integrasi |

---

## Detail Skenario Pengujian

### TC-01 — Validasi Input Judul Kosong dan Spasi Saja (`AddNote`)
- **Jenis Test**: Unit Test (`test/notes_validation_and_rules_test.dart`)
- **Kondisi Awal**: Instance `AddNote` terhubung ke `FakeNoteRepository` dalam keadaan bersih (`addCallCount == 0`).
- **Tindakan**:
  1. Memanggil `addNote.call(title: '', body: 'Isi catatan')`.
  2. Memanggil `addNote.call(title: '   \t\n  ', body: 'Isi catatan')`.
- **Hasil yang Diharapkan**:
  - Kedua pemanggilan mengembalikan `note == null` dan `failure` bertipe `ValidationFailure` dengan pesan `'Judul tidak boleh kosong.'`.
  - `FakeNoteRepository.addNote` **tidak pernah dipanggil** (`addCallCount == 0`).

### TC-02 — Validasi Nilai Batas Panjang Judul & Trimming (`AddNote`) — *Kasus Tepi*
- **Jenis Test**: Unit Test (`test/notes_validation_and_rules_test.dart`)
- **Kondisi Awal**: Instance `AddNote` terhubung ke `FakeNoteRepository`.
- **Tindakan**:
  1. Mengirim judul `1` karakter (`'A'`).
  2. Mengirim judul tepat `100` karakter (`'a' * 100`) serta judul `100` karakter dibungkus spasi di awal/akhir (`'  ${'a' * 100}  '`).
  3. Mengirim judul `101` karakter (`'a' * 101`).
  4. Mengirim judul `'  Jadwal UTS  '` dan isi `'  Ruang 301  '`.
- **Hasil yang Diharapkan**:
  - Panjang `1` dan `100` karakter (termasuk yang memiliki spasi pembungkus sehingga panjang bersihnya `100`) **berhasil** (`failure == null`, `note != null`).
  - Panjang `101` karakter **ditolak** dengan `ValidationFailure('Judul maksimal 100 karakter.')` dan tidak diteruskan ke repository.
  - Judul dan isi disimpan dalam bentuk sudah di-`trim()` (`'Jadwal UTS'` dan `'Ruang 301'`).

### TC-03 — Aturan Pencarian Catatan (`SearchNotes`) — *Kasus Tepi*
- **Jenis Test**: Unit Test (`test/notes_validation_and_rules_test.dart`)
- **Kondisi Awal**: Daftar berisi 3 catatan berbeda (`'Catatan Kuliah'`, `'Belanja Kampus'`, `'Jadwal UTS'`).
- **Tindakan**:
  1. Mengevaluasi `isQueryActive('')`, `isQueryActive('   ')`, dan `isQueryActive('uts')`.
  2. Memanggil `searchNotes(notes, '   ')` (spasi saja).
  3. Memanggil `searchNotes(notes, '  uTs  ')` (huruf besar-kecil campuran dengan spasi tepi).
  4. Memanggil `searchNotes(notes, 'tidak-ada')`.
- **Hasil yang Diharapkan**:
  - `isQueryActive` bernilai `false` untuk string kosong/spasi saja, dan `true` untuk `'uts'`.
  - Query kosong/spasi mengembalikan seluruh 3 catatan dalam list *unmodifiable*.
  - Query `'  uTs  '` mencocokkan `'Jadwal UTS'` secara *case-insensitive*.
  - Query tidak cocok mengembalikan list kosong (`[]`).

### TC-04 — Isolasi Repository & Penanganan Error `NotesNotifier` — *Kegagalan*
- **Jenis Test**: Unit / Provider Test (`test/notes_repository_and_notifier_test.dart`)
- **Kondisi Awal**: `ProviderContainer` dengan override `noteRepositoryProvider` menggunakan `FakeNoteRepository` untuk 3 skenario terpisah:
  - Mode **sukses** (2 catatan awal)
  - Mode **kosong** (0 catatan)
  - Mode **error** (`failFetch: true` mengembalikan `LocalFailure`, serta `failAdd: true` saat menyimpan)
- **Tindakan**:
  1. Membaca `notesProvider.future` pada masing-masing mode.
  2. Memanggil `notesProvider.notifier.add('Judul Valid', 'Isi')` saat `failAdd: true`.
- **Hasil yang Diharapkan**:
  - Mode sukses menghasilkan `AsyncData` berisi 2 catatan terurut.
  - Mode kosong menghasilkan `AsyncData` berisi `[]`.
  - Mode error membuat `notesProvider` berstatus **`AsyncError`** berisi `LocalFailure` asli (**bukan** diam-diam berubah menjadi `AsyncData([])`).
  - Saat `add` gagal di repository, fungsi mengembalikan pesan error non-null dan state daftar catatan sebelumnya tidak rusak.

### TC-05 — Tampilan Awal, Loading, dan Data Kosong (`NotesPage`)
- **Jenis Test**: Widget Test (`test/notes_widget_test.dart`)
- **Kondisi Awal**: `NotesPage` dibungkus `ProviderScope` dengan override `noteRepositoryProvider` memakai `FakeNoteRepository`.
- **Tindakan**:
  1. Pada mode *pending* (`Completer` belum diselesaikan), render widget lalu `pump()`.
  2. Selesaikan `Completer` dengan 2 catatan, lalu `pumpAndSettle()`.
  3. Pada test terpisah dengan repository kosong (`items: []`), render widget dan `pumpAndSettle()`.
  4. Pada daftar terisi, masukkan kata kunci tidak cocok di `notes_search_field`.
- **Hasil yang Diharapkan**:
  - Saat masih pending, `CircularProgressIndicator` tampil di layar.
  - Setelah data masuk, kedua judul catatan tampil di daftar.
  - Saat data kosong tanpa pencarian, teks `'Belum ada catatan.'` tampil.
  - Saat pencarian tidak cocok, teks `'Tidak ada catatan yang cocok.'` tampil.

### TC-06 — Pesan Error dan Pemulihan Coba Lagi (`NotesPage`) — *Kegagalan*
- **Jenis Test**: Widget Test (`test/notes_widget_test.dart`)
- **Kondisi Awal**: `FakeNoteRepository(failFetch: true)` melempar `LocalFailure('Database terkunci (simulasi)')`.
- **Tindakan**:
  1. Render `NotesPage` dan `pumpAndSettle()`.
  2. Ubah kondisi fake menjadi `failFetch: false` dengan 1 catatan, lalu tekan tombol `'Coba lagi'`.
- **Hasil yang Diharapkan**:
  - `ErrorView` tampil menampilkan pesan `'Database terkunci (simulasi)'` dan tombol `'Coba lagi'` (tidak menampilkan `'Belum ada catatan.'`).
  - Setelah `'Coba lagi'` ditekan, indikator error hilang dan catatan tampil di daftar.

### TC-07 — Input Tidak Valid & Tambah Catatan Berhasil (`NotesPage` + `_AddNoteDialog`)
- **Jenis Test**: Widget Test (`test/notes_widget_test.dart`)
- **Kondisi Awal**: `NotesPage` tampil dengan `FakeNoteRepository` kosong yang bersifat stateful (*in-memory*).
- **Tindakan**:
  1. Ketuk FAB tambah catatan (`Key('notes_add_fab')`).
  2. Biarkan `Key('note_title_field')` berisi spasi saja `'   '`, lalu ketuk `Key('save_note_button')`.
  3. Masukkan judul valid `'Tugas Minggu 12'` dan isi `'Menulis unit, widget, dan integration test'`, lalu ketuk `Key('save_note_button')` dan `pumpAndSettle()`.
- **Hasil yang Diharapkan**:
  - Pada input spasi saja, dialog tidak tertutup dan pesan validasi `'Judul tidak boleh kosong.'` tampil.
  - Setelah input valid disimpan, dialog tertutup dan `'Tugas Minggu 12'` langsung muncul pada `NotesList`.

### TC-08 — Alur Utama End-to-End Fitur Catatan (`MyApp`)
- **Jenis Test**: Integration Test (`integration_test/app_test.dart`)
- **Kondisi Awal**: Aplikasi penuh `MyApp()` (`GoRouter` + `ProviderScope`) dijalankan dengan dependency terkendali (`FakeNoteRepository`, `FakeAnnouncementRepository`, `FakeAiStorage`, `FakeSseHttpClient`) tanpa database SQLite disk atau server asli.
- **Tindakan**:
  1. Verifikasi halaman beranda `'Catatan'` dan kondisi kosong `'Belum ada catatan.'`.
  2. Ketuk `notes_add_fab`, uji simpan judul kosong (pastikan dialog tetap muncul bersama pesan validasi), lalu isi judul `'Catatan Integrasi QA'` dan isi `'Alur lengkap tambah, cari, dan buka detail'`, lalu ketuk `save_note_button`.
  3. Ketik `'Integrasi'` pada `notes_search_field` untuk memastikan filtering bekerja.
  4. Ketuk item `'Catatan Integrasi QA'` untuk menavigasi ke `NoteDetailPage`, verifikasi isi detail tampil, lalu kembali ke halaman `'Catatan'`.
- **Hasil yang Diharapkan**:
  - Seluruh alur navigasi, validasi, penyimpanan state, pencarian, dan tampilan detail berjalan mulus dari awal hingga kembali ke daftar tanpa error.
