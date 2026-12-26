# Audit Paritas Kyora Kotlin → Kyora v2 (Flutter)

Tanggal audit: 26 Desember 2026 (sesi lanjutan).
Sumber kebenaran: `Gxyenn/Kyora` Kotlin (`fd3cc955`, v2.95.0) dan `docs/DESIGN.md`.
Target: `Gxyenn/Kyora-v2` Flutter `main`, mulai dari commit pengguna terbaru `3561b21`.

Keterangan status:

- **Sesuai** — fitur ada dan alur/UI/data sudah setara secara fungsional.
- **Sebagian** — fitur ada tetapi ada bagian Kotlin yang belum atau berbeda.
- **Belum** — belum ada di Flutter.
- **Dikecualikan** — fitur game sesuai permintaan.

Perubahan pengguna setelah commit `46f96a9` sampai `3561b21` (20 commit, termasuk Duel Catur 2D,
Kyroom Emote Lempar, BroadcastDialog, OfflineBanner/Popup, perbaikan build WatchScreen) dipertahankan
dan tidak ditimpa.

## 1. Ringkasan per domain

| Domain | Status | Temuan utama |
|---|---|---|
| Auth, onboarding, sesi | Sesuai | Google login, pemulihan sesi, refresh 401 sekali, logout, gerbang ban/maintenance/update |
| Beranda | Sesuai (diperbaiki) | Urutan Cari → ChatTicker → hero → Premium; banner Premium baru memakai `isPremium`/`premium_until` |
| Jelajah (Explore) | Sesuai (diperbaiki) | Banner dinamis Giveaway/Level/Clan + auto-putar; menu 5 item persis Kotlin; genre/Clan/Gacha/Game/Kyroom |
| Jadwal | Sesuai (diperbaiki) | Geser kiri/kanan PageView, otomatis ke hari ini, label "Hari ini" dan badge jumlah judul |
| Koleksi | Sesuai | Bookmark, riwayat, lanjut tonton, hapus massal, hapus per episode |
| Cari | Sesuai | Debounce, riwayat, paging, saran, genre |
| Jelajah genre | Sesuai (baru) | `GenreBrowseScreen` dengan bar chip genre, paging, loading/empty/error |
| Detail | Sesuai | Hero, sinopsis, genre, episode, terkait, bookmark, eksplisit |
| Tonton / pemutar | Sesuai | Player native, server/stream baru, subtitle, skip, gestur, mini player, PiP dasar |
| Reader komik | Sesuai | Vertikal, bab sebelumnya/berikutnya, progres |
| Komentar | Sesuai | Pohon balasan, suka, hapus, sematan, Populer/Terbaru, batas/jeda, gift |
| Chat global/DM | Sesuai | Kirim, balas, edit, hapus, purge, slow mode, stiker, foto, polling, reaksi, mention, gift |
| Chat Manager | Sesuai (diperbaiki) | System, developer pinned, pencarian → profil + tambah/terima/tolak teman, bingkai, verified, gear pengaturan popup |
| Popup chat mengambang | Sesuai (diperbaiki) | Hanya untuk Premium/admin/developer; bisa diseret, badge unread, sembunyi ke tepi, buka Global/DM di dalam popup |
| Afinitas & teman | Sesuai | Preferensi, ajukan/terima/tolak/akhiri; notifikasi afinitas masuk di tab Afinitas |
| Clan | Sebagian | Beranda/chat/hall/gacha/kas/kelola/blacklist cari+blokir/peringkat; identitas edit + review, toko kosmetik, notifikasi clan, musim belum lengkap |
| Leaderboard | Sesuai (diperbaiki) | Tab Clan memakai `PapanClan` nyata (podium, daftar, bilah "Clan kamu") |
| Banner/hero | Sesuai (diperbaiki) | Hero Beranda, banner Premium, banner Explore dinamis |
| Notifikasi/inbox | Sesuai (diperbaiki) | Tab Semua/Afinitas/Balasan/Sistem, permintaan afinitas masuk, bingkai avatar, aksi terima/tolak |
| Profil & kosmetik | Sebagian | Header pil mode/pengaturan, edit profil, banner/GIF, bingkai, lencana, warna nama, frame mythic/legendaris; beberapa gaya tag/badge lanjutan & foto profil GIF khusus Premium belum setara penuh |
| Pengaturan | Sesuai (diperbaiki) | Kartu Kyora Premium + status, dialog tier/level, notifikasi global chat |
| Premium | Sesuai (diperbaiki) | Mode manual QRIS dirender QR, upload bukti, Midtrans QR + polling, riwayat, penolakan |
| Kyrstal/gacha | Sesuai | Saldo/pity, tarik 1x/10x, border, warna nama, equip, kirim Kyrstal owner |
| Gift/giveaway | Sesuai | Gift card, klaim/hapus, giveaway di leaderboard/chat |
| Unduhan offline | Sebagian | MP4 Range resume, HLS segmen, multi-host, layar Unduhan; HLS terenkripsi belum |
| Kyroom | Sebagian | Room/chat/emote/nobar signal; transport suara WebRTC belum |
| Panel transaksi owner | Sebagian (diperbaiki) | Monitoring pelanggan/transaksi, cari/filter, setujui/tolak, sinkron Midtrans, cabut/kurangi, hapus riwayat, kelola paket/bonus/diskon/tambah/hapus, hadiah level, mode pembayaran + payload QRIS; pemindaian QR dari foto belum, review manual belum dipisah |
| Panel admin/system | Sebagian | Admin, blokir/bisu, persetujuan developer, filter kata, maintenance, pengumuman, cek update, push uji, masukan; beberapa aksi massal/alat lanjutan belum |
| Updater | Sebagian | Cek rilis `/update/check` + buka URL; unduh/instal APK otomatis dalam aplikasi belum |
| Remote config | Sesuai | Maintenance, pengumuman, filter chat, batas fitur |
| Maintenance/ban | Sesuai | Gerbang di `main.dart`, layar khusus |
| Filter kata | Sesuai | Panel admin + filter chat global/clan |
| FCM | Sebagian | Hook backend `/push/*`, preferensi, fallback polling inbox; SDK Firebase & `google-services.json` belum dibundel |
| Game catur | Dikecualikan | Sudah di-port pengguna (`catur_screen.dart`), dipertahankan |

