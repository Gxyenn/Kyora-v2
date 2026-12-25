# `sql/` — jalur impor standar Kyora

Folder ini adalah **satu-satunya jalur impor database yang didukung** untuk pemasangan
lokal/basic: skema penuh + data dasar yang memang dipakai aplikasi Kyora.

Impor dari database lain (Supabase, Turso, dump pihak ketiga) **sudah dihapus**. Kalau punya
data lama, pindahkan sendiri ke bentuk tabel Kyora, lalu masukkan lewat `psql`/panel setelah
database Kyora berdiri.

## Berkas

| Berkas | Isi |
|---|---|
| `penuh-basic.sql` | Skema penuh (`backend/schema.sql` + semua `backend/migrations/*.sql` sesuai urutan) + data dasar (`app_settings`, room Chat Global, paket Premium). |
| `README.md` | Aturan ini. |

Sejak migrasi `20261219_kyora_media.sql`, tabel `public.media` ikut di baseline. Sejak
`20261220_kyora_media_hibrida.sql`, isinya dibatasi pada **avatar, bukti transfer/TRX, dan gambar
QRIS** (`kind` avatar/bukti/qris); chat global, gift, background, dan stiker tetap di Imgur/catbox.
Kind `background`/`lain` hanya dipertahankan di CHECK untuk baris warisan yang dipindahkan dengan
`vps/media-pindah.sh`. Binernya ada di kolom `data` (bytea), jadi database tetap tumbuh dan
`penuh-basic.sql` ikut membawa struktur tabel itu — bukan isi gambarnya. Backup Postgres
(`vps/backup.sh`) sudah menyertakan tabel ini.

`penuh-basic.sql` adalah **berkas hasil gabungan**. Jangan mengeditnya tangan. Kalau skema
berubah, buat migrasi baru di `backend/migrations/` lalu gabungkan ulang dengan urutan yang
benar (lihat `vps/migrasi.sh`).

## Cara pakai

### Di VPS (disarankan)

```bash
cd vps
./sql-jalan.sh                 # git pull → jalankan SQL baru → migrasi → restart backend
./sql-jalan.sh --dry-run       # lihat rencana, tidak mengubah apa pun
./sql-jalan.sh --tanpa-tarik   # lewati git pull (mis. repo sudah diperbarui manual)
```

Atau dari panel: **Database & Backup → Run SQL**.

`sql-jalan.sh` mencatat setiap berkas yang sudah diterapkan di tabel
`public.skema_terpasang` (nama berkas + checksum SHA-256 + waktu). Berkas yang checksum-nya
sudah sama tidak dijalankan lagi.

### Manual (database kosong)

```bash
psql -v ON_ERROR_STOP=1 -1 -f sql/penuh-basic.sql
```

Gunakan **database kosong**. Berkas ini mencatat seluruh migrasi lama ke
`kyora_infra.migrasi`, sehingga `vps/migrasi.sh` berikutnya tidak menjalankan ulang migrasi
yang bisa menomori ulang `public_id`.

## Urutan

1. `sql/*.sql` diurutkan menurut nama berkas. `penuh-basic.sql` adalah baseline dan harus
   tetap menjadi berkas pertama yang diterapkan pada database kosong.
2. Setelah SQL di `sql/`, `vps/sql-jalan.sh` menjalankan `vps/migrasi.sh` untuk migrasi
   `backend/migrations/` yang belum tercatat.
3. Terakhir backend dinyalakan ulang agar PostgREST dan Deno membaca skema baru.

Pada database yang **sudah berisi** (`public.users` ada), `sql-jalan.sh` melewati
`penuh-basic.sql` dan menandainya sebagai baseline lama. Ini disengaja: menjalankan ulang
migrasi penomoran `public_id` pada data yang sudah ada akan mengubah ID pengguna.

## Aturan berkas

- **Jangan mengubah berkas lama.** Berkas yang sudah pernah diterapkan adalah riwayat; kalau
  isinya diubah, checksum tidak cocok dan `sql-jalan.sh` menolak menjalankannya otomatis.
- **Berkas baru = berkas baru bernomor**, mis. `sql/002_tambah_kolom_x.sql`. Nama harus unik
  dan urut secara leksikografis.
- Satu berkas harus **idempoten sedapat mungkin**: `IF NOT EXISTS`, `ON CONFLICT DO NOTHING`,
  dan jangan pernah `DROP TABLE`, `TRUNCATE`, atau `DELETE` data pengguna.
- Tulis komentar secukupnya dalam bahasa Indonesia, dan sertakan verifikasi singkat di akhir
  berkas bila perlu.
- Jangan menaruh rahasia (token, password, connection string) di berkas SQL.

## Pemulihan

`sql/penuh-basic.sql` bukan alat pemulihan data. Untuk mengembalikan data, gunakan backup
Postgres di `~/backup` dan `vps/pulihkan.sh` (lihat `vps/BACKUP-README.md`).
