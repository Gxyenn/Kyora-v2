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
- Password dan alias signing asli belum tersedia dari pemilik; release asli tidak boleh diklaim selesai sebelum secret lengkap dan verifikasi SHA-1 lulus.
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
