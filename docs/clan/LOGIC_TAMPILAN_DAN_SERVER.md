# Clan Kyora: tampilan, logic server, API, dan database

Dokumen ini menjelaskan implementasi clan yang aktif pada commit `8d25f8a` dan perubahan UI yang sudah masuk sebelum commit tersebut. Fokusnya adalah alur Android Compose, otoritas backend, struktur database, role, progression, badge, gacha, dan cara merawat fitur tanpa membuat client mengambil keputusan yang seharusnya dibuat server.

## Status implementasi pada commit terbaru

Commit `8d25f8a` melakukan dua penyesuaian pada alur clan:

- Akses data gacha dibatasi untuk anggota clan.
- Pull dan equip gacha dibatasi untuk role `Leader` dan `Vice`.
- Daftar anggota dikembalikan ke Beranda dan ditempatkan tepat di bawah hero/banner clan.

Perubahan UI clan yang sudah aktif sebelumnya tetap berlaku:

- Hub clan hanya memiliki tab `Beranda`, `Chat`, dan `Peringkat` setelah pengguna bergabung.
- Tab terpisah `Anggota` dan `Level` tidak dipakai di hub.
- Level, EXP, tier badge, kontributor, saldo kas, donasi, bulletin, dan aktivitas ditampilkan dari Beranda.
- Entry point `Clan Hall` sudah dihapus dari alur UI.
- Foto tidak lagi dipakai sebagai logo visual utama clan. Identitas utama memakai ikon badge geometris berdasarkan tier level.
- `banner_url` masih dipakai sebagai cover banner bila tersedia.
- Kontributor teratas ditampilkan di area hero/banner melalui komponen hero clan.
- Gaya komponen tetap mengikuti Kyora: permukaan transparan, radius terarah, tanpa border dekoratif, dan aksen warna yang dipakai untuk hierarki.

## Arsitektur data dan batas tanggung jawab

### Android client

Aplikasi Android memakai Kotlin dan Jetpack Compose.

- `ClanScreens.kt` mengatur routing hub dan tab.
- `ClanBeranda.kt` menyusun Beranda clan sendiri, pengambilan data, daftar anggota, donasi, gacha, bulletin, dan aktivitas.
- `ClanBanner.kt` berisi banner cover, warna identitas, pemetaan tier client, dan emblem badge.
- `ClanUiKit.kt` berisi hero, baris anggota, baris kontributor, badge, role chip, dan komponen visual clan.
- `ClanGacha.kt` berisi sheet gacha, katalog, emblem, warna, item yang terpasang, pity, dan riwayat.
- `ClanKelola.kt` berisi operasi pengelolaan clan sesuai permission dari server.
- `Clan.kt` berisi model response dan wrapper API Android.

Client hanya mengatur cara data ditampilkan dan kapan aksi dipanggil. Client tidak boleh menjadi sumber kebenaran untuk saldo, role, permission, peluang gacha, level, XP, atau keanggotaan.

### Backend

Backend memakai Deno dan TypeScript. Router utama meneruskan request ke modul di `backend/server/clan/`.

- `clan.ts`: daftar clan, detail, konfigurasi, create, update, dan field identitas.
- `membership.ts`: join, request, invite, leave, kick, perubahan role, transfer leader, dan daftar anggota.
- `permission.ts`: daftar role, ranking role, dan matriks permission.
- `xp.ts`: level, XP, progression, badge tier, profile, dan kontribusi.
- `wallet.ts`: donasi, saldo kas, pengeluaran, dan ledger.
- `reward.ts`: daily reward dan status klaim.
- `leaderboard.ts`: leaderboard clan dan season.
- `gacha.ts`: katalog, inventory, pity, pull, equip, dan riwayat gacha.
- `kosmetik.ts`: kosmetik clan model lama yang masih tersedia untuk kompatibilitas.
- `chat.ts`: chat clan dan moderasi.
- `activity.ts`: log aktivitas.
- `identity.ts`: perubahan nama, tag, review, dan bulletin.
- `hall.ts`: implementasi legacy Hall yang masih ada di server.
- `index.ts`: penggabungan handler modul clan ke router utama.

