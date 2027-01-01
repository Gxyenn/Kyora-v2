import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import 'warna_nama.dart';
import 'mode_ringan.dart';
import 'jam_hias.dart';
import 'efek_ketuk.dart';

/// Tag peran rakitan bebas — port `DevTag.kt` + `LencanaPeran`/`warnaCentang`
/// (`UserBits.kt`) Kyora Kotlin.
///
/// Kode tersimpan di server: `warna.bentuk.ikon[.tema][.bingkai][.c-centang]`,
/// mis. `violet.pita.star.aurora.glow.c-emas`. Field payload yang sudah ada:
/// `dev_tag_style` (Developer), `admin_tag_style` (Admin), dan
/// `premium_tag_style` (gaya badge Premium lama; kini Premium hanya centang).
///
/// Deviasi sadar dari Kotlin saat ini: parser Kotlin memaksa ikon `none`
/// ("pita selalu teks saja") dan bingkai centang disederhanakan jadi cincin
/// tipis. Di sini ikon & gaya bingkai tetap dirender sesuai katalog, supaya
/// pilihan editor tidak hilang saat disimpan ulang.

// ---------------------------------------------------------------- katalog --

class WarnaTagUser {
  const WarnaTagUser(this.id, this.nama, this.warna);
  final String id, nama;
  final Color warna;
  @override
  bool operator ==(Object other) => other is WarnaTagUser && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// 14 warna dasar (`WARNA_TAG_DEV`).
const warnaTagUser = <WarnaTagUser>[
  WarnaTagUser('violet', 'Violet', Color(0xFF8B5CF6)),
  WarnaTagUser('indigo', 'Indigo', Color(0xFF6366F1)),
  WarnaTagUser('azure', 'Azure', Color(0xFF3B82F6)),
  WarnaTagUser('cyan', 'Cyan', Color(0xFF22D3EE)),
  WarnaTagUser('teal', 'Teal', Color(0xFF14B8A6)),
  WarnaTagUser('emerald', 'Emerald', Color(0xFF10B981)),
  WarnaTagUser('lime', 'Lime', Color(0xFF84CC16)),
  WarnaTagUser('amber', 'Amber', Color(0xFFF59E0B)),
  WarnaTagUser('orange', 'Oranye', Color(0xFFFB923C)),
  WarnaTagUser('crimson', 'Crimson', Color(0xFFEF4444)),
  WarnaTagUser('rose', 'Rose', Color(0xFFF43F5E)),
  WarnaTagUser('pink', 'Pink', Color(0xFFEC4899)),
  WarnaTagUser('magenta', 'Magenta', Color(0xFFD946EF)),
  WarnaTagUser('slate', 'Kelabu', Color(0xFF94A3B8)),
];

/// 12 bentuk ujung/pinggiran (`BentukTagDev`); [padUjung] pecahan tinggi.
enum BentukTagUser {
  pita('pita', 'Pita', .30),
  walet('walet', 'Walet', .50),
  lancip('lancip', 'Lancip', .55),
  miring('miring', 'Miring', .34),
  lurus('lurus', 'Kotak', 0),
  kapsul('kapsul', 'Kapsul', 0),
  panah('panah', 'Panah', .45),
  tiket('tiket', 'Tiket', .34),
  potong('potong', 'Potong', .30),
  daun('daun', 'Daun', .36),
  berlian('berlian', 'Berlian', .42),
  lengkung('lengkung', 'Lengkung', 0);

