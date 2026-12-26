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
| Ban / maintenance / wajib update | `BanScreen.kt`, `MaintenanceScreen.kt`, `UpdateScreen.kt` | Belum | Batch 6 |
| Updater APK dari GitHub Release | `ApkUpdater.kt`, `UpdateScreen.kt` | Belum | Batch 3 sisa |
| Remote config & pengumuman global | `RemoteConfig.kt`, `BroadcastDialog.kt` | Belum | Batch 6 |

### 1.2 Beranda, katalog & pencarian

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Beranda: hero populer, genre, update terbaru, selesai, rekomendasi, lanjut tonton | `HomeScreen.kt` | Sudah | `home_screen.dart` |
| Mode konten (Anime/Donghua/Komik) | `ModeKonten.kt` | Belum | Batch 5 (Reader komik) |
| Daftar katalog (genre / ongoing / completed / popular) + paging | `ListScreen.kt`, `BrowseScreen.kt` | Sudah | `CatalogScreen` di `search_screen.dart` |
| Jelajah genre / tipe / A–Z | `BrowseScreens.kt` | Sudah | Batch 2: `browse_screen.dart` (Tipe & A–Z), genre dari Beranda/Cari |
| Pencarian judul + debounce + riwayat + paging | `SearchScreen.kt` | Sudah | `search_screen.dart` |
| Jadwal rilis mingguan per hari | `ScheduleScreen.kt` | Sudah | `schedule_screen.dart`, data `/schedule` |
| Filter konten eksplisit | `KyoraRepo.kt` | Sudah | `AnimeDetail.isExplicit`, `CatalogApi.filter` |
| Judul English (opsional) | `JudulEnglish.kt` | Sudah | Batch 2: `title_pref.dart` + sakelar di Pengaturan |

### 1.3 Detail, pemutar & koleksi

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Detail anime: hero, sinopsis, genre, info, episode, terkait/rekomendasi, bookmark | `DetailScreen.kt` | Sudah | `detail_screen.dart` |
| Tonton: native player, kualitas, kecepatan, ±10 dtk, seek, fullscreen, Fit/Fill, next/prev, autoplay, resume, pilih server, subtitle, skip intro/outro, gestur kecerahan/volume, mini player | `WatchScreen.kt`, `KyoraVideoPlayer.kt`, `PlayerHub.kt` | Sudah | Batch 3: parser `servers[]`/`streams[]` baru, `MiniPlayerSession` + `MiniPlayerBar`, subtitle VTT/SRT, skip-learning; PiP belum |
| Komentar episode: pohon balasan, suka, hapus, sematan, Populer/Terbaru, batas/jeda kirim, tab Gift | `CommentsSection.kt` | Sudah | Batch 1 + Batch 3: komposer di atas, garis balasan, sorot, batas 5/15, jeda 12 dtk, refresh berkala |
| Gestur pemutar: ketuk dua kali ±10 dtk (sakelar) | `SettingsScreen.kt`, `WatchScreen.kt` | Sudah | Batch 1: sakelar di Pengaturan |
| Geser vertikal kecerahan/volume | `WatchScreen.kt` | Sudah | Batch 3: MethodChannel native `kyora/system` (kecerahan + volume sistem) |
| Subtitle track terpisah & skip-learning | `WatchScreen.kt`, `KyoraVideoPlayer.kt` | Sudah | Batch 3: overlay VTT/SRT + header track, tombol Lewati Intro/Outro, sampel seek `/skip/sample` |
| Mini player lintas halaman (`PlayerHub`) | `PlayerHub.kt`, `MiniPlayer.kt` | Sudah | Batch 3: mini player melayang di atas navbar; PiP native belum |
| Koleksi: bookmark + riwayat, lanjut tonton, hapus bookmark/riwayat | `LibraryScreens.kt` | Sudah | Batch 1: hapus per judul/semua + resume |
| Mode pilih massal & hapus per episode di riwayat | `LibraryScreens.kt` | Sudah | Batch 2: pilih massal, hapus per episode + tombstone |
| Unduhan offline (multi-host, HLS, resume, layar Unduhan) | `DownloadService.kt`, `KyoraDownloads.kt`, `DownloadsScreen.kt`, `HlsUnduh.kt` | Belum | Batch 3 sisa |
| Riwayat tontonan & progres sinkron cloud | `KyoraRepo.kt`, `WatchHistoryStore.kt` | Sudah | tombstone hapus ikut batch 1 |

