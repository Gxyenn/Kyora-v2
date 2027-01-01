# Kyora v2 — Midnight Cinema

## Brief dan asumsi
Pengguna Android berbahasa Indonesia, terutama ponsel, mencari anime lalu melanjutkan tontonan dengan sedikit langkah. Target desain: pencarian jelas, satu aksi tonton utama, progres mudah dikenali. Ini asumsi desain, bukan hasil riset pengguna. Identitas dipertahankan dari sumber: hitam/violet, Plus Jakarta Sans, mascot dan logo Kyora. Tidak ada backend/provider baru.

## Flow dan wireframe
Login Google (syarat harus disetujui) → Beranda → Detail → Tonton → lanjut episode / kembali detail. Beranda → Cari (debounce, genre, paging) → Detail. Profil → edit nama / kualitas default / autoplay / bookmark / riwayat / logout dengan konfirmasi.

Home: `logo + avatar | sapaan | kolom cari | [hero poster + judul + CTA] | lanjut nonton | update terbaru rail | populer rail | rekomendasi rail | bottom nav`.
Detail: `poster immersive + back/bookmark | metadata + judul | CTA lanjut/mulai | sinopsis | genre | episode bernomor + pencarian | terkait/rekomendasi`.
Watch: `video tetap di atas | judul episode | kualitas/kecepatan/fullscreen | previous/next | daftar episode`.

## Tokens
- Background `#000000` (hitam polos, sama dengan splash), surface `#14151D`, elevated `#1D1E29`, border `#30313D`.
- Text `#F5F4F8`, muted `#AAA7BA`, brand/on-dark `#B39AFF`, button `#7444D6` dengan teks putih, success `#75D8B4`.
- Plus Jakarta Sans lokal: body 16, label 12–14, section 22, hero 32; weight 400/500/600/700/800.
- Spacing 4/8/12/16/24/32. Radius 12 input, 18 card, 24 hero. Area sentuh minimal 48dp.
- Motion 180–280ms ease-out untuk state/route; shared poster Hero hanya pada satu pasangan route. Hormati `MediaQuery.disableAnimations`.
- Poster dan tipografi menentukan suasana; tidak menggunakan random orb, gradient dekoratif di semua kartu, angka palsu, atau data anime demo. Gradient hanya scrim di atas gambar agar teks terbaca.

## Skill yang dipakai
Terpasang sebagai skill Markdown portable di `.agents/skills/`: UI/UX Pro Max, UI/UX Design, Anti-Slop UI, Code Review. Source/license/revision dicatat di `SKILLS.md`. Arahan generik tool (green CTA, Inter, marketing showcase) tidak diadopsi karena bertentangan dengan identitas Kyora dan alur aplikasi. Yang diambil: OLED content-first, kontras, semantics, touch target, loading feedback, reduced-motion, dan Hero Flutter.

## State dan QA
Setiap request: loading skeleton, empty yang memberi arahan, error ramah + retry, atau konten asli. Aksi async disabled/busy; error tidak mengungkap token/URL teknis. Tooltip ikon, label input, semantics gambar, layout adaptif, focus dan reduced-motion. Screenshot browser bisa memverifikasi layout Flutter web, bukan membuktikan Google login/video Android atau TalkBack. Verifikasi aktual dicatat terpisah, tidak diasumsikan.

## Panel Kelola, lencana level, dan tema
- Kelola Clan memakai bilah tab ringkas (ikon + label) dan tombol **Semua** yang membuka halaman penuh seluruh tab; tombol **Sembunyikan** menutupnya kembali. Tiap tab dirender sebagai halaman penuh yang bisa digulir, memakai komponen bersama `JudulKelola`, `KartuKelola`, dan `KosongKelola` di `clan_beranda.dart`.
- Halaman Kelola Clan berlatar solid `GayaClan.latar` (hitam); kartu `isiKartu`, kontrol `isiKontrol`, sorot lewat `GayaClan.tint`. Jangan memakai isian transparan.
- Semua kartu, sorot, tombol, dan garis di Kelola diambil dari token aksen `K.accent` / `K.action` sehingga ikut berubah otomatis saat pengguna mengganti warna aplikasi. Jangan menulis warna aksen ungu secara literal di layar.
- Lencana level (`LencanaLevel` di `level.dart`) membesar bertingkat mengikuti tier (`skalaLencanaLevel`), memakai cincin berkilau mulai tier menengah, dan tetap dapat diketuk untuk membuka progres level.
- Pratinjau koleksi gacha clan memakai widget item asli (`KartuKoleksiClan` → `VisualItemGachaClan` + `KilapAnime`) agar warna, gradien, dan efek sama dengan item yang didapat.