### Database

Data clan berada di PostgreSQL melalui pola RPC SQL dan query backend. Tabel clan memakai RLS dan akses langsung untuk `anon` serta `authenticated` dicabut. Backend memakai `service_role`, lalu memanggil RPC `SECURITY DEFINER` untuk operasi bisnis yang perlu transaksi dan lock.

Migrasi utama adalah:

| Migrasi | Fungsi |
|---|---|
| `20261222_kyora_clan_fondasi.sql` | Clan, role, permission, anggota, request join, invite, dan settings. |
| `20261223_kyora_clan_tahap2.sql` | RPC create, update, join, request, invite, leave, kick, role, transfer, dan disband. |
| `20261224_kyora_clan_tahap3.sql` | Progression, wallet, ledger, kontribusi, daily claim, XP, dan reward. |
| `20261225_kyora_clan_tahap4.sql` | Season dan kosmetik clan model lama. |
| `20261230_kyora_clan_kelola.sql` | Join policy, kuota role, notification, dan transfer leader. |
| `20261231_kyora_clan_grade.sql` | Grade donasi, batas donasi, bonus reward, target donasi, dan report. |
| `20270101_kyora_clan_gacha.sql` | Katalog gacha, inventory, equipped, pity, history, rate, refund, dan badge tier. |
| `20270102_kyora_clan_identitas.sql` | Review identitas, bulletin, kategori activity, dan log operasi. |
| `20270103_kyora_clan_hall.sql` | Tabel dan RPC Hall legacy. |

Setiap migrasi harus tetap didaftarkan di `vps/migrasi.sh` dan digabung ke `sql/penuh-basic.sql` agar database baru mendapat skema yang sama.

## Lifecycle Beranda clan di Android

`ClanSayaBeranda` hanya dirender ketika `ClanMeData.clan` tidak null. Saat layar dibuka, atau saat `refreshKey` dan `reload` berubah, `LaunchedEffect` mengambil data berikut:

1. `GET /clan/:id/profile` untuk profile, progression, wallet, badge tier, kontributor, XP mingguan, dan ranking mingguan.
2. `GET /clan/:id/daily-reward` untuk reward, grade, batas donasi, donasi hari ini, dan target.
3. `GET /clan/:id/donations` untuk ringkasan donasi seluruh anggota.
4. `GET /clan/:id/activity` untuk aktivitas terbaru.
5. `GET /clan/:id/contributions` untuk kontribusi XP anggota.
6. `GET /clan/:id/members` berulang dengan cursor sampai `next_cursor` kosong.

Daftar anggota digabung ke list lokal dan di-deduplicate berdasarkan `userId`. Urutan tampilan adalah jabatan clan tertinggi lebih dulu, lalu XP mingguan, XP total, dan waktu bergabung.

State `memuat` dipakai saat data masih diambil. Jika request utama gagal, pesan error disimpan pada `galat` dan client menyediakan aksi ketuk untuk menaikkan `reload`. Data sekunder dapat gagal tanpa membuat seluruh layar berhenti menampilkan data yang sudah berhasil diterima.

Setelah data tersedia, Beranda menyusun konten dalam urutan berikut:

1. Hero clan.
2. Shortcut `Donasi`, `Gacha` jika role berhak, dan `Kelola` jika role memiliki kemampuan kelola.
3. Judul `Anggota Clan` dan seluruh daftar anggota.
4. Saldo kas clan.
5. Donasi hari ini dan target bila target aktif.
6. Papan pengumuman bila bulletin tidak kosong.
7. Aktivitas terbaru, maksimal empat item di area ringkas.

Dialog donasi dan sheet gacha melakukan operasi sendiri. Setelah operasi berhasil, `reload` dan callback `onChanged` dipanggil agar profile dan angka kas dimuat ulang dari server.

## Struktur hero dan banner clan

`HeroClanCard` menampilkan ringkasan clan dan kontributor teratas. Data hero berasal dari profile server, bukan dari kalkulasi lokal yang berdiri sendiri.

