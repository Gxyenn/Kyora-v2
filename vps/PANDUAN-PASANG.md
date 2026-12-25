# PANDUAN — memasang backend Kyora di VPS

Installer satu perintah untuk branch `main`. Kamu clone sendiri, jalankan sendiri;
tidak ada token atau kredensial yang ikut di dalam berkas ini.

---

## 1. Taruh berkasnya

`pasang.sh` harus berada **di dalam folder `vps/`** repo, sejajar dengan
`docker-compose.yml`, `siapkan.sh`, `pulihkan.sh`, `backup.sh`, dan `.env.example`.
Script menolak jalan kalau `docker-compose.yml` tidak ada di sebelahnya.

```bash
git clone https://github.com/Gxyenn/Kyora.git
cd Kyora
git checkout main

# salin pasang.sh hasil unduhan ke sini
cp /path/ke/pasang.sh vps/pasang.sh

chmod +x vps/pasang.sh
```

## 2. Jalankan

```bash
cd vps
./pasang.sh
```

Yang ditanyakan (sisanya otomatis):

| Ditanya | Keterangan |
|---|---|
| `MIDTRANS_SERVER_KEY` | **wajib** untuk pembayaran Premium otomatis (mode Sandbox/Produksi otomatis dari awalan kunci) |
| `KYORA_CATALOG_KEY` | API key katalog anime (VelyDocs) |
| `DANA_WEBHOOK_SECRET` | opsional (dibuat otomatis bila dikosongkan) |
| `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY` | push notification |

Saat memasang, kamu bisa memilih:
- **Database baru (0 data)**: skema + data dasar diterapkan dari `sql/penuh-basic.sql` + semua migrasi terbaru.
- **Pulihkan dari backup (pindah server)**: unggah berkas backup lama maupun baru (`.zip` / `.dump` / `.sql.gz` / `.sql`), lalu jalankan `./start.sh --backup /path/kyora-backup.zip` atau `./pasang.sh --backup /path/kyora-backup.zip`. Bila memakai ZIP, rahasia & JWT dari `.env` lama otomatis digabung pintar ke `.env` baru!

**Alamat backend tidak ditanya di awal.** Backend menyala dulu dengan IP VPS (`http://IP`, terdeteksi otomatis).
Setelah `/health` menjawab 200, baru ditanya alamat final `http://` atau `https://` (Enter = tetap pakai IP).
Bila memilih domain HTTPS dan ternyata gagal (DNS/port belum siap), alamat dikembalikan ke yang lama otomatis.

Yang **tidak** ditanyakan karena dibuat sendiri: password Postgres, password
authenticator, `JWT_SECRET`, `SERVICE_ROLE_KEY`, `KYORA_CRON_TOKEN`, dan
`KYORA_API_TOKEN` (diambil dari `Social.kt` supaya APK tetap cocok).

## Ringkasnya

```bash
# Server baru (0 data)
git clone -b main https://github.com/Gxyenn/Kyora.git && cd Kyora && ./start.sh

# Pindah server (pulihkan backup lama/baru langsung saat install)
git clone -b main https://github.com/Gxyenn/Kyora.git && cd Kyora && ./start.sh --backup ~/kyora-backup-YYYYMMDD-HHMMSS.zip
```
`pasang.sh` menyiapkan Docker, database (baru atau hasil pulih + migrasi terbaru), backup pintar harian, dan penjaga `sqld`. Setelah selesai, buat
variabel repo `KYORA_BACKEND_URL` di GitHub (alamatnya dicetak installer) lalu jalankan
workflow **Build App** di branch `main`.

## 3. Impor lokal/basic (sql standar)

Satu-satunya jalur impor yang didukung adalah folder `sql/`:

```bash
# database kosong, manual
psql -v ON_ERROR_STOP=1 -1 -f sql/penuh-basic.sql

# di VPS: git pull → SQL baru → migrasi → restart backend
cd vps && ./sql-jalan.sh
```

`sql/penuh-basic.sql` berisi skema penuh + data dasar. Aturan berkas baru ada di
[`sql/README.md`](../sql/README.md). Impor dari sumber luar, berkas `.db`, atau dump
pihak ketiga **tidak lagi tersedia**.

## 4. Urutan yang dijalankan script

