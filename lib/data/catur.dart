import 'dart:ui' show Color;

import 'game_models.dart';

/// Logika murni Duel Catur, cermin `TemaCatur.kt` + `GameScreen.kt` +
/// `PapanCaturScreen.kt` + `PapanCatur2D.kt` Kyora Kotlin.
///
/// Kontrak server (backend `game/room.ts`): `giliran` dan `pemenang`
/// adalah **user ID** pemain (bukan "tuan"/"tamu"), `langkah` berisi
/// pasangan asal+tujuan 4 huruf yang sudah terdedup (promosi TIDAK
/// dikodekan di langkah; promosi dikirim terpisah, bawaan "q"), dan
/// langkah sah hanya dikirim ke pemain yang sedang giliran.

/// Warna petak dan bingkai papan (`TemaPapan` Kotlin).
class TemaPapanCatur {
  const TemaPapanCatur(
    this.nama,
    this.terang,
    this.gelap,
    this.aksen,
    this.bingkai,
  );
  final String nama;
  final Color terang, gelap, aksen, bingkai;
}

/// Latar layar duel, dari atas ke bawah (`TemaLatar` Kotlin).
class TemaLatarCatur {
  const TemaLatarCatur(this.nama, this.warna);
  final String nama;
  final List<Color> warna;
}

const List<TemaPapanCatur> temaPapanCatur = [
  TemaPapanCatur(
    'Neon',
    Color(0xFFE9E4FF),
    Color(0xFF7C4DFF),
    Color(0xFFC084FC),
    Color(0xFF2A1458),
  ),
  TemaPapanCatur(
    'Emas',
    Color(0xFFFFF1C9),
    Color(0xFFC8871E),
    Color(0xFFFFD54A),
    Color(0xFF4A2E08),
  ),
  TemaPapanCatur(
    'Zamrud',
    Color(0xFFF0F5D8),
    Color(0xFF3F9A55),
    Color(0xFF6EF0A0),
    Color(0xFF0F3320),
  ),
  TemaPapanCatur(
    'Laut',
    Color(0xFFE3F4FF),
    Color(0xFF2F86D6),
    Color(0xFF5EE7FF),
    Color(0xFF0C2A4D),
  ),
  TemaPapanCatur(
    'Kayu',
    Color(0xFFF2D9B1),
    Color(0xFFA8693D),
    Color(0xFFE0B66C),
    Color(0xFF4A2C1A),
  ),
];

const List<TemaLatarCatur> temaLatarCatur = [
  TemaLatarCatur('Kyora', [Color(0xFF1E1638), Color(0xFF0E0B18)]),
  TemaLatarCatur('Galaksi', [
    Color(0xFF14234F),
    Color(0xFF2A0F45),
    Color(0xFF080814),
  ]),
  TemaLatarCatur('Hutan', [Color(0xFF12362A), Color(0xFF07140F)]),
  TemaLatarCatur('Bara', [Color(0xFF43131D), Color(0xFF14070A)]),
  TemaLatarCatur('Hitam', [Color(0xFF0A0A0C), Color(0xFF000000)]),
  TemaLatarCatur('Arena', [
    Color(0xFF3A2619),
    Color(0xFF17100C),
    Color(0xFF0B0807),
  ]),
];

/// Tema bawaan: tampilan lanskap (papan kayu di arena gelap).
final int papanKayuCatur = temaPapanCatur.indexWhere((t) => t.nama == 'Kayu');
final int latarArenaCatur = temaLatarCatur.indexWhere((t) => t.nama == 'Arena');

/// Kunci SharedPreferences pilihan tema (indeks, seperti `SimpanTema`).
const String kunciTemaPapanCatur = 'tema_catur_papan';
const String kunciTemaLatarCatur = 'tema_catur_latar';

/// Jepit indeks tema tersimpan ke rentang yang sah.
int jepitIndeksTema(int? nilai, int bawaan, int jumlah) =>
    (nilai ?? bawaan).clamp(0, jumlah - 1);

/// Emote lempar lucu untuk dilempar ke lawan (`EMOTE_LEMPAR` Kotlin).
class ItemEmoteCatur {
  const ItemEmoteCatur(
    this.kode,
    this.ikon,
    this.nama,
    this.reaksi,
    this.warna, {
    this.putar = true,
  });
  final String kode, ikon, nama, reaksi;
  final Color warna;
  final bool putar;
}

