# Peta Porting Kyora Kotlin → Kyora v2 (Flutter)

Dokumen ini memetakan seluruh layar, fitur, dan lapisan data Kyora Kotlin ke versi Flutter,
lalu membagi porting menjadi beberapa batch. Sumber kebenaran fitur adalah
`Gxyenn/Kyora@fd3cc955` (Kotlin, v2.95.0); target adalah `Gxyenn/Kyora-v2` (Flutter).

Aturan tetap:

- Backend, database, Google OAuth, dan signing key sama dengan Kyora Kotlin. Tidak ada backend baru.
- UI mengikuti `docs/DESIGN.md` (token warna, tanpa border default, popup solid `#141319`,
  ikon Kyora, loading/empty/error, ukuran adaptif).
- Tidak ada tombol fitur yang berpura-pura sudah bekerja. Fitur yang belum di-port ditandai jelas.
- Verifikasi build/test hanya lewat GitHub Actions `.github/workflows/flutter.yml`.

> **Pembaruan audit**: status rinci terbaru ada di [`docs/AUDIT_PARITAS.md`](AUDIT_PARITAS.md).
> Dokumen ini mempertahankan peta porting awal; beberapa baris di bawah sudah disesuaikan
> setelah audit dan perbaikan tahap 1–3.

## 1. Inventaris fitur Kotlin vs Flutter

Keterangan status: **Sudah** = setara/berfungsi di Flutter; **Sebagian** = alur utama ada tetapi
ada bagian Kotlin yang belum; **Belum** = belum ada di Flutter.

### 1.1 Gerbang masuk & akun

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Splash animasi + pemeriksaan awal | `AuthScreens.kt`, `MainActivity.kt` | Sudah | `splash_screen.dart` |
| Onboarding 3 langkah + syarat & ketentuan | `AuthScreens.kt` | Sudah | `onboarding_screen.dart` |
| Login Google (Credential/Google Sign-In) + sesi | `AuthScreens.kt`, `Social.kt` | Sudah | `login_screen.dart`, `app_state.dart` |
| Pemulihan sesi, refresh 401 sekali, logout | `KyoraCloud.kt`, `KyoraRepo.kt` | Sudah | aman per akun |
| Ban / maintenance / wajib update | `BanScreen.kt`, `MaintenanceScreen.kt`, `UpdateScreen.kt` | Sudah | Batch 6: `maintenance_screen.dart`, `update_screen.dart`, gerbang di `main.dart` |
| Updater APK dari GitHub Release | `ApkUpdater.kt`, `UpdateScreen.kt` | Sebagian | Batch 6: `/update/check` + tombol buka URL unduhan; belum unduh/instal APK otomatis di dalam aplikasi |
| Remote config & pengumuman global | `RemoteConfig.kt`, `BroadcastDialog.kt` | Sudah | Batch 6: `loadRemoteConfig`, dialog pengumuman di shell |

### 1.2 Beranda, katalog & pencarian

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Beranda: hero populer, genre, update terbaru, selesai, rekomendasi, lanjut tonton | `HomeScreen.kt` | Sudah | `home_screen.dart` |
| Mode konten (Anime/Donghua/Komik) | `ModeKonten.kt` | Sudah | Batch 5: pilihan di Profil → Mode konten, prefix katalog `dh--/mg--/mw--/mh--` |
| Daftar katalog (genre / ongoing / completed / popular) + paging | `ListScreen.kt`, `BrowseScreen.kt` | Sudah | `CatalogScreen` di `search_screen.dart` |
| Jelajah genre / tipe / A–Z | `BrowseScreens.kt` | Sudah | Batch 2: `browse_screen.dart` (Tipe & A–Z), genre dari Beranda/Cari |
| Pencarian judul + debounce + riwayat + paging | `SearchScreen.kt` | Sudah | `search_screen.dart` |
| Jadwal rilis mingguan per hari | `ScheduleScreen.kt` | Sudah | `schedule_screen.dart`, data `/schedule`; geser kiri/kanan, otomatis hari ini, label Hari ini |
| Filter konten eksplisit | `KyoraRepo.kt` | Sudah | `AnimeDetail.isExplicit`, `CatalogApi.filter` |
| Judul English (opsional) | `JudulEnglish.kt` | Sudah | Batch 2: `title_pref.dart` + sakelar di Pengaturan |

