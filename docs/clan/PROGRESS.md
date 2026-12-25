# Progres Fitur Clan Kyora

Audit lengkap: [`AUDIT.md`](AUDIT.md).

## Rencana 7 tahap

| # | Tahap | Status |
|---|---|---|
| 1 | Audit, rancangan database, dan fondasi API | **Selesai** |
| 2 | Clan, membership, role, dan permission | **Selesai** |
| 3 | Ekonomi clan: XP, level, kontribusi, wallet, reward | **Selesai** |
| 4 | Leaderboard, season, dan kosmetik | **Selesai** |
| 5 | Clan chat, announcement, dan activity | **Selesai** |
| 6 | UI/UX, sistem ikon, dan integrasi Explore | **Selesai** |
| 7 | Testing akhir dan regresi | **Selesai** |

## Perubahan database

| Migrasi | Tahap | Isi |
|---|---|---|
| `backend/migrations/20261222_kyora_clan_fondasi.sql` | 1 | `clans`, `clan_roles`, `clan_role_permissions`, `clan_members`, `clan_join_requests`, `clan_invites`, `clan_settings` |
| `backend/migrations/20261223_kyora_clan_tahap2.sql` | 2 | Seed `clan_role_permissions` (13 permission), `kyora_clan_has_perm`, RPC `kyora_clan_create/update/update_settings/join/request/decide_request/cancel_request/invite/respond_invite/cancel_invite/leave/kick/change_role/transfer_leader/disband` |
| `backend/migrations/20261224_kyora_clan_tahap3.sql` | 3 | `clan_progression`, `clan_wallets`, `clan_wallet_ledger`, `clan_member_contributions`, `clan_daily_claims`, `clan_level_rewards`, kurva level `kyora_clan_level_for_xp`, `kyora_clan_donate`, `kyora_clan_wallet_spend`, `kyora_clan_claim_daily` |
| `backend/migrations/20261225_kyora_clan_tahap4.sql` | 4 | `clan_seasons`, `clan_season_standings`, `clan_cosmetics` (+6 seed), `clan_owned_cosmetics`, `clan_equipped_cosmetics`, `kyora_clan_leaderboard`, `kyora_clan_close_season`, `kyora_clan_buy_cosmetic`, `kyora_clan_equip_cosmetic` |
| `backend/migrations/20261226_kyora_clan_tahap5.sql` | 5 | `clan_chat_messages`, `clan_chat_mutes`, `clan_announcements`, `clan_activity`, trigger pencatatan activity otomatis, `kyora_clan_mute_member`, `kyora_clan_unmute_member` |

Semua migrasi terdaftar di `vps/migrasi.sh` dan digabung ke `sql/penuh-basic.sql`. Tabel `clan_chat_messages` juga didaftarkan di `backend/server/sqld.ts` agar otomatis memakai sqld saat `KYORA_SQLD_URL` aktif.

## Perubahan API (`backend/server/clan/`)

- **Tahap 2 (`clan.ts`, `membership.ts`, `permission.ts`, `validation.ts`)**: `GET /clan/list`, `GET /clan/me`, `GET /clan/:id`, `POST /clan`, `PATCH /clan/:id`, `PATCH /clan/:id/settings`, `POST /clan/:id/disband`, `GET /clan/:id/members`, `POST /clan/:id/join`, `POST /clan/:id/leave`, `POST /clan/:id/kick`, `POST /clan/:id/members/:userId/role`, `POST /clan/:id/transfer`, `POST /clan/:id/request`, `GET /clan/:id/requests`, `POST /clan/:id/requests/:requestId/decide`, `POST /clan/requests/:requestId/cancel`, `POST /clan/:id/invite`, `GET /clan/:id/invites`, `GET /clan/invites/me`, `POST /clan/invites/:inviteId/respond`, `POST /clan/:id/invites/:inviteId/cancel`.
- **Tahap 3 (`xp.ts`, `wallet.ts`, `reward.ts`)**: `GET /clan/:id/profile`, `GET /clan/:id/contributions`, `POST /clan/:id/donate`, `GET /clan/:id/wallet`, `POST /clan/:id/wallet/spend`, `GET /clan/:id/daily-reward`, `POST /clan/:id/daily-reward/claim`.
- **Tahap 4 (`leaderboard.ts`, `kosmetik.ts`)**: `GET /clan/leaderboard`, `GET /clan/seasons`, `POST /clan/seasons/:id/close`, `GET /clan/seasons/:id/standings`, `GET /clan/cosmetics/catalog`, `GET /clan/:id/cosmetics`, `POST /clan/:id/cosmetics/:cosmeticId/buy`, `POST /clan/:id/cosmetics/:cosmeticId/equip`.
- **Tahap 5 (`chat.ts`, `activity.ts`)**: `GET/POST /clan/:id/chat`, `DELETE /clan/:id/chat/:msgId`, `POST /clan/:id/chat/mute`, `POST /clan/:id/chat/unmute`, `GET/POST /clan/:id/announcements`, `PATCH/DELETE /clan/:id/announcements/:annId`, `POST /clan/:id/announcements/:annId/pin`, `GET /clan/:id/activity`.