1. Cek OS, arsitektur, RAM, disk, CPU, port 80/443, koneksi ke Docker Hub
2. Pasang Docker + compose plugin bila belum ada, urus izin grup `docker`
3. Database baru: skema + data dasar diterapkan dari `sql/penuh-basic.sql`
4. Siapkan `.env` lewat `siapkan.sh` dengan alamat sementara = IP VPS (tidak menimpa nilai yang sudah ada)
5. Wizard untuk secret yang hanya kamu tahu
6. Nyalakan db, terapkan skema, nyalakan sqld + PostgREST, build & nyalakan backend
7. Tunggu service sehat, uji `GET /health` dengan `x-kyora-token`
8. **Baru sekarang** tanya alamat final http/https (Enter = tetap IP); diuji dan di-rollback bila gagal
9. Pasang backup harian 03:15 ke crontab (idempoten, tidak dobel)
10. Cetak ringkasan + perintah uji siap salin

## 5. Panel (`panel.sh`)

```bash
cd vps && ./panel.sh            # atau: ./pasang.sh panel
```

Menu pilihan: panah ↑/↓ atau angka, Enter untuk membuka, `q` kembali.

| Menu | Isi |
|---|---|
| Cari pengguna | gift Premium, cabut Premium, kirim Kyrstal, blokir/buka, jadikan/cabut admin |
| Premium & Gift | gift satu / semua pengguna, giveaway Chat Global, pelanggan, pengajuan Premium (setujui/tolak + lihat bukti `/media/<id>`), riwayat, unggah QRIS |
| Blokir akun | cari lalu blokir, daftar blokir |
| Admin | tambah, cabut, setujui permintaan |
| Aplikasi | mode perawatan, popup, notifikasi ke semua, tautan donasi, masukan |
| Server & Domain | ganti domain/IP, cek DNS, restart, log, backup, Run SQL, email pemilik/admin, `.env`, perbarui backend |
| Database & Backup | backup penuh, daftar, pulihkan, jalankan SQL, Run SQL (`sql/` + migrasi), psql, ukuran tabel, media (database vs layanan luar, pindah & bersihkan) |
| Dashboard real-time | CPU/RAM/disk, service, `/health`, pengajuan pending, pendapatan bulan ini, QRIS, backup terakhir, skema |

Saat pertama dibuka, panel membuat `KYORA_PANEL_TOKEN` dan membangun ulang backend sekali.
Akun pemilik harus sudah pernah login di aplikasi.

**Ganti IP ⇄ domain** (`a`): pilih IP / domain / ketik sendiri. Untuk domain, panel mengecek A record
dulu, menerapkan ke `.env`, menyalakan ulang `kyora` + `caddy`, lalu menguji `/health`. Kalau
alamat baru tidak menjawab, otomatis **dikembalikan** ke alamat lama. Tanpa dashboard:

```bash
./panel.sh --alamat api.domainmu.com   # ganti ke domain (HTTPS otomatis)
./panel.sh --alamat ip                 # kembali ke IP VPS (http)
./panel.sh --sekali                    # satu potret status (aman untuk ssh/cron/log)
```

Setelah alamat berubah, perbarui juga `KYORA_BACKEND_URL` di GitHub Variables (lalu build ulang APK)
dan alamat webhook DANA. Panel mengingatkan langkah ini.

## 5b. Media di database

Semua media (foto profil, GIF, background, lampiran chat, stiker, logo/banner clan, bukti bayar,
QRIS) disimpan di Postgres (`public.media`); tidak ada lagi Imgur/catbox. Batas 10 MiB per berkas
(bukti, qris, ikon 4 MiB; stiker 8 MiB), kuota 200 berkas / 100 MiB per akun. Foto lama yang masih
menunjuk catbox/imgur tetap tampil lewat proksi `/img`. Perintah bantu:

```bash
cd vps
./media-impor.sh --dry-run   # avatar & bukti lama (catbox/imgur) → DB
./media-impor.sh
./media.sh statistik         # jumlah, ukuran, yatim
./media.sh bersihkan --dry-run
```

Backup harian sudah menyertakan tabel `media` (avatar/bukti/qris), jadi tidak ada langkah tambahan. Database akan
tumbuh seiring jumlah gambar; pantau ukurannya dari panel (Database & Backup → Ukuran tabel).

## 6. Pilihan lain