Hero memuat:

- Ikon badge tier clan.
- Nama dan tag clan.
- Level clan.
- Progress EXP ke level berikutnya.
- XP mingguan dan ranking mingguan jika tersedia.
- Rail kontributor teratas dari `top_contributors`.
- Cover banner jika `banner_url` tidak kosong.

`BannerClanProfil` memakai cover dengan tinggi tetap, overlay dan kilau banner yang mengikuti gaya Explore. Jika tidak ada cover, area atas memakai latar kaca dan crest bawaan. Animasi kilau dihentikan ketika `isReduceMotion()` aktif.

Teks di atas cover harus tetap terbaca. Jika cover baru ditambahkan atau treatment banner diubah, gunakan scrim atau latar yang cukup gelap sebelum mengklaim kontras aman.

## Logo ikon, cover banner, dan warna clan

Field identitas lama tetap tersedia:

- `name`
- `tag`
- `description`
- `logo_url`
- `banner_url`
- `membership_type`
- `join_policy`

Perilaku visual terbaru membedakan dua hal:

- `banner_url` adalah aset cover. `AsyncImage` di `ClanBanner.kt` masih dibutuhkan untuk merender cover.
- `logo_url` masih dipertahankan di model, database, dan beberapa endpoint lama, tetapi `EmblemClan` tidak merendernya sebagai foto. Emblem utama memakai `BentukBadgeClan`.

Warna dasar clan di client diturunkan secara stabil dari ID clan. Warna ini menjadi aksen untuk badge, progress, dan beberapa highlight. Kosmetik warna dari gacha dapat mengubah identitas yang dipasang server, sehingga jangan menambahkan warna permanen baru di client tanpa memperhatikan item equipped dari server.

## Tier badge berdasarkan level

Backend dan client memakai ambang yang sama:

| Level | Tier | Label |
|---:|---|---|
| 1 sampai 9 | `bulat` | Bulat |
| 10 sampai 19 | `perisai` | Perisai |
| 20 sampai 34 | `bintang` | Bintang |
| 35 sampai 49 | `kristal` | Kristal |
| 50 | `mahkota` | Mahkota |

Backend menghitung tier melalui `badgeTier()` dan fungsi SQL `kyora_clan_badge_tier`. Client memakai `tierDariLevel()` untuk fallback render dan membaca `badge_tier` dari profile untuk status server.

Level maksimal adalah 50. `next_badge_level` bernilai 10, 20, 35, atau 50 sampai tier terakhir tercapai. Setelah level 50, nilainya null.

Kurva minimum XP level di backend adalah:

```text
xpMinimalLevel(level) = 500 × (level - 1) × level
```

Untuk level aktif, backend mengembalikan `progression` yang berisi XP saat ini, batas XP level sekarang, batas XP berikutnya, sisa XP, dan rasio progress. Client menampilkan hasil tersebut tanpa menghitung ulang angka ekonomi.

## Kontributor dan daftar anggota

Profile server mengembalikan `top_contributors`. Setiap kontributor dapat membawa nama, avatar, total XP, total donasi, role global, bingkai avatar, dan ranking global. Hero menampilkan rail atau daftar kontributor dengan format visual yang mengikuti banner Explore, tetapi tetap memakai komponen daftar Kyora yang transparan dan tanpa border.

Daftar anggota di Beranda memakai `GET /clan/:id/members` dengan pagination cursor. Setiap item membawa role clan, waktu bergabung, identitas pengguna, status online, dan level pengguna. Kontribusi XP diperkaya dari endpoint kontribusi.

Daftar anggota adalah data aktual, bukan placeholder. State kosong menampilkan `Belum ada anggota.`. Jika data masih dimuat, skeleton list dipakai. Ketuk anggota membuka profil pengguna.

Role global seperti admin atau developer berbeda dari role clan. Role global hanya memengaruhi label identitas pengguna. Hak pengelolaan clan tetap ditentukan oleh `clan_members.role` dan permission clan.

## Tab hub yang aktif