## Perubahan UI/UX & Ikon (`app/`)

- `app/src/main/kotlin/com/kyora/app/ui/icons/ClanIcons.kt`: 22 ikon vektor kustom (grid 24dp, stroke 1.75f, rounded, varian aktif) + `RoleBadgeChip` tanpa emoji.
- `app/src/main/kotlin/com/kyora/app/data/Clan.kt` & `KyoraCloud.kt`: model data Clan, `PATCH` support, dan `ClanApi`.
- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanBanner.kt`: `BannerClanProfil` memakai gaya identik banner Explore (`28.dp`, `kilauBanner`, overlay gelap + glow ungu).
- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanScreens.kt` & `ClanSubScreens.kt`: Beranda Clan, Clan Saya / Detail, Chat, Leaderboard & Season, Pengaturan, Preview Ikon, lengkap dengan 4 state (loading, kosong, error, tanpa izin) dan dukungan reduce motion.
- `app/src/main/kotlin/com/kyora/app/ui/screens/ExploreScreen.kt`: menyambungkan kartu menu Clan ke `ClanHubScreen`.

## Hasil tes tahap 7 (2026-12-15, PostgreSQL 15.20, Deno 2.9.9)

| Tes | Hasil |
|---|---|
| `tools/clan-db-test.sh` (33 constraint/relasi/cascade/RLS) | 33/33 lulus |
| `tools/clan-stage2-5-db-test.sh` (transaksi tahap 2–5, role, ekonomi, season, kosmetik, activity, mute) | 4/4 suite lulus |
| Uji paralel konkuren (`kyora_clan_join` slot terakhir 2x, `kyora_clan_claim_daily` 5x, `kyora_clan_donate` 5x) | Lulus (`JOIN_OK=1`, `CLAIM_OK=1`, `DON_OK=2`, `USER_SALDO=10`) |
| `deno test --allow-read backend/server/clan/` | 8/8 lulus |
| `deno check backend/server/clan/*.ts backend/server/sqld.ts` | 0 galat |
| `vps/migrasi.sh` pada DB upgrade (`kyora_test`) & DB pasang baru (`sql/penuh-basic.sql` → `kyora_fresh`) + run ulang | Lulus, idempoten ("Skema sudah terbaru.") |

### Sisa catatan

- Build APK Android (`./gradlew assembleDebug`) tidak dijalankan di sandbox karena Android SDK tidak terpasang; kompilasi Kotlin diverifikasi lewat GitHub Actions (`.github/workflows/build-apk.yml`) saat push.

---

## Plan "Clan Kyora ≈ Clan Wibuku" — per fase

Dikerjakan per fase, diuji di sandbox dengan PGlite (Postgres WASM) + Deno. Catatan penting:
PGlite menyerialkan eksekusi, jadi uji balapan paralel nyata tidak bisa dijalankan di sandbox;
proteksi transaksi dibuktikan lewat `FOR UPDATE`, constraint unik, dan uji berurutan.

### Fase 1 — Kelola Clan & Member (SELESAI)

**Database:** `backend/migrations/20261230_kyora_clan_kelola.sql` (terdaftar di `vps/migrasi.sh`,
digabung ke `sql/penuh-basic.sql`; sekaligus melengkapi 20261227–20261229 yang belum masuk baseline).
- Kolom `clans.join_policy` (`open/approval/invite`) + trigger sinkron dari `membership_type`.
- RPC `kyora_clan_role_quota(level, role)` (vice 1, admiral 1+level/10, officer 2+level/5).
- Validasi kuota di `kyora_clan_change_role` (409 bila penuh).
- Tabel `clan_notifications` + notif otomatis saat `kyora_clan_transfer_leader` + RPC tandai dibaca.
- Indeks pencarian clan/role.

**API (`backend/server/clan/`):**
- `GET /clan/list` mendukung `section=open|new|all` dan `sort`; bentuk clan memuat `join_policy`.
- `GET /clan/me` memuat `pending_requests_count`.
- `GET /clan/invite-candidates` (teman accepted yang belum punya clan).
- `GET /clan/notifications`, `POST /clan/notifications/read`.
- Transfer leader memicu push opsional lewat `ClanDeps.push`.
- `GET /clan/:id/members` memuat `level` anggota.