  const BentukTagUser(this.id, this.nama, this.padUjung);
  final String id, nama;
  final double padUjung;
}

class IkonTagUser {
  const IkonTagUser(this.id, this.nama, this.ikon);
  final String id, nama;
  final IconData? ikon;
  @override
  bool operator ==(Object other) => other is IkonTagUser && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// 15 ikon (`IKON_TAG_DEV`): tanpa ikon + 14 ikon. Ikon khusus badge Kotlin
/// (mahkota/petir/permata/kilau/kode/perisai) memakai padanan Material.
const ikonTagUser = <IkonTagUser>[
  IkonTagUser('none', 'Tanpa ikon', null),
  IkonTagUser('mahkota', 'Mahkota', Icons.workspace_premium_rounded),
  IkonTagUser('petir', 'Petir', Icons.bolt_rounded),
  IkonTagUser('permata', 'Permata', Icons.diamond_rounded),
  IkonTagUser('star', 'Bintang', KyoraIcons.star),
  IkonTagUser('verified', 'Centang', KyoraIcons.verified),
  IkonTagUser('api', 'Api', KyoraIcons.whatshot),
  IkonTagUser('kilau', 'Kilau', Icons.auto_awesome_rounded),
  IkonTagUser('kode', 'Kode', Icons.code_rounded),
  IkonTagUser('perisai', 'Perisai', Icons.shield_rounded),
  IkonTagUser('hati', 'Hati', KyoraIcons.favorite),
  IkonTagUser('film', 'Film', KyoraIcons.movieCreation),
  IkonTagUser('kunci', 'Kunci', KyoraIcons.lock),
  IkonTagUser('pengumuman', 'Pengumuman', KyoraIcons.campaign),
  IkonTagUser('orang', 'Orang', KyoraIcons.person),
];

class TemaTagUser {
  const TemaTagUser(this.id, this.nama, this.warnaKedua, this.glow);
  final String id, nama;
  final Color warnaKedua;
  final double glow;
  @override
  bool operator ==(Object other) => other is TemaTagUser && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// 13 tema umum (`TEMA_TAG_DEV`, termasuk klasik = isian rata versi lama).
const temaTagUser = <TemaTagUser>[
  TemaTagUser('klasik', 'Klasik', Colors.transparent, 0),
  TemaTagUser('aurora', 'Aurora', Color(0xFF22D3EE), .30),
  TemaTagUser('galaksi', 'Galaksi', Color(0xFF6366F1), .34),
  TemaTagUser('neon', 'Neon', Color(0xFFEC4899), .42),
  TemaTagUser('emas', 'Emas', Color(0xFFFBBF24), .36),
  TemaTagUser('es', 'Es', Color(0xFF7DD3FC), .26),
  TemaTagUser('sakura', 'Sakura', Color(0xFFF9A8D4), .28),
  TemaTagUser('hutan', 'Hutan', Color(0xFF34D399), .26),
  TemaTagUser('senja', 'Senja', Color(0xFFF97316), .34),
  TemaTagUser('laut', 'Laut', Color(0xFF0EA5E9), .30),
  TemaTagUser('lava', 'Lava', Color(0xFFDC2626), .40),
  TemaTagUser('permen', 'Permen', Color(0xFFA855F7), .34),
  TemaTagUser('malam', 'Malam', Color(0xFF1E1B4B), .20),
];

/// 4 tema khusus Developer Utama/pemilik (`TEMA_TAG_DEV_UTAMA`).
const temaTagUserUtama = <TemaTagUser>[
  TemaTagUser('utama', 'Utama', Color(0xFFFFD54A), .52),
  TemaTagUser('kosmik', 'Kosmik', Color(0xFFC026D3), .46),
  TemaTagUser('spektrum', 'Spektrum', Color(0xFF2DD4BF), .44),
  TemaTagUser('obsidian', 'Obsidian', Color(0xFF64748B), .26),
];

/// 8 bingkai centang (`BingkaiTagDev`); aurora & kaisar khusus pemilik.
enum BingkaiTagUser {
  bawaan('bawaan', 'Bawaan'),
  glow('glow', 'Glow'),
  cincin('cincin', 'Cincin Ganda'),
  orbit('orbit', 'Orbit Berputar'),
  berlian('berlian', 'Berlian'),
  api('api', 'Nyala'),
  aurora('aurora', 'Aurora'),
  kaisar('kaisar', 'Kaisar');

