import 'models.dart';
import 'suara_pcm.dart';

/// Pemain di room duel catur (port 1:1 `Game.kt`).
class PemainGame {
  const PemainGame({
    required this.id,
    required this.nama,
    required this.handle,
    required this.avatarUrl,
    required this.bingkai,
    this.peran = '',
    this.tag = '',
    this.developer = false,
    this.gayaDev = '',
    this.gayaAdmin = '',
  });

  factory PemainGame.fromJson(Json j) => PemainGame(
    id: textOf(j['id']),
    nama: textOf(j['nama']),
    handle: textOf(j['handle']),
    avatarUrl: textOf(j['avatar_url']),
    bingkai: textOf(j['avatar_frame']),
    peran: textOf(j['role']),
    tag: textOf(j['tag']),
    developer: j['is_developer'] == true,
    gayaDev: textOf(j['dev_tag_style']),
    gayaAdmin: textOf(j['admin_tag_style']),
  );

  final String id,
      nama,
      handle,
      avatarUrl,
      bingkai,
      peran,
      tag,
      gayaDev,
      gayaAdmin;
  final bool developer;
}

/// Keadaan papan catur dari server.
class PapanGame {
  const PapanGame({
    required this.fen,
    required this.giliran,
    required this.skak,
    required this.langkah,
    required this.terakhir,
    required this.alasan,
    required this.pemenang,
    required this.riwayat,
    this.waktuTuanMs = 600000,
    this.waktuTamuMs = 600000,
    this.sisaMs = 0,
  });

  factory PapanGame.fromJson(Json m) {
    final selesai = m['selesai'] is Map ? objectOf(m['selesai']) : null;
    final rawLangkah = m['langkah'] is List ? m['langkah'] as List : const [];
    final rawRiwayat = m['riwayat'] is List ? m['riwayat'] as List : const [];
    return PapanGame(
      fen: textOf(m['fen']),
      giliran: m['giliran'] == null ? '' : textOf(m['giliran']),
      skak: m['skak'] == true,
      langkah: rawLangkah.map((e) => e.toString()).toList(),
      terakhir: textOf(m['terakhir']),
      alasan: selesai == null ? '' : textOf(selesai['alasan']),
      pemenang: (selesai == null || selesai['pemenang'] == null)
          ? ''
          : textOf(selesai['pemenang']),
      riwayat: rawRiwayat.map((e) => e.toString()).toList(),
      waktuTuanMs: intOf(m['waktu_tuan_ms'], 600000),
      waktuTamuMs: intOf(m['waktu_tamu_ms'], 600000),
      sisaMs: intOf(m['sisa_ms']),
    );
  }

  final String fen, giliran, terakhir, alasan, pemenang;
  final bool skak;
  final List<String> langkah, riwayat;
  final int waktuTuanMs, waktuTamuMs, sisaMs;
}

class PesanGame {
  const PesanGame({
    required this.n,
    required this.dari,
    required this.nama,
    required this.teks,
    required this.emote,
    required this.baru,
  });

  factory PesanGame.fromJson(Json p) => PesanGame(
    n: intOf(p['n']),
    dari: textOf(p['dari']),
    nama: textOf(p['nama']),
    teks: textOf(p['teks']),
    emote: p['emote'] == true,
    baru: p['baru'] == true,
  );

  final int n;
  final String dari, nama, teks;
  final bool emote, baru;
}

class RoomGame {
  const RoomGame({
    required this.id,
    required this.mode,
    this.tuan,
    this.tamu,
    this.diajak,
    this.peranSaya = '',
    this.untukSaya = false,
    this.main,
    this.penonton = const [],
    this.pesan = const [],
  });

  factory RoomGame.fromJson(Json o) => RoomGame(
    id: textOf(o['id']),
    mode: textOf(o['mode'], 'room'),
    tuan: o['tuan'] is Map ? PemainGame.fromJson(objectOf(o['tuan'])) : null,
    tamu: o['tamu'] is Map ? PemainGame.fromJson(objectOf(o['tamu'])) : null,
    diajak: o['diajak'] is Map
        ? PemainGame.fromJson(objectOf(o['diajak']))
        : null,
    peranSaya: o['peran_saya'] == null ? '' : textOf(o['peran_saya']),
    untukSaya: o['untuk_saya'] == true,
    main: o['main'] is Map ? PapanGame.fromJson(objectOf(o['main'])) : null,
    penonton: objectsOf(o['penonton']).map(PemainGame.fromJson).toList(),
    pesan: objectsOf(o['pesan']).map(PesanGame.fromJson).toList(),
  );

  final String id, mode, peranSaya;
  final PemainGame? tuan, tamu, diajak;
  final bool untukSaya;
  final PapanGame? main;
  final List<PemainGame> penonton;
  final List<PesanGame> pesan;
}

/// Hasil long-poll suara catur: nomor terakhir + potongan PCM base64.
class HasilSuaraGame {
  HasilSuaraGame.fromJson(Json j)
    : n = intOf(j['n']),
      suara = objectsOf(j['suara'])
          .map((x) => PotonganSuaraMasuk(textOf(x['dari']), textOf(x['data'])))
          .toList();
  final int n;
  final List<PotonganSuaraMasuk> suara;
}