const List<ItemEmoteCatur> emoteLemparCatur = [
  ItemEmoteCatur('sandal', '🩴', 'Sandal', 'PLAK!', Color(0xFFFF7A59)),
  ItemEmoteCatur('tomat', '🍅', 'Tomat', 'CRAT!', Color(0xFFEF4444)),
  ItemEmoteCatur('telur', '🥚', 'Telur', 'CEPLOK!', Color(0xFFFBBF24)),
  ItemEmoteCatur('bata', '🧱', 'Bata', 'BONK!', Color(0xFFF97316)),
  ItemEmoteCatur('bom', '💣', 'Bom', 'DUAR!', Color(0xFFFB7185)),
  ItemEmoteCatur(
    'petir',
    '⚡',
    'Setrum',
    'ZAP!',
    Color(0xFF38BDF8),
    putar: false,
  ),
  ItemEmoteCatur(
    'air',
    '💦',
    'Siram',
    'BYUR!',
    Color(0xFF60A5FA),
    putar: false,
  ),
  ItemEmoteCatur(
    'kopi',
    '☕',
    'Kopi',
    'SANTAI~',
    Color(0xFFD97706),
    putar: false,
  ),
  ItemEmoteCatur('mawar', '🌹', 'Mawar', 'CIEE~', Color(0xFFF472B6)),
  ItemEmoteCatur(
    'mahkota',
    '👑',
    'Mahkota',
    'SEPUH!',
    Color(0xFFFACC15),
    putar: false,
  ),
  ItemEmoteCatur(
    'api',
    '🔥',
    'Bakar',
    'PANAS!',
    Color(0xFFFF6B35),
    putar: false,
  ),
  ItemEmoteCatur('badut', '🤡', 'Badut', 'WKWK!', Color(0xFFA78BFA)),
];

/// Cari emote dari teks pesan `lempar:<kode>` (atau ikon mentah lama).
ItemEmoteCatur cariEmoteCatur(String teks) {
  final kode = teks.replaceFirst('lempar:', '').trim();
  for (final e in emoteLemparCatur) {
    if (e.kode == kode || e.ikon == teks) return e;
  }
  return ItemEmoteCatur(
    'lain',
    teks.length <= 4 ? teks : teks.substring(0, 4),
    'Emote',
    'WUSHH!',
    const Color(0xFFC084FC),
  );
}

/// Alasan akhir partai dikirim server dalam Bahasa Indonesia.
String alasanEnglishCatur(String alasan) => switch (alasan) {
  'Koneksi terputus' => 'Connection lost',
  'Menyerah' => 'Resigned',
  'Waktu habis' => 'Time out',
  'Skakmat' => 'Checkmate',
  'Pat' => 'Stalemate',
  'Seri' => 'Draw',
  _ => alasan,
};

/// Format milidetik ke MM:SS (jam catur 10 menit), dibulatkan ke atas.
String formatJamCatur(int ms) {
  final totalDetik = ((ms < 0 ? 0 : ms) + 999) ~/ 1000;
  final menit = (totalDetik ~/ 60).toString().padLeft(2, '0');
  final detik = (totalDetik % 60).toString().padLeft(2, '0');
  return '$menit:$detik';
}

/// Petak ("e2") ke huruf bidak FEN; huruf besar = putih.
Map<String, String> bacaFenCatur(String fen) {
  final hasil = <String, String>{};
  final baris = fen.split(' ').first.split('/');
  for (var i = 0; i < baris.length; i++) {
    var x = 0;
    for (final c in baris[i].split('')) {
      final d = int.tryParse(c);
      if (d != null) {
        x += d;
      } else {
        hasil['${String.fromCharCode(97 + x)}${8 - i}'] = c;
        x++;
      }
    }
  }
  return hasil;
}

/// Petak raja yang sedang skak, dari giliran di FEN ("w" = raja putih).
/// Kosong bila tidak skak.
String rajaSkakCatur(PapanGame main, Map<String, String> bidak) {
  if (!main.skak) return '';
  final bagian = main.fen.split(' ');
  final raja = (bagian.length > 1 && bagian[1] == 'w') ? 'K' : 'k';
  for (final e in bidak.entries) {
    if (e.value == raja) return e.key;
  }
  return '';
}

/// Asal tiap bidak yang baru berpindah (tujuan ke asal) dan bidak yang
/// termakan di petak tujuan, untuk animasi geser (`gerak` Kotlin).
class GerakBidakCatur {
  const GerakBidakCatur(this.asal, this.hilang);
  final Map<String, String> asal;
  final Map<String, String> hilang;
}