### 1.3 Detail, pemutar & koleksi

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Detail anime: hero, sinopsis, genre, info, episode, terkait/rekomendasi, bookmark | `DetailScreen.kt` | Sudah | `detail_screen.dart` |
| Tonton: native player, kualitas, kecepatan, ±10 dtk, seek, fullscreen, Fit/Fill, next/prev, autoplay, resume, pilih server, subtitle, skip intro/outro, gestur kecerahan/volume, mini player | `WatchScreen.kt`, `KyoraVideoPlayer.kt`, `PlayerHub.kt` | Sudah | Batch 3: parser `servers[]`/`streams[]` baru, `MiniPlayerSession` + `MiniPlayerBar`, subtitle VTT/SRT, skip-learning; PiP native dasar Batch 6 |
| Komentar episode: pohon balasan, suka, hapus, sematan, Populer/Terbaru, batas/jeda kirim, tab Gift | `CommentsSection.kt` | Sudah | Batch 1 + Batch 3: komposer di atas, garis balasan, sorot, batas 5/15, jeda 12 dtk, refresh berkala |
| Gestur pemutar: ketuk dua kali ±10 dtk (sakelar) | `SettingsScreen.kt`, `WatchScreen.kt` | Sudah | Batch 1: sakelar di Pengaturan |
| Geser vertikal kecerahan/volume | `WatchScreen.kt` | Sudah | Batch 3: MethodChannel native `kyora/system` (kecerahan + volume sistem) |
| Subtitle track terpisah & skip-learning | `WatchScreen.kt`, `KyoraVideoPlayer.kt` | Sudah | Batch 3: overlay VTT/SRT + header track, tombol Lewati Intro/Outro, sampel seek `/skip/sample` |
| Mini player lintas halaman (`PlayerHub`) | `PlayerHub.kt`, `MiniPlayer.kt` | Sudah | Batch 3: mini player melayang di atas navbar; tombol PiP native (MethodChannel `enterPip`) Batch 6 |
| Koleksi: bookmark + riwayat, lanjut tonton, hapus bookmark/riwayat | `LibraryScreens.kt` | Sudah | Batch 1: hapus per judul/semua + resume |
| Mode pilih massal & hapus per episode di riwayat | `LibraryScreens.kt` | Sudah | Batch 2: pilih massal, hapus per episode + tombstone |
| Unduhan offline (multi-host, HLS, resume, layar Unduhan) | `DownloadService.kt`, `KyoraDownloads.kt`, `DownloadsScreen.kt`, `HlsUnduh.kt` | Sudah | Batch 3 sisa: `download_service.dart`, `downloads_screen.dart`; MP4 Range resume + HLS segmen + fallback host; HLS terenkripsi belum |
| Riwayat tontonan & progres sinkron cloud | `KyoraRepo.kt`, `WatchHistoryStore.kt` | Sudah | tombstone hapus ikut batch 1 |