  const BingkaiTagUser(this.id, this.nama);
  final String id, nama;
  bool get khususPemilik => this == aurora || this == kaisar;
}

/// 6 warna centang (`WARNA_CENTANG`); `off` = centang disembunyikan.
const warnaCentangTagUser = <(String, String, Color)>[
  ('biru', 'Biru', Color(0xFF1D9BF0)),
  ('emas', 'Emas', Color(0xFFF5B301)),
  ('hijau', 'Hijau', Color(0xFF22C55E)),
  ('ungu', 'Ungu', Color(0xFFA855F7)),
  ('pink', 'Pink', Color(0xFFEC4899)),
  ('putih', 'Putih', Color(0xFFE5E7EB)),
];

// ------------------------------------------------------------------ model --

class GayaTagUser {
  const GayaTagUser({
    this.warna = const WarnaTagUser('violet', 'Violet', Color(0xFF8B5CF6)),
    this.bentuk = BentukTagUser.pita,
    this.ikon = const IkonTagUser('none', 'Tanpa ikon', null),
    this.tema,
    this.bingkai,
    this.centang = 'biru',
  });

  final WarnaTagUser warna;
  final BentukTagUser bentuk;
  final IkonTagUser ikon;

  /// `null` = klasik.
  final TemaTagUser? tema;

  /// `null` = bawaan.
  final BingkaiTagUser? bingkai;
  final String centang;

  /// Bentuk tersimpan di server, persis `GayaTagDev.kode` Kotlin.
  String get kode {
    final b = StringBuffer('${warna.id}.${bentuk.id}.${ikon.id}');
    if (tema != null || bingkai != null || centang != 'biru') {
      b.write('.${tema?.id ?? 'klasik'}');
    }
    if (bingkai != null || centang != 'biru') {
      b.write('.${bingkai?.id ?? 'bawaan'}');
    }
    if (centang != 'biru') b.write('.c-$centang');
    return b.toString();
  }

  GayaTagUser copyWith({
    WarnaTagUser? warna,
    BentukTagUser? bentuk,
    IkonTagUser? ikon,
    TemaTagUser? tema,
    bool hapusTema = false,
    BingkaiTagUser? bingkai,
    bool hapusBingkai = false,
    String? centang,
  }) => GayaTagUser(
    warna: warna ?? this.warna,
    bentuk: bentuk ?? this.bentuk,
    ikon: ikon ?? this.ikon,
    tema: hapusTema ? null : (tema ?? this.tema),
    bingkai: hapusBingkai ? null : (bingkai ?? this.bingkai),
    centang: centang ?? this.centang,
  );

