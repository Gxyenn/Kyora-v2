# Kyora v2 — Midnight Cinema

## Brief dan asumsi
Pengguna Android berbahasa Indonesia, terutama ponsel, mencari anime lalu melanjutkan tontonan dengan sedikit langkah. Target desain: pencarian jelas, satu aksi tonton utama, progres mudah dikenali. Ini asumsi desain, bukan hasil riset pengguna. Identitas dipertahankan dari sumber: hitam/violet, Plus Jakarta Sans, mascot dan logo Kyora. Tidak ada backend/provider baru.

## Flow dan wireframe
Login Google (syarat harus disetujui) → Beranda → Detail → Tonton → lanjut episode / kembali detail. Beranda → Cari (debounce, genre, paging) → Detail. Profil → edit nama / kualitas default / autoplay / bookmark / riwayat / logout dengan konfirmasi.

Home: `logo + avatar | sapaan | kolom cari | [hero poster + judul + CTA] | lanjut nonton | update terbaru rail | populer rail | rekomendasi rail | bottom nav`.
Detail: `poster immersive + back/bookmark | metadata + judul | CTA lanjut/mulai | sinopsis | genre | episode bernomor + pencarian | terkait/rekomendasi`.
Watch: `video tetap di atas | judul episode | kualitas/kecepatan/fullscreen | previous/next | daftar episode`.

## Tokens
- Implementasi terbaru memakai bahasa glass gelap ungu-navy sesuai referensi pengguna; rincian ada di [`docs/DESIGN_UI.md`](DESIGN_UI.md).
- Background `#1B1640` → `#17133A` → `#13102D` → `#0F0D1F`, kaca kartu putih 8%, sheet/popup `#14122A` transparan, tanpa border default (border khusus `#33FFFFFF` hanya untuk fokus/outline).
- Text `#F7F4FF`, muted `#A9A0C7`, aksen bawaan `#8A6CFF` / action `#7C5CFF`, success `#22C55E`, rose `#F43F5E`, gold `#F5B301`.
- Plus Jakarta Sans lokal: body 14–16, label 11–14, section 17–20, hero 32; weight 400/500/600/700/800.
- Spacing 4/8/12/16/20/24/28/32. Radius input 16, baris 18, kartu 24, popup 28, sheet 30, pill 50. Area sentuh minimal 44–48dp.
- Motion 160/240/340ms ease-out untuk state/route; shared poster Hero hanya pada satu pasangan route. Hormati `MediaQuery.disableAnimations`.
- Poster dan tipografi menentukan suasana; latar memakai gradien ungu-navy dan debu bintang halus, kartu kaca transparan, chip genre bergradien warna-warni. Tidak memakai angka palsu atau data anime demo.

## Skill yang dipakai
Terpasang sebagai skill Markdown portable di `.agents/skills/`: UI/UX Pro Max, UI/UX Design, Anti-Slop UI, Code Review. Source/license/revision dicatat di `SKILLS.md`. Arahan generik tool (green CTA, Inter, marketing showcase) tidak diadopsi karena bertentangan dengan identitas Kyora dan alur aplikasi. Yang diambil: OLED content-first, kontras, semantics, touch target, loading feedback, reduced-motion, dan Hero Flutter.

## State dan QA
Setiap request: loading skeleton, empty yang memberi arahan, error ramah + retry, atau konten asli. Aksi async disabled/busy; error tidak mengungkap token/URL teknis. Tooltip ikon, label input, semantics gambar, layout adaptif, focus dan reduced-motion. Screenshot browser bisa memverifikasi layout Flutter web, bukan membuktikan Google login/video Android atau TalkBack. Verifikasi aktual dicatat terpisah, tidak diasumsikan.