### 1.4 Profil, pengaturan & sosial

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Profil: identitas, level/XP, statistik, tema aksen, kualitas, autoplay, reduced motion, cache, sync, privasi, tentang, keluar | `ProfileScreen.kt` | Sudah | `profile_screen.dart` |
| Edit profil: nama, username/handle, bio | `ProfileSettingsScreen.kt` | Sudah | `profile_settings_screen.dart` + dialog cepat di profil |
| Edit profil: foto/avatar crop, background, banner, dekorasi, badge/frame | `ProfileSettingsScreen.kt`, `AvatarCropScreen.kt`, `BackgroundCropScreen.kt`, `BackgroundAdjustScreen.kt` | Sudah | Batch 2 + 6: `profile_settings_screen.dart`, `image_crop_screen.dart`, `profile_backdrop.dart` (gambar/GIF + video MP4), `avatar_frame.dart` |
| Privasi aktivitas publik | `SettingsScreen.kt`, `Social.kt` | Sudah | Batch 2: sakelar di Edit Profil (`/profile/activity-visibility`) |
| Kirim masukan teks ke Developer | `FeedbackScreen.kt` | Sudah | Batch 1: `feedback_screen.dart` |
| Kirim masukan dengan lampiran gambar | `FeedbackScreen.kt`, `ImageUpload.kt` | Sudah | Batch 2: pilih/crop/unggah 1 gambar via `POST /media` |
| Kebijakan privasi | `PrivacyPolicyScreen.kt` | Sudah | bottom sheet di profil |
| Pengaturan: notifikasi, XP popup, animasi level | `SettingsScreen.kt` | Sudah | Batch 2: sakelar tersimpan; popup XP/tier tampil setelah menonton; Batch 6: sakelar notifikasi & balasan memanggil `/push/enabled` & `/push/reply` |
| Profil pengguna lain (publik) + aktivitas | `UserProfileScreen.kt`, `AktivitasProfil.kt` | Sudah | Batch 2: `public_profile_screen.dart`; dibuka dari Cari, komentar, chat, leaderboard |
| Leaderboard Level / Giveaway / Clan | `LeaderboardScreen.kt`, `ExploreScreen.kt` | Sudah | Batch 1: `leaderboard_screen.dart` |
| Afinitas (peta hubungan) | `AfinitasScreen.kt`, `AfinitasBanner.kt` | Sudah | Batch 4: `afinitas_screen.dart` (preferensi, ajukan/terima/tolak/akhiri) + bagian afinitas di profil publik |
| Chat Manager: cari orang, teman, permintaan, room global, thread pribadi | `ChatManagerScreen.kt` | Sudah | `chat_manager_screen.dart`: System, developer tersemat, pencarian ke profil + aksi teman, bingkai, verified, pengaturan popup |
| Chat pribadi & Chat Global: kirim, balas, edit, hapus, purge, slow mode, belum dibaca | `ChatScreen.kt`, `GlobalChatScreen.kt` | Sudah | `global_chat_screen.dart` |
| Chat: stiker, foto, polling, reaksi, mention, gift | `GlobalChatScreen.kt`, `Stiker.kt`, `Fotolampiran.kt`, `Gift.kt` | Sudah | Batch 4: stiker koleksi server, daftar/cari GIF (Giphy) + simpan GIF lokal, foto, polling (owner), reaksi, mention, gift/giveaway; GIF butuh `KYORA_GIPHY_KEY` untuk hasil penuh, fallback GIF tersimpan |
| Popup chat mengambang + badge belum dibaca | `FloatingChatPopup.kt`, `NotificationSheet.kt` | Sudah | `floating_chat.dart`: khusus Premium/admin/developer, dapat diseret, badge unread, sembunyi ke tepi, Global/DM di dalam popup |
| Notifikasi / Inbox / permintaan teman push | `Inbox.kt`, `NotificationSheet.kt`, `PushRouter.kt` | Sudah | `notifications_screen.dart`: tab Semua/Afinitas/Balasan/Sistem, permintaan afinitas masuk, bingkai avatar |
| Push FCM + balas dari notifikasi | `KyoraMessagingService.kt`, `ChatReplyReceiver.kt`, `PushNotifier.kt` | Sebagian | Batch 6: semua hook backend (`/push/register`, `enabled`, `reply`, `test`, `unregister`) + sakelar preferensi + fallback polling inbox; SDK Firebase/FCM & `google-services.json` tidak dibundel karena proyek Firebase eksternal belum tersedia |

