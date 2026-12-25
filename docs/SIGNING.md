# Signing: gunakan identitas Kyora yang sama

Package Android: `com.kyora.app`. Sertifikat rilis yang diharapkan:

```
5F:AE:20:C7:0E:72:DD:51:C9:F2:C1:84:36:79:83:59:8C:4C:50:07
```

Jangan membuat keystore pengganti. APK dengan package sama tetapi sertifikat berbeda tidak dapat meng-upgrade Kyora Kotlin dan belum tentu dapat Google Sign-In.

## GitHub Actions secrets

Di **Settings → Secrets and variables → Actions** repo `Gxyenn/Kyora-v2`, gunakan:

| Secret | Sumber |
|---|---|
| `KYORA_API_TOKEN` | Nilai client `CLOUD_API_TOKEN` dari Kyora; bukan service-role Supabase |
| `KYORA_CATALOG_KEY` | Nilai client `CATALOG_KEY` dari Kyora |
| `KEYSTORE_BASE64` | Base64 dari **keystore asli** Kyora; bukan file baru |
| `KEYSTORE_PASSWORD` | Password keystore yang sama dengan repo sumber |
| `KEY_ALIAS` | Alias private key di keystore sumber |
| `KEY_PASSWORD` | Password private key; boleh kosong bila sama dengan password keystore |

GitHub tidak mengizinkan pembacaan nilai secret yang sudah tersimpan di repo lain. Pemilik perlu menyalin password/alias dari sumber kredensialnya sendiri, atau membagikan organization secrets ke kedua repo. Jangan menaruh password di issue, commit, chat atau log CI.

Workflow normal (push `main` / manual) membuat **APK debug dan release dalam satu run**. Jika signing lengkap, **debug dan release sama-sama menggunakan key asli** untuk menjaga SHA-1 OAuth; APK release ditambahkan ke artifact dan prerelease. Jika signing belum lengkap (mis. `KEYSTORE_PASSWORD` belum diisi), workflow memberi peringatan, tetap membangun APK debug dengan temporary debug key, dan **melewati build release** dengan keterangan di Actions summary. APK debug itu hanya untuk pengujian build; jangan dianggap rilis produksi atau bukti login Google bekerja.

Untuk memaksa rilis: jalankan **Actions → Flutter analyzer, tests & APK → Run workflow → signed_release = true**. Mode ini berhenti jika secret kurang, key tidak bisa dibuka, atau SHA-1 berbeda. Tidak ada fallback release ke debug signing.

## Lokal

Letakkan keystore asli di luar version control, lalu set:

```bash
export KYORA_KEYSTORE_FILE=/absolute/path/kyora-release.jks
export KYORA_STORE_PASSWORD='…'
export KYORA_KEY_ALIAS='…'
export KYORA_KEY_PASSWORD='…' # jika beda dari store password
python3 tools/verify_signing.py
flutter build apk --release --dart-define-from-file=config.local.json
```

Alternatif `android/key.properties` (di-ignore): `storeFile`, `storePassword`, `keyAlias`, `keyPassword`. `storeFile` relatif terhadap folder `android` atau path absolut.

Versi Flutter awal `3.0.0+30000`, lebih tinggi dari sumber `2.59.13+25913`. Data cloud tetap sama. Data lokal Kotlin tidak otomatis terkonversi; baca audit migrasi sebelum membagikan sebagai upgrade.

## Status delivery awal

`KYORA_API_TOKEN`, `KYORA_CATALOG_KEY`, `KEYSTORE_BASE64` dari file sumber dan `KEY_ALIAS=kyora` sudah dikonfigurasi di repo baru. Alias dibaca dari metadata PKCS12 tanpa membuka private key. Isi `KEYSTORE_PASSWORD` sendiri di GitHub Secrets, dan `KEY_PASSWORD` bila berbeda. Setelah itu jalankan workflow manual dengan `signed_release=true`; fingerprint baru bisa diverifikasi setelah keystore dibuka dengan password yang benar.