  @override
  bool operator ==(Object other) => other is GayaTagUser && other.kode == kode;
  @override
  int get hashCode => kode.hashCode;
}

const _aliasWarna = {
  'sunset': 'orange',
  'royal': 'indigo',
  'mint': 'teal',
  'obsidian': 'slate',
};

/// Baca kode gaya dari server (`gayaTagDev` Kotlin): toleran kode lama satu
/// kata, alias warna lama, bagian `c-…` di posisi mana pun, dan nilai asing
/// jatuh ke bawaan — tag tidak boleh gagal tampil karena kodenya asing.
GayaTagUser gayaTagUser(String? kode) {
  final bagian = (kode ?? '').trim().toLowerCase().split('.');
  String? ambil(int i) => i < bagian.length ? bagian[i] : null;
  final idWarna = _aliasWarna[ambil(0)] ?? ambil(0);
  final idTema = ambil(3);
  final idBingkai = ambil(4);
  final idCentang = bagian
      .where((e) => e.startsWith('c-'))
      .map((e) => e.substring(2))
      .lastOrNull;
  return GayaTagUser(
    warna:
        warnaTagUser.where((e) => e.id == idWarna).firstOrNull ??
        warnaTagUser.first,
    bentuk:
        BentukTagUser.values.where((e) => e.id == ambil(1)).firstOrNull ??
        BentukTagUser.values.first,
    ikon:
        ikonTagUser.where((e) => e.id == ambil(2)).firstOrNull ??
        ikonTagUser.first,
    tema: (idTema == null || idTema.isEmpty || idTema == 'klasik')
        ? null
        : [
            ...temaTagUser,
            ...temaTagUserUtama,
          ].where((e) => e.id == idTema).firstOrNull,
    bingkai:
        (idBingkai == null ||
            idBingkai.isEmpty ||
            idBingkai == 'bawaan' ||
            idBingkai.startsWith('c-'))
        ? null
        : BingkaiTagUser.values.where((e) => e.id == idBingkai).firstOrNull,
    centang:
        (idCentang == 'off' ||
            warnaCentangTagUser.any((e) => e.$1 == idCentang))
        ? idCentang!
        : 'biru',
  );
}

/// Warna centang dari kode gaya; `null` bila dimatikan (`warnaCentangDariGaya`).
Color? warnaCentangDariGaya(String? kode) {
  final id = gayaTagUser(kode).centang;
  if (id == 'off') return null;
  return warnaCentangTagUser.where((e) => e.$1 == id).firstOrNull?.$3 ??
      warnaCentangTagUser.first.$3;
}

/// Warna teks/ikon: warna dasar diterangkan 68% ke putih (`warnaTeksTag`).
Color warnaTeksTag(Color warna) => Color.lerp(warna, Colors.white, .68)!;

/// Warna kedua gradien (`warnaPasangan`): dari tema, selain itu pasangan
/// serasi warna dasarnya (indeks +2, slate tidak ikut rotasi).
Color warnaPasanganTag(Color warna, [TemaTagUser? tema]) {
  if (tema != null && tema.id != 'klasik') return tema.warnaKedua;
  final i = warnaTagUser.indexWhere((e) => e.warna == warna);
  if (i < 0) return Color.lerp(warna, Colors.white, .3)!;
  return warnaTagUser[(i + 2) % (warnaTagUser.length - 1)].warna;
}

/// Garis tepi tag (`tepiTag`).
Color tepiTagUser(Color warna, [TemaTagUser? tema]) => Color.lerp(
  Color.lerp(warna, warnaPasanganTag(warna, tema), .5),
  Colors.white,
  .45,
)!.withValues(alpha: .85);

// ------------------------------------------------------------------- izin --

/// Izin editor tag sesuai Kotlin: hanya Developer/Admin yang boleh mengatur
/// gaya badge (Premium biasa tidak — centangnya selalu biru); tema utama &
/// bingkai aurora/kaisar hanya tampil di pemilih pemilik asli.
class IzinTagUser {
  const IzinTagUser({required this.bolehAtur, required this.pemilik});
  final bool bolehAtur;
  final bool pemilik;

  List<TemaTagUser> get temaBolehDipilih =>
      pemilik ? [...temaTagUser, ...temaTagUserUtama] : temaTagUser;
  List<BingkaiTagUser> get bingkaiBolehDipilih =>
      BingkaiTagUser.values.where((e) => pemilik || !e.khususPemilik).toList();

