/// Primitif cache SWR (stale-while-revalidate) Kyora.
///
/// Semua cache di sini **hanya memori proses**: tidak ada yang ditulis ke
/// disk, jadi isi chat/URL bertoken tidak bertahan sesudah aplikasi mati
/// dan tidak bocor ke akun berikutnya di perangkat yang sama. Ukuran
/// selalu dibatasi (LRU) dan pemiliknya bisa dibersihkan serentak saat
/// logout/ganti akun lewat [CacheStatisAkun].
library;

/// Cache LRU terbatas dengan TTL opsional.
///
/// [ambil] menyentuh entri (jadi paling baru dipakai) dan mengembalikan
/// `null` bila entri sudah melewati [ttl] — entri kedaluwarsa langsung
/// dibuang, bukan disajikan. [simpan] membuang entri paling lama dipakai
/// begitu jumlahnya melewati [maksEntri].
class CacheLru<K, V> {
  CacheLru({required this.maksEntri, this.ttl, DateTime Function()? sekarang})
    : _sekarang = sekarang ?? DateTime.now {
    assert(maksEntri > 0);
  }

  final int maksEntri;
  final Duration? ttl;
  final DateTime Function() _sekarang;

  // LinkedHashMap Dart mempertahankan urutan sisip: kunci pertama adalah
  // yang paling lama tidak disentuh.
  final Map<K, ({V nilai, DateTime pada})> _isi = {};

  int get panjang => _isi.length;
  Iterable<K> get kunci => _isi.keys;

  bool _kedaluwarsa(DateTime pada) {
    final batas = ttl;
    return batas != null && _sekarang().difference(pada) >= batas;
  }

  V? ambil(K kunci) {
    final entri = _isi.remove(kunci);
    if (entri == null) return null;
    if (_kedaluwarsa(entri.pada)) return null;
    _isi[kunci] = entri;
    return entri.nilai;
  }

  /// Seperti [ambil] tetapi tanpa menyentuh urutan LRU dan tanpa membuang
  /// entri kedaluwarsa dari peta (hanya menyembunyikannya).
  V? intip(K kunci) {
    final entri = _isi[kunci];
    if (entri == null || _kedaluwarsa(entri.pada)) return null;
    return entri.nilai;
  }

  void simpan(K kunci, V nilai) {
    _isi.remove(kunci);
    _isi[kunci] = (nilai: nilai, pada: _sekarang());
    while (_isi.length > maksEntri) {
      _isi.remove(_isi.keys.first);
    }
  }

  void hapus(K kunci) => _isi.remove(kunci);

  void bersihkan() => _isi.clear();
}

/// Gabung daftar segar dari server ke daftar lama **per id**.
///
/// Urutan dan keanggotaan mengikuti [segar] (server otoritatif: pesan yang
/// dihapus hilang, pesan baru muncul di posisinya), tetapi item yang
/// isinya tidak berubah ([sama]) memakai **instance lama** persis. Dengan
/// kunci widget per id, baris yang tidak berubah tidak dibangun ulang —
/// daftar tidak berkedip dan posisi gulir tidak lompat saat refresh latar
/// tiba. Item duplikat id di [segar] hanya diambil yang pertama.
List<T> gabungPerId<T>(
  List<T> lama,
  List<T> segar, {
  required String Function(T item) id,
  required bool Function(T lama, T segar) sama,
}) {
  if (lama.isEmpty) {
    final terlihat = <String>{};
    return [
      for (final item in segar)
        if (id(item).isEmpty || terlihat.add(id(item))) item,
    ];
  }
  final perId = <String, T>{for (final item in lama) id(item): item};
  final terlihat = <String>{};
  final hasil = <T>[];
  for (final item in segar) {
    final kunci = id(item);
    if (kunci.isNotEmpty && !terlihat.add(kunci)) continue;
    final sebelum = kunci.isEmpty ? null : perId[kunci];
    hasil.add(sebelum != null && sama(sebelum, item) ? sebelum : item);
  }
  return hasil;
}

/// True bila dua daftar hasil [gabungPerId] identik item-per-item, jadi
/// pemanggil boleh melewati `setState` sama sekali (tidak ada kedip).
bool daftarIdentik<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!identical(a[i], b[i])) return false;
  }
  return true;
}

/// Registri pembersih cache statis/top-level milik akun.
///
/// Cache statis (papan clan, leaderboard, XP, lencana, …) hidup lebih lama
/// dari satu layar dan dulu tidak dibersihkan saat logout/ganti akun,
/// sehingga data akun lama sempat tampil di akun baru. Setiap pemilik
/// cache mendaftarkan fungsi pembersihnya sekali (idempoten untuk
/// tear-off statis/top-level yang sama); [bersihkanSemua] dipanggil
/// AppState setiap ruang akun (uid+generasi) berubah.
abstract final class CacheStatisAkun {
  static final Set<void Function()> _pembersih = {};

  static void daftarkan(void Function() pembersih) => _pembersih.add(pembersih);

  static void bersihkanSemua() {
    for (final pembersih in List.of(_pembersih)) {
      pembersih();
    }
  }

  /// Jumlah pembersih terdaftar — untuk test.
  static int get jumlahPembersih => _pembersih.length;
}