GerakBidakCatur gerakBidakCatur(
  Map<String, String> lama,
  Map<String, String> baru,
) {
  final pergi = <String, String>{
    for (final e in lama.entries)
      if (baru[e.key] != e.value) e.key: e.value,
  };
  final asal = <String, String>{};
  for (final e in baru.entries) {
    if (lama[e.key] == e.value) continue;
    final h = e.value;
    // Huruf berbeda hanya terjadi saat promosi: asalnya pion sewarna.
    String? dari;
    for (final p in pergi.entries) {
      if (p.value == h && !baru.containsKey(p.key)) {
        dari = p.key;
        break;
      }
    }
    dari ??= () {
      final pion = h == h.toUpperCase() ? 'P' : 'p';
      for (final p in pergi.entries) {
        if (p.value == pion && !baru.containsKey(p.key)) return p.key;
      }
      return null;
    }();
    if (dari != null) {
      asal[e.key] = dari;
      pergi.remove(dari);
    }
  }
  return GerakBidakCatur(asal, {
    for (final e in pergi.entries)
      if (asal.containsKey(e.key)) e.key: e.value,
  });
}

/// Petak pada kolom/baris layar; [hitam] = bidak hitam di bawah.
String petakDiCatur(int kolom, int baris, bool hitam) =>
    '${String.fromCharCode(97 + (hitam ? 7 - kolom : kolom))}'
    '${hitam ? baris + 1 : 8 - baris}';

/// Sudut kiri-atas petak dalam satuan petak (kali sisi petak di kanvas).
(double, double) sudutPetakCatur(String petak, bool hitam) {
  final x = petak.codeUnitAt(0) - 97;
  final y = 8 - (petak.codeUnitAt(1) - 48);
  return ((hitam ? 7 - x : x).toDouble(), (hitam ? 7 - y : y).toDouble());
}

/// Hasil ketukan petak (`ketuk` Kotlin).
sealed class KeputusanKetukCatur {
  const KeputusanKetukCatur();
}

/// Kirim langkah sekarang; [promosi] "q" untuk langkah biasa.
class KirimLangkahCatur extends KeputusanKetukCatur {
  const KirimLangkahCatur(this.dari, this.ke, this.promosi);
  final String dari, ke, promosi;
}

/// Pion mencapai baris terakhir: tampilkan pemilih promosi dulu.
class MintaPromosiCatur extends KeputusanKetukCatur {
  const MintaPromosiCatur(this.dari, this.ke);
  final String dari, ke;
}

/// Ubah pilihan petak (kosong = batal pilih).
class PilihPetakCatur extends KeputusanKetukCatur {
  const PilihPetakCatur(this.petak);
  final String petak;
}

/// Keputusan ketuk persis Kotlin: langkah sah hanya ada untuk pemain
/// yang sedang giliran, jadi tidak perlu cek giliran terpisah. Promosi
/// terdeteksi dari pion + baris tujuan, BUKAN panjang langkah (server
/// mengirim langkah 4 huruf terdedup).
KeputusanKetukCatur keputusanKetukCatur({
  required String pilih,
  required String petak,
  required List<String> langkah,
  required Map<String, String> bidak,
}) {
  if (pilih.isNotEmpty && langkah.contains('$pilih$petak')) {
    final pion = bidak[pilih]?.toLowerCase() == 'p';
    if (pion && (petak[1] == '8' || petak[1] == '1')) {
      return MintaPromosiCatur(pilih, petak);
    }
    return KirimLangkahCatur(pilih, petak, 'q');
  }
  return PilihPetakCatur(langkah.any((l) => l.startsWith(petak)) ? petak : '');
}

/// Sisi saya: penonton melihat dari sisi putih (`putih` Kotlin).
bool putihCatur(RoomGame room) => room.peranSaya != 'tamu';
bool nontonCatur(RoomGame room) => room.peranSaya.isEmpty;
PemainGame? sayaCatur(RoomGame room) =>
    putihCatur(room) ? room.tuan : room.tamu;
PemainGame? lawanCatur(RoomGame room) =>
    putihCatur(room) ? room.tamu : room.tuan;

/// Teks status di panel kanan (`status` Kotlin). `giliran`/`pemenang`
/// dibandingkan dengan user ID.
String statusCatur(RoomGame room) {
  final main = room.main!;
  final selesai = main.alasan.isNotEmpty;
  final saya = sayaCatur(room);
  if (nontonCatur(room) && selesai) {
    if (main.pemenang.isEmpty) {
      return 'Draw (${alasanEnglishCatur(main.alasan)})';
    }
    final juara = main.pemenang == room.tuan?.id ? room.tuan : room.tamu;
    return '${juara?.nama} wins (${alasanEnglishCatur(main.alasan)})';
  }
  if (nontonCatur(room)) {
    final giliran = main.giliran == room.tuan?.id ? room.tuan : room.tamu;
    return '${giliran?.nama}’s turn';
  }
  if (selesai && main.pemenang.isEmpty) {
    return 'Draw (${alasanEnglishCatur(main.alasan)})';
  }
  if (selesai) {
    return '${main.pemenang == saya?.id ? 'You win' : 'You lose'} '
        '(${alasanEnglishCatur(main.alasan)})';
  }
  if (main.giliran == saya?.id) {
    return main.skak ? 'Check! Your turn' : 'Your turn';
  }
  return 'Opponent’s turn';
}