## 2. Ketidaksesuaian yang diperbaiki

### Tahap 1 — `454bf35`

- **Explore**: banner sebelumnya statis tanpa data dan menu berisi item/label yang salah. Sekarang
  banner mengambil data nyata Giveaway/Level/Clan, berputar tiap 5 detik, tab banner membuka
  leaderboard; menu disamakan persis 5 item Kotlin: Afinitas, Clan, Gacha (Summon border), Game,
  Kyroom; menu Premium/Unduhan palsu dihapus; Gacha membuka `KyrstalScreen`.
- **Beranda**: urutan disamakan (Cari → ChatTicker → hero → banner Premium); banner Premium baru
  menampilkan status aktif, sisa masa aktif dari `premium_until`, dan keuntungan; menuju `PremiumScreen`.
- **Leaderboard & Clan Peringkat**: tab Clan dan layar peringkat clan memakai widget `PapanClan`
  nyata (podium 3 besar, daftar, bilah "Clan kamu"), bukan daftar lama.
- **Jelajah genre**: ditambahkan `GenreBrowseScreen` dengan bar chip genre dan paging;
  navigasi genre dari Beranda/Cari memakai layar ini.

### Tahap 2 — `178461b`

- **Popup chat**: sebelumnya selalu tampil untuk semua pengguna. Sekarang khusus Premium/admin/
  developer, nonaktif bawaan, bisa diseret, badge unread, tekan lama untuk sembunyi ke tepi,
  dan membuka Global/DM di dalam dialog popup.
- **Chat Manager**: ditambahkan entri System, kontak developer tersemat, gear pengaturan dengan
  sakelar "Popup chat" (terkunci untuk non-Premium dan mengarah ke Premium), pencarian membuka
  profil publik dengan aksi Terima/Tolak/Batal/Tambah, bingkai avatar + centang verified.