### 1.5 Komunitas, ekonomi & hiburan

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Clan: beranda, chat, anggota, level, peringkat, donasi, gacha, hall, kelola | `Clan*.kt`, `Clan.kt`, `ClanIcons.kt` | Sebagian | Beranda/daftar/detail/kelola, chat clan, Hall nobar, gacha emblem/warna, kas/donasi/slot, aktivitas, peringkat, blacklist cari/tambah/hapus; sisa: edit identitas + review, toko kosmetik, notifikasi clan, musim |
| Premium: paket, QRIS, bukti, perpanjangan | `Premium.kt`, `PremiumManual.kt`, `PremiumGift.kt` | Sudah | `premium_screen.dart`: QRIS manual dirender QR (`qr_flutter`), bukti manual, Midtrans QR + polling, riwayat, penolakan |
| Kyrstal, toko, gacha border/warna nama, equip | `Kyrstal.kt`, `KyrstalScreen.kt`, `GachaUi.kt`, `KoleksiBorder.kt`, `Kyrstal.kt` | Sudah | Batch 5: `kyrstal_screen.dart` (saldo/pity, tarik 1x/10x, border & warna nama, equip, kirim Kyrstal owner) |
| Gift & giveaway Premium | `Gift.kt`, `PremiumGift.kt`, `Giveaway` | Sudah | Batch 5: `gift_card.dart` + `GiftDialog` di chat/komentar/profil, klaim & hapus |
| Panel transaksi owner & panel admin/system | `SystemScreen.kt`, `ChatManagerScreen.kt` (System), `OwnerPanel` | Sebagian | `panel_trx_screen.dart`: monitoring pelanggan/transaksi, cari/filter, setujui/tolak, sinkron Midtrans, cabut/kurangi, hapus riwayat, kelola paket/diskon/bonus/tambah/hapus, hadiah level, mode bayar + payload QRIS; sisa: pindai QR dari foto, review manual terpisah. `system_screen.dart` untuk admin/system |
| Game catur (papan 2D, tema, suara) | `GameScreen.kt`, `PapanCaturScreen.kt`, `PapanCatur2D.kt` | Sengaja tidak di-port | Dikecualikan sesuai permintaan (fitur game) |
| Kyroom voice room + nobar/watch party | `KyroomScreen.kt`, `KyroomNobar.kt`, `KyroomInteraksi.kt`, `Kyroom*.kt` | Sebagian | Batch 6: `kyroom_screen.dart` (daftar/buat/gabung, anggota, mic state, chat, emote, sinyal nobar); transport suara WebRTC belum ada |
| Reader komik | `ReaderScreen.kt` | Sudah | Batch 5: `reader_screen.dart` (gambar vertikal, bab sebelumnya/berikutnya, simpan progres) |
| Filter kata & moderasi chat | `FilterKataPanel.kt`, `ChatCommon.kt` | Sudah | Batch 6: panel filter kata di Panel Admin + `remoteConfig.chatFilter`; moderasi chat global/clan (hapus, bisu) |
| Tema gacha/bubble kosmetik | `BubbleTheme.kt`, `BorderGacha.kt`, `SeniMythic.kt`, `SeniLegendaris.kt` | Sebagian | Batch 5/6: 8 tema gelembung chat lokal (`chat_themes.dart`), border gacha/legendaris pengguna; efek latar animasi Kotlin belum ditiru |

### 1.6 Lapisan data & infrastruktur

| Modul Kotlin | Padanan Flutter | Status |
|---|---|---|
| `VelyApi.kt` (katalog, cache, filter) | `lib/data/catalog_api.dart` | Sudah untuk katalog inti |
| `KyoraCloud.kt` / `Social.kt` (REST backend) | `lib/data/cloud_api.dart` | Sudah untuk auth, profil, media, aktivitas publik, inbox, XP, bookmark, riwayat, komentar, chat, friend, leaderboard, feedback, afinitas, kyrstal, gift, premium, remote config, ban/mute, admin, staff, push hooks, kyroom, skip manual, clan |
| `KyoraRepo.kt` (state lokal + cloud) | `lib/state/app_state.dart` | Sudah untuk preferensi lokal, tombstone riwayat, profil/media, XP popup, remote config, ban/mute, mode konten, GIF tersimpan, tema chat |
| `Models.kt` | `lib/data/models.dart`, `extra_models.dart`, `clan.dart` | Sudah untuk model inti, komentar, leaderboard, profil publik, inbox/XP, polling chat, afinitas, kyrstal, premium, gift, remote config, admin, kyroom, clan |
| `KyoraIcons.kt` / `ClanIcons.kt` | `lib/ui/kyora_icons.dart` (font) | Sudah untuk ikon inti; ikon clan memakai Material |
| `ThemeStore.kt` / `StyleStore.kt` / `Color.kt` | `lib/ui/theme.dart`, `core/chat_themes.dart` | Sudah (8 tema aksen + 8 tema gelembung chat) |
| `DownloadService.kt` / `DownloadStore.kt` | `lib/data/download_service.dart` | Sudah (MP4 Range resume, HLS segmen, multi-host, pause/resume/hapus) |
| `Push*` / `NotifikasiLokal.kt` | `lib/data/cloud_api.dart` + preferensi | Sebagian: hook backend & preferensi ada; FCM SDK belum |
| `ApkUpdater.kt` | `lib/ui/screens/update_screen.dart` | Sebagian: cek rilis + buka URL; instal otomatis belum |
| `ThemeStore` kosmetik bubble/border | `core/chat_themes.dart`, `avatar_frame*.dart` | Sebagian: tema bubble lokal + bingkai gacha/legendaris; efek latar animasi belum |

