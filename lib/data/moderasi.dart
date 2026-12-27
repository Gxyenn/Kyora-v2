// Aturan moderasi in-app yang AKTIF di Kotlin (paritas tahap 7 area admin).
//
// Panel Admin/Developer in-app sudah tidak ada di Kotlin: rute dan layar
// pemanggilnya dihapus, tersisa komentar yatim di `ProfileScreen.kt`/
// `MainActivity.kt` serta komponen/API mati (`FilterKataPanel`,
// `admins`/`addAdmin`/`removeAdmin`, `staffRequests`, `bans`/`banUser`/
// `unbanUser`, `purgeAllData`, `saveGlobalRoom`/`deleteGlobalRoom`,
// `setAdminTagStyle`). Jalur admin asli adalah panel VPS, jadi Flutter
// tidak membangun UI admin di luar yang terjangkau navigasi Kotlin:
// System (masukan), mute profil publik, hapus komentar (admin), hapus
// pesan/purge room + Pengumuman (Developer Utama), Panel Transaksi
// (Developer Utama), dan notifikasi uji (admin/Developer).


/// Boleh me-mute [target] dari profil publik — port persis gerbang
/// `UserProfileScreen.kt` Kotlin:
///
/// - Developer Utama (email pemilik atau `isDeveloper`) boleh me-mute
///   siapa pun kecuali pemilik aplikasi.
/// - Admin hanya boleh me-mute pengguna non-staf (bukan admin/Developer)
///   dan bukan pemilik aplikasi.
bool bolehMutePengguna({
  required bool akuAdmin,
  required bool akuDeveloper,
  required bool akuPemilik,
  required bool targetAdmin,
  required bool targetDeveloper,
  required bool targetPemilik,
}) {
  final akuDevUtama = akuPemilik || akuDeveloper;
  final targetStaf = targetAdmin || targetDeveloper;
  return (akuDevUtama && !targetPemilik) ||
      (akuAdmin && !targetPemilik && !targetStaf);
}

/// Batas durasi mute per satuan — sama dengan `DialogMutePengguna` Kotlin
/// (menit ≤ 43200, jam ≤ 8760, hari ≤ 365).
int maksDurasiMute(String satuan) => switch (satuan) {
  'hari' => 365,
  'jam' => 8760,
  _ => 43200,
};

bool durasiMuteValid(int jumlah, String satuan) =>
    jumlah >= 1 && jumlah <= maksDurasiMute(satuan);