- **Notifikasi**: tab Afinitas baru, permintaan afinitas masuk dengan Terima/Tolak, bingkai avatar
  pengirim.
- **Profil**: header memakai pil "Profil" dan tombol kaca mode/pengaturan; baris menu duplikat
  dihapus.
- **Pengaturan**: kartu Kyora Premium + status dan aksi lihat tier/progres level.
- **Premium**: alur QRIS manual tidak lagi diabaikan; QR dirender dengan `qr_flutter` baik untuk
  QRIS manual maupun order Midtrans, dengan fallback URL QR.
- **Pengaturan chat**: perbaikan konteks navigasi setelah dialog ditutup.

### Tahap 3 — panel transaksi, jadwal, blacklist clan

- **Jadwal**: hari bisa digeser kiri/kanan (PageView), otomatis membuka hari ini, label
  "Hari ini" pada strip dan judul, badge jumlah judul.
- **Clan Kelola**: blacklist kini bisa dicari (nama/username) dan pengguna bisa ditambahkan ke
  blacklist dari hasil pencarian, selain mencabut yang sudah ada.
- **Panel Transaksi**:
  - Model `PremiumHistory` diperluas (pengguna, bukti, catatan, paket, durasi, sumber, order,
    status Midtrans, catatan pencabutan) dan model `PremiumSubscriber` ditambahkan.
  - Cloud API: `premiumSubscribers`, `premiumMidtransSync`, `premiumRevoke` dengan `days`/`order_id`,
    `premiumHapusRiwayat`, `premiumMode`, `premiumSimpanQris`.
  - UI: sub-tab Pelanggan/Transaksi, statistik total/aktif/kedaluwarsa, pencarian, filter status,
    pilih & hapus riwayat, setujui/tolak, lihat bukti, sinkron Midtrans, cabut/kurangi Premium,
    kelola paket per paket (harga normal, diskon, batas waktu, bonus), tambah/hapus paket tambahan,
    hadiah level, ganti mode Midtrans/DANA, atur payload QRIS.

## 3. Sisa ketidaksesuaian / fitur belum lengkap

Di luar game, yang masih belum setara penuh:

1. **Clan**: ubah identitas (nama/tag) dengan cek ketersediaan + biaya/cooldown + riwayat review,
   toko kosmetik clan (beli/equip item di luar gacha), UI notifikasi clan, dan tampilan musim.
   Blacklist sudah bisa cari/tambah/hapus; permintaan kick dan role sudah ada.
2. **Panel Transaksi**: pemindaian QRIS dari foto galeri (Flutter memakai tempel payload QRIS),
   tab Review manual terpisah, dan sinkronisasi/otomatis refresh berkala 15 detik belum ditiru
   penuh (manual muat ulang).
3. **Profil & kosmetik**: beberapa gaya badge/tag lanjutan dan aturan foto profil GIF khusus
   Premium belum setara penuh; efek latar animasi Kotlin belum ditiru.
4. **Kyroom**: transport suara WebRTC belum ada; sinyal room/chat/emote/nobar sudah ada.
5. **Unduhan offline**: HLS terenkripsi belum didukung.
6. **FCM**: SDK Firebase dan `google-services.json` belum dibundel; hook backend + polling ada.
7. **Updater**: belum mengunduh dan memasang APK di dalam aplikasi.
8. **Panel admin/system**: beberapa aksi massal/alat lanjutan Kotlin belum lengkap.
9. **Catatan kecil**: `docs/PORTING.md` lama masih menyebut beberapa fitur "Sudah" padahal
   sebelumnya masih sebagian; dokumen ini yang menjadi acuan status terbaru.

## 4. Verifikasi

- `flutter analyze --fatal-infos`: tidak ada isu.
- `flutter test`: seluruh test lulus (70 test setelah penambahan test tahap 2 dan 3).
- Verifikasi build APK hanya melalui GitHub Actions `.github/workflows/flutter.yml`.