```bash
./pasang.sh --baru                      # database baru, 0 data (kompatibilitas)
./pasang.sh --domain https://api.x.com  # alamat final tanpa tanya (diterapkan setelah backend jalan)
./pasang.sh panel                       # dashboard real-time (= ./panel.sh)
./pasang.sh sqld cadangan              # cadangkan sqld ke folder backup
./pasang.sh --yes                       # tanpa tanya (pakai .env yang ada)
./pasang.sh --env-file /path/kyora.env  # berkas env alternatif
./pasang.sh --skip-build                # hanya nyalakan, tanpa build ulang
./pasang.sh --no-cron                   # tanpa backup harian

cd vps && ./sql-jalan.sh                # Run SQL: git pull → sql/ baru → migrasi → restart
cd vps && ./sql-jalan.sh --dry-run      # lihat rencana tanpa mengubah apa pun
```

Aman dijalankan berulang: nilai `.env` yang sudah terisi tidak ditimpa, entri crontab
tidak diduplikasi.

## 7. Setelah backend menyala

1. Arahkan webhook DANA ke `https://alamatmu/functions/v1/kyora/webhook/dana` dengan header `x-device-secret: <DANA_WEBHOOK_SECRET>`
2. Ubah `CLOUD_BASE_URL` di `app/src/main/kotlin/com/kyora/app/data/Social.kt`
   menjadi `https://alamatmu/functions/v1/kyora`, lalu build ulang APK
3. Belum ganti alamat? `./pasang.sh --domain https://api.domainkamu.com` (backend tidak dibangun ulang dari nol)

## Database: aman, hanya menyalin

- `./migrasi.sh` menerapkan skema dengan urutan benar; database berisi data dicadangkan dulu ke `~/backup`. Otomatis dipanggil `pasang.sh`.
- `./pulihkan.sh <dump|.sql.gz>` memulihkan ke database salinan. Database aktif baru diganti setelah kamu setuju; yang lama tetap disimpan sebagai `kyora_lama_<waktu>`.
- Isi backup dan cara pulihkan tiap jenis berkas: `vps/BACKUP-README.md`.
- Kembali ke database lama: `docker compose stop kyora postgrest cron`, lalu di `psql -d template1` ganti nama `postgres` menjadi nama lain dan `kyora_lama_<waktu>` menjadi `postgres`, lalu `docker compose up -d`.

## 8. Catatan migrasi untuk pengguna lama

- `./pasang.sh --import`, `--dump`, `turso pindah`, dan `turso db` sudah dihapus. Database
  yang sudah berjalan tidak perlu diimpor ulang.
- Jalankan `cd vps && ./sql-jalan.sh --dry-run`, lalu `./sql-jalan.sh`. Pada database lama,
  `sql/penuh-basic.sql` dilewati otomatis agar `public_id` tidak berubah; migrasi baru tetap
  diterapkan.
- Backup lama tetap bisa dipulihkan lewat `vps/pulihkan.sh`.

## 9. Kalau gagal

Script berhenti dengan pesan spesifik dan **tidak menghapus apa pun**. Yang paling sering:

| Pesan | Tindakan |
|---|---|
| `docker-compose.yml tidak ditemukan` | jalankan dari dalam folder `vps/`, bukan folder repo |
| `Port 80 sudah dipakai proses lain` | hentikan nginx/apache dulu |
| `siapkan.sh gagal` | token API tidak ditemukan di `Social.kt`; isi `KYORA_API_TOKEN` manual di `.env` |
| `Service 'db' tidak sehat` | lihat 40 baris log yang dicetak script |
| `Backend belum menjawab` | biasanya secret Firebase belum lengkap; cek `docker compose logs kyora` |

Diagnosa manual:

```bash
cd vps
docker compose ps
docker compose logs --tail=100 kyora
docker compose exec db psql -U postgres -c '\dt'
```

---

## Yang belum teruji

Semua pengecekan di atas diuji di sandbox tanpa Docker dan tanpa VPS asli, jadi yang
**sudah** terverifikasi hanya: sintaks bash, tidak ada warning `shellcheck` level
warning, `--help`, penolakan flag asing, penolakan saat `docker-compose.yml` tidak ada,
wizard + `.env` (tidak menimpa nilai lama), validasi dump (tidak ada / kosong), dan
peringatan database kosong.

Yang **belum** teruji dan harus kamu lihat sendiri saat menjalankan: pemasangan Docker
di distro kamu, `docker compose up --build`, kesehatan tiap container, endpoint
`/health`, dan pemulihan dump sungguhan. Kalau ada yang gagal, kirimkan keluarannya ke
sini — perbaikannya cepat karena pesan errornya sudah spesifik.