Ketika pengguna sudah masuk clan, hub hanya merender:

| Tab | Isi |
|---|---|
| Beranda | Hero, anggota, progression, donasi, kas, gacha, bulletin, dan activity. |
| Chat | Chat clan, status online, pengiriman pesan, penghapusan pesan sendiri, dan moderasi sesuai permission. |
| Peringkat | Leaderboard clan dan pilihan season yang tersedia. |

`Anggota` dan `Level` tidak lagi menjadi tab hub. Kode atau layar pendukung level masih dapat ada untuk detail atau kompatibilitas, tetapi jangan menambahkan kembali tab tersebut tanpa perubahan desain yang disengaja.

Pengguna yang belum punya clan melihat Beranda onboarding dan Peringkat. Tab Chat tidak menjadi pintasan aktif untuk pengguna yang belum menjadi anggota.

## Role dan permission server-authoritative

Role clan yang sah adalah:

| Role | Ranking | Permission utama |
|---|---:|---|
| `leader` | 50 | Semua permission clan. Hanya 1 Leader, yaitu Pemilik (`clans.owner_id`). Hanya Pemilik yang boleh transfer kepemimpinan dan hapus clan. |
| `vice` | 40 | `edit_clan`, `invite_member`, `review_requests`, `kick_member`, `change_role`, `post_announcement`, `pin_announcement`, `moderate_chat`; boleh jadi host nobar; boleh Summon/equip gacha. Kuota maks 10. |
| `admiral` | 30 | `invite_member`, `review_requests`, `kick_member`, `change_role` (Officer & Member), `post_announcement`, `pin_announcement`, `moderate_chat`; kontrol nobar. Kuota maks 15. |
| `officer` | 20 | `invite_member`, `review_requests`, `kick_member` (Member), `post_announcement`, `moderate_chat`; mulai/kontrol nobar. Kuota maks 20. |
| `member` | 10 | Tidak memiliki permission pengelolaan. |

Matriks final (berjenjang: role atas ⊇ role bawah) ada di `20270131_kyora_clan_slot_anggota_leader.sql` dan harus sama dengan `permission.ts`. Kick/blacklist langsung berlaku untuk role dengan peringkat lebih rendah dari pelaku. Permission yang digunakan server meliputi `edit_clan`, `edit_settings`, `disband_clan`, `transfer_leader`, `invite_member`, `review_requests`, `kick_member`, `change_role`, `post_announcement`, `pin_announcement`, `manage_wallet`, `buy_cosmetic`, dan `moderate_chat`.

Client boleh menyembunyikan shortcut berdasarkan `myData.role` atau `myData.permissions`, tetapi server tetap wajib memvalidasi setiap request. Menyembunyikan tombol bukan mekanisme keamanan.

Perubahan role memeriksa ranking actor terhadap target dan role baru. Role `leader` tidak diberikan lewat perubahan role karena slotnya hanya 1 (Pemilik). Transfer leader memakai operasi khusus: hanya Pemilik, Pemilik lama turun ke tingkat tertinggi di bawah Leader yang kuotanya belum penuh (Vice, lalu Admiral, Officer, Member), `owner_id` pindah. Migrasi `20270214_kyora_clan_kuota_role.sql` merapikan clan yang kelebihan jabatan: Leader selain Pemilik otomatis turun menjadi Vice, dan kelebihan Vice/Admiral/Officer turun satu tingkat berjenjang.

Kuota role dihitung SQL melalui `kyora_clan_role_quota`. Validasi kuota tidak boleh diganti dengan hitungan anggota di client.

## Join policy, request, invite, dan membership

`membership_type` disinkronkan dengan `join_policy` yang memiliki bentuk `open`, `approval`, atau `invite`.

- `open`: pengguna yang memenuhi syarat dapat langsung join.
- `approval`: pengguna membuat request dan role yang memiliki `review_requests` memutuskan.
- `invite`: pengguna masuk melalui invite yang masih aktif.

