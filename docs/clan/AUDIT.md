# Audit Project Kyora untuk Fitur Clan

Dibuat pada Tahap 1. Dasar semua tahap berikutnya: pakai pola yang sudah ada, jangan buat pola baru.
Hasil audit ini dibaca dari branch `main` (commit `169e65c`).

## 1. Struktur

| Bagian | Isi |
|---|---|
| `app/` | Aplikasi Android (Kotlin + Jetpack Compose). Paket `com.kyora.app`: `data/`, `ui/screens`, `ui/components`, `ui/theme`, `ui/icons/KyoraIcons.kt`. |
| `backend/server/index.ts` | Backend Deno, satu berkas ±10.200 baris: semua rute di satu `Deno.serve`. `sqld.ts` = adaptor sqld. |
| `backend/schema.sql` + `backend/migrations/` | Skema dasar + migrasi bernomor `YYYYMMDD_kyora_<nama>.sql`. |
| `sql/penuh-basic.sql` | Baseline hasil gabungan skema + semua migrasi. Dipakai pasang baru. |
| `vps/` | Docker Compose (Postgres 17, PostgREST, sqld, Deno, Caddy, cron), `migrasi.sh`, `sql-jalan.sh`, `panel.sh`, backup. |
| `tools/backend-smoke-test.sh` | Uji bash+curl backend (mode `KYORA_TEST_MODE=1`). |
| `.github/workflows/build-apk.yml` | Satu-satunya CI: build APK, lalu publikasi pre-release per branch. Tidak ada CI backend. |

## 2. Backend dan database

- **Dua penyimpanan.** Postgres (via PostgREST dan koneksi langsung `postgres`) untuk data utama: `users`, `user_xp`, `user_kyrstal`, `friendships`, `media`, premium. sqld (libSQL) untuk tabel berat: chat, komentar, riwayat, bookmark, gift, transaksi. **Transaksi tidak bisa melintasi kedua penyimpanan.**
- Fungsi akses data di `index.ts`: `rows()` (PostgREST, otomatis dialihkan ke sqld untuk tabel milik sqld), `rpcJson()` (memanggil fungsi SQL), dan koneksi `postgres` langsung untuk SQL multi-pernyataan.
- **Pola transaksi terbaik yang sudah ada: fitur Teman** (`20261209_kyora_friendships.sql`). Logika bisnis ada di fungsi plpgsql `SECURITY DEFINER` (`kyora_friend_request`, dst.) yang mengunci baris pengguna dengan `FOR UPDATE` berurutan, mengembalikan JSON `{ok, error|...}`, dan dipanggil lewat `rpcJson`. Rute hanya membaca `ok` lalu menjawab 409 bila gagal. Fitur Clan memakai pola ini.
- Konvensi tabel: id pengguna `TEXT` (subject Google) dengan `REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE`; `uuid` untuk id baris; `RLS` menyala; `REVOKE ALL FROM anon, authenticated`; hanya `service_role` (backend) yang mengakses; `pg_advisory_xact_lock(<angka>)` di awal migrasi; idempoten (`IF NOT EXISTS`); `NOTIFY pgrst, 'reload schema'` di akhir.
- Migrasi harus: (a) berkas baru di `backend/migrations/`, (b) didaftarkan di daftar urutan `vps/migrasi.sh` (berkas yang belum terdaftar membuat `migrasi.sh` berhenti), (c) digabung ke `sql/penuh-basic.sql` karena `pasang.sh` pada database kosong **hanya** menerapkan baseline itu.
- Pola lama `siapkanSkema*()` (skema dibuat saat rute pertama dipakai) ada untuk beberapa fitur. **Tidak dipakai untuk Clan**: skema Clan hanya lewat migrasi, supaya tidak ada dua sumber skema.

## 3. API: pola yang dipakai

- Router: rangkaian `if (path === "/x" && method === "GET")` di dalam satu `Deno.serve`. Path dirapikan (prefiks `/functions/v1/kyora` dibuang).
- Balasan sukses `{ "data": ... }` (`ok()`), galat `{ "error": "kalimat Indonesia" }` (`fail(status, pesan)`). Konflik bisnis memakai **409**, tidak login **401**, tidak punya izin **403**, input salah **400**, terlalu sering **429** (pesan berawalan "Sabar ya — ...").
- Galat tak terduga diubah `pesanGalatRamah()` menjadi kalimat aman (tidak membocorkan SQL).
- Nama: fungsi dan variabel berbahasa Indonesia (`bolehPanel`, `kirimKabarTeman`); tabel snake_case Inggris; fungsi SQL berawalan `kyora_`.
- **Pagination:** belum ada utilitas bersama; rute yang ada umumnya hanya memakai `limit` + urutan waktu (offset hanya sekali, untuk penomoran internal). Clan memakai satu pola konsisten (limit + cursor) di modulnya.
- **Rate limit:** tidak ada middleware umum. Pola yang ada: jeda per pengguna dihitung dari cap waktu di database (chat, komentar, masukan, jawab 429). Untuk invite Clan dipakai pola yang sama (indeks `clan_invites_inviter_idx`).

## 4. Autentikasi dan akun