  bool temaDiizinkan(TemaTagUser? tema) =>
      tema == null || temaBolehDipilih.contains(tema);
  bool bingkaiDiizinkan(BingkaiTagUser? bingkai) =>
      bingkai == null || bingkaiBolehDipilih.contains(bingkai);
}

IzinTagUser izinTagUser({
  bool developer = false,
  bool admin = false,
  bool pemilik = false,
  String tag = '',
}) {
  final dev = developer || pemilik || tag.trim().toLowerCase() == 'developer';
  return IzinTagUser(bolehAtur: dev || admin, pemilik: pemilik);
}

// ------------------------------------------------------------- keputusan --

/// Keputusan lencana peran (`LencanaPeran` Kotlin): Developer selalu tampil;
/// Admin & label kustom hanya bila [tampilkanSemua] (halaman profil, atau
/// permukaan yang memang sudah menampilkannya); PREMIUM tidak pernah jadi
/// pita. `null` = tidak ada pita.
({String teks, String kode})? lencanaPeranUntuk({
  bool developer = false,
  bool admin = false,
  String tag = '',
  String devTagStyle = '',
  String adminTagStyle = '',
  bool tampilkanSemua = false,
}) {
  final dev = developer || tag.trim().toLowerCase() == 'developer';
  final adminTampil =
      tampilkanSemua &&
      admin &&
      (tag.trim().isNotEmpty || adminTagStyle.trim().isNotEmpty);
  final tagTampil =
      tampilkanSemua &&
      tag.trim().isNotEmpty &&
      tag.trim().toUpperCase() != 'PREMIUM';
  if (!dev && !adminTampil && !tagTampil) return null;
  final kode = dev
      ? (devTagStyle.trim().isEmpty ? 'amber.kapsul.none' : devTagStyle)
      : adminTampil
      ? (adminTagStyle.trim().isEmpty ? 'azure.kapsul.none' : adminTagStyle)
      : 'slate.kapsul.none';
  final teks = tag.trim().isEmpty
      ? (dev ? 'DEVELOPER' : 'ADMIN')
      : tag.trim().toUpperCase();
  return (teks: teks, kode: kode);
}

/// Bingkai centang yang dipakai seseorang: mengikuti gaya peran yang sama
/// dengan warna centangnya; Premium biasa selalu bawaan.
BingkaiTagUser? bingkaiCentangUntuk({
  bool developer = false,
  bool admin = false,
  String tag = '',
  String devTagStyle = '',
  String adminTagStyle = '',
}) {
  final dev = developer || tag.trim().toLowerCase() == 'developer';
  if (!dev && !admin) return null;
  return gayaTagUser(dev ? devTagStyle : adminTagStyle).bingkai;
}

// ----------------------------------------------------------------- bentuk --

/// Jalur bentuk pita (`BentukTag` Kotlin), koordinat persis.
Path pathBentukTag(BentukTagUser jenis, Size size) {
  final w = size.width, h = size.height;
  final path = Path();
  switch (jenis) {
    case BentukTagUser.pita:
      final d = h * .30;
      path
        ..moveTo(0, 0)
        ..lineTo(w, 0)
        ..lineTo(w - d, h / 2)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..lineTo(d, h / 2)
        ..close();
    case BentukTagUser.walet:
      final d = h * .48;
      path
        ..moveTo(0, 0)
        ..lineTo(w, 0)
        ..lineTo(w - d, h / 2)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..lineTo(d, h / 2)
        ..close();
    case BentukTagUser.lancip:
      final t = h * .55;
      path
        ..moveTo(0, h / 2)
        ..lineTo(t, 0)
        ..lineTo(w - t, 0)
        ..lineTo(w, h / 2)
        ..lineTo(w - t, h)
        ..lineTo(t, h)
        ..close();
    case BentukTagUser.miring:
      final o = h * .34;
      path
        ..moveTo(o, 0)
        ..lineTo(w, 0)
        ..lineTo(w - o, h)
        ..lineTo(0, h)
        ..close();
    case BentukTagUser.lurus:
      path.addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(h * .26)),
      );
    case BentukTagUser.kapsul:
      path.addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(h / 2)),
      );
    case BentukTagUser.panah:
      path
        ..moveTo(0, 0)
        ..lineTo(w - h * .5, 0)
        ..lineTo(w, h / 2)
        ..lineTo(w - h * .5, h)
        ..lineTo(0, h)
        ..close();
    case BentukTagUser.tiket:
      const gigi = 3;
      final tinggiGigi = h / (gigi * 2);
      path
        ..moveTo(0, 0)
        ..lineTo(w - h * .18, 0);
      var y = 0.0;
      for (var i = 0; i < gigi; i++) {
        path.lineTo(w - h * .18 - tinggiGigi, y + tinggiGigi);
        y += tinggiGigi * 2;
        path.lineTo(w - h * .18, y);
      }
      path
        ..lineTo(0, h)
        ..close();
    case BentukTagUser.potong:
      final d = h * .55;
      path
        ..moveTo(d, 0)
        ..lineTo(w, 0)
        ..lineTo(w, h - d)
        ..lineTo(w - d, h)
        ..lineTo(0, h)
        ..lineTo(0, d)
        ..close();
    case BentukTagUser.daun:
      final d = h * .42;
      path
        ..moveTo(0, 0)
        ..lineTo(w, 0)
        ..quadraticBezierTo(w - d, h / 2, w, h)
        ..lineTo(0, h)
        ..quadraticBezierTo(d, h / 2, 0, 0)
        ..close();
    case BentukTagUser.berlian:
      final r = h * .5;
      path
        ..moveTo(r, 0)
        ..lineTo(w - r, 0)
        ..lineTo(w, h / 2)
        ..lineTo(w - r, h)
        ..lineTo(r, h)
        ..lineTo(0, h / 2)
        ..close();
    case BentukTagUser.lengkung:
      final r = h * .5;
      path
        ..moveTo(r, 0)
        ..lineTo(w - r, 0)
        ..quadraticBezierTo(w + r * .35, h * .5, w - r * .4, h)
        ..lineTo(r * .4, h)
        ..quadraticBezierTo(-r * .35, h * .5, r, 0)
        ..close();
  }
  return path;
}

