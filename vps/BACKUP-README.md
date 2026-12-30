# Backup Pintar Kyora — isi berkas & cara pulihkan

Backup dibuat oleh `vps/backup.sh` (dijadwalkan tiap hari pukul 03:15 dengan `--otomatis`) dan disimpan
di `~/backup` (retensi 14 hari, selalu menjaga minimal 3 ZIP terbaru). Backup manual:
- `./backup.sh` — backup pintar penuh + ZIP terverifikasi SHA-256
- `./backup.sh --ringkas` — hanya simpan ZIP terverifikasi (hemat ruang disk)
- `./backup.sh --cek <berkas.zip>` — periksa isi, statistik, & checksum SHA-256 tanpa memulihkan
- Atau lewat panel → **Database & Backup**.

Semua perintah di bawah dijalankan dari folder `vps/` (kecuali `./start.sh` dari root repo).

## Pindah server (1 perintah — backup lama maupun baru)

Tiap backup membuat **satu** berkas `kyora-backup-<waktu>.zip` (dan symlink `kyora-backup-terbaru.zip`)
berisi Postgres (**semua skema aplikasi** termasuk tabel `media`, clan, pengguna), `sqld`
(chat, komentar, transaksi, gift), salinan `.env`, daftar migrasi (`migrasi.txt`), serta
`manifest.json` berisi checksum SHA-256 dan versi repo.

Di server baru, cukup unggah berkas backup (baik **backup baru format v2** maupun **backup lama v1 / `.dump` / `.sql.gz`**) lalu jalankan:

```bash
ssh user@IP_VPS_BARU 'mkdir -p ~/backup'
scp kyora-backup-YYYYMMDD-HHMMSS.zip user@IP_VPS_BARU:~/backup/
ssh user@IP_VPS_BARU
git clone https://github.com/Gxyenn/Kyora-v2.git && cd Kyora-v2
./start.sh --backup ~/backup/kyora-backup-YYYYMMDD-HHMMSS.zip
```

Atau langsung lewat installer tanpa menu:

```bash
cd ~/Kyora-v2/vps
./pasang.sh --backup ~/backup/kyora-backup-YYYYMMDD-HHMMSS.zip
```

Yang terjadi otomatis saat pindah server:
1. Integritas ZIP & checksum SHA-256 diverifikasi terlebih dahulu.
2. Rahasia & konfigurasi dari `.env` di dalam ZIP (`JWT_SECRET`, `SERVICE_ROLE_KEY`, Firebase, Midtrans, Katalog, DANA, email pemilik/admin, limit) **digabung pintar** ke `.env` server baru — sehingga login pengguna tidak terputus dan kamu tidak perlu mengetik ulang kunci, sementara `PUBLIC_URL`, `DOMAIN`, dan password Postgres tetap memakai milik server baru.
3. Postgres dan `sqld` dipulihkan ke database salinan, catatan migrasi asal dipulihkan, lalu `migrasi.sh` menerapkan semua migrasi terbaru secara otomatis (backup lama langsung naik ke skema terbaru).

Untuk memulihkan pada server yang sudah berjalan:

```bash
cd ~/Kyora-v2/vps
./pulihkan.sh ~/backup/kyora-backup-YYYYMMDD-HHMMSS.zip
```

`pulihkan.sh` juga menerima `--env-mode gabung|simpan|timpa`, `--yes`, dan `--tanpa-cadangan`.
Database lama tidak dihapus (diganti nama menjadi `kyora_lama_<waktu>`), dan bila database aktif
sudah berisi pengguna, cadangan pengaman ringkas dibuat otomatis sebelum ditukar.
Lewat panel: **Database & Backup → Pulihkan dari backup (ZIP / dump / path sendiri)**.

## Berkas yang dibuat

