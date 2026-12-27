/// Pemeriksa filter kata kasar di chat — port `KataKasar` dari `Inbox.kt` Kotlin.
abstract final class KataKasar {
  static String _normalisasi(String s) => s
      .toLowerCase()
      .replaceAll('0', 'o')
      .replaceAll('1', 'i')
      .replaceAll('3', 'e')
      .replaceAll('4', 'a')
      .replaceAll('5', 's')
      .replaceAll('7', 't')
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');

  /// Mengembalikan kata terlarang pertama yang cocok, atau `null` bila aman.
  static String? temukan(
    String teks, {
    required bool aktif,
    required List<String> daftarKata,
  }) {
    if (!aktif || daftarKata.isEmpty || teks.trim().isEmpty) return null;
    final norm = _normalisasi(teks);
    final tokens = norm
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toSet();
    for (final raw in daftarKata) {
      final kata = _normalisasi(raw).trim();
      if (kata.isEmpty) continue;
      if (kata.contains(' ')) {
        if (norm.contains(kata)) return raw;
      } else if (tokens.contains(kata)) {
        return raw;
      }
    }
    return null;
  }
}

// Sheet pengelola filter kata DIHAPUS: di Kotlin komponennya
// (FilterKataPanel) sudah tidak terjangkau navigasi sejak Panel
// Admin/Developer dicabut. Daftar kata diubah lewat panel VPS;
// pemeriksa di atas tetap aktif untuk menolak pesan sebelum terkirim.