// ----------------------------------------------------------------- widget --

/// Pita tag peran (`TagDevBanner` Kotlin): pendar berdenyut, gradien
/// mengalir (periode cermin), pantulan kaca, kilau menyapu, garis tepi
/// berlari. [fontSize] menentukan skala konteks: chat ±10.5, profil ±11,
/// bawaan 8.5. Padding `7 + padUjung*(fontSize+7)` horizontal, 2 vertikal.
class TagUserBanner extends StatefulWidget {
  const TagUserBanner({
    super.key,
    required this.gaya,
    this.teks = 'DEVELOPER',
    this.fontSize = 8.5,
    this.animasi = true,
  });

  factory TagUserBanner.dariKode(
    String kode, {
    Key? key,
    String teks = 'DEVELOPER',
    double fontSize = 8.5,
    bool animasi = true,
  }) => TagUserBanner(
    key: key,
    gaya: gayaTagUser(kode),
    teks: teks,
    fontSize: fontSize,
    animasi: animasi,
  );

  final GayaTagUser gaya;
  final String teks;
  final double fontSize;
  final bool animasi;

  @override
  State<TagUserBanner> createState() => _TagUserBannerState();
}

class _TagUserBannerState extends State<TagUserBanner> {
  late final PutaranHemat _c = PutaranHemat(
    duration: const Duration(milliseconds: 6000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.senyap = !TickerMode.of(context);
    final jalan = widget.animasi && hiasanBergerak(context);
    if (jalan && !_c.isAnimating) {
      _c.repeat();
    } else if (!jalan && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gaya = widget.gaya;
    final tinggi = widget.fontSize + 7;
    final padUjung = tinggi * gaya.bentuk.padUjung;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.isAnimating ? _c.value : .08;
          return CustomPaint(painter: _PitaPainter(gaya, t), child: child);
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(7 + padUjung, 2, 7 + padUjung, 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (gaya.ikon.ikon case final ikon?) ...[
                Icon(ikon, size: widget.fontSize + 1.5, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  widget.teks,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: widget.fontSize,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                    height: 1.2,
                    shadows: const [
                      Shadow(
                        color: Color(0x8C000000),
                        offset: Offset(0, 1.5),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PitaPainter extends CustomPainter {
  _PitaPainter(this.gaya, this.t);
  final GayaTagUser gaya;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = pathBentukTag(gaya.bentuk, size);
    final warna = gaya.warna.warna;
    final tema = gaya.tema?.id == 'klasik' ? null : gaya.tema;
    final kedua = warnaPasanganTag(warna, tema);
    // Kotlin kini menyamakan Admin/Developer: kuat pendar tetap .42.
    const kuatPendar = .42;
    final napas = .5 + .5 * math.sin(2 * math.pi * t * 3);

    for (final (tebal, a) in [(6.0, .10), (3.5, .20), (1.8, .38)]) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = tebal
          ..color = Color.lerp(warna, kedua, napas)!.withValues(
            alpha: (a * kuatPendar * (.55 + .45 * napas)).clamp(0, 1),
          ),
      );
    }

    final geser = t * 2 * w;
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Color.lerp(warna, Colors.black, .12)!,
            Color.lerp(kedua, Colors.black, .18)!,
            Color.lerp(warna, kedua, .5)!,
          ],
          tileMode: TileMode.mirror,
          transform: _Geser(geser, w),
        ).createShader(Offset.zero & size),
    );

    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x57FFFFFF),
            Color(0x14FFFFFF),
            Colors.transparent,
            Color(0x2E000000),
          ],
          stops: [0, .5, .51, 1],
        ).createShader(Offset.zero & size),
    );
    final x = (t % 1) * (w * 2.4) - w * .7;
    canvas.drawLine(
      Offset(x + h * .5, -2),
      Offset(x - h * .5, h + 2),
      Paint()
        ..strokeWidth = h * .38
        ..color = Colors.white.withValues(alpha: .38),
    );
    canvas.restore();