**UI (`app/`):**
- Hub 4 tab: Beranda · Chat · Anggota · Peringkat.
- Beranda: kartu Clan kamu, jumlah permintaan, notifikasi, Top Clan (Level/Anggota), jelajah
  section Terbuka/Baru/Semua, badge status Terbuka/Persetujuan/Undangan/Penuh, onboarding
  "Belum punya clan" 3 langkah, tombol Kelola Clan.
- Detail clan: deskripsi penuh, tombol Gabung / Ajukan / Menunggu (batal) / terima-tolak undangan.
- Timestamp relatif (`waktuRelatifIso`) dan label Indonesia `txType`/aktivitas.
- Chat: pemilik pesan bisa menghapus pesannya sendiri.
- Sheet Kelola Clan sesuai izin: logo/warna, kebijakan join, level minimal stepper 5, daftar
  permintaan, role & kuota, undang teman (dari `friendState` server via kandidat), pindah leader
  dengan konfirmasi + checkbox, tutorial, keluar, bubarkan.
- Tab Anggota: cari, urutkan Role/Donasi/Gabung/Level, sheet aksi (profil, ganti role, tambah
  teman, keluarkan).

**Tes Fase 1:**
| Tes | Hasil |
|---|---|
| PGlite SQL Fase 1 (`test_fase1.mjs`: kuota role, join_policy, transfer+notif, mark read) | 25/25 lulus |
| `deno test --allow-read backend/server/clan/` | 13/13 lulus |
| `deno check backend/server/clan/*.ts` | 0 galat |
| `sql/penuh-basic.sql` pada PGlite DB kosong | Lulus |

### Fase 2 — Grade + Donasi (SELESAI)

**Database:** `backend/migrations/20261231_kyora_clan_grade.sql` (terdaftar di `vps/migrasi.sh`,
digabung ke `sql/penuh-basic.sql`).
- `kyora_clan_grade_for_donation(total)` → grade 0..30 (grade n butuh `50·n²` kumulatif).
- `kyora_clan_role_bonus_pct` (leader 20, vice 15, admiral 10, officer 5, member 0),
  `kyora_clan_daily_limit(grade) = 100 + grade×50`,
  `kyora_clan_claim_base(level) = least(10+(level-1)×5, 200)`,
  `kyora_clan_claim_kyrstal = bulat(base × (1 + grade% + role%))`.
- Tabel `clan_daily_donations`, kolom `clans.daily_target_pct` (0–100).
- `kyora_clan_donate` mengecek batas harian per grade dan mencatat donasi harian.
- `kyora_clan_claim_daily` memakai rumus grade + bonus role; `kyora_clan_daily_status` untuk
  pratinjau; `kyora_clan_set_daily_target` (khusus Leader); `kyora_clan_donations_report`.

**API:** `GET /clan/:id/daily-reward` kini mengembalikan grade/batas/target/donasi hari ini;
`POST /clan/:id/daily-target`; `GET /clan/:id/donations?filter=belum_donasi|belum_target`.

**UI:** kartu Beranda "Donasi kamu hari ini" vs batas + progres grade + target; dialog donasi
stepper/Max (sisa batas)/Reset + preview EXP; tab Anggota → Donasi (hari ini/minggu/total,
filter Belum donasi/Belum target); menu Target Donasi Harian di Kelola Clan (Leader).

**Tes Fase 2:**
| Tes | Hasil |
|---|---|
| PGlite SQL Fase 2 (`test_fase2.mjs`: ambang grade, bonus role, base, batas donasi harian, klaim, target, laporan) | 35/35 lulus |
| `deno test --allow-read backend/server/clan/` | 15/15 lulus |
| `sql/penuh-basic.sql` pada PGlite DB kosong | Lulus |

Catatan penyimpangan kecil: rasio XP donasi tetap 10 XP per Kyrstal (perilaku lama yang sudah
teruji di tahap 3), bukan 1 XP; pratinjau di UI menampilkan angka aktual 10 XP per Kyrstal.

### Fase 3 — Gacha Emblem/Warna + Badge (SELESAI)

**Database:** `backend/migrations/20270101_kyora_clan_gacha.sql` (terdaftar di `vps/migrasi.sh`,
digabung ke `sql/penuh-basic.sql`).
- Tabel `clan_gacha_items` (24 item: 6 C, 6 R, 6 E, 4 L, 2 M untuk emblem & warna),
  `clan_gacha_inventory`, `clan_gacha_equipped`, `clan_gacha_pity`, `clan_gacha_history`.