## 2. Rencana batch porting

Urutan dipilih supaya fitur harian yang paling sering dipakai pengguna lebih dulu, lalu fitur
sekunder/komunitas, dan terakhir integrasi platform yang berat.

### Batch 1 — Inti harian (selesai)

- Koleksi: hapus bookmark (tekan lama + konfirmasi), hapus riwayat per judul/semua, lanjut tonton
  dari riwayat (buka pemutar episode terakhir), tombstone hapus riwayat agar sync tidak
  mengembalikan entri lama.
- Komentar episode: balasan bertingkat, balas ke komentar/balasan, suka optimis, hapus
  (pemilik/admin), sematan Developer, lipat/buka balasan, urutan Populer/Terbaru, waktu relatif.
- Leaderboard: tab Giveaway, Level, Clan dengan data asli, podium 3 teratas, daftar 4–100,
  pull-to-refresh, loading/empty/error; banner Explore tersambung ke tab yang dipilih.
- Kirim masukan teks ke Developer dari Profil.
- Pengaturan: sakelar gestur ketuk dua kali ±10 detik yang benar-benar mengatur pemutar.
- Tes unit untuk model komentar/leaderboard, API baru, dan hapus riwayat/tombstone.

Kriteria selesai: `dart format`, `flutter analyze --fatal-infos`, dan `flutter test` lolos di CI.

### Batch 2 — Profil lanjutan, pencarian & notifikasi (selesai)

- Edit profil lengkap: unggah/crop avatar (galeri + preset server), background/banner gambar atau GIF
  dengan blur/zoom/geser, dekorasi (bingkai avatar, gaya tag/badge), nama/handle/bio, privasi
  aktivitas publik. Background video MP4 belum didukung (hanya gambar/GIF); ornamen bingkai
  animasi disederhanakan menjadi bingkai gradien.
- XP popup + animasi naik level/tier setelah sesi menonton (≥60 detik), sakelar Judul English,
  Popup XP, Animasi naik level, dan Notifikasi tersimpan per perangkat.
- Pintasan Jelajah Tipe (TV/Movie/OVA/ONA/Special) dan A–Z di Cari, pencarian pengguna,
  profil publik + aktivitas + permintaan teman, dibuka dari Cari/komentar/chat/leaderboard.
- Halaman Notifikasi/Inbox (Semua/Komentar/Teman), tandai dibaca, hapus, balas komentar,
  terima/tolak/batalkan permintaan teman, buka chat; lencana belum dibaca di Beranda.
- Kirim masukan dengan lampiran gambar (pilih, crop, unggah via `POST /media`).
- Riwayat: hapus per episode + mode pilih massal (pilih semua, hapus terpilih) dengan tombstone
  lokal dan retry cloud.
- Tes unit model/API/state baru; `dart format`, `flutter analyze --fatal-infos`, `flutter test` lolos.

### Batch 3 — Pemutar lanjutan & offline (selesai)

- Perbaikan pemutar: parser episode format baru (`servers[]`, header per server/stream,
  `selected_server`), pemilihan server + kualitas angka, hint HLS, pemulihan otomatis sekali
  saat stream error, Fit/Fill tanpa memotong gambar, pilihan server di pengaturan.
- Subtitle track eksternal (VTT/SRT) dengan header per track + overlay, gestur vertikal
  kecerahan (kiri) / volume sistem (kanan), HUD, tombol lewati intro/outro + sampel seek.
- Mini player lintas halaman yang tetap memutar video dan menyimpan progres.
- Komentar disamakan dengan Kotlin: komposer di atas, tab Komentar/Gift, garis balasan
  bertingkat, sorot/jump ke komentar, batas 5/15 komentar per episode, jeda kirim 12 detik,
  refresh berkala, dialog hapus dengan cuplikan, badge/tag penulis.
- Sisa Batch 3 yang sudah dikerjakan: PiP native dasar (`enterPip`), unduhan offline multi-host/HLS + layar Unduhan + pemutar offline, updater APK (cek rilis + buka URL), editor skip manual owner di layar Tonton.