    final terang = Color.lerp(warna, Colors.white, .45)!;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          colors: [Colors.white, terang.withValues(alpha: .75), kedua],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          tileMode: TileMode.mirror,
          transform: _Geser(-geser, w * .5),
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_PitaPainter old) => old.gaya != gaya || old.t != t;
}

/// Geser gradien sejauh [dx] dengan periode [periode] (tile cermin/ulang).
class _Geser extends GradientTransform {
  const _Geser(this.dx, this.periode);
  final double dx, periode;
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx % (periode * 2), 0, 0);
}

/// Centang verifikasi + bingkai gaya (`DevBadge`/`DevBadgeFrame`).
class CentangUser extends StatelessWidget {
  const CentangUser({
    super.key,
    required this.warna,
    this.ukuran = 15,
    this.bingkai,
  });
  final Color warna;
  final double ukuran;
  final BingkaiTagUser? bingkai;

  @override
  Widget build(BuildContext context) {
    final ikon = Icon(KyoraIcons.verified, size: ukuran, color: warna);
    if (bingkai == null || bingkai == BingkaiTagUser.bawaan) return ikon;
    final kotak = ukuran * 1.15;
    return SizedBox(
      width: kotak,
      height: kotak,
      child: CustomPaint(
        painter: _BingkaiCentangPainter(bingkai!, warna),
        child: Center(child: ikon),
      ),
    );
  }
}