- `kyora_clan_gacha_cost` (1x=100, 10x=900), `kyora_clan_gacha_refund` (C10/R25/E60/L150/M400),
  `kyora_clan_gacha_rarity` (C60/R25/E10/L4/M1 + pity L ke-50, M ke-100),
  `kyora_clan_gacha_guarantee` (10x minimal Rare+).
- `kyora_clan_gacha_pull` (RNG server, khusus Leader/Vice, potong kas, refund duplikat ke kas,
  catat ledger `gacha_pull`/`gacha_refund`), `kyora_clan_gacha_equip`.
- `kyora_clan_badge_tier` (1 bulat / 10 perisai / 20 bintang / 35 kristal / 50 mahkota).
- Tabel kosmetik lama tetap utuh; item lama yang sudah dibeli tetap dimiliki.

**API:** modul `backend/server/clan/gacha.ts`: `GET /clan/gacha/catalog`,
`GET /clan/:id/gacha`, `POST /clan/:id/gacha/pull`, `POST /clan/:id/gacha/equip`,
`GET /clan/:id/gacha/history`. Profil clan memuat `badge_tier` & `next_badge_level`.

**UI:** menu "Gacha" menggantikan toko kosmetik lama (sheet Gacha: pity, rate, tombol 1x/10x,
hasil pull, editor Emblem/Warna dengan filter rarity hanya item dimiliki + tombol Acak, riwayat);
kartu progres tier + sheet "Bentuk Badge Clan" di Beranda; ikon vektor bentuk badge ditambahkan.

**Tes Fase 3:**
| Tes | Hasil |
|---|---|
| PGlite SQL Fase 3 (`test_fase3.mjs`: rate, jaminan 10x, harga, refund, pity 50/100, duplikat refund, potongan kas, izin, equip, tier badge) | 46/46 lulus |
| `deno test --allow-read backend/server/clan/` | 17/17 lulus |
| `sql/penuh-basic.sql` pada PGlite DB kosong | Lulus |

Catatan: hasil gacha acak memakai `random()` Postgres; determinisme rate/pity diuji lewat fungsi
murni `kyora_clan_gacha_rarity` dan `kyora_clan_gacha_guarantee`, sedangkan alur pull diuji dengan
mengatur counter pity di data uji.

### Fase 4 — Identitas + Log + Pengumuman + Onboarding (SELESAI)

**Database:** `backend/migrations/20270102_kyora_clan_identitas.sql` (terdaftar di `vps/migrasi.sh`,
digabung ke `sql/penuh-basic.sql`).
- Kolom identitas: `name_changed_at`, `tag_changed_at`, `name_review_status`,
  `tag_review_status`, `bulletin_text`, `bulletin_pinned`, `bulletin_updated_by/at`.
- Tabel `clan_identity_reviews` (antrian review flag).
- Kolom `clan_activity.category` (`umum/ekonomi/member/pengaturan`) + backfill + trigger
  request (`request_created/approved/rejected`) dan log `member_kicked`.
- RPC `kyora_clan_identity_check` (ketersediaan live), `kyora_clan_change_identity` (nama 500,
  tag 300 dari kas, cooldown 30 hari per kolom, cek unik, review pending, ledger
  `identity_change`), `kyora_clan_review_identity` (khusus admin/developer),
  `kyora_clan_set_bulletin` (officer+).

**API:** modul `backend/server/clan/identity.ts`: `GET /clan/identity/check`,
`POST /clan/:id/identity`, `GET /clan/:id/identity/reviews`,
`POST /clan/identity/reviews/:id/review`, `POST /clan/:id/bulletin`. `GET /clan/:id/activity`
mendukung `category` dan `q` (cari pelaku/target).

**UI:** menu Kelola Clan "Ganti Nama & Tag" (cek ketersediaan live, biaya, cooldown, status
review) dan "Papan Pengumuman" (teks + pin); kartu papan pengumuman di Beranda; panel Log
Aktivitas dengan kategori Semua/Ekonomi/Member/Pengaturan + pencarian + label Indonesia;
onboarding "Belum punya clan" (fitur, 3 langkah, pager); seksi TOP CLAN 3 teratas di Home utama.

**Tes Fase 4:**
| Tes | Hasil |
|---|---|
| PGlite SQL Fase 4 (`test_fase4.mjs`: ketersediaan, biaya+cooldown 30 hari, review admin, bulletin, kategori log & trigger request/kick) | 25/25 lulus |
| `deno test --allow-read backend/server/clan/` | 19/19 lulus |
| `sql/penuh-basic.sql` pada PGlite DB kosong | Lulus |