Syarat join seperti level minimum, kapasitas clan, status sudah punya clan, cooldown keluar atau kick, dan status request diperiksa server. Tabel utama membership adalah `clan_members` dengan unique index agar satu pengguna hanya berada pada satu clan.

Request dan invite memakai status serta expiry. Operasi approve, reject, cancel, accept, dan decline memakai RPC agar pemeriksaan kapasitas dan perubahan terkait tetap berada dalam transaksi.

## XP, donasi, wallet, dan daily reward

Donasi memakai Kyrstal pribadi dan menambah kas clan. Aturan dasar donasi adalah:

```text
1 Kyrstal = 10 XP clan
```

Donasi diproses oleh `kyora_clan_donate`. RPC tersebut mengunci saldo pengguna dan wallet clan dalam urutan yang konsisten, mengurangi saldo pengguna, menambah saldo clan, menambah progression, memperbarui kontribusi, dan menulis ledger.

Grade donasi berada pada rentang 0 sampai 30. Batas donasi harian adalah:

```text
100 + grade × 50
```

Bonus role untuk daily reward:

| Role | Bonus |
|---|---:|
| Leader | 20% |
| Vice | 15% |
| Admiral | 10% |
| Officer | 5% |
| Member | 0% |

Base reward daily mengikuti level clan dan dibatasi maksimum 200 sebelum bonus. Reward akhir dipengaruhi level, grade, dan role. Server juga menghitung target donasi harian dan status apakah target tercapai.

Semua perubahan kas dicatat pada `clan_wallet_ledger`, termasuk `donation`, `spend`, `level_up_reward`, `season_reward`, `cosmetic_purchase`, `gacha_pull`, `gacha_refund`, dan `identity_change`.

UI memakai data wallet dan daily reward dari server. Angka saldo setelah pull, donasi, klaim, atau pembelian harus dimuat ulang dari response server, bukan ditambah atau dikurangi manual di client.

## Gacha emblem dan warna

Gacha baru memakai lima tabel utama:

- `clan_gacha_items`: katalog item aktif, jenis `emblem` atau `warna`, rarity, warna, simbol, dan metadata.
- `clan_gacha_inventory`: item yang sudah dimiliki clan.
- `clan_gacha_equipped`: item yang sedang dipasang berdasarkan `kind`.
- `clan_gacha_pity`: counter pity per clan.
- `clan_gacha_history`: riwayat hasil pull dan refund duplikat.

### Akses

- Katalog global dapat dibaca melalui endpoint katalog.
- Membuka data gacha clan hanya boleh untuk anggota clan.
- Pull hanya boleh dilakukan oleh `leader` atau `vice`.
- Equip hanya boleh dilakukan oleh `leader` atau `vice`.
- Riwayat hanya boleh dilihat anggota clan.
- Server RPC tetap mengulang validasi role walaupun handler TypeScript sudah melakukan validasi.

### Biaya, rate, pity, dan refund

| Rarity | Rate dasar | Refund duplikat |
|---|---:|---:|
| C | 60% | 10 Kyrstal |
| R | 25% | 25 Kyrstal |
| E | 10% | 60 Kyrstal |
| L | 4% | 150 Kyrstal |
| M | 1% | 400 Kyrstal |

Biaya pull adalah 100 Kyrstal untuk 1x dan 900 Kyrstal untuk 10x. Request pull selain `1` atau `10` ditolak.

Pity Legendary aktif pada pull ke-50 dan pity Mythic pada pull ke-100 sesuai counter server. Pull 10x mendapat jaminan minimal Rare+ melalui `kyora_clan_gacha_guarantee`.

Peluang setiap item dihitung server dengan membagi rate rarity terhadap jumlah item aktif pada rarity tersebut. Client menerima `chance_percent` per item dan tidak boleh membuat distribusi sendiri.

Saat item sudah dimiliki, hasil tersebut menjadi duplikat. Server tidak menambah item kedua ke inventory. Server mengembalikan refund sesuai rarity, memperbarui saldo clan, mencatat `gacha_refund`, dan menulis hasilnya ke history.

### Equip