- Setiap permintaan wajib header `x-kyora-token` (token aplikasi), dicek terpusat. Pemblokiran (`activeBan`) juga terpusat sebelum rute.
- Identitas lewat `identify(req)`: `x-kyora-session` (sesi 30 hari, jalur utama) atau `x-google-id-token`. Mode uji `x-kyora-test-actor` hanya bila `KYORA_TEST_MODE=1`.
- Peran global: `admin`/`member` di `users.role`, plus Developer utama lewat env `KYORA_OWNER_EMAILS`. **Role Clan (Leader, Vice, dst.) adalah konsep terpisah** dan hanya hidup di `clan_members.role`; jangan dicampur dengan `users.role`.
- Modul Clan menerima fungsi-fungsi di atas lewat objek `ClanDeps` (lihat `backend/server/clan/types.ts`) supaya tidak mengimpor `index.ts`.

## 5. Mata uang, XP, dan leaderboard yang sudah ada

- **XP pengguna:** `user_xp`, 1.000 XP per level, ditambah fungsi `kyora_add_xp` dari detik tontonan (server yang menghitung).
- **Mata uang pengguna:** Kyrstal (`user_kyrstal.saldo`). Satu-satunya mata uang yang ada. Wallet dan donasi Clan (tahap 3) memakai Kyrstal. Karena Kyrstal dan wallet Clan sama-sama di Postgres, donasi bisa satu transaksi.
- **Leaderboard:** sudah ada leaderboard donasi (`kyora_donation_leaderboard`, filter minggu/bulan/semua) dan peringkat giveaway. Leaderboard Clan memakai pola fungsi SQL + indeks yang sama.
- **Status online:** server menghitung `online` bila terlihat dalam 75 detik (klien mengirim ping ±30 detik). Aplikasi mencatatnya di `Kehadiran.kt`.
- **Realtime:** tidak ada WebSocket/SSE di backend maupun aplikasi. Chat Global memakai polling di `GlobalChatScreen.kt` (3,5 detik saat aktif, 10 detik saat sepi). Chat Clan (tahap 5) memakai polling efisien dengan cursor, dan status online memakai mekanisme yang sama.
- **Media:** `POST /media` hanya menerima jenis `avatar`, `bukti`, `qris` (kuota 30 berkas/15 MiB per akun); jenis lain memakai Imgur/catbox. Lihat risiko R2.

## 6. Halaman Clan yang sudah ada di Explore

- `ExploreScreen.kt`: menu "Clan — Gabung squad" berlencana `SEGERA`; ketukan hanya menampilkan Toast "Clan masih dalam pengembangan".
- `ClanBanner.kt`: banner Clan statis (terkunci), aksen biru `0xFF38BDF8`, gaya sama dengan banner Leaderboard dan Afinitas.
- Belum ada layar, API, atau tabel Clan. Tidak ada yang perlu dimigrasi.

## 7. Risiko dan keputusan untuk tahap berikutnya

| # | Risiko / temuan | Rencana |
|---|---|---|
| R1 | `index.ts` berupa berkas monolit 10 ribu baris; `deno check` melaporkan 9 galat tipe yang **sudah ada sebelum Clan** (bukan dari Clan). Build Docker memakai `deno cache`, bukan type-check, jadi tidak menggagalkan build. | Kode Clan di `backend/server/clan/` (lolos type-check sendiri). `index.ts` hanya disentuh 12 baris (satu impor + satu pemanggilan). Galat lama tidak diperbaiki karena di luar cakupan. |
| R2 | Logo/banner Clan butuh jenis media baru, sedangkan kebijakan media hibrida adalah keputusan pemilik (hanya `avatar/bukti/qris` di database). | Keputusan di tahap 2: pakai Imgur/catbox seperti `background`, atau tambah jenis `clan` ke `public.media`. Diajukan ke pemilik sebelum membuat unggahan. |
| R3 | Dua penyimpanan (Postgres dan sqld) tanpa transaksi lintas. | Semua tabel Clan di Postgres. Chat Clan (tahap 5) di sqld seperti chat lain; tidak ada operasi uang/XP yang melibatkan sqld. |
| R4 | Tidak ada rate limit umum. | Rate limit per aksi di database (cap waktu), tidak membuat middleware baru. |
| R5 | Prompt tahap 6 menyebut "SVG" dan folder `components/icons/clan/`, tetapi aplikasi adalah Android Compose. | Ikon dibuat sebagai `ImageVector` Kotlin (`app/.../ui/icons/`), bukan berkas SVG. Halaman preview ikon berupa layar Compose. |
| R6 | Prompt tahap 6 meminta glow ungu; banner Clan yang ada beraksen biru. | Dibahas di awal tahap 6: ikuti komponen banner Explore apa adanya, aksen diputuskan bersama. |
| R7 | Push ke `main` memicu build APK dan pre-release di GitHub Actions. | Setiap push diikuti pengecekan hasil build. |
| R8 | `sql/penuh-basic.sql` berstatus "jangan diedit tangan" dan checksum-nya dicatat. Mengubahnya hanya menghasilkan peringatan di database lama (tidak dijalankan ulang). | Migrasi Clan digabung ke baseline lewat skrip, dan tetap terdaftar di `vps/migrasi.sh` agar database lama ikut mendapat tabelnya. |