| Berkas | Isi | Cara pulihkan |
|---|---|---|
| `kyora-backup-<waktu>.zip` | **Paket pintar v2**: dump Postgres (semua skema + media) + SQL fallback + `sqld.jsonl` + `.env` + `migrasi.txt` + `manifest.json` (SHA-256). | `./start.sh --backup <zip>` atau `./pulihkan.sh <zip>` |
| `kyora-backup-terbaru.zip` | Symlink ke ZIP terverifikasi terbaru. | Praktis untuk `scp` cepat. |
| `postgres-<waktu>.dump` | Postgres semua skema aplikasi, format custom `pg_dump -Fc`. | `./pulihkan.sh ~/backup/postgres-<waktu>.dump` |
| `postgres-sql-<waktu>.sql.gz` | SQL teks **skema + data** (siap-jalan, fallback lintas versi). | `./pulihkan.sh ~/backup/postgres-sql-<waktu>.sql.gz` |
| `postgres-data-<waktu>.sql.gz` | SQL teks **data saja** (tanpa skema). | Isi ke database yang sudah punya skema: `gunzip -c ... \| docker compose exec -T db psql -U postgres -d postgres -v ON_ERROR_STOP=1` |
| `postgres-penuh-<waktu>.sql.gz` | `pg_dumpall`: semua database + peran/role. | `gunzip -c ... \| docker compose exec -T db psql -U postgres -d postgres` (hati-hati: menimpa peran) |
| `sqld-<waktu>.jsonl` | Seluruh isi sqld (chat, komentar, transaksi Premium, gift). | `./pulihkan.sh ~/backup/sqld-<waktu>.jsonl` |
| `env-<waktu>.bak` | Salinan `.env` (rahasia, mode 600). | Salin kembali ke `vps/.env`, lalu `docker compose up -d kyora`. |

Semua media Kyora (foto profil, GIF, background, lampiran chat, stiker, logo/banner clan, bukti
bayar, QRIS) disimpan di `public.media` dan **ikut otomatis** di semua backup Postgres & ZIP.

`postgres-*.dump` dan `postgres-sql-*.sql.gz` adalah pilihan utama untuk memulihkan seluruh
database. `postgres-data-*.sql.gz` berguna bila ingin memindahkan data ke database baru yang
sudah dibuatkan skema.

## Pulihkan Postgres (aman)

```bash
cd vps
./pulihkan.sh ~/backup/postgres-YYYYMMDD-HHMM.dump
```

Skrip memulihkan ke database **salinan** (`kyora_coba_<waktu>`), menjalankan migrasi, lalu
menanyakan apakah hasilnya dijadikan database aktif. Database lama tidak dihapus; namanya
diubah menjadi `kyora_lama_<waktu>` sehingga bisa dikembalikan.

Untuk SQL teks:

```bash
./pulihkan.sh ~/backup/postgres-sql-YYYYMMDD-HHMM.sql.gz
```

## Pulihkan data saja

Jalankan ke database yang **sudah ada skemanya** (mis. setelah `sql/penuh-basic.sql`):

```bash
gunzip -c ~/backup/postgres-data-YYYYMMDD-HHMM.sql.gz \
  | docker compose exec -T db psql -U postgres -d postgres -X -v ON_ERROR_STOP=1
```

Berkas ini dibuat dengan `--disable-triggers`, jadi foreign key tidak menghalangi urutan
pemulihan. Tetap buat backup sebelum menimpanya.

## Pulihkan sqld

`sqld-*.jsonl` berisi skema dan baris sqld. Pemulihan otomatis dari sumber luar/berkas `.db` sudah
dihapus dari repo; yang tersisa hanya alat ekspor/impor JSONL (`vps/sqld-alat.ts`).
Cara aman: hentikan backend, kosongkan sqld, lalu impor berkas JSONL dengan alat itu.

```bash
docker compose stop kyora
docker run --rm --network kyora_default --user "$(id -u):$(id -g)" \
  -e DENO_DIR=/tmp/deno -e DB_URL=http://sqld:8080 -e DB_TOKEN=lokal \
  -v "$PWD/sqld-alat.ts:/w/sqld-alat.ts:ro" -v "$HOME/backup:/backup" \
  denoland/deno:2.1.4 run --allow-net --allow-env --allow-read --allow-write \
  /w/sqld-alat.ts impor /backup/sqld-YYYYMMDD-HHMM.jsonl
docker compose start kyora
```

Berkas JSONL dari backup Kyora sendiri aman diimpor karena dibuat oleh alat yang sama.
Jangan mengimpor dump dari database lain.

## Retensi

Berkas yang lebih tua dari 14 hari dihapus otomatis (`find ... -mtime +14`). Simpan salinan
`~/backup` di tempat lain (mis. `scp` ke laptop) — backup yang hanya ada di VPS ikut hilang
bila VPS hilang.