Item yang dipasang disimpan berdasarkan `kind`. Artinya emblem dan warna memiliki slot terpasang masing-masing. Endpoint equip memeriksa bahwa item aktif dan dimiliki clan sebelum mengubah `clan_gacha_equipped`.

`ClanGacha.kt` menampilkan tab atau area untuk Gacha, Katalog, Emblem, Warna, dan Riwayat. Item yang dimiliki diberi status `owned`, item aktif diberi status `equipped`, dan tombol aksi harus mengikuti role hasil `ClanMeData` serta error server.

## API utama dan mapping ke UI

Semua response sukses dibungkus dalam `{ "data": ... }`. Error memakai `{ "error": ... }`. Status umum adalah 401 untuk belum login, 403 untuk tanpa izin, 404 untuk data tidak ditemukan, 409 untuk konflik bisnis, 400 untuk input salah, dan 429 untuk rate limit.

### Identitas dan hub

| Endpoint | Dipakai untuk |
|---|---|
| `GET /clan/me` | Clan aktif pengguna, role, permission, settings, dan jumlah request pending. |
| `GET /clan/list` | Jelajah clan, section, sorting, join policy, level, dan jumlah anggota. |
| `GET /clan/:id` | Detail publik clan dan status membership pengguna. |
| `GET /clan/config` | Biaya create, level minimum create, biaya gacha, dan pity. |
| `POST /clan` | Membuat clan. |
| `PATCH /clan/:id` | Mengubah identitas clan sesuai izin. |
| `PATCH /clan/:id/settings` | Mengubah settings clan. |

### Profile dan Beranda

| Endpoint | Response utama |
|---|---|
| `GET /clan/:id/profile` | `clan`, `member_count`, `progression`, `badge_tier`, `next_badge_level`, `wallet`, `top_contributors`, `weekly_xp`, `weekly_rank`. |
| `GET /clan/:id/members` | `items` anggota dan `next_cursor`. |
| `GET /clan/:id/contributions` | Kontribusi XP, donasi, harian, mingguan, dan `next_cursor`. |
| `GET /clan/:id/activity` | Aktivitas terbaru dengan actor, kategori, dan waktu. |
| `GET /clan/:id/daily-reward` | Reward, grade, batas, target, dan status klaim. |
| `GET /clan/:id/donations` | Report donasi anggota dan status target. |
| `GET /clan/:id/wallet` | Saldo, total masuk, total keluar, dan ledger. |

### Operasi ekonomi

| Endpoint | Operasi |
|---|---|
| `POST /clan/:id/donate` | Donasi Kyrstal pribadi ke kas clan. |
| `POST /clan/:id/wallet/spend` | Pengeluaran kas yang memiliki permission. |
| `POST /clan/:id/daily-reward/claim` | Klaim reward harian sekali per tanggal. |
| `POST /clan/:id/daily-target` | Menetapkan target donasi, khusus role yang diizinkan. |

### Membership dan pengelolaan

Endpoint utama membership mencakup `POST /clan/:id/join`, `POST /clan/:id/request`, `GET /clan/:id/requests`, `POST /clan/:id/requests/:requestId/decide`, `POST /clan/:id/invite`, `GET /clan/invites/me`, `POST /clan/invites/:inviteId/respond`, `POST /clan/:id/leave`, `POST /clan/:id/kick`, `POST /clan/:id/members/:userId/role`, `POST /clan/:id/transfer`, dan `POST /clan/:id/disband`.

### Gacha

| Endpoint | Akses |
|---|---|
| `GET /clan/gacha/catalog` | Katalog item aktif. |
| `GET /clan/:id/gacha` | Anggota clan. Mengembalikan item, owned, equipped, pity, history, rate, biaya, dan refund. |
| `POST /clan/:id/gacha/pull` | Leader atau Vice. Body `count` harus 1 atau 10. |
| `POST /clan/:id/gacha/equip` | Leader atau Vice. Body `item_id` wajib. |
| `GET /clan/:id/gacha/history` | Anggota clan. Mendukung `limit`. |

### Chat dan peringkat