class _BingkaiCentangPainter extends CustomPainter {
  _BingkaiCentangPainter(this.gaya, this.warna);
  final BingkaiTagUser gaya;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final tengah = size.center(Offset.zero);
    final r = size.shortestSide / 2 * .92;
    Paint garis(Color c, double tebal) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal
      ..color = c;
    switch (gaya) {
      case BingkaiTagUser.bawaan:
        break;
      case BingkaiTagUser.glow:
        canvas.drawCircle(
          tengah,
          r,
          Paint()
            ..color = warna.withValues(alpha: .45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
        canvas.drawCircle(tengah, r, garis(warna.withValues(alpha: .55), 1));
      case BingkaiTagUser.cincin:
        canvas.drawCircle(tengah, r, garis(warna.withValues(alpha: .8), 1));
        canvas.drawCircle(
          tengah,
          r * .78,
          garis(warna.withValues(alpha: .45), .8),
        );
      case BingkaiTagUser.orbit:
        canvas.drawCircle(tengah, r, garis(warna.withValues(alpha: .35), .8));
        for (final sudut in [.6, .6 + math.pi]) {
          canvas.drawCircle(
            tengah + Offset(math.cos(sudut) * r, math.sin(sudut) * r),
            1.6,
            Paint()..color = warna,
          );
        }
      case BingkaiTagUser.berlian:
        final p = Path()
          ..moveTo(tengah.dx, tengah.dy - r)
          ..lineTo(tengah.dx + r, tengah.dy)
          ..lineTo(tengah.dx, tengah.dy + r)
          ..lineTo(tengah.dx - r, tengah.dy)
          ..close();
        canvas.drawPath(p, garis(warna.withValues(alpha: .8), 1));
      case BingkaiTagUser.api:
        for (var i = 0; i < 8; i++) {
          final a = i / 8 * 2 * math.pi;
          final dari =
              tengah + Offset(math.cos(a) * r * .82, math.sin(a) * r * .82);
          final ke =
              tengah + Offset(math.cos(a) * r * 1.02, math.sin(a) * r * 1.02);
          canvas.drawLine(
            dari,
            ke,
            garis(const Color(0xFFF97316).withValues(alpha: .85), 1.4)
              ..strokeCap = StrokeCap.round,
          );
        }
      case BingkaiTagUser.aurora:
        canvas.drawCircle(
          tengah,
          r,
          garis(Colors.white, 1.4)
            ..shader = const SweepGradient(
              colors: [
                Color(0xFFFBBF24),
                Color(0xFF8B5CF6),
                Color(0xFF22D3EE),
                Color(0xFFF43F5E),
                Color(0xFFFBBF24),
              ],
            ).createShader(Offset.zero & size),
        );
      case BingkaiTagUser.kaisar:
        const emas = Color(0xFFFFD54A);
        canvas.drawCircle(tengah, r, garis(emas, 1.4));
        canvas.drawCircle(
          tengah,
          r * .8,
          garis(emas.withValues(alpha: .55), .8),
        );
        for (var i = 0; i < 4; i++) {
          final a = i / 4 * 2 * math.pi - math.pi / 2;
          canvas.drawCircle(
            tengah + Offset(math.cos(a) * r, math.sin(a) * r),
            1.5,
            Paint()..color = emas,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_BingkaiCentangPainter old) =>
      old.gaya != gaya || old.warna != warna;
}

/// Pita lencana peran siap pakai; kosong bila tidak ada lencana.
class LencanaPeranUser extends StatelessWidget {
  const LencanaPeranUser({
    super.key,
    this.developer = false,
    this.admin = false,
    this.tag = '',
    this.devTagStyle = '',
    this.adminTagStyle = '',
    this.fontSize = 10.5,
    this.tampilkanSemua = false,
    this.animasi = true,
  });
  final bool developer, admin, tampilkanSemua, animasi;
  final String tag, devTagStyle, adminTagStyle;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final lencana = lencanaPeranUntuk(
      developer: developer,
      admin: admin,
      tag: tag,
      devTagStyle: devTagStyle,
      adminTagStyle: adminTagStyle,
      tampilkanSemua: tampilkanSemua,
    );
    if (lencana == null) return const SizedBox.shrink();
    return EfekKetuk(
      warna: Theme.of(context).colorScheme.primary,
      child: TagUserBanner.dariKode(
        lencana.kode,
        teks: lencana.teks,
        fontSize: fontSize,
        animasi: animasi,
      ),
    );
  }
}

/// Nama + centang (`NamaBercentang` Kotlin): nama berwarna gacha dari
/// [avatarFrame] (`nc=…`) bila ada, selain itu [warna]; centang berjarak 3,
/// ukuran `fontSize + 2.5`.
class NamaBercentangUser extends StatelessWidget {
  const NamaBercentangUser({
    super.key,
    required this.nama,
    this.centang,
    this.bingkai,
    this.avatarFrame = '',
    this.warna = Colors.white,
    this.fontSize = 12,
    this.fontWeight = FontWeight.w700,
    this.textAlign,
  });
  final String nama, avatarFrame;
  final Color? centang;
  final BingkaiTagUser? bingkai;
  final Color warna;
  final double fontSize;
  final FontWeight fontWeight;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: NamaWarna(
          nama,
          id: idWarnaNama(avatarFrame),
          cadangan: warna,
          ukuran: fontSize,
          fontWeight: fontWeight,
          textAlign: textAlign,
        ),
      ),
      if (centang != null) ...[
        const SizedBox(width: 3),
        CentangUser(warna: centang!, ukuran: fontSize + 2.5, bingkai: bingkai),
      ],
    ],
  );
}