## Backup data penting dari aplikasi (panel Developer) + Google Drive

Selain backup ZIP penuh di atas, backend menyediakan backup **hanya data penting**
berformat `kyora-backup-<waktu>.json.gz` dari panel Developer aplikasi: pengguna
(tanpa token/sesi), pengaturan, clan + anggota/peran/progres/dompet, afinitas,
pertemanan, XP/Kyrstal, catatan Premium/paket/transaksi (tanpa foto bukti),
kosmetik/koleksi/stiker, bookmark/riwayat, ban, dan media penting
(avatar/background/clan/stiker/ikon/QRIS) lengkap dengan binernya. Chat pribadi,
chat global/clan, komentar, foto chat/bukti/feedback, sesi, token perangkat, log
push, dan cache **tidak** ikut. Restore bersifat upsert idempoten (data yang tidak
ada di backup tidak dihapus) dan butuh konfirmasi `RESTORE` di aplikasi.

Berkas itu bisa diunduh ke HP, atau di-upload ke folder **Kyora Backup** di Google
Drive dan di-restore langsung dari sana.

### Login Google (dari panel server atau aplikasi)

Dua cara, hasil akhirnya sama (refresh token terenkripsi di database):

1. **Dari panel server (tanpa aplikasi)** — `./start.sh --backup-drive` →
   **Login Google Drive**. Panel menampilkan URL login Google; buka di
   HP/browser, login dan izinkan akses Drive, lalu browser diarahkan ke
   halaman callback backend yang menampilkan **kode**. Salin kode itu (atau
   URL lengkap halaman callback dari address bar) dan tempel ke terminal.
   Backend menukar kode jadi refresh token dan menyimpannya terenkripsi;
   status menu Backup langsung menampilkan email Drive yang terhubung, dan
   backup/restore Drive dari panel langsung bisa. Kode berlaku 10 menit dan
   hanya bisa dipakai sekali.
2. **Dari aplikasi** — Developer membuka panel **Backup** di aplikasi lalu
   mengetuk **Login Google** sekali: akun Google yang sama dengan login
   aplikasi diminta izin tambahan `drive.file`, server auth code-nya ditukar
   backend. Cara ini tidak perlu redirect URI.

Konfigurasi sekali di server (`vps/.env`, lihat `vps/.env.example`): aktifkan
Google Drive API di Google Cloud Console, lalu isi
`KYORA_GOOGLE_DRIVE_CLIENT_SECRET` (secret OAuth client Web yang sama dengan
login Google; client ID-nya otomatis memakai client login) dan
`KYORA_BACKUP_SECRET` (rahasia acak panjang; mengenkripsi refresh token Drive —
menggantinya memutus koneksi Drive), lalu restart backend. Tanpa dua env itu
endpoint Drive membalas 503 "belum dikonfigurasi"; backup unduh/restore berkas
tetap jalan. Migrasi tabelnya: `20270217_kyora_backup_drive`.

Konfigurasi sekali khusus login dari panel: redirect URI callback harus
terdaftar di Google Cloud Console pada OAuth client Web yang sama
(**Authorized redirect URIs**). Panel menampilkan URI persisnya saat login.
URI itu diambil dari `KYORA_GOOGLE_DRIVE_REDIRECT_URI` bila diisi; bila
kosong, diturunkan dari alamat publik HTTPS menjadi
`<PUBLIC_URL>/functions/v1/kyora/backup/drive/callback`. Bila alamat publik
masih HTTP/IP (belum HTTPS), login dari panel belum bisa: isi
`KYORA_GOOGLE_DRIVE_REDIRECT_URI` dengan URI HTTPS callback di atas,
daftarkan di Console, restart backend — atau login dari aplikasi. Bila
Google menampilkan `redirect_uri_mismatch`, URI yang didaftarkan belum sama
persis dengan yang ditampilkan panel.

### Menu start.sh

Di VPS: `./start.sh --backup-drive` (atau panel → **Database & Backup** →
**Backup**) berisi Login Google Drive (langsung dari panel, tanpa aplikasi),
backup ke lokal, backup ke Google Drive, dan restore (lokal/Google Drive).
Restore wajib mengetik `RESTORE`.