### 1.4 Profil, pengaturan & sosial

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Profil: identitas, level/XP, statistik, tema aksen, kualitas, autoplay, reduced motion, cache, sync, privasi, tentang, keluar | `ProfileScreen.kt` | Sudah | `profile_screen.dart` |
| Edit profil: nama, username/handle, bio | `ProfileSettingsScreen.kt` | Sudah | dialog di profil |
| Edit profil: foto/avatar crop, background, banner, dekorasi, badge/frame | `ProfileSettingsScreen.kt`, `AvatarCropScreen.kt`, `BackgroundCropScreen.kt`, `BackgroundAdjustScreen.kt` | Sudah | Batch 2: `profile_settings_screen.dart`, `image_crop_screen.dart`, `profile_backdrop.dart`, `avatar_frame.dart`; background video MP4 belum |
| Privasi aktivitas publik | `SettingsScreen.kt`, `Social.kt` | Sudah | Batch 2: sakelar di Edit Profil (`/profile/activity-visibility`) |
| Kirim masukan teks ke Developer | `FeedbackScreen.kt` | Sudah | Batch 1: `feedback_screen.dart` |
| Kirim masukan dengan lampiran gambar | `FeedbackScreen.kt`, `ImageUpload.kt` | Sudah | Batch 2: pilih/crop/unggah 1 gambar via `POST /media` |
| Kebijakan privasi | `PrivacyPolicyScreen.kt` | Sudah | bottom sheet di profil |
| Pengaturan: notifikasi, XP popup, animasi level | `SettingsScreen.kt` | Sudah | Batch 2: sakelar tersimpan; popup XP/tier tampil setelah menonton; push FCM Batch 6 |
| Profil pengguna lain (publik) + aktivitas | `UserProfileScreen.kt`, `AktivitasProfil.kt` | Sudah | Batch 2: `public_profile_screen.dart`; dibuka dari Cari, komentar, chat, leaderboard |
| Leaderboard Level / Giveaway / Clan | `LeaderboardScreen.kt`, `ExploreScreen.kt` | Sudah | Batch 1: `leaderboard_screen.dart` |
| Afinitas (peta hubungan) | `AfinitasScreen.kt`, `AfinitasBanner.kt` | Belum | Batch 4 |
| Chat Manager: cari orang, teman, permintaan, room global, thread pribadi | `ChatManagerScreen.kt` | Sudah | `chat_manager_screen.dart` |
| Chat pribadi & Chat Global: kirim, balas, edit, hapus, purge, slow mode, belum dibaca | `ChatScreen.kt`, `GlobalChatScreen.kt` | Sudah | `global_chat_screen.dart` |
| Chat: stiker, foto, polling, reaksi, mention, gift | `GlobalChatScreen.kt`, `Stiker.kt`, `Fotolampiran.kt`, `Gift.kt` | Sebagian | teks + balasan + edit/hapus sudah; media/polling/gift Batch 4 |
| Popup chat mengambang + badge belum dibaca | `FloatingChatPopup.kt`, `NotificationSheet.kt` | Belum | Batch 4 |
| Notifikasi / Inbox / permintaan teman push | `Inbox.kt`, `NotificationSheet.kt`, `PushRouter.kt` | Sudah | Batch 2: `notifications_screen.dart` + lencana di Beranda; push FCM Batch 6 |
| Push FCM + balas dari notifikasi | `KyoraMessagingService.kt`, `ChatReplyReceiver.kt`, `PushNotifier.kt` | Belum | Batch 6 |

### 1.5 Komunitas, ekonomi & hiburan

| Fitur (Kotlin) | Sumber Kotlin | Status Flutter | Catatan / batch |
|---|---|---|---|
| Clan: beranda, chat, anggota, level, peringkat, donasi, gacha, hall, kelola | `Clan*.kt`, `Clan.kt`, `ClanIcons.kt` | Belum | Batch 4 (peringkat clan sudah tampil di Leaderboard) |
| Premium: paket, QRIS, bukti, perpanjangan | `Premium.kt`, `PremiumManual.kt`, `PremiumGift.kt` | Belum | Batch 5 |
| Kyrstal, toko, gacha border/warna nama, equip | `Kyrstal.kt`, `KyrstalScreen.kt`, `GachaUi.kt`, `KoleksiBorder.kt`, `Kyrstal.kt` | Belum | Batch 5 |
| Gift & giveaway Premium | `Gift.kt`, `PremiumGift.kt`, `Giveaway` | Belum | Batch 5 |
| Panel transaksi owner & panel admin/system | `SystemScreen.kt`, `ChatManagerScreen.kt` (System), `OwnerPanel` | Belum | Batch 6 |
| Game catur (papan 2D, tema, suara) | `GameScreen.kt`, `PapanCaturScreen.kt`, `PapanCatur2D.kt` | Belum | Batch 5 |
| Kyroom voice room + nobar/watch party | `KyroomScreen.kt`, `KyroomNobar.kt`, `KyroomInteraksi.kt`, `Kyroom*.kt` | Belum | Batch 6 |
| Reader komik | `ReaderScreen.kt` | Belum | Batch 5 |
| Filter kata & moderasi chat | `FilterKataPanel.kt`, `ChatCommon.kt` | Belum | Batch 6 |
| Tema gacha/bubble kosmetik | `BubbleTheme.kt`, `BorderGacha.kt`, `SeniMythic.kt`, `SeniLegendaris.kt` | Belum | Batch 5 |