### Fase 5 — Clan Hall / Nobar (SELESAI dengan catatan teknis)

**Audit infrastruktur pemutaran/realtime sebelum mulai:**
- Backend Kyora **tidak memiliki WebSocket/SSE**; pola realtime yang ada adalah polling
  (`GlobalChatScreen`, `ClanChatTab` 3,5 detik). Karena itu Clan Hall memakai polling state room
  tiap 2 detik + heartbeat penonton tiap 5 detik, dengan `server_time` dan `updated_at` dari
  server untuk memproyeksikan posisi pemutaran.
- Katalog tontonan berasal dari API katalog Kyora yang sudah ada (`VelyApi.list` / `detail`,
  diteruskan backend lewat `/anime/*`), bukan tabel katalog lokal. Picker memakai API nyata itu;
  bila katalog belum dikonfigurasi (`KYORA_CATALOG_KEY` kosong), picker menampilkan pesan error,
  bukan data palsu.
- Pemutar video tidak ditanam ulang di dalam Hall; Hall mengelola **state room tersinkron**
  (judul, episode, posisi, play/pause, host, penonton, chat ringkas). Membuka stream video tetap
  memakai layar pemutar Kyora yang sudah ada. Tidak ada implementasi dummy.

**Database:** `backend/migrations/20270103_kyora_clan_hall.sql` (terdaftar di `vps/migrasi.sh`,
digabung ke `sql/penuh-basic.sql`).
- Tabel `clan_hall_rooms`, `clan_hall_viewers`, `clan_hall_messages`.
- RPC `kyora_clan_hall_update` (host hanya Leader/Vice, validasi posisi/judul),
  `kyora_clan_hall_heartbeat`, `kyora_clan_hall_chat_send` (validasi 1–300 karakter + rate limit
  1 detik).

**API:** modul `backend/server/clan/hall.ts`: `GET /clan/:id/hall`,
`POST /clan/:id/hall/update`, `POST /clan/:id/hall/heartbeat`, `POST /clan/:id/hall/chat`.

**UI:** `ClanHall.kt` + tombol "Clan Hall" di Beranda: daftar penonton aktif, picker katalog
(daftar ongoing → daftar episode), state tontonan + posisi tersinkron, kontrol host (play/pause,
±10 detik, ganti tontonan, tutup room), chat ringkas. Semua state loading/kosong/error/tanpa izin.

**Tes Fase 5:**
| Tes | Hasil |
|---|---|
| PGlite SQL Fase 5 (`test_fase5.mjs`: izin host, update/jeda/posisi/tutup room, heartbeat, chat + rate limit, RLS 3 tabel baru) | 15/15 lulus |
| `deno test --allow-read backend/server/clan/` | 20/20 lulus |
| `sql/penuh-basic.sql` pada PGlite DB kosong | Lulus |

**Sisa catatan/risiko Fase 5:**
- Sinkronisasi berbasis polling (bukan SSE/WebSocket) sehingga latensi posisi ±2 detik dan beban
  request lebih tinggi; cukup untuk skala clan saat ini, tetapi bisa ditingkatkan bila backend
  kelak punya kanal realtime.
- Hall belum menyematkan video player sendiri (state room + kontrol sinkron saja); pemutaran
  aktual tetap melalui layar pemutar yang sudah ada.
- Build APK tetap diverifikasi lewat GitHub Actions saat push; tidak ada Android SDK di sandbox.

### Ringkasan seluruh fase (Plan Clan Kyora ≈ Clan Wibuku)

| Fase | Migrasi | Tes SQL PGlite | Status |
|---|---|---|---|
| 1 Kelola Clan & Member | `20261230_kyora_clan_kelola.sql` | 25/25 | Selesai, push |
| 2 Grade + Donasi | `20261231_kyora_clan_grade.sql` | 35/35 | Selesai, push |
| 3 Gacha + Badge | `20270101_kyora_clan_gacha.sql` | 46/46 | Selesai, push |
| 4 Identitas + Log + Pengumuman + Onboarding | `20270102_kyora_clan_identitas.sql` | 25/25 | Selesai, push |
| 5 Clan Hall (nobar) | `20270103_kyora_clan_hall.sql` | 15/15 | Selesai, push |

Total tes SQL PGlite: 146/146 lulus. `deno test` modul Clan: 20/20 lulus. `deno check`: 0 galat.
`sql/penuh-basic.sql` berhasil diterapkan pada PGlite database kosong. Harness uji sementara berada
di `/home/user/work/uji-clan/` (di luar repo, tidak di-commit).