/// Judul + kemeriahan layar hasil (`LayarHasil` Kotlin).
(String, bool) judulHasilCatur(RoomGame room) {
  final main = room.main!;
  final saya = sayaCatur(room);
  final juara = main.pemenang == room.tuan?.id ? room.tuan : room.tamu;
  final judul = switch ((
    main.alasan == 'Koneksi terputus',
    main.pemenang.isEmpty,
    nontonCatur(room),
    main.pemenang == saya?.id,
  )) {
    (true, _, _, _) => 'Game cancelled',
    (_, true, _, _) => 'Draw',
    (_, _, true, _) => '${juara?.nama} wins',
    (_, _, _, true) => 'You win!',
    _ => 'You lose',
  };
  final meriah =
      main.pemenang.isNotEmpty &&
      (nontonCatur(room) || main.pemenang == saya?.id);
  return (judul, meriah);
}

/// Bunyi papan untuk satu perubahan keadaan; null = diam. Layar yang
/// baru dibuka tidak ikut berbunyi (keadaan sama dengan sebelumnya).
enum BunyiCatur { jalan, makan, skak, selesai }

BunyiCatur? bunyiUntukPerubahanCatur({
  required (String, String, int) sebelumnya,
  required PapanGame main,
}) {
  final kini = (main.terakhir, main.alasan, main.riwayat.length);
  if (kini == sebelumnya) return null;
  if (main.alasan.isNotEmpty) return BunyiCatur.selesai;
  if (main.skak) return BunyiCatur.skak;
  final notasi = main.riwayat.isEmpty ? '' : main.riwayat.last;
  if (notasi.contains('x')) return BunyiCatur.makan;
  return BunyiCatur.jalan;
}

/// Emote lempar terbaru yang layak dianimasikan: pesan emote `baru`
/// dari salah satu pemain dengan nomor di atas [terakhirN].
PesanGame? emoteTerbaruCatur(RoomGame room, int terakhirN) {
  PesanGame? hasil;
  for (final p in room.pesan) {
    if (p.emote &&
        p.baru &&
        p.n > terakhirN &&
        (p.dari == room.tuan?.id || p.dari == room.tamu?.id)) {
      hasil = p;
    }
  }
  return hasil;
}

// ── Lobi (`GameScreen.kt`) ─────────────────────────────────────────────

/// Pertandingan yang langsung dibuka begitu lawan bergabung (atau room
/// yang sedang ditonton), mengabaikan room yang sudah ditinggalkan.
RoomGame? pertandinganCatur(
  List<RoomGame>? rooms,
  String tonton,
  Set<String> ditinggal,
) {
  if (rooms == null) return null;
  for (final r in rooms) {
    if (!ditinggal.contains(r.id) && r.peranSaya.isNotEmpty && r.main != null) {
      return r;
    }
  }
  for (final r in rooms) {
    if (!ditinggal.contains(r.id) && r.id == tonton && r.main != null) {
      return r;
    }
  }
  return null;
}

/// Room saya yang masih menunggu lawan.
RoomGame? roomSayaCatur(List<RoomGame> rooms) {
  for (final r in rooms) {
    if (r.peranSaya.isNotEmpty) return r;
  }
  return null;
}

/// Undangan custom untuk saya yang belum dijawab.
List<RoomGame> permintaanCatur(List<RoomGame> rooms) => [
  for (final r in rooms)
    if (r.untukSaya && r.tamu == null) r,
];

/// Duel yang sedang berlangsung untuk ditonton.
List<RoomGame> berlangsungCatur(List<RoomGame> rooms) => [
  for (final r in rooms)
    if (r.main != null && r.main!.alasan.isEmpty && r.peranSaya.isEmpty) r,
];

/// Judul/isi/label popup keluar lobi sesuai keadaan antrean.
(String, String, String) teksKeluarLobiCatur(RoomGame? roomSaya) {
  if (roomSaya != null && roomSaya.mode == 'cari') {
    return (
      'Batalkan matching?',
      'If you leave now, the search for an opponent will stop.',
      'Stay here',
    );
  }
  if (roomSaya != null) {
    return (
      'Batalkan room custom?',
      'If you leave, your invite will be cancelled and the room closed.',
      'Stay here',
    );
  }
  return ('Leave Chess?', 'You will go back to the Kyora home page.', 'Cancel');
}

/// Judul layar menunggu (`Menunggu` Kotlin).
String judulMenungguCatur(RoomGame r) => switch (r.mode) {
  'cari' => 'Matching...',
  'ajak' => 'Waiting for ${r.diajak?.nama ?? 'your friend'}',
  _ => 'Room custom terbuka',
};