- `GET/POST /clan/:id/chat` untuk membaca dan mengirim chat.
- `DELETE /clan/:id/chat/:msgId` untuk menghapus pesan yang diizinkan.
- `POST /clan/:id/chat/mute` dan `POST /clan/:id/chat/unmute` untuk moderasi.
- `GET /clan/leaderboard` untuk leaderboard berdasarkan metric dan period.
- `GET /clan/seasons` dan `GET /clan/seasons/:id/standings` untuk season.

## State UI yang harus dipertahankan

Setiap layar data clan harus memiliki state berikut:

| State | Perilaku |
|---|---|
| Loading | Tampilkan skeleton atau pesan konteks. Jangan menampilkan angka seolah-olah sudah final. |
| Empty | Jelaskan bahwa belum ada data dan berikan aksi yang memang tersedia. |
| Error | Tampilkan pesan server yang aman dan aksi retry bila operasi dapat diulang. |
| No permission | Sembunyikan aksi yang tidak relevan atau tampilkan state tanpa izin. Jangan menganggap tombol tersembunyi sebagai proteksi. |
| Success | Refresh data yang terpengaruh dari server setelah mutasi. |

State tanpa izin penting untuk gacha, Kelola, chat moderation, request, role, wallet spend, bulletin, dan identitas. Jangan menampilkan tombol pull atau equip kepada member biasa, tetapi tetap anggap validasi server sebagai pagar utama.

## Status Clan Hall

Hall sudah dihapus dari alur UI clan terbaru. Hub tidak lagi menampilkan tab atau tombol Hall, sehingga pengguna tidak diarahkan ke fitur tersebut dari Beranda.

Backend dan migrasi Hall masih ada:

- `backend/server/clan/hall.ts`
- `backend/migrations/20270103_kyora_clan_hall.sql`
- method client `getHall`, `updateHall`, `heartbeatHall`, dan `sendHallChat` di `Clan.kt`

Implementasi server legacy ini mengelola state room, viewer heartbeat, posisi pemutaran, dan chat ringkas melalui polling. Penghapusan entry point UI tidak sama dengan penghapusan backend. Jika Hall benar-benar akan dihapus, perlu rencana migrasi data, penghapusan route, penghapusan tabel, penghapusan method client, pembaruan baseline SQL, dan pengujian ulang.

## Alur debugging maintainer

Gunakan urutan berikut ketika tampilan clan tidak sesuai:

1. Cek `git status`, branch, dan commit yang sedang dipakai.
2. Cek `GET /clan/me` untuk memastikan clan aktif, role, dan permission.
3. Cek `GET /clan/:id/profile` untuk membandingkan level, badge, wallet, kontributor, dan ranking.
4. Cek `GET /clan/:id/members` sampai cursor selesai jika daftar anggota tampak kurang.
5. Cek `GET /clan/:id/gacha` untuk item, pity, owned, equipped, rate, dan biaya.
6. Untuk pull atau equip, cek role di `clan_members`, lalu cek response RPC dan ledger wallet.
7. Untuk angka XP atau reward, bandingkan response API dengan fungsi SQL terkait, bukan dengan angka yang dihitung Compose.
8. Untuk masalah banner, bedakan `banner_url` dari `logo_url`. Banner boleh memakai URL foto, emblem utama tidak.
9. Untuk masalah Hall, cek apakah masalahnya benar-benar route backend atau hanya entry point UI yang sudah dihapus.
10. Setelah perubahan, jalankan test backend yang relevan dan tunggu GitHub Actions untuk build APK karena sandbox tidak menyediakan Android SDK.

## Checklist perubahan UI clan

Sebelum push perubahan clan, pastikan:

