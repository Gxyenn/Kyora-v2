# Audit Kyora → Flutter

Baseline: `Gxyenn/Kyora@70b67dd8c8b11493cd5e06ed3d78c23e7379a4b1`.
Audit dibuat sebelum implementasi Flutter. Inventaris semua berkas sumber beserta hash dan simbol berada di `source-inventory.json` (bukan klaim pengujian runtime semua fitur).

## Struktur dan cakupan seluruh produk sumber

- Android Kotlin / Compose: MainActivity mengatur splash, syarat, login, navigasi, ban/maintenance/update. Data layer: VelyApi, KyoraCloud, KyoraRepo, penyaring konten, cache, settings, koleksi, history. Pemutar Media3 dipusatkan di PlayerHub, mendukung mini-player, kualitas, headers, skip, subtitle, fullscreen dan resume.
- Discovery: Home, Browse, daftar katalog, jadwal, search, genre/type/A–Z, detail/related/recommendations.
- Akun: Google Credential Manager, profil, username dengan cooldown server, avatar/upload/crop, background image/GIF/video beserta transformasi, badge/frame/tag, preferensi tampilan dan pemutar.
- Sosial: komentar episode bercabang, pinned comment, global rooms, pesan pribadi, inbox/read state, presence, pencarian pengguna, profil publik, feedback, FCM/reply dari notifikasi.
- Administrasi: owner/admin, bans, permintaan staff, pengumuman, maintenance, remote settings, filter kata, ikon profil, update APK, purge data dan pengaturan skip.
- Offline: antrean download multi-host, layanan foreground, resume unduhan, history lokal per akun, cache katalog.
- Server: Supabase Edge Function produksi; alternatif Node/Postgres di `backend/`; SQL dan migrasi Supabase. Tidak ada migrasi database yang diperlukan untuk tahap 1.

## Kontrak yang wajib dipertahankan

| Area | Kontrak sumber |
|---|---|
| Package | `com.kyora.app`, min Android 26 |
| Backend | `https://exroacinloirouierqkj.supabase.co/functions/v1/kyora` |
| Katalog | `https://velydocs.ai.studio/gxyenn/api/anime`, `source=kuramanime` |
| Header aplikasi | `x-kyora-token` (nilai yang sama dari konfigurasi sumber; disuplai saat build) |
| Google | Web OAuth client yang sama; Android OAuth terikat package + SHA-1 |
| Login | Google ID token → `POST /session` (`x-google-id-token`) → `data.token` |
| Sesi | `x-kyora-session`; simpan token secara secure; pulihkan via `GET /me`; refresh sekali pada 401, bukan loop |
| Profil | `PUT /profile`, response `data`; jangan kirim background/role untuk sinkronisasi login |
| Koleksi | `GET/POST/DELETE /bookmarks`, body `sub`, `anime` atau `slug` |
| Riwayat | `GET/POST /history`, body `sub`, `entry`; posisi/durasi epoch dalam milidetik |
| List | `GET /recent-updates`, `/popular`, `/recommended`, `/search?q=…&page=…`; `data` array, `pagination.next_page` |
| Detail | `/detail/{slug}`; `episodes`, `related_anime`, `recommendations`, genres dan metadata |
| Video | `/episode/{slug}?refresh=true`; fallback ke jalur biasa; **tidak di-cache** |
| Stream | MP4/HLS langsung, bukan WebView. Gabungkan fallback headers → `stream_headers` → `streams[].headers` secara case-insensitive |
| Filter | Tolak genre hentai, age_rating Rx, title [18+], explicit hanya nilai tegas (`?` bukan explicit). Detail diblokir juga |
| Signing | Keystore sumber, release SHA-1 `5F:AE:20:C7:0E:72:DD:51:C9:F2:C1:84:36:79:83:59:8C:4C:50:07`; jangan buat key release baru |

## Alur data tahap 1

1. Startup memuat preferensi, token secure dan profil cache per akun; validasi `/me` jika tersedia.
2. Login asli Google; buat sesi Kyora, sinkronisasi profil tanpa menimpa kustomisasi server; ambil bookmark/history. Pembatalan picker tidak dianggap login berhasil.
3. Home mengambil section secara independen; kegagalan satu section tidak menghapus section lainnya. Cache katalog punya TTL dan fallback offline, bukan data demo.
4. Search debounce dan pagination; response query lama tidak boleh menimpa query baru. Query dipertahankan saat kembali dari detail.
5. Detail menyegarkan episode dan menyaring konten; bookmark menggunakan tabel yang sama. Episode diurut numerik dan dideduplikasi.
6. Watch meminta signed URL baru; native video player menerima headers; simpan progress lokal per akun lalu sinkronkan ke history. Ganti kualitas mempertahankan posisi, next episode menggunakan daftar yang sama.
7. Logout mencabut sesi (best effort), membersihkan token dan tampilan data akun; data akun tidak bocor ke akun berikutnya.

## Batas tahap 1

Implementasi Flutter ini berfokus pada Login, Profile, Home, Search, Anime Detail, Watch, plus bookmark/history yang dibutuhkan alur tersebut. Chat, admin, push, download, background editor, skip-learning, updater dan mini-player lintas halaman belum dimigrasikan. Tidak menampilkan tombol fitur yang belum tersedia seolah sudah bekerja.

## Signing dan kompatibilitas upgrade

Keystore di repo sumber tersedia; password/alias private tidak dapat dibaca dari GitHub Actions secrets. CI debug bisa berjalan tanpa secret signing, tetapi SHA debug acak **tidak dijamin cocok untuk login Google**. Release wajib memakai keystore asli dan secret yang disalin pemilik, tanpa fallback debug. Menggunakan applicationId yang sama membuat Flutter menggantikan APK Kotlin; preferensi SharedPreferences Kotlin tidak otomatis terbaca oleh Flutter. Koleksi/profil/history dipulihkan dari backend yang sama setelah login; unduhan dan preferensi lokal Kotlin belum dimigrasikan.
