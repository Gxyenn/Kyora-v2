# Verification ledger

## Dijalankan di workspace

- Flutter 3.38.5 / Dart 3.10.4 terpasang dari tag resmi Flutter.
- `flutter analyze --fatal-infos`: **No issues found** pada pemeriksaan final.
- **39 unit/widget tests lulus**, `flutter test --concurrency=1 --coverage`. Cakupan: parser, filter explicit (`?` tidak dianggap explicit), deduplikasi/urutan episode, stream header case-insensitive, pagination, cache/offline, signed URL tanpa cache, fallback endpoint, error redaction, sesi/refresh bounded, per-account storage, bookmark rollback, progress merge, logout, preferensi.
- Widget tests: gerbang terms login; layout login 320×720, 390×844, 768×1024, 1280×900; pencarian, home sections, profil member tanpa badge admin. Network/account fixture hanya di folder `test`, tidak di aplikasi produksi.
- Smoke read-only ke backend existing: `/health`, katalog recent, search, detail dan metadata signed stream berhasil. Tidak menulis user/database atau menjalankan migrasi.
- Perhitungan kontras enam pasangan token utama lulus AA 4.5:1: teks utama 18.17, muted/background 8.48, muted/surface 7.75, accent/surface 7.78, white/button 5.93, success/surface 10.60. Ini pemeriksaan token, bukan sertifikasi WCAG menyeluruh.
- Screenshot widget Flutter di `docs/screenshots`: login menggunakan aset produksi; screenshot search/profile diberi nama `test-fixture`/`test-account` dan bukan akun/data produksi.

## Batas dan pengujian perangkat yang masih diperlukan

- Login Google end-to-end belum dijalankan pada perangkat Android dengan sertifikat asli.
- Alias `kyora` berhasil dibaca dari metadata keystore asli dan dipasang sebagai secret. Password signing asli belum tersedia dari pemilik; release asli tidak boleh diklaim selesai sebelum password lengkap dan verifikasi SHA-1 lulus.
- Pemutaran decoder/CDN aktual, rotasi/fullscreen, lifecycle, seek dan autoplay perlu diuji di perangkat Android fisik. Metadata stream yang berhasil bukan bukti decode video berhasil.
- TalkBack, keyboard hardware, skala font ekstrem, koneksi lambat/putus-nyambung dan kompatibilitas upgrade Kotlin perlu diuji di perangkat.
- Flutter web bukan target release; scaffold web tidak membuktikan OAuth browser/CORS produksi.
- Local Kotlin SharedPreferences dan berkas download belum dimigrasikan; hanya data backend dipakai bersama.

## Code review

Fokus review: wire contract sumber, token hanya melalui header, server role tidak dibuat oleh client, konfigurasi signing fail-closed, query stale invalidation, stream cache disabled, progress serialized, account-scoped local state, logout dan lifecycle player. Pembatasan scope tahap 1 dicatat eksplisit; tidak ada tombol palsu untuk fitur tahap berikutnya.

## Build dan CI

- Run pertama [47329011525](https://github.com/Gxyenn/Kyora-v2/actions/runs/47329011525), commit `c54f704`: **success**, termasuk analyzer, tests dan kompilasi Android debug. APK dan checksum benar-benar terbit di prerelease `flutter-latest`.
- Setelah review: batas nama disamakan dengan backend (24 karakter), divider dipoles, kontrol player diberi fade nyata dan controller dibersihkan bila play gagal. Analyzer dan **39 tests** dijalankan ulang lokal dan lulus. CI delivery berikutnya menggunakan APK split per ABI untuk ukuran unduhan lebih kecil.
- Build APK lokal dihentikan karena sandbox 2 GB kehabisan memori saat kompilasi Gradle/Kotlin; keberhasilan build yang dilaporkan berasal dari runner GitHub Actions, bukan build lokal yang dihentikan.
- `diff_guard.py` review lanjutan menandai dua HIGH berupa `async/await` **di test validasi nama yang baru**. Ini penambahan perilaku pengujian yang disengaja, bukan perubahan tersembunyi dalam visual-only restyle. Proyek ini rewrite fungsional baru, bukan klaim perubahan visual-only.
- Scan kredensial sumber: PAT dan nilai shared backend/catalog keys tidak ada dalam tracked source. Nilai client dikirim lewat build defines/Actions secrets; seperti sumber Kotlin, nilai client di APK tetap dapat diekstrak dan bukan rahasia server.

## Delivery final

- Run [47330690145](https://github.com/Gxyenn/Kyora-v2/actions/runs/47330690145), source commit `ae4d22d`: **success**. Format, analyzer, **39 tests**, Android debug build, split APK artifacts dan publikasi prerelease semuanya berhasil.
- APK yang benar-benar terbit: `kyora-v2-arm64-v8a-debug.apk`, `kyora-v2-armeabi-v7a-debug.apk`, `kyora-v2-x86_64-debug.apk`, beserta `SHA256SUMS.txt`. Universal APK lama dari run pertama telah dihapus agar tidak tertukar dengan build terbaru.
- Secrets repo sudah dikonfigurasi: `KYORA_API_TOKEN`, `KYORA_CATALOG_KEY`, `KEYSTORE_BASE64`, `KEY_ALIAS`. Hanya `KEYSTORE_PASSWORD` dan `KEY_PASSWORD` jika berbeda yang masih perlu diisi pemilik.
- Metadata alias tidak membuka private key atau membuktikan fingerprint; pemeriksaan fingerprint asli tetap menunggu password. APK delivery saat ini adalah **debug temporary-signed**, bukan rilis produksi yang signed dengan key asli.
- Coverage lokal: **889/1910 baris (46.5%)**. Banyak jalur native player/perangkat belum dicakup; angka ini bukan klaim pengujian end-to-end lengkap.