### 1.6 Lapisan data & infrastruktur

| Modul Kotlin | Padanan Flutter | Status |
|---|---|---|
| `VelyApi.kt` (katalog, cache, filter) | `lib/data/catalog_api.dart` | Sudah untuk katalog inti |
| `KyoraCloud.kt` / `Social.kt` (REST backend) | `lib/data/cloud_api.dart` | Sudah untuk auth, profil, media, aktivitas publik, inbox, XP, bookmark, riwayat, komentar, chat, friend, leaderboard, feedback |
| `KyoraRepo.kt` (state lokal + cloud) | `lib/state/app_state.dart` | Sebagian; preferensi lokal, tombstone riwayat, profil/media, XP popup sudah; unduhan/clan/gacha belum |
| `Models.kt` | `lib/data/models.dart` | Sudah untuk model inti + komentar + leaderboard + profil publik/aktivitas/inbox/XP |
| `KyoraIcons.kt` / `ClanIcons.kt` | `lib/ui/kyora_icons.dart` (font) | Sudah untuk ikon inti; ikon clan/kosmetik Batch 4/5 |
| `ThemeStore.kt` / `StyleStore.kt` / `Color.kt` | `lib/ui/theme.dart` | Sudah (8 tema aksen) |
| `DownloadService.kt` / `DownloadStore.kt` | belum ada | Batch 3 |
| `Push*` / `NotifikasiLokal.kt` | belum ada | Batch 6 |
| `ApkUpdater.kt` | belum ada | Batch 3 |
| `ThemeStore` kosmetik bubble/border | belum ada | Batch 5 |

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

### Batch 3 — Pemutar lanjutan & offline (sebagian selesai)

- Perbaikan pemutar: parser episode format baru (`servers[]`, header per server/stream,
  `selected_server`), pemilihan server + kualitas angka, hint HLS, pemulihan otomatis sekali
  saat stream error, Fit/Fill tanpa memotong gambar, pilihan server di pengaturan.
- Subtitle track eksternal (VTT/SRT) dengan header per track + overlay, gestur vertikal
  kecerahan (kiri) / volume sistem (kanan), HUD, tombol lewati intro/outro + sampel seek.
- Mini player lintas halaman yang tetap memutar video dan menyimpan progres.
- Komentar disamakan dengan Kotlin: komposer di atas, tab Komentar/Gift, garis balasan
  bertingkat, sorot/jump ke komentar, batas 5/15 komentar per episode, jeda kirim 12 detik,
  refresh berkala, dialog hapus dengan cuplikan, badge/tag penulis.
- **Sisa Batch 3:** PiP native, unduhan offline multi-host/HLS + layar Unduhan, updater APK.

### Batch 4 — Komunitas

- Clan lengkap (beranda, chat, anggota, level, peringkat, donasi, gacha, hall, kelola).
- Afinitas, popup chat mengambang + badge, stiker/foto/polling/reaksi/mention di chat.
- Ikon clan dan komponen komunitas.

### Batch 5 — Ekonomi & hiburan

- Premium (paket, QRIS/Midtrans, bukti, riwayat), Kyrstal, toko gacha border/warna nama.
- Gift/giveaway Premium, kosmetik bubble/border Mythic/Legendary.
- Reader komik + mode konten, Game catur, panel transaksi owner.

### Batch 6 — Platform & admin

- Push FCM + balasan dari notifikasi, notifikasi lokal.
- Kyroom voice/nobar + watch party sesuai DESIGN.md §9.
- Panel admin/System, filter kata, remote config, maintenance/ban/wajib update.
- Audit paritas akhir, tes widget layar baru, dokumentasi status final.

## 3. Catatan verifikasi

- CI menjalankan `flutter pub get --enforce-lockfile`, `dart format lib test`,
  `flutter analyze --fatal-infos`, `flutter test --coverage`, lalu build APK debug/release.
- Batch 1 sudah diverifikasi lokal dengan Flutter 3.38.5/Dart 3.10.4 (analyze + test) dan
  diverifikasi ulang lewat GitHub Actions setelah push ke `main`.
- Batch 2 sudah diverifikasi lokal dengan Flutter 3.38.5/Dart 3.10.4 (analyze + test) dan
  diverifikasi ulang lewat GitHub Actions setelah push ke `main`.
- Perbaikan pemutar/komentar + Batch 3 sebagian sudah diverifikasi lokal dengan Flutter
  3.38.5/Dart 3.10.4 (analyze + test) dan diverifikasi ulang lewat GitHub Actions setelah push
  ke `main`.