### Batch 4 — Komunitas (selesai)

- Clan: chat clan (balas, foto, stiker/GIF, moderasi), Clan Hall nobar (state room, penonton, heartbeat, chat, host update), gacha emblem/warna, kas clan (donasi, pengeluaran, beli slot, ledger), aktivitas clan.
- Afinitas: preferensi, daftar aktif/masuk/keluar, ajukan/terima/tolak/akhiri, bagian afinitas di profil publik.
- Popup chat mengambang + badge belum dibaca.
- Chat: stiker koleksi server, daftar & pencarian GIF + simpan/hapus GIF, kirim foto, polling owner, reaksi, mention, gift/giveaway, tema gelembung chat.
- Gift personal/giveaway di komentar, chat, dan profil.

### Batch 5 — Ekonomi & hiburan (selesai, tanpa game)

- Premium: status, paket, bukti manual, Midtrans checkout + polling, riwayat, penolakan.
- Kyrstal: saldo, pity, gacha border & warna nama 1x/10x, koleksi, equip, kirim Kyrstal owner.
- Gift/giveaway Premium, bingkai avatar gacha/legendaris, tema bubble chat.
- Reader komik + mode konten (Anime/Donghua/Manga/Manhwa/Manhua).
- Game catur sengaja tidak di-port.

### Batch 6 — Platform & admin (selesai sebagian)

- Remote config, pengumuman global, maintenance, ban, wajib update, cek update APK.
- Panel admin/System: transaksi Premium, kelola paket/hadiah, admin, blokir/bisu, persetujuan developer, filter kata, maintenance, pengumuman, push uji, masukan sistem.
- Kyroom: daftar/buat/gabung room, anggota, mic state, chat, emote, sinyal nobar; suara WebRTC belum.
- Push: hook backend & sakelar preferensi siap; SDK FCM butuh proyek Firebase eksternal (`google-services.json`) yang belum tersedia, fallback ke polling inbox.
- Audit paritas akhir dan tes model/state baru; dokumentasi status final.

## 3. Catatan verifikasi

- CI menjalankan `flutter pub get --enforce-lockfile`, `dart format lib test`,
  `flutter analyze --fatal-infos`, `flutter test --coverage`, lalu build APK debug/release.
- Batch 1 sudah diverifikasi lokal dengan Flutter 3.38.5/Dart 3.10.4 (analyze + test) dan
  diverifikasi ulang lewat GitHub Actions setelah push ke `main`.
- Batch 2 sudah diverifikasi lokal dengan Flutter 3.38.5/Dart 3.10.4 (analyze + test) dan
  diverifikasi ulang lewat GitHub Actions setelah push ke `main`.
- Perbaikan pemutar/komentar + Batch 3 sudah diverifikasi lokal dengan Flutter
  3.38.5/Dart 3.10.4 (analyze + test) dan diverifikasi ulang lewat GitHub Actions setelah push
  ke `main`.
- Batch 4–6 sudah diverifikasi lokal dengan Flutter 3.38.5/Dart 3.10.4 (format, analyze
  `--fatal-infos`, unit/widget test) dan diverifikasi ulang lewat GitHub Actions setelah push
  ke `main`.

## 4. Batasan yang diketahui

- Game (catur) tidak di-port sesuai permintaan.
- Suara Kyroom (WebRTC) belum diimplementasikan; kontrol room, chat, emote, dan sinyal nobar tetap tersambung ke backend.
- Push FCM memerlukan proyek Firebase + `google-services.json`; tanpa itu aplikasi memakai polling/Inbox dan hook `/push/*` sudah siap.
- GIF memakai Giphy; tanpa `KYORA_GIPHY_KEY` memakai kunci beta bawaan yang bisa dibatasi, dan GIF yang disimpan pengguna tetap tersedia.
- HLS terenkripsi (AES-128) belum didukung unduhan offline; HLS biasa dan MP4 didukung.
- Updater membuka URL rilis; instal APK otomatis dalam aplikasi belum ada.
- Efek latar animasi tema chat Kotlin belum ditiru; tema gelembung gradien lokal sudah ada.
- Toko kosmetik clan dan UI notifikasi clan belum dibuat; API-nya sudah tersedia.
- Panel admin sebagian aksi memakai input ID/email manual (belum semua pemilih pengguna khusus).
