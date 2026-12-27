# Sistem UI Glass Kyora v2

Dokumen ini mencatat audit tema, sistem desain terpadu, dan penerapannya pada
Kyora v2 (Flutter). Acuan arah visual: `docs/DESIGN.md` ditambah referensi
glass gelap ungu-navy dari pengguna (latar `#1B1640` ke `#0F0D1F`, bintang
halus, kartu kaca lembut tanpa border, pill aktif gradien ungu, ikon garis
seragam, navbar kaca melayang).

## 1. Inkonsistensi yang ditemukan sebelum perbaikan

- Token latar masih netral gelap `#1C1A24` dan aksen lama `#7052E8`; belum
  memakai gradien ungu-navy dan aksen ungu elektrik seperti referensi.
- Kartu memakai kaca putih 5% dengan radius bercampur (12, 14, 16, 18, 20,
  22, 24, 26, 28, 30) dan beberapa garis tepi acak.
- Popup/dialog/sheet bercampur: ada `KyoraAlertDialog` solid, ada `Dialog`
  langsung dengan `backgroundColor` sendiri, ada `showModalBottomSheet`
  langsung tanpa dasar kaca yang sama.
- Navbar memakai permukaan solid dan ubin aktif radius 16 tanpa efek kaca;
  beberapa ikon Material masih tercampur dengan font `KyoraIcons`.
- Splash belum memakai zoom-through dan halo kaca; kontrol pemutar Watch masih
  memakai kapsul hitam datar dan sheet sendiri; label episode masih memakai
  simbol panah Unicode dan sebagian teks Inggris.
- Layar Jelajah masih memakai ikon Material (`mic`, `shield`), Profil masih
  memakai kartu datar, Jadwal memakai kapsul datar, dan chip genre belum
  berwarna seperti referensi.

## 2. Sistem desain terpadu

### Warna dan permukaan (`lib/ui/theme.dart`)

- Latar: `latarAtas #1B1640`, `latarAtasTengah #17133A`,
  `latarTengah #13102D`, `latarBawah #0F0D1F`.
- Aksen bawaan Kyora: primary `#8A6CFF`, action `#7C5CFF`, ujung terang
  `#A58CFF`; semua turunan tetap mengikuti aksen aktif.
- Kaca: `kartuTipis 0x16FFFFFF`, `glassGradient` sheen kiri-atas ke
  kanan-bawah, `glassSheetGradient` untuk sheet/popup/navbar,
  `sheetSurface 0xE614122A`.
- Border: default tidak ada. `borderKhusus 0x33FFFFFF` hanya dipakai lewat
  parameter `bordered` untuk fokus/outline/tombol terpilih khusus. Garis form
  memakai `garisForm`; divider memakai `hairlineSoft`.
- Bayangan: `bayanganLembut` untuk kartu dan `bayanganPopup` untuk overlay,
  plus `bayanganAksen` untuk CTA/tab aktif.
- Radius: input 16, baris 18, kartu/daftar 24, popup 28, sheet 30, pill 50.
- Gerak: `motionCepat 160 ms`, `motion 240 ms`, `motionLambat 340 ms`,
  kurva utama `easeOutCubic`; semua menghormati `disableAnimations`.
- Latar `KyoraBackdrop`: gradien ungu-navy, dua semburat radial lembut, dan
  42 partikel debu bintang halus (berhenti saat reduced-motion).

### Komponen dasar (`lib/ui/widgets/kyora_komponen.dart`)

- `KyoraGlassPanel`: dasar kaca tanpa border, mendukung `blur` (overlay),
  `strong` (sheet/popup/navbar), `bordered` khusus, gradien, dan bayangan.
- `KyoraGlassCard`: kartu kaca dengan ripple transparan dan press-scale.
- `KyoraGlassIconButton`: tombol ikon kaca bulat/kotak membulat seragam.
- `KyoraGlassPill`: chip/pil kaca, aktif bergradien aksen.
- `KyoraAlertDialog` + `showKyoraDialog`: dialog kaca blur, radius 28,
  tanpa border, tombol pil gradien.
- `showKyoraSheet`: bottom sheet kaca blur, radius atas 30, drag handle
  seragam; `KyoraSheetHeader` dan `KyoraTombolTutup` dipakai bersama.
- Ikon: `KyoraIcons` untuk navbar, aksi utama, pemutar, clan, chat, dan
  status; ikon Material tersisa hanya untuk kasus khusus yang belum punya
  padanan glyph di font Kyora.

## 3. Penerapan per layar

- **Navbar**: dok kaca blur radius 28 tanpa border, ikon `KyoraIcons` satu
  ukuran, tab aktif kotak membulat radius 18 gradien ungu dengan pendar,
  label aksesibilitas Indonesia (Beranda, Jelajah, Jadwal, Koleksi, Profil).
- **Splash**: logo dalam orb kaca dengan halo radial, animasi garis → isi →
  menyatu → kilau, zoom-through saat keluar, nama terbuka dari tengah,
  indikator muat bergradien pada jalur kaca; reduced-motion tetap utuh.
- **Watch**: badge episode memakai pil gradien, kartu sinopsis dan daftar
  episode memakai panel kaca, kontrol pemutar memudar halus dengan pil kaca,
  tombol putar/seek/bottom bar seragam, sheet Server/Resolusi/Subtitle,
  Kecepatan, dan Daftar Episode memakai `showKyoraSheet` + komponen kaca;
  label Indonesia (`Episode`, `Daftar episode`, `Penuh/Pas`, `Mengunduh`).
- **Beranda**: kolom cari kaca, tombol header kaca, chip genre bergradien
  warna-warni, scrim hero memakai warna latar bawah, banner Premium dan
  kartu memakai token kaca baru.
- **Jelajah**: ikon menu memakai `KyoraIcons`, warna Gacha mengikuti aksen
  baru; kartu banner dan menu tetap memakai gradien warna referensi.
- **Jadwal**: kapsul hari kaca tanpa border, judul dan label hari memakai
  bahasa Indonesia (`Jadwal rilis`, `Hari ini`), panel status ikon gradien.
- **Koleksi/Profil**: kartu identitas kaca bergradien, grup menu memakai
  `KyoraGlassPanel`, tombol kaca bulat, ikon menu gradien.
- **Cari/Jelajah genre**: kolom cari kaca, chip filter kaca, header tombol
  kaca, chip genre berwarna.
- **Pengaturan**: kartu bagian kaca bergradien, ikon gradien, judul
  `Pengaturan`, konstanta permukaan disamakan dengan token kaca.
- **Premium**: kartu memakai gradien kaca dan bayangan lembut.
- **Detail**: pil metadata kaca.
- **Chat/popup**: gelembung, tab tepi, dan jendela popup chat memakai
  gradien kaca tanpa border; sheet mode/unduh memakai komponen kaca.
- **Dialog/sheet lain**: background `sheetSurface` kini kaca transparan,
  radius dan drag handle mengikuti tema; dialog khusus memakai permukaan
  kaca yang sama.

## 4. Catatan sisa

- Sebagian teks lama dari Kotlin masih berbahasa Inggris (mis. beberapa aksi
  Koleksi dan status muat) dan dapat dilokalkan bertahap tanpa mengubah alur.
- Beberapa ikon kosmetik khusus (mahkota, petir, permata, dll.) kini memakai
  padanan terdekat `KyoraIcons`; bila font ikon diperluas, pemetaan dapat
  dipertajam.
- Verifikasi visual tetap dilakukan lewat build APK di GitHub Actions; tidak
  ada build lokal di sandbox.