- Tab yang ditampilkan sama dengan alur terbaru: Beranda, Chat, Peringkat.
- Daftar anggota tetap berada di bawah hero/banner pada Beranda clan.
- Level dan badge berasal dari profile/progression server.
- Ambang tier tetap 1, 10, 20, 35, dan 50.
- Logo utama tetap badge geometris, bukan `AsyncImage` dari `logo_url`.
- `banner_url` tetap didukung sebagai cover dan import `AsyncImage` tidak dihapus.
- Kontributor memakai data `top_contributors`, bukan nama atau angka buatan.
- Tombol Gacha hanya muncul untuk Leader atau Vice, tetapi server tetap memvalidasi.
- Biaya, rate, pity, refund, dan saldo selalu berasal dari backend.
- Mutasi selalu melakukan refresh data setelah berhasil.
- Loading, empty, error, dan no-permission tetap memiliki tampilan yang jelas.
- Tidak ada border dekoratif baru yang bertentangan dengan gaya transparan Kyora.
- Tap target, urutan konten, dan scrolling tetap nyaman di Android dengan daftar panjang.
- Reduced motion tetap dihormati pada kilau atau animasi banner.
- Perubahan migrasi masuk ke `vps/migrasi.sh` dan `sql/penuh-basic.sql` bila menyentuh database.
- Dokumentasi `PROGRESS.md` dan dokumen ini diperbarui jika kontrak API atau status UI berubah.
- Build Android diverifikasi melalui GitHub Actions setelah push.

## Referensi file

### Android

- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanScreens.kt`
- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanBeranda.kt`
- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanBanner.kt`
- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanUiKit.kt`
- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanGacha.kt`
- `app/src/main/kotlin/com/kyora/app/ui/screens/ClanKelola.kt`
- `app/src/main/kotlin/com/kyora/app/data/Clan.kt`

### Backend

- `backend/server/clan/index.ts`
- `backend/server/clan/clan.ts`
- `backend/server/clan/membership.ts`
- `backend/server/clan/permission.ts`
- `backend/server/clan/xp.ts`
- `backend/server/clan/wallet.ts`
- `backend/server/clan/reward.ts`
- `backend/server/clan/leaderboard.ts`
- `backend/server/clan/gacha.ts`
- `backend/server/clan/kosmetik.ts`
- `backend/server/clan/chat.ts`
- `backend/server/clan/activity.ts`
- `backend/server/clan/identity.ts`
- `backend/server/clan/hall.ts`

### Database dan CI

- `backend/migrations/20261222_kyora_clan_fondasi.sql`
- `backend/migrations/20261223_kyora_clan_tahap2.sql`
- `backend/migrations/20261224_kyora_clan_tahap3.sql`
- `backend/migrations/20261225_kyora_clan_tahap4.sql`
- `backend/migrations/20261230_kyora_clan_kelola.sql`
- `backend/migrations/20261231_kyora_clan_grade.sql`
- `backend/migrations/20270101_kyora_clan_gacha.sql`
- `backend/migrations/20270102_kyora_clan_identitas.sql`
- `backend/migrations/20270103_kyora_clan_hall.sql`
- `sql/penuh-basic.sql`
- `.github/workflows/build-apk.yml`


## Slot anggota berbayar dan kuota role

Migrasi `20270131_kyora_clan_slot_anggota_leader.sql`.

- Kapasitas efektif = kapasitas level (`10 + level/5`) + `clans.extra_member_slots`.
- Beli slot: `POST /clan/:id/member-slots` `{ "amount": 1..100 }` memanggil `kyora_clan_buy_member_slots`. Harga 5.000 Kyrstal per slot dari kas clan (ledger `member_slot`), izin `manage_wallet` (Leader). Total slot tambahan maksimal 100. Slot yang dibeli tidak hilang saat clan naik level.
- `GET /clan/config` membawa `member_slot_price`, `member_slot_max_extra`, dan `leader_slots`.
- `GET /clan/me` membawa `membership.is_owner`; objek clan membawa `owner_id` dan `extra_member_slots`.
- Kuota role tetap, tidak mengikuti level (`kyora_clan_role_quota` = `kuota*Level` di `xp.ts`, migrasi `20270214_kyora_clan_kuota_role.sql`): Leader 1 · Vice 10 · Admiral 15 · Officer 20. Daftar level (`/clan/:id/levels`) memuat `max_leader`, `max_vice`, `max_admiral`, `max_officer`, `max_members`.
