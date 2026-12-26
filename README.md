# Kyora v2 · Flutter

Aplikasi Android Kyora yang ditulis ulang dengan Flutter. **Provider, database, Google OAuth, dan backend tetap sama dengan [Kyora Kotlin](https://github.com/Gxyenn/Kyora).** Tidak ada cluster, schema, proxy atau deployment backend baru.

## Tahap 1

- **Login** — Google account picker, persetujuan ketentuan, sesi Kyora, secure token storage, pemulihan sesi dan satu percobaan refresh pada 401.
- **Home** — hero populer, update terbaru, populer/rekomendasi, lanjut tonton, pull-to-refresh, error per section, cache TTL/offline.
- **Search** — debounce, invalidasi respons lama, genre, pagination, query tetap utuh saat kembali dari detail.
- **Anime Detail** — poster, metadata, sinopsis, genre, bookmark cloud, episode terurut/deduplikasi, penanda riwayat, terkait/rekomendasi dengan filter konten.
- **Watch** — pemutar native `video_player` (bukan WebView), signed URL segar, stream headers, fallback kualitas saat inisialisasi, pilihan kualitas dan kecepatan, ±10 detik, seek, fullscreen, episode sebelumnya/berikutnya, autoplay, resume/progres lokal + backend, pause saat aplikasi ke latar belakang.
- **Profile** — profil akun yang sama, nama panggilan, role dari server, public ID, statistik dari koleksi asli, bookmark/riwayat, kualitas default, autoplay, reduced motion, sync, cache dan logout.

Tema mengikuti `DESIGN.md` Kyora: gradien latar `#1C1A24 → #16151D → #111017`, permukaan `#141319`, kartu kaca 5% putih, tanpa border default, Plus Jakarta Sans, ukuran adaptif KOMPAK/STANDAR/LEBAR/TABLET, serta **8 tema aksen dinamis** (`ThemeController`, dipilih di Profil → Gaya aplikasi) yang mengubah seluruh tampilan. Navbar berupa pil melayang tanpa garis tepi, dengan permukaan gelap 95% opak. Tab aktif melebar dengan gradien aksen, ikon isi putih, dan label; tab lain hanya menampilkan ikon garis. Premium, Afinitas, dan Unduhan diakses dari Explore, bukan dari menu Profil. Status paritas fitur dan rencana batch ada di [docs/PORTING.md](docs/PORTING.md).

> Tahap ini sudah mencakup chat (stiker, GIF + simpan GIF, foto, polling, reaksi, mention, gift/giveaway, tema gelembung), komentar bertingkat lengkap, leaderboard, jadwal, koleksi, kirim masukan berlampiran, edit profil lengkap (avatar/banner/GIF/video MP4/bingkai/tag), judul English, XP popup, Jelajah Tipe/A–Z, profil publik, Afinitas, Notifikasi/Inbox, hapus riwayat per episode/massal, pemutar dengan pilih server/kualitas, subtitle eksternal, gestur kecerahan/volume, lewati intro/outro, mini player, PiP native dasar, unduhan offline multi-host/HLS, updater APK (buka URL), Clan (chat, Hall nobar, gacha, kas), Premium, Kyrstal/gacha border & warna nama, Reader komik + mode konten, Kyroom (kontrol room/chat/nobar; suara WebRTC belum), remote config, maintenance/ban/wajib update, dan Panel Admin/System. Fitur game (catur) sengaja tidak di-port. Push FCM membutuhkan proyek Firebase eksternal; hook backend dan fallback polling sudah tersedia. Riwayat/cloud tersambung ke akun lama; data preferensi/unduhan lokal Kotlin belum dimigrasikan. Lihat docs/PORTING.md untuk status dan batasan lengkap.

## Menjalankan

Gunakan **Flutter 3.38.5 / Dart 3.10.4**, JDK 17, Android SDK yang sesuai Flutter; min Android 26.

```bash
flutter pub get --enforce-lockfile
# Kedua repo disimpan berdampingan; baca nilai client yang sama tanpa mencetaknya.
python3 tools/import_legacy_config.py ../Kyora
flutter run --dart-define-from-file=config.local.json
```

Tanpa repo sumber, buat `config.local.json` lokal (di-ignore) dengan `KYORA_API_TOKEN` dan `KYORA_CATALOG_KEY` yang sama dari konfigurasi Kyora. Shared keys aplikasi ini memang ikut masuk APK, sama seperti sumber; bukan pengganti autentikasi akun. Jangan pernah memakai service-role database atau Google client secret di aplikasi. GitHub PAT tidak dibutuhkan aplikasi dan tidak disimpan.

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test --concurrency=1 --coverage
python3 tools/smoke_backend.py --episode   # read-only; butuh config.local.json
flutter build apk --debug --dart-define-from-file=config.local.json
```

**Google login/upgrade memerlukan signing asli**, bukan debug key baru. Lihat [panduan signing](docs/SIGNING.md). Release hanya dibangun bila keystore asli dan password tersedia; tidak ada fallback release ke debug signing.

## GitHub Actions & APK

Workflow [`.github/workflows/flutter.yml`](.github/workflows/flutter.yml):

1. Push / PR / manual → format, analyzer, unit dan widget tests.
2. Push `main` / manual (setelah checks sukses) → satu run membangun **APK debug per ABI** (`arm64-v8a`, `armeabi-v7a`, `x86_64`) dan **APK release** bila signing lengkap (keystore asli, SHA-1 diverifikasi).
3. Bila `KEYSTORE_PASSWORD` (atau secret signing lain) belum diisi, debug tetap dibangun dengan sertifikat sementara dan release dilewati dengan keterangan di Actions summary.
4. Manual `signed_release=true` → gagal bila secret signing belum lengkap (tidak ada fallback debug).
5. Artifact APK (7 hari, debug + release bila ada), checksums, dan [prerelease `flutter-latest`](https://github.com/Gxyenn/Kyora-v2/releases/tag/flutter-latest), sehingga unduhan tidak bergantung kuota artifact storage.

PR tidak menerima backend/signing secrets atau mempublikasikan APK. Workflow hanya memerlukan `contents: read`; job publikasi APK mendapat `contents: write`. Tidak ada cleanup yang menghapus riwayat workflow lama.

## Backend

Folder `backend/`, `sql/`, `vps/`, dan `start.sh` disalin persis dari repo [Kyora Kotlin](https://github.com/Gxyenn/Kyora) (commit `fd3cc955`) sehingga deployment backend tetap sama. Tidak ada perubahan skema, proxy, atau konfigurasi server baru.

## Struktur

```
lib/
  core/config.dart         identifier layanan, build defines, error ramah
  data/                    parser defensif, VelyDocs API/cache/filter, Kyora REST
  state/app_state.dart     auth, secure session, profil, koleksi, progress per akun
  ui/theme.dart            tokens dan komponen tema
  ui/widgets/              widget bersama, loading/empty/error, rail/grid
  ui/screens/              enam layar tahap 1
android/                   package dan signing compatible dengan Kyora
.agents/skills/            UI/UX Pro Max, UI/UX Design, Anti-Slop UI, Code Review
```

## Audit, desain dan verifikasi

- [Audit fitur/struktur/API/auth/alur data](docs/MIGRATION_AUDIT.md), baseline sumber dipin ke commit.
- [Design brief, flow, wireframe, tokens](docs/DESIGN.md).
- [Skill sources, licenses, revisions](docs/SKILLS.md).
- [Verification ledger dan batas pengujian](docs/VERIFICATION.md).

Target pengiriman utama adalah **APK Android**. Folder web merupakan scaffold pengembangan; Google OAuth browser origins dan batas CORS penyedia tidak dikonfigurasi sebagai produk web. Tidak ada bypass login/demo mode dalam aplikasi produksi.
