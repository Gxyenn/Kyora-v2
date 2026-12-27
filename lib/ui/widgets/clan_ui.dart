import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/lencana_pengguna.dart';
import '../theme.dart';
import 'clan_emblem_data.dart';

const emasClan = Color(0xFFF5B301);

/// Aksen halaman clan: selalu ikut tema aktif.
Color get biruClan => K.accent;

// ---------------------------------------------------------------------------
// Bahasa desain overhaul clan & ekonomi: latar ungu-navy berbintang (backdrop
// bersama), kartu solid radius 28–32, tipografi besar, chip/tab/CTA pil ungu
// elektrik (aksen aktif), emas untuk peringkat/VIP, oranye untuk gift.
// Semua warna diturunkan dari token `K.*` supaya 8 aksen tema tetap jalan.
// ---------------------------------------------------------------------------
abstract final class Foto {
  /// Radius kartu besar / kartu dalam.
  static const double radiusKartu = 30;
  static const double radiusDalam = 28;

  /// Oranye gift (satu-satunya warna baru; emas memakai `K.gold`).
  static const Color oranyeGift = Color(0xFFFF8A2A);

  /// Permukaan kartu solid ungu-navy: aksen aktif di atas latar atas,
  /// bukan kaca putih tipis.
  static Color get kartu =>
      Color.alphaBlend(K.accent.withValues(alpha: .10), K.latarAtas);

  /// Kartu di dalam kartu / baris sekunder, sedikit lebih gelap.
  static Color get kartuDalam =>
      Color.alphaBlend(K.accent.withValues(alpha: .07), K.latarTengah);

  /// Garis tepi halus berwarna aksen.
  static Color get garis => K.accent.withValues(alpha: .22);

  /// Dekorasi kartu solid standar area ini.
  static BoxDecoration dekorKartu({
    Color? warna,
    double radius = radiusKartu,
    bool bergaris = true,
  }) => BoxDecoration(
    color: warna ?? kartu,
    borderRadius: BorderRadius.circular(radius),
    border: bergaris ? Border.all(color: garis) : null,
  );

  /// Judul layar/bagian besar 26–32 w800.
  static TextStyle judul([double ukuran = 28]) => TextStyle(
    color: K.text,
    fontSize: ukuran,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.15,
  );

  /// Nama clan/pengguna/paket 17–19 w800.
  static TextStyle nama([double ukuran = 18]) => TextStyle(
    color: K.text,
    fontSize: ukuran,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
    height: 1.2,
  );

  /// Angka statistik/harga 20–24 w800.
  static TextStyle angka([double ukuran = 22, Color warna = K.text]) =>
      TextStyle(
        color: warna,
        fontSize: ukuran,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        height: 1.1,
      );

  /// Label kapital kecil ber-letter-spacing.
  static TextStyle label([Color warna = K.muted]) => TextStyle(
    color: warna,
    fontSize: 11,
    fontWeight: FontWeight.w800,
    letterSpacing: 1.4,
    height: 1.2,
  );

  /// Meta sekunder di bawah nama.
  static TextStyle meta([double ukuran = 12.5]) => TextStyle(
    color: K.muted,
    fontSize: ukuran,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );
}

/// Label kapital letter-spaced (mis. `EXP TOTAL`, `VIP`).
class FotoLabel extends StatelessWidget {
  const FotoLabel(this.teks, {super.key, this.warna = K.muted});
  final String teks;
  final Color warna;

  @override
  Widget build(BuildContext context) => Text(
    teks.toUpperCase(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Foto.label(warna),
  );
}

/// Ketuk dengan press-scale lembut 220ms (mengecil ke 0.97), menghormati
/// reduced motion. Skala digerakkan [Listener] supaya tidak berebut arena
/// gestur dengan ketukan bersarang di dalam [child].
class FotoTekan extends StatefulWidget {
  const FotoTekan({
    super.key,
    required this.onTap,
    required this.child,
    this.aktif = true,
  });
  final VoidCallback? onTap;
  final Widget child;
  final bool aktif;

  @override
  State<FotoTekan> createState() => _FotoTekanState();
}

class _FotoTekanState extends State<FotoTekan> {
  bool _ditekan = false;

  bool get _bisa => widget.aktif && widget.onTap != null;

  void _atur(bool v) {
    if (_bisa && _ditekan != v) setState(() => _ditekan = v);
  }

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: _bisa,
      child: Listener(
        onPointerDown: (_) => _atur(true),
        onPointerUp: (_) => _atur(false),
        onPointerCancel: (_) => _atur(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _bisa ? widget.onTap : null,
          child: AnimatedScale(
            scale: _ditekan && !diam ? 0.97 : 1,
            duration: diam ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

Color warnaHexClan(String hex, [Color cadangan = const Color(0xFF7052E8)]) {
  final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return v == null || hex.length != 7 ? cadangan : Color(0xFF000000 | v);
}

/// Warna cadangan style badge ke-[indeks] (`warnaTingkatClan` Kotlin).
Color warnaTierClan(int indeks) => warnaHexClan(
  warnaTierClanHex[indeks.clamp(0, warnaTierClanHex.length - 1)],
  const Color(0xFF64748B),
);

/// Tingkat emblem gacha dari awalannya: `l_…` Legendaris, `m_…` Mythic
/// (`tingkatDariEmblem` GayaWarnaClan.kt).
String? tingkatEmblemClan(String emblem) {
  final k = emblem.trim().toLowerCase();
  if (k.length > 2 && k[2].contains(RegExp(r'\d'))) {
    if (k.startsWith('l_')) return 'L';
    if (k.startsWith('m_')) return 'M';
  }
  return null;
}

/// Gaya warna pita Legendaris/Mythic (`GayaWarnaClan.kt`): gradasi mengalir
/// digambar aplikasi dari tabel ini, kunci = hex warna gacha huruf besar.
class _GayaWarna {
  const _GayaWarna(
    this.tingkat,
    this.warna,
    this.durasiMs, {
    this.denyut = false,
    this.kilau = Colors.white,
  });
  final String tingkat;
  final List<Color> warna;
  final int durasiMs;
  final bool denyut;
  final Color kilau;
}

Color _hx(int hex) => Color(0xFF000000 | hex);

final _gayaWarnaClan = <String, _GayaWarna>{
  // Legendaris
  '#FFC933': _GayaWarna(
    'L',
    [_hx(0x8A5A00), _hx(0xFFC933), _hx(0xFFF3B0), _hx(0xFFC933), _hx(0xB87800)],
    3400,
    kilau: _hx(0xFFFBE0),
  ),
  '#FFA726': _GayaWarna('L', [
    _hx(0xFFD54A),
    _hx(0xFF8F1F),
    _hx(0xE0243C),
    _hx(0xFF8F1F),
    _hx(0xFFD54A),
  ], 3600),
  '#3D7BFF': _GayaWarna(
    'L',
    [_hx(0x0B2A8A), _hx(0x3D7BFF), _hx(0xB8E6FF), _hx(0x3D7BFF), _hx(0x0B2A8A)],
    3400,
    kilau: _hx(0xE6F6FF),
  ),
  '#1FD18B': _GayaWarna('L', [
    _hx(0x04654A),
    _hx(0x1FD18B),
    _hx(0xFFE08A),
    _hx(0x1FD18B),
    _hx(0x04654A),
  ], 3500),
  '#FF3355': _GayaWarna(
    'L',
    [_hx(0x6E0720), _hx(0xFF3355), _hx(0xFFB3C0), _hx(0xFF3355), _hx(0x6E0720)],
    3200,
    kilau: _hx(0xFFE3E8),
  ),
  '#A66BFF': _GayaWarna('L', [
    _hx(0x3B1486),
    _hx(0xA66BFF),
    _hx(0xE9D5FF),
    _hx(0xA66BFF),
    _hx(0x3B1486),
  ], 3600),
  '#CFE3FF': _GayaWarna(
    'L',
    [_hx(0x7C8BA6), _hx(0xCFE3FF), _hx(0xFFFFFF), _hx(0xCFE3FF), _hx(0x7C8BA6)],
    3000,
    kilau: _hx(0xFFFFFF),
  ),
  '#F4A58A': _GayaWarna('L', [
    _hx(0xB4553F),
    _hx(0xF4A58A),
    _hx(0xFFE3D6),
    _hx(0xF4A58A),
    _hx(0xB4553F),
  ], 3600),
  '#3CF2C5': _GayaWarna('L', [
    _hx(0x0EA37F),
    _hx(0x3CF2C5),
    _hx(0x6A8CFF),
    _hx(0xB66BFF),
    _hx(0x3CF2C5),
  ], 4000),
  '#D9A441': _GayaWarna(
    'L',
    [_hx(0x14110C), _hx(0x5B4216), _hx(0xD9A441), _hx(0xFFE08A), _hx(0x14110C)],
    3800,
    kilau: _hx(0xFFE8A8),
  ),
  '#6FE3F2': _GayaWarna('L', [
    _hx(0x1580A0),
    _hx(0x6FE3F2),
    _hx(0xFFFFFF),
    _hx(0x6FE3F2),
    _hx(0x1580A0),
  ], 3200),
  '#FF7A59': _GayaWarna('L', [
    _hx(0xFFB347),
    _hx(0xFF7A59),
    _hx(0xE040A0),
    _hx(0x7B3FE4),
    _hx(0xFF7A59),
  ], 4000),
  '#FFBF00': _GayaWarna('L', [
    _hx(0x735600),
    _hx(0xFFBF00),
    _hx(0xFFE9A6),
    _hx(0xFFBF00),
    _hx(0x735600),
  ], 3200),
  '#1565FF': _GayaWarna('L', [
    _hx(0x092D73),
    _hx(0x1565FF),
    _hx(0xADC9FF),
    _hx(0x1565FF),
    _hx(0x092D73),
  ], 3350),
  '#D6002A': _GayaWarna('L', [
    _hx(0x600013),
    _hx(0xD6002A),
    _hx(0xF1A6B4),
    _hx(0xD6002A),
    _hx(0x600013),
  ], 3500),
  '#00B87A': _GayaWarna('L', [
    _hx(0x005337),
    _hx(0x00B87A),
    _hx(0xA6E6D0),
    _hx(0x00B87A),
    _hx(0x005337),
  ], 3650),
  '#8A2BE2': _GayaWarna('L', [
    _hx(0x3E1366),
    _hx(0x8A2BE2),
    _hx(0xD6B5F5),
    _hx(0x8A2BE2),
    _hx(0x3E1366),
  ], 3800),
  // Mythic
  '#7B2FFF': _GayaWarna(
    'M',
    [_hx(0x2A0B6E), _hx(0x7B2FFF), _hx(0xE040FB), _hx(0x22D3EE), _hx(0x7B2FFF)],
    2400,
    denyut: true,
  ),
  '#FF4D2E': _GayaWarna(
    'M',
    [_hx(0x1A0505), _hx(0xE0200F), _hx(0xFF6A00), _hx(0xFFD24A), _hx(0xE0200F)],
    2200,
    denyut: true,
    kilau: _hx(0xFFE08A),
  ),
  '#FF4DA6': _GayaWarna(
    'M',
    [
      _hx(0xFF4DA6),
      _hx(0xFFB020),
      _hx(0x4ADE80),
      _hx(0x38BDF8),
      _hx(0xA855F7),
      _hx(0xFF4DA6),
    ],
    2600,
    denyut: true,
  ),
  '#FFF1A8': _GayaWarna(
    'M',
    [_hx(0xFFFFFF), _hx(0xFFE680), _hx(0xFFB020), _hx(0x7DF9FF), _hx(0xFFFFFF)],
    2400,
    denyut: true,
    kilau: _hx(0xFFFFFF),
  ),
  '#00F0FF': _GayaWarna(
    'M',
    [_hx(0x0A2A8F), _hx(0x00F0FF), _hx(0xFFFFFF), _hx(0xFF2BD6), _hx(0x00F0FF)],
    2000,
    denyut: true,
  ),
  '#FFB000': _GayaWarna(
    'M',
    [_hx(0x08050A), _hx(0x3A2300), _hx(0xFFB000), _hx(0xFFF2B0), _hx(0x08050A)],
    2600,
    denyut: true,
    kilau: _hx(0xFFF2B0),
  ),
  '#B8F2FF': _GayaWarna(
    'M',
    [
      _hx(0xFF8AD8),
      _hx(0xB8F2FF),
      _hx(0xFFF59E),
      _hx(0x9FFFC6),
      _hx(0xC4A8FF),
      _hx(0xFF8AD8),
    ],
    2400,
    denyut: true,
  ),
  '#FF6B35': _GayaWarna(
    'M',
    [_hx(0xC1121F), _hx(0xFF6B35), _hx(0xFFD60A), _hx(0xFFFFFF), _hx(0xFF6B35)],
    2200,
    denyut: true,
    kilau: _hx(0xFFF3B0),
  ),
};

/// Tingkat gaya warna mewah untuk hex warna gacha (`L`/`M`), atau `null`
/// bila warna biasa.
String? tingkatGayaWarnaClan(String hex) =>
    _gayaWarnaClan[hex.trim().toUpperCase()]?.tingkat;

/// Ornamen badge clan untuk satu style + kelangkaan emblem/warna, persis
/// ambang `LencanaClanBadge` Kotlin: tingkat = min(indeks style, 4);
/// kilau & mahkota mulai tingkat 2, permata ujung tingkat 3, sayap emas
/// tingkat 4; Legendaris/Mythic/Imortal menaikkan semuanya.
({
  int tingkat,
  bool kilauPita,
  bool mahkota,
  bool permataUjung,
  bool sayapEmas,
  bool cincinBerputar,
  bool gradasiMengalir,
  bool imortal,
  bool mythic,
  bool legendaris,
})
ornamenBadgeClan({
  required int indeksStyle,
  String emblem = '',
  String warnaHex = '',
}) {
  final tingkat = indeksStyle.clamp(0, 19).clamp(0, 4);
  final e = emblem.trim().toLowerCase();
  final hex = warnaHex.trim().toUpperCase();
  final gaya = _gayaWarnaClan[hex];
  final imortal =
      e.startsWith('imortal') ||
      e.startsWith('e_') ||
      hex == '#00E5FF' ||
      hex == '#7DF9FF';
  final mythic =
      !imortal &&
      (e == 'phoenix' ||
          e == 'naga' ||
          hex == '#BE123C' ||
          hex == '#581C87' ||
          hex == '#FF4D6D' ||
          gaya?.tingkat == 'M' ||
          tingkatEmblemClan(e) == 'M');
  final legendaris =
      !imortal &&
      !mythic &&
      (hex == '#D97706' ||
          hex == '#92400E' ||
          hex == '#1E40AF' ||
          hex == '#F59E0B' ||
          gaya?.tingkat == 'L' ||
          tingkatEmblemClan(e) == 'L');
  final mewah = imortal || mythic || legendaris;
  return (
    tingkat: tingkat,
    kilauPita: tingkat >= 2 || mewah,
    mahkota: tingkat >= 2 || mewah,
    permataUjung: tingkat >= 3 || mewah,
    sayapEmas: tingkat >= 4 || imortal || mythic,
    cincinBerputar: tingkat >= 3 || mewah,
    gradasiMengalir: gaya != null || mewah,
    imortal: imortal,
    mythic: mythic,
    legendaris: legendaris,
  );
}

/// 2434 -> 2.434
String ribuan(int n) =>
    '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// Pembaca path SVG (M L H V C S Q T A Z) untuk gambar emblem.
Path bacaPath(String d) {
  final t = RegExp(
    r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)',
  ).allMatches(d).map((m) => m[0]!).toList();
  final p = Path()..fillType = PathFillType.evenOdd;
  var i = 0;
  var cmd = '';
  var cur = Offset.zero, awal = Offset.zero, kontrol = Offset.zero;
  var sebelum = '';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    if (RegExp(r'[A-Za-z]').hasMatch(t[i])) cmd = t[i++];
    final rel = cmd == cmd.toLowerCase();
    final c = cmd.toUpperCase();
    Offset titik() {
      final o = Offset(n(), n());
      return rel ? cur + o : o;
    }

    // Titik kontrol pertama untuk S/T: cerminan kontrol sebelumnya.
    Offset cermin(String keluarga) =>
        keluarga.contains(sebelum) ? cur * 2 - kontrol : cur;
    switch (c) {
      case 'M':
        cur = awal = titik();
        p.moveTo(cur.dx, cur.dy);
        cmd = rel ? 'l' : 'L';
      case 'L':
        cur = titik();
        p.lineTo(cur.dx, cur.dy);
      case 'H':
        cur = Offset(n() + (rel ? cur.dx : 0), cur.dy);
        p.lineTo(cur.dx, cur.dy);
      case 'V':
        cur = Offset(cur.dx, n() + (rel ? cur.dy : 0));
        p.lineTo(cur.dx, cur.dy);
      case 'C' || 'S':
        final a = c == 'C' ? titik() : cermin('CS');
        final b = titik();
        final e = titik();
        p.cubicTo(a.dx, a.dy, b.dx, b.dy, e.dx, e.dy);
        kontrol = b;
        cur = e;
      case 'Q' || 'T':
        final a = c == 'Q' ? titik() : cermin('QT');
        final e = titik();
        p.quadraticBezierTo(a.dx, a.dy, e.dx, e.dy);
        kontrol = a;
        cur = e;
      case 'A':
        final r = Radius.elliptical(n(), n());
        final putar = n();
        final besar = n() != 0;
        final jarum = n() != 0;
        cur = titik();
        p.arcToPoint(
          cur,
          radius: r,
          rotation: putar,
          largeArc: besar,
          clockwise: jarum,
        );
      case 'Z':
        p.close();
        cur = awal;
      default:
        return p;
    }
    sebelum = c;
  }
  return p;
}

/// Motif emblem efektif: kode gacha tanpa gambar path sendiri dipetakan ke
/// motif bernama seperti `GambarEmblemMedali` Kotlin; style 5–19 memakai
/// bentuk tertinggi (mahkota); kode tak dikenal jatuh ke motif tier-nya,
/// bukan bintang.
String _motifEmblem(String emblem, int indeksStyle) {
  final kode = emblem.trim().toLowerCase();
  if (kode.isEmpty) {
    return indeksStyle >= 5 ? 'mahkota' : kodeTierClan[indeksStyle];
  }
  if (gambarEmblem.containsKey(kode)) return kode;
  final n = int.tryParse(kode.split('_').last);
  if (n != null && kode.contains('_')) {
    const daftar = {
      'b': [
        'perisai',
        'roh',
        'bintang',
        'bulan',
        'pedang',
        'api',
        'salib',
        'sayap',
        'kristal',
        'serigala',
        'katana',
        'singa',
      ],
      'e': [
        'imortal_aurora',
        'imortal_naga',
        'naga',
        'phoenix',
        'katana',
        'sayap',
        'mahkota',
        'kristal',
        'serigala',
        'singa',
      ],
      'l': [
        'naga',
        'phoenix',
        'mahkota',
        'sayap',
        'katana',
        'singa',
        'serigala',
        'kristal',
        'pedang',
        'salib',
      ],
      'm': [
        'imortal_naga',
        'phoenix',
        'mahkota',
        'imortal_aurora',
        'katana',
        'singa',
      ],
    };
    final list = daftar[kode.split('_').first];
    if (list != null) return list[(n - 1).clamp(0, 1 << 30) % list.length];
  }
  if (kodeTierClan.contains(kode)) {
    return indeksStyleClanDariKode(kode) >= 5 ? 'mahkota' : kode;
  }
  return kode;
}

void _kilauEmpat(Canvas canvas, Offset pusat, double jari, Color warna) {
  if (jari <= 0) return;
  final tipis = jari * .24;
  final p = Path()
    ..moveTo(pusat.dx, pusat.dy - jari)
    ..lineTo(pusat.dx + tipis, pusat.dy - tipis)
    ..lineTo(pusat.dx + jari, pusat.dy)
    ..lineTo(pusat.dx + tipis, pusat.dy + tipis)
    ..lineTo(pusat.dx, pusat.dy + jari)
    ..lineTo(pusat.dx - tipis, pusat.dy + tipis)
    ..lineTo(pusat.dx - jari, pusat.dy)
    ..lineTo(pusat.dx - tipis, pusat.dy - tipis)
    ..close();
  canvas.drawPath(p, Paint()..color = warna);
}

/// Gambar motif emblem di pusat medali (`GambarEmblemMedali` Kotlin,
/// disederhanakan: bentuk-bentuk pokoknya sama, detail denyut dikurangi).
void _gambarMotif(
  Canvas canvas,
  String motif,
  Offset pusat,
  double r,
  Color warna,
  double denyut,
) {
  final terang = Color.lerp(warna, Colors.white, .48)!;
  final gelap = Color.lerp(warna, Colors.black, .32)!;
  const emas = Color(0xFFFFCA45);
  const cyan = Color(0xFF7DF9FF);
  final cx = pusat.dx, cy = pusat.dy;
  Paint grad(List<Color> warnaGrad) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: warnaGrad,
    ).createShader(Rect.fromCircle(center: pusat, radius: r));
  Path poli(List<double> t) {
    final p = Path()..moveTo(cx + t[0] * r, cy + t[1] * r);
    for (var i = 2; i < t.length; i += 2) {
      p.lineTo(cx + t[i] * r, cy + t[i + 1] * r);
    }
    return p..close();
  }

  final data = gambarEmblem[motif];
  if (data != null) {
    canvas.save();
    canvas.translate(cx - r, cy - r);
    canvas.scale(r * 2 / 24);
    canvas.drawPath(
      bacaPath(data),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [terang, warna, gelap],
        ).createShader(const Rect.fromLTWH(0, 0, 24, 24)),
    );
    canvas.restore();
    return;
  }
  switch (motif) {
    case 'imortal_aurora':
      for (final arah in [-1.0, 1.0]) {
        canvas.drawPath(
          poli([
            0,
            .25,
            arah * .95,
            -.48,
            arah * .62,
            .05,
            arah * .85,
            .28,
            arah * .3,
            .52,
          ]),
          grad([Colors.white, cyan, const Color(0xFF7052E8)]),
        );
      }
      _kilauEmpat(canvas, pusat, r * (.56 + .12 * denyut), Colors.white);
      canvas.drawCircle(pusat, r * .18, Paint()..color = cyan);
    case 'imortal_naga' || 'naga' || 'naga_surya':
      final p = Path()
        ..moveTo(cx - r * .72, cy + r * .62)
        ..cubicTo(
          cx - r * .8,
          cy - r * .12,
          cx - r * .3,
          cy - r * .8,
          cx + r * .26,
          cy - r * .86,
        )
        ..lineTo(cx + r * .04, cy - r * .44)
        ..lineTo(cx + r * .68, cy - r * .5)
        ..lineTo(cx + r * .34, cy - r * .14)
        ..lineTo(cx + r * .86, cy + r * .08)
        ..lineTo(cx + r * .28, cy + r * .36)
        ..lineTo(cx + r * .56, cy + r * .5)
        ..cubicTo(
          cx + r * .12,
          cy + r * .78,
          cx - r * .35,
          cy + r * .84,
          cx - r * .72,
          cy + r * .62,
        )
        ..close();
      canvas.drawPath(
        p,
        grad(
          motif == 'imortal_naga'
              ? [Colors.white, cyan, emas]
              : [terang, warna, gelap],
        ),
      );
      canvas.drawCircle(
        Offset(cx + r * .14, cy - r * .14),
        r * (.11 + .03 * denyut),
        Paint()..color = const Color(0xFFFF4D6D),
      );
    case 'serigala':
      canvas.drawPath(
        poli([
          0,
          .88,
          .56,
          .28,
          .82,
          -.1,
          .58,
          -.28,
          .68,
          -.88,
          .22,
          -.44,
          0,
          -.56,
          -.22,
          -.44,
          -.68,
          -.88,
          -.58,
          -.28,
          -.82,
          -.1,
          -.56,
          .28,
        ]),
        grad([terang, warna, gelap]),
      );
      final mata = Paint()
        ..color = Colors.white
        ..strokeWidth = r * .13
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - r * .38, cy - r * .08),
        Offset(cx - r * .14, cy + r * .04),
        mata,
      );
      canvas.drawLine(
        Offset(cx + r * .38, cy - r * .08),
        Offset(cx + r * .14, cy + r * .04),
        mata,
      );
    case 'katana':
      canvas.drawCircle(
        pusat,
        r * .68,
        Paint()..color = warna.withValues(alpha: .55),
      );
      final garis = Paint()
        ..strokeWidth = r * .16
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - r * .72, cy - r * .72),
        Offset(cx + r * .72, cy + r * .72),
        garis..color = Colors.white,
      );
      canvas.drawLine(
        Offset(cx + r * .72, cy - r * .72),
        Offset(cx - r * .72, cy + r * .72),
        garis..color = terang,
      );
      canvas.drawCircle(pusat, r * .18, Paint()..color = emas);
    case 'singa':
      final surai = Path();
      for (var i = 0; i < 16; i++) {
        final rad = i.isEven ? r * .94 : r * .66;
        final a = i * math.pi / 8 - math.pi / 2;
        final x = cx + math.cos(a) * rad, y = cy + math.sin(a) * rad;
        i == 0 ? surai.moveTo(x, y) : surai.lineTo(x, y);
      }
      canvas.drawPath(surai..close(), grad([emas, warna, gelap]));
      canvas.drawCircle(
        pusat,
        r * .44,
        Paint()..color = const Color(0xFF1A142B),
      );
      _kilauEmpat(canvas, pusat, r * .3, emas);
    case 'pedang' || 'pedang_suci' || 'perisai':
      canvas.drawPath(
        poli([0, -.9, .76, -.54, .66, .24, 0, .92, -.66, .24, -.76, -.54]),
        grad([terang, warna]),
      );
      if (motif == 'perisai') {
        _kilauEmpat(canvas, Offset(cx, cy - r * .04), r * .38, Colors.white);
      } else {
        final garis = Paint()
          ..color = Colors.white
          ..strokeWidth = r * .2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(cx, cy - r * .62),
          Offset(cx, cy + r * .58),
          garis,
        );
        canvas.drawLine(
          Offset(cx - r * .38, cy - r * .14),
          Offset(cx + r * .38, cy - r * .14),
          garis..strokeWidth = r * .18,
        );
      }
    case 'roh':
      final badan = Path()
        ..moveTo(cx, cy - r * .82)
        ..cubicTo(
          cx + r * .75,
          cy - r * .62,
          cx + r * .95,
          cy + r * .08,
          cx + r * .78,
          cy + r * .6,
        )
        ..cubicTo(
          cx + r * .52,
          cy + r * .88,
          cx - r * .52,
          cy + r * .88,
          cx - r * .78,
          cy + r * .6,
        )
        ..cubicTo(
          cx - r * .95,
          cy + r * .08,
          cx - r * .75,
          cy - r * .62,
          cx,
          cy - r * .82,
        )
        ..close();
      canvas.drawPath(badan, grad([terang, warna]));
      for (final arah in [-1.0, 1.0]) {
        canvas.drawCircle(
          Offset(cx + arah * r * .28, cy + r * .08),
          r * .13,
          Paint()..color = const Color(0xFF161326),
        );
        canvas.drawCircle(
          Offset(cx + arah * r * .25, cy + r * .04),
          r * .05,
          Paint()..color = Colors.white,
        );
      }
    case 'salib':
      canvas.drawCircle(
        pusat,
        r * .86,
        Paint()..color = warna.withValues(alpha: .38 + .18 * denyut),
      );
      final garis = Paint()
        ..color = emas
        ..strokeWidth = r * .22
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx, cy - r * .55),
        Offset(cx, cy + r * .68),
        garis,
      );
      canvas.drawLine(
        Offset(cx - r * .48, cy - r * .05),
        Offset(cx + r * .48, cy - r * .05),
        garis,
      );
      canvas.drawPath(
        poli([-.42, -.48, -.32, -.82, 0, -.62, .32, -.82, .42, -.48]),
        Paint()..color = Colors.white,
      );
    case 'api' || 'phoenix':
      final luar = Path()
        ..moveTo(cx, cy - r * (.92 + .08 * denyut))
        ..cubicTo(
          cx + r * .72,
          cy - r * .32,
          cx + r * .86,
          cy + r * .45,
          cx,
          cy + r * .92,
        )
        ..cubicTo(
          cx - r * .86,
          cy + r * .45,
          cx - r * .72,
          cy - r * .32,
          cx,
          cy - r * (.92 + .08 * denyut),
        )
        ..close();
      canvas.drawPath(luar, grad([emas, terang, warna]));
      final inti = Path()
        ..moveTo(cx, cy - r * .36)
        ..cubicTo(
          cx + r * .38,
          cy + r * .05,
          cx + r * .36,
          cy + r * .55,
          cx,
          cy + r * .82,
        )
        ..cubicTo(
          cx - r * .36,
          cy + r * .55,
          cx - r * .38,
          cy + r * .05,
          cx,
          cy - r * .36,
        )
        ..close();
      canvas.drawPath(
        inti,
        Paint()..color = Colors.white.withValues(alpha: .88),
      );
    case 'bulan':
      final sabit = Path()
        ..addOval(Rect.fromCircle(center: pusat, radius: r * .82));
      final potong = Path()
        ..addOval(Rect.fromLTWH(cx - r * .32, cy - r * .95, r * 1.37, r * 1.5));
      canvas.drawPath(
        Path.combine(PathOperation.difference, sabit, potong),
        grad([terang, warna]),
      );
      _kilauEmpat(
        canvas,
        Offset(cx + r * .34, cy - r * .22),
        r * .34,
        Colors.white,
      );
    case 'sayap':
      for (final arah in [-1.0, 1.0]) {
        final s = Path()
          ..moveTo(cx, cy + r * .45)
          ..cubicTo(
            cx + arah * r * .25,
            cy - r * .25,
            cx + arah * r * .65,
            cy - r * (.76 + .06 * denyut),
            cx + arah * r * .95,
            cy - r * .68,
          )
          ..lineTo(cx + arah * r * .68, cy - r * .18)
          ..lineTo(cx + arah * r * .88, cy + r * .02)
          ..lineTo(cx + arah * r * .52, cy + r * .26)
          ..cubicTo(
            cx + arah * r * .42,
            cy + r * .58,
            cx + arah * r * .18,
            cy + r * .68,
            cx,
            cy + r * .45,
          )
          ..close();
        canvas.drawPath(s, grad([Colors.white, terang, warna]));
      }
    case 'kristal':
      canvas.drawPath(
        poli([0, -.95, .72, 0, 0, .95, -.72, 0]),
        grad([Colors.white, terang, warna]),
      );
      _kilauEmpat(canvas, pusat, r * (.3 + .1 * denyut), Colors.white);
    case 'mahkota' || 'imperial':
      canvas.drawPath(
        poli([
          -.8,
          .58,
          -.86,
          -.34,
          -.32,
          .12,
          0,
          -.68,
          .32,
          .12,
          .86,
          -.34,
          .8,
          .58,
        ]),
        grad([Colors.white, emas, warna]),
      );
      canvas.drawCircle(
        Offset(cx, cy + r * .22),
        r * .12,
        Paint()..color = Colors.white.withValues(alpha: .6 + .4 * denyut),
      );
    case 'bintang' || 'bintang_nova':
      final p = Path();
      for (var i = 0; i < 10; i++) {
        final rad = i.isEven ? r * .92 : r * .42;
        final a = i * math.pi / 5 - math.pi / 2;
        final x = cx + math.cos(a) * rad, y = cy + math.sin(a) * rad;
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      canvas.drawPath(p..close(), grad([Colors.white, terang, warna]));
    default:
      // `bulat` (tier Dasar) dan kode tak dikenal: inti bundar bergradasi.
      canvas.drawCircle(
        pusat,
        r * .76,
        Paint()
          ..shader = RadialGradient(
            colors: [Colors.white, terang, warna],
          ).createShader(Rect.fromCircle(center: pusat, radius: r * .76)),
      );
  }
}

/// Warna pendamping ornamen tiap style (`OrnamenLevelClan.kt`).
const _pendampingOrnamen = [
  0xFF94A3B8,
  0xFF7DD3FC,
  0xFFFDE68A,
  0xFFA5F3FC,
  0xFFC4B5FD,
  0xFF60A5FA,
  0xFF86EFAC,
  0xFFFFB347,
  0xFFFFD166,
  0xFFF9A8D4,
  0xFF22D3EE,
  0xFF5EEAD4,
  0xFFFB923C,
  0xFFC084FC,
  0xFF818CF8,
  0xFFFFFFFF,
  0xFFF0ABFC,
  0xFFFDE047,
  0xFFFB7185,
  0xFF7DF9FF,
];

/// Ornamen medali khas style level (`gambarOrnamenLevel` Kotlin,
/// dipadatkan ke jari-jari luar [luar] supaya badge tetap setinggi
/// `tinggi` dan tidak menimpa baris chat/komentar).
void _gambarOrnamen(
  Canvas canvas,
  Offset pusat,
  double r,
  double luar,
  int level,
  double fase,
) {
  final lv = level.clamp(1, 1000);
  final gaya = indeksStyleClanDariLevel(lv);
  final pangkat = peringkatBadgeClanDariLevel(lv);
  final puncak = lv >= 1000;
  final warna = puncak ? const Color(0xFFFFD24A) : warnaTierClan(gaya);
  final terang = Color.lerp(warna, Colors.white, .6)!;
  final pendamping = Color(_pendampingOrnamen[gaya]);
  final ruang = luar - r;
  final tebal = math.max(1.0, r * .09);
  // Denyut jantung sederhana: dua hentakan per putaran.
  final u = (fase * 3) % 1;
  final d = math.exp(-math.pow(u - .12, 2) / .0056).clamp(0.0, 1.0).toDouble();
  Offset di(double derajat, double jarak) {
    final a = derajat * math.pi / 180;
    return pusat + Offset(math.cos(a) * jarak, math.sin(a) * jarak);
  }

  void cahaya(Offset o, double jari, Color isi, [double kuat = 1]) {
    canvas.drawCircle(
      o,
      jari * 2.4,
      Paint()
        ..shader = RadialGradient(
          colors: [
            isi.withValues(alpha: .55 * kuat),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: o, radius: jari * 2.4)),
    );
    canvas.drawCircle(o, jari, Paint()..color = isi.withValues(alpha: kuat));
    canvas.drawCircle(
      o,
      jari * .42,
      Paint()..color = Colors.white.withValues(alpha: .85 * kuat),
    );
  }

  Path selaput(double dasar, double amp, int gelombang, double putar) {
    final p = Path();
    for (var i = 0; i <= 72; i++) {
      final sudut = i * 5.0;
      final a = sudut * math.pi / 180;
      final j =
          dasar +
          amp * math.sin(a * gelombang + putar) +
          amp * .35 * math.sin(a * (gelombang + 2) - putar * 2);
      final o = di(sudut, j);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  void kelopak(
    double sudut,
    double dalam,
    double ujung,
    double lebar,
    Color isi,
  ) {
    final a = di(sudut, dalam);
    final p = Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(
        di(sudut - lebar, ujung).dx,
        di(sudut - lebar, ujung).dy,
        di(sudut, ujung * 1.03).dx,
        di(sudut, ujung * 1.03).dy,
      )
      ..quadraticBezierTo(
        di(sudut + lebar, ujung).dx,
        di(sudut + lebar, ujung).dy,
        a.dx,
        a.dy,
      )
      ..close();
    canvas.drawPath(p, Paint()..color = isi);
  }

  void busur(
    double jarak,
    double mulai,
    double sapu,
    Color isi, [
    double? lebar,
  ]) {
    canvas.drawArc(
      Rect.fromCircle(center: pusat, radius: jarak),
      mulai * math.pi / 180,
      sapu * math.pi / 180,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = lebar ?? tebal
        ..strokeCap = StrokeCap.round
        ..color = isi,
    );
  }

  // Pendar + dua selaput lentur berlawanan arah.
  final halo = luar * (1.02 + .1 * d);
  canvas.drawCircle(
    pusat,
    halo,
    Paint()
      ..shader = RadialGradient(
        colors: [
          warna.withValues(alpha: .4 + .3 * d),
          warna.withValues(alpha: .14),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: pusat, radius: halo)),
  );
  final gelombang = 3 + gaya % 5;
  final dasar = r + ruang * (.36 + .3 * d);
  final amp = ruang * (.09 + .06 * d);
  final s1 = selaput(dasar + ruang * .12, amp, gelombang, 2 * math.pi * fase);
  final s2 = selaput(dasar, amp * .8, gelombang + 1, -4 * math.pi * fase);
  canvas.drawPath(
    s1,
    Paint()..color = pendamping.withValues(alpha: .2 + .14 * d),
  );
  canvas.drawPath(
    s1,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal * .45
      ..color = pendamping.withValues(alpha: .75),
  );
  canvas.drawPath(s2, Paint()..color = warna.withValues(alpha: .42 + .2 * d));
  canvas.drawPath(
    s2,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal * .55
      ..color = terang.withValues(alpha: .9),
  );
  // Gelombang denyut lepas; makin tinggi peringkat makin banyak.
  for (var i = 0; i < 1 + pangkat ~/ 2; i++) {
    final uu = (fase * 3 - .12 - i * .16 + 2) % 1;
    final pudar = (1 - uu) * (1 - uu);
    canvas.drawCircle(
      pusat,
      r + ruang * 1.05 * uu,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tebal * (.25 + .9 * pudar)
        ..color = terang.withValues(alpha: .8 * pudar),
    );
  }
  // Ciri tiap style.
  final n = 3 + pangkat;
  final jarak = r + ruang * (.72 + .2 * d);
  switch (puncak ? 20 : gaya) {
    case 0: // Mutiara bernapas.
      for (var i = 0; i < pangkat; i++) {
        cahaya(
          di(fase * 360 + i * 360 / pangkat, jarak),
          tebal * (.55 + .35 * d),
          terang,
        );
      }
    case 1: // Lengkung pelindung.
      for (var i = 0; i < 3; i++) {
        busur(
          jarak,
          i * 120 + fase * 120,
          42 + pangkat * 6 + 24 * d,
          terang,
          tebal * (.9 + .7 * d),
        );
      }
    case 2: // Kunang-kunang bintang.
      for (var i = 0; i < n; i++) {
        _kilauEmpat(
          canvas,
          di(fase * 360 + i * 360 / n, jarak),
          r * (.1 + .1 * d),
          terang,
        );
      }
    case 3: // Tetes kristal.
      for (var i = 0; i < n + 3; i++) {
        kelopak(
          i * 360 / (n + 3),
          r,
          r + ruang * (.55 + .4 * d),
          9,
          terang.withValues(alpha: .75),
        );
      }
    case 4: // Dua komet mahkota.
      for (var i = 0; i < 2; i++) {
        for (var k = 0; k <= 7 + pangkat; k++) {
          cahaya(
            di(fase * 360 + i * 180 - k * 7, jarak),
            tebal * .8 * (1 - k / (9 + pangkat)),
            pendamping,
            1 - k / (10 + pangkat),
          );
        }
      }
    case 5: // Riak tetesan.
      for (var i = 0; i < n; i++) {
        final uu = (fase * 2 + i / n) % 1;
        canvas.drawCircle(
          di(i * 360 / n + 20, jarak),
          tebal * 3 * uu + tebal * .4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = tebal * .4
            ..color = pendamping.withValues(alpha: 1 - uu),
        );
      }
    case 6: // Kuncup daun.
      for (var i = 0; i < n + 2; i++) {
        final sudut = i * 360 / (n + 2) + fase * 360 / (n + 2);
        kelopak(
          sudut,
          r,
          r + ruang * (.5 + .45 * d),
          12 + 6 * d,
          pendamping.withValues(alpha: .85),
        );
      }
    case 7: // Nyala api lembut.
      for (var i = 0; i < n + 6; i++) {
        final sudut = i * 360 / (n + 6);
        kelopak(
          sudut,
          r,
          r + ruang * (.6 + .25 * d),
          13,
          warna.withValues(alpha: .7),
        );
        kelopak(
          sudut,
          r,
          r + ruang * (.4 + .15 * d),
          8,
          pendamping.withValues(alpha: .9),
        );
      }
    case 8: // Korona matahari.
      for (var i = 0; i < n * 2; i++) {
        kelopak(
          i * 180 / n + fase * 360 / n,
          r,
          r + ruang * (i.isEven ? .55 + .45 * d : .45 + .2 * d),
          7,
          (i.isEven ? pendamping : terang).withValues(alpha: .8),
        );
      }
    case 9: // Gelembung warna-warni.
      const pelangi = [
        Color(0xFFA5B4FC),
        Color(0xFFF9A8D4),
        Color(0xFF99F6E4),
        Color(0xFFFDE68A),
      ];
      for (var i = 0; i < n + 2; i++) {
        cahaya(
          di(i * 360 / (n + 2), jarak),
          r * (.07 + .035 * (i % 3)) * (1 + .3 * d),
          pelangi[i % 4],
        );
      }
    case 10: // Orbit elektron.
      for (var i = 0; i < 3; i++) {
        canvas.save();
        canvas.translate(pusat.dx, pusat.dy);
        canvas.rotate((i * 60 + fase * 120) * math.pi / 180);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: jarak * 2,
            height: r * 1.24,
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = tebal * .4
            ..color = pendamping.withValues(alpha: .55),
        );
        canvas.restore();
        final a = 2 * math.pi * (fase * 3 + i / 3);
        cahaya(
          pusat + Offset(math.cos(a) * jarak, math.sin(a) * r * .62),
          tebal * .9,
          terang,
        );
      }
    case 11: // Teratai mekar.
      for (var i = 0; i < n + 3; i++) {
        kelopak(
          i * 360 / (n + 3),
          r,
          r + ruang * (.55 + .45 * d),
          14 + 5 * d,
          warna.withValues(alpha: .8),
        );
        kelopak(
          i * 360 / (n + 3) + 180 / (n + 3),
          r,
          r + ruang * (.4 + .3 * d),
          10,
          terang.withValues(alpha: .8),
        );
      }
    case 12: // Bara naik.
      for (var i = 0; i < n * 2; i++) {
        final uu = (fase * 2 + i / (n * 2)) % 1;
        cahaya(
          di(90 + (i.isEven ? 1 : -1) * uu * 170, r + ruang * (.6 + .35 * uu)),
          r * .08 * (1 - uu * .6),
          pendamping,
          1 - uu * .7,
        );
      }
    case 13: // Kabut obsidian + inti ungu berputar masuk.
      canvas.drawPath(
        selaput(
          r + ruang * (.75 - .25 * d),
          ruang * .2,
          5,
          -6 * math.pi * fase,
        ),
        Paint()..color = const Color(0xFF1E1035).withValues(alpha: .6),
      );
      for (var i = 0; i < n; i++) {
        final uu = (fase * 2 + i / n) % 1;
        cahaya(
          di(i * 360 / n + uu * 160, r + ruang * (1.05 - uu)),
          tebal * .8,
          const Color(0xFFC084FC),
          math.sin(uu * math.pi).clamp(0, 1),
        );
      }
    case 14: // Pita aurora bergelombang.
      const warnaAurora = [
        Color(0xFF34D399),
        Color(0xFF818CF8),
        Color(0xFFF0ABFC),
      ];
      for (var k = 0; k < 2 + pangkat ~/ 3; k++) {
        canvas.drawPath(
          selaput(
            r + ruang * (.55 + .18 * k + .15 * d),
            ruang * .14,
            3 + k,
            2 * math.pi * fase * (k + 1),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = tebal * .8
            ..color = warnaAurora[k % 3].withValues(alpha: .8),
        );
      }
    case 15: // Kilatan nova.
      for (var i = 0; i < n + 4; i++) {
        cahaya(
          di(i * 360 / (n + 4) + fase * 90, r + ruang * (.3 + .7 * d)),
          tebal * (.4 + .7 * d),
          i.isEven ? terang : pendamping,
        );
      }
    case 16: // Lengan spiral galaksi.
      for (var lengan = 0; lengan < 3; lengan++) {
        for (var i = 0; i < 8 + pangkat; i++) {
          final uu = i / (8 + pangkat);
          cahaya(
            di(
              fase * 360 + lengan * 120 + uu * 140,
              r + ruang * uu * (.95 + .2 * d),
            ),
            r * .065 * (1 - uu * .6),
            i.isEven ? terang : pendamping,
            1 - uu * .5,
          );
        }
      }
    case 17: // Busur petir lentur.
      for (var i = 0; i < n; i++) {
        final mulai = i * 360 / n + fase * 360;
        var lama = di(mulai, r + ruang * .5);
        for (var k = 1; k <= 10; k++) {
          final baru = di(
            mulai + k * 4,
            r +
                ruang *
                    (.5 +
                        .45 * math.sin(k * .8 + 6 * math.pi * fase + i) * d +
                        .2 * d),
          );
          canvas.drawLine(
            lama,
            baru,
            Paint()
              ..strokeWidth = tebal * .55
              ..strokeCap = StrokeCap.round
              ..color = pendamping.withValues(alpha: .35 + .65 * d),
          );
          lama = baru;
        }
      }
    case 18: // Kipas fajar + surya mengitari.
      for (var i = 0; i <= n + 2; i++) {
        kelopak(
          180 + i * 180 / (n + 2),
          r,
          r + ruang * (.55 + .45 * d),
          9,
          (i.isEven ? warna : pendamping).withValues(alpha: .75),
        );
      }
      cahaya(
        di(90 + math.sin(2 * math.pi * fase) * 75, jarak),
        r * .11 * (1 + .3 * d),
        const Color(0xFFFDE68A),
      );
    default: // Abadi/puncak: sayap cahaya lembut.
      for (final sisi in [-1.0, 1.0]) {
        for (var i = 0; i < (puncak ? 6 : 3 + pangkat ~/ 2); i++) {
          final sudut = (sisi > 0 ? 0.0 : 180.0) - sisi * (48 - i * 17);
          kelopak(
            sudut,
            r * .95,
            r + ruang * (1.0 - i * .07 + .1 * d),
            11,
            (i.isEven ? terang : warna).withValues(alpha: .85),
          );
        }
      }
      if (puncak) {
        busur(jarak, fase * 360, 110, const Color(0xFF7DF9FF));
        busur(jarak, fase * 360 + 180, 110, const Color(0xFFFF7AB8));
        for (var i = 0; i < 6; i++) {
          _kilauEmpat(
            canvas,
            di(-fase * 360 + i * 60, r + ruang),
            r * (.14 + .12 * d),
            Colors.white,
          );
        }
      } else {
        for (var i = 0; i < n; i++) {
          cahaya(di(fase * 360 + i * 360 / n, jarak), tebal * .7, Colors.white);
        }
      }
  }
  // Cincin inti + satu titik menyala tiap level di dalam kelipatan 10.
  canvas.drawCircle(
    pusat,
    r * (1.05 + .03 * d),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal * (.45 + .55 * d)
      ..color = terang,
  );
  final titik = puncak ? 9 : lv % 10;
  for (var i = 0; i < titik; i++) {
    final sudut = 90 + (i - (titik - 1) / 2) * 13;
    canvas.drawCircle(
      di(sudut, r * 1.14),
      math.max(.6, r * .055) * (1 + .3 * d),
      Paint()..color = Colors.white.withValues(alpha: .65 + .35 * d),
    );
  }
}

/// Medali bulat berisi emblem; `mahkota` menambah mahkota emas di atasnya.
/// Emblem kosong/tak dikenal memakai motif tier ([tier]/[level]), bukan
/// bintang; warna cadangan ungu/slate lama diganti warna tier bila [tier]
/// disebut.
class MedaliEmblem extends StatelessWidget {
  const MedaliEmblem({
    super.key,
    required this.emblem,
    required this.warna,
    this.ukuran = 56,
    this.mahkota = false,
    this.tier = '',
    this.level = 1,
  });
  final String emblem;
  final Color warna;
  final double ukuran;
  final bool mahkota;
  final String tier;
  final int level;

  @override
  Widget build(BuildContext context) {
    final indeks = tier.trim().isEmpty
        ? indeksStyleClanDariLevel(level)
        : indeksStyleClanDariKode(tier);
    final warnaAktif =
        tier.trim().isNotEmpty &&
            (warna == const Color(0xFF7052E8) ||
                warna == const Color(0xFF64748B))
        ? warnaTierClan(indeks)
        : warna;
    return CustomPaint(
      size: Size(ukuran, ukuran * 1.25),
      painter: _Medali(
        _motifEmblem(emblem, indeks),
        warnaAktif,
        mahkota || indeks.clamp(0, 4) >= 2 && tier.trim().isNotEmpty,
      ),
    );
  }
}

class _Medali extends CustomPainter {
  _Medali(this.motif, this.warna, this.mahkota);
  final String motif;
  final Color warna;
  final bool mahkota;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final pusat = Offset(s / 2, size.height - s / 2);
    canvas.drawCircle(
      pusat,
      s * .48,
      Paint()..color = Color.lerp(warna, Colors.black, .68)!,
    );
    canvas.drawCircle(
      pusat,
      s * .46,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .075
        ..color = Color.lerp(warna, Colors.white, .5)!,
    );
    _gambarMotif(canvas, motif, pusat, s * .3, warna, 0);
    if (mahkota) {
      final y = pusat.dy - s * .44;
      final m = Path()
        ..moveTo(s * .25, y)
        ..lineTo(s * .2, y - s * .26)
        ..lineTo(s * .37, y - s * .12)
        ..lineTo(s * .5, y - s * .3)
        ..lineTo(s * .63, y - s * .12)
        ..lineTo(s * .8, y - s * .26)
        ..lineTo(s * .75, y)
        ..close();
      canvas.drawPath(m, Paint()..color = emasClan);
    }
  }

  @override
  bool shouldRepaint(_Medali o) =>
      o.motif != motif || o.warna != warna || o.mahkota != mahkota;
}

/// Plat nama clan (`LencanaClanBadge` ClanBanner.kt): medali bundar
/// berornamen style level + pita lengkung meruncing berisi tag.
///
/// Warna gacha menang, cadangannya warna tier — sebut [warnaHex] (boleh
/// kosong) untuk resolusi persis; pemanggil lama yang hanya meneruskan
/// [warna] hasil `warnaHexClan(...)` tetap benar karena warna cadangan
/// ungu/slate lama dikenali dan diganti warna tier. Emblem gacha menang,
/// cadangannya motif tier. [tier] menentukan style bila disebut (badge
/// per-pengguna), [level] menentukan ornamen persis (permukaan clan
/// langsung); level 0 memakai awal tier.
class PlatClan extends StatefulWidget {
  const PlatClan({
    super.key,
    required this.tag,
    required this.emblem,
    required this.warna,
    required this.level,
    this.tinggi = 56,
    this.tier = '',
    this.warnaHex,
  });
  final String tag, emblem, tier;
  final Color warna;
  final String? warnaHex;
  final int level;
  final double tinggi;

  @override
  State<PlatClan> createState() => _PlatClanState();
}

class _PlatClanState extends State<PlatClan>
    with SingleTickerProviderStateMixin {
  AnimationController? _kontrol;

  int get _indeksStyle => widget.tier.trim().isEmpty
      ? indeksStyleClanDariLevel(widget.level)
      : indeksStyleClanDariKode(widget.tier);

  int get _levelOrnamen =>
      widget.level > 0 ? widget.level : levelAwalStyleClan(_indeksStyle);

  _GayaWarna? get _gaya =>
      _gayaWarnaClan[widget.warnaHex?.trim().toUpperCase()];

  bool get _perluAnimasi =>
      _gaya != null ||
      ornamenBadgeClan(
        indeksStyle: _indeksStyle,
        emblem: widget.emblem,
        warnaHex: widget.warnaHex ?? '',
      ).kilauPita;

  Duration get _durasi {
    final gaya = _gaya;
    if (gaya != null) return Duration(milliseconds: gaya.durasiMs);
    final o = ornamenBadgeClan(
      indeksStyle: _indeksStyle,
      emblem: widget.emblem,
      warnaHex: widget.warnaHex ?? '',
    );
    return Duration(
      milliseconds: o.imortal
          ? 2400
          : o.mythic
          ? 3000
          : 3800,
    );
  }

  void _sinkronAnimasi() {
    final diam = MediaQuery.disableAnimationsOf(context);
    if (diam || !_perluAnimasi) {
      _kontrol?.stop();
      return;
    }
    _kontrol ??= AnimationController(vsync: this, duration: _durasi);
    _kontrol!.duration = _durasi;
    if (!_kontrol!.isAnimating) _kontrol!.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sinkronAnimasi();
  }

  @override
  void didUpdateWidget(PlatClan old) {
    super.didUpdateWidget(old);
    _sinkronAnimasi();
  }

  @override
  void dispose() {
    _kontrol?.dispose();
    super.dispose();
  }

  Color get _warnaDasar {
    final hex = widget.warnaHex;
    if (hex != null) {
      return warnaHexClan(hex, warnaTierClan(_indeksStyle));
    }
    // Pemanggil lama: warna cadangan ungu/slate dari `warnaHexClan` berarti
    // belum ada warna gacha, jadi pakai warna tier.
    if (widget.warna == const Color(0xFF7052E8) ||
        widget.warna == const Color(0xFF64748B)) {
      return warnaTierClan(_indeksStyle);
    }
    return widget.warna;
  }

  @override
  Widget build(BuildContext context) {
    final tinggi = widget.tinggi;
    final tagTampil = widget.tag.trim().toUpperCase();
    final tag = (tagTampil.isEmpty ? 'CLAN' : tagTampil).substring(
      0,
      math.min(6, tagTampil.isEmpty ? 4 : tagTampil.length),
    );
    final ornamen = ornamenBadgeClan(
      indeksStyle: _indeksStyle,
      emblem: widget.emblem,
      warnaHex: widget.warnaHex ?? '',
    );
    final diameter = tinggi * .8;
    final ekstraKiri = ornamen.sayapEmas ? tinggi * .22 : tinggi * .1;
    final jarakTag = tinggi * .06;
    final lebarTeks = tinggi * (.36 * math.max(3, tag.length));
    final lebarTotal =
        ekstraKiri + diameter + jarakTag + lebarTeks + tinggi * .62;
    final diam = MediaQuery.disableAnimationsOf(context) || !_perluAnimasi;
    Widget isi(double fase) => SizedBox(
      width: lebarTotal,
      height: tinggi,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _PlatClanPainter(
                indeksStyle: _indeksStyle,
                levelOrnamen: _levelOrnamen,
                motif: _motifEmblem(widget.emblem, _indeksStyle),
                warnaDasar: _warnaDasar,
                gaya: _gaya,
                ornamen: ornamen,
                ekstraKiri: ekstraKiri,
                fase: diam ? 0 : fase,
              ),
            ),
          ),
          Positioned(
            left: ekstraKiri + diameter + jarakTag + tinggi * .04,
            right: tinggi * (ornamen.permataUjung ? .34 : .22),
            top: 0,
            bottom: 0,
            child: Center(
              child: Text(
                tag,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: math.max(8.5, tinggi * .37),
                  height: 1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .5,
                  shadows: const [
                    Shadow(
                      color: Color(0xBF080612),
                      offset: Offset(0, 1),
                      blurRadius: 2.5,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final kontrol = _kontrol;
    if (diam || kontrol == null) return isi(0);
    return AnimatedBuilder(
      animation: kontrol,
      builder: (_, _) => isi(kontrol.value),
    );
  }
}

class _PlatClanPainter extends CustomPainter {
  _PlatClanPainter({
    required this.indeksStyle,
    required this.levelOrnamen,
    required this.motif,
    required this.warnaDasar,
    required this.gaya,
    required this.ornamen,
    required this.ekstraKiri,
    required this.fase,
  });
  final int indeksStyle, levelOrnamen;
  final String motif;
  final Color warnaDasar;
  final _GayaWarna? gaya;
  final ({
    int tingkat,
    bool kilauPita,
    bool mahkota,
    bool permataUjung,
    bool sayapEmas,
    bool cincinBerputar,
    bool gradasiMengalir,
    bool imortal,
    bool mythic,
    bool legendaris,
  })
  ornamen;
  final double ekstraKiri, fase;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, w = size.width;
    final medaliR = h * .4;
    final cx = ekstraKiri + medaliR;
    final cy = h * .5;
    final pusat = Offset(cx, cy);
    final denyut = math.sin(fase * 2 * math.pi) * .5 + .5;
    const emasTerang = Color(0xFFFFE07D);
    const emasUtama = Color(0xFFF5B301);
    const emasTua = Color(0xFFB4690E);
    const perakTerang = Color(0xFFF1F5F9);
    const perakTua = Color(0xFF94A3B8);
    final warnaTerang = Color.lerp(warnaDasar, Colors.white, .34)!;
    final warnaGelap = Color.lerp(warnaDasar, Colors.black, .28)!;

    // Sayap emas melengkung di kiri medali (tingkat 4/Imortal/Mythic).
    if (ornamen.sayapEmas) {
      for (final (idx, s) in [-.62, 0.0, .62].indexed) {
        final panjang = medaliR * (idx == 1 ? 1.48 : 1.32);
        final arah = math.pi + s;
        final ujung = Offset(
          cx + math.cos(arah) * panjang,
          cy + math.sin(arah) * panjang * .78,
        );
        final p = Path()
          ..moveTo(cx - medaliR * .72, cy + s * medaliR * .55 - medaliR * .22)
          ..quadraticBezierTo(
            cx - medaliR * 1.12,
            ujung.dy - medaliR * .14,
            ujung.dx,
            ujung.dy,
          )
          ..quadraticBezierTo(
            cx - medaliR * 1.02,
            ujung.dy + medaliR * .18,
            cx - medaliR * .68,
            cy + s * medaliR * .55 + medaliR * .22,
          )
          ..close();
        canvas.drawPath(
          p,
          Paint()
            ..shader = const LinearGradient(
              colors: [emasTerang, emasUtama, emasTua],
            ).createShader(Rect.fromLTWH(0, 0, cx, h)),
        );
      }
    }

    // Pita lengkung meruncing di kanan medali.
    final pitaTinggi = h * .58;
    final atasY = cy - pitaTinggi / 2;
    final bawahY = cy + pitaTinggi / 2;
    final panahLebar = pitaTinggi * .44;
    final kananUjung = w - h * .04;
    final bahuKanan = kananUjung - panahLebar;
    final lengkung = pitaTinggi * .05;
    final pita = Path()
      ..moveTo(cx, atasY)
      ..quadraticBezierTo(
        (cx + bahuKanan) / 2,
        atasY + lengkung,
        bahuKanan,
        atasY,
      )
      ..lineTo(kananUjung, cy)
      ..lineTo(bahuKanan, bawahY)
      ..quadraticBezierTo((cx + bahuKanan) / 2, bawahY - lengkung, cx, bawahY)
      ..close();
    final gayaAktif = gaya;
    final Shader shaderPita;
    if (gayaAktif != null) {
      // Gradasi mengalir: geser tepat 2× panjang per putaran, mode mirror.
      final panjang = math.max(1.0, kananUjung - cx);
      shaderPita =
          LinearGradient(
            colors: gayaAktif.warna,
            tileMode: TileMode.mirror,
          ).createShader(
            Rect.fromLTWH(cx + fase * panjang * 2, atasY, panjang, pitaTinggi),
          );
    } else {
      shaderPita = LinearGradient(
        colors: ornamen.imortal
            ? const [
                Color(0xFF4F46E5),
                Color(0xFF00E5FF),
                Color(0xFFB06BFF),
                Color(0xFF7DF9FF),
              ]
            : ornamen.mythic
            ? [
                const Color(0xFF2D0A1B),
                warnaDasar,
                const Color(0xFFFF4D6D),
                const Color(0xFFFFCA45),
              ]
            : ornamen.legendaris
            ? [warnaGelap, warnaDasar, const Color(0xFFFFC53D)]
            : [warnaGelap, warnaDasar, warnaTerang],
      ).createShader(Rect.fromLTWH(cx, atasY, kananUjung - cx, pitaTinggi));
    }
    canvas.drawPath(pita, Paint()..shader = shaderPita);
    // Sapuan kilau diagonal berjalan (tingkat ≥2 / mewah).
    if (ornamen.kilauPita) {
      void sapuan(double faseSapu, double lebarRelatif, double alpha) {
        final sapuX = cx + (kananUjung - cx) * (faseSapu * 1.4 - .2);
        final lebarSapu = (kananUjung - cx) * lebarRelatif;
        canvas.drawPath(
          pita,
          Paint()
            ..shader =
                LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.white.withValues(alpha: alpha),
                    Colors.transparent,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ).createShader(
                  Rect.fromLTRB(
                    sapuX - lebarSapu,
                    atasY,
                    sapuX + lebarSapu,
                    bawahY,
                  ),
                ),
        );
      }

      sapuan(fase, .28, ornamen.imortal || ornamen.mythic ? .46 : .3);
      // Style 9+ (Opal dst.): sapuan kedua berselang.
      if (indeksStyleClanDariLevel(levelOrnamen) >= 8) {
        sapuan((fase + .5) % 1, .2, .26);
      }
    }
    if (gayaAktif != null) {
      if (gayaAktif.denyut) {
        canvas.drawPath(
          pita,
          Paint()..color = Colors.white.withValues(alpha: .04 + .16 * denyut),
        );
      }
      final kedip = math.sin((fase * 2 + .15) * 2 * math.pi) * .5 + .5;
      _kilauEmpat(
        canvas,
        Offset(cx + (kananUjung - cx) * .55, atasY + pitaTinggi * .2),
        pitaTinggi * (.1 + .1 * kedip),
        gayaAktif.kilau.withValues(alpha: .35 + .65 * kedip),
      );
      _kilauEmpat(
        canvas,
        Offset(cx + (kananUjung - cx) * .86, bawahY - pitaTinggi * .2),
        pitaTinggi * (.18 - .08 * kedip),
        gayaAktif.kilau.withValues(alpha: .95 - .6 * kedip),
      );
    }
    // Kilau kaca paruh atas + garis tepi pita.
    final kilauAtas = Path()
      ..moveTo(cx, atasY)
      ..quadraticBezierTo(
        (cx + bahuKanan) / 2,
        atasY + lengkung,
        bahuKanan,
        atasY,
      )
      ..lineTo((bahuKanan + kananUjung) / 2, (atasY + cy) / 2)
      ..lineTo(cx, cy - pitaTinggi * .04)
      ..close();
    canvas.drawPath(
      kilauAtas,
      Paint()..color = Colors.white.withValues(alpha: .16),
    );
    canvas.drawPath(
      pita,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, h * .042)
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(
          colors: ornamen.tingkat >= 4
              ? [emasUtama, Colors.white.withValues(alpha: .85), emasTerang]
              : ornamen.tingkat >= 2
              ? [perakTerang, Colors.white, warnaTerang]
              : [warnaTerang, Colors.white.withValues(alpha: .75)],
        ).createShader(Rect.fromLTWH(cx, atasY, kananUjung - cx, pitaTinggi)),
    );
    // Permata ketupat di ujung panah (tingkat ≥3 / mewah).
    if (ornamen.permataUjung) {
      final p = Offset(kananUjung - panahLebar * .62, cy);
      final rp = pitaTinggi * .15;
      canvas.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - rp)
          ..lineTo(p.dx + rp, p.dy)
          ..lineTo(p.dx, p.dy + rp)
          ..lineTo(p.dx - rp, p.dy)
          ..close(),
        Paint()..color = emasTerang,
      );
    }
    _kilauEmpat(
      canvas,
      Offset(cx + medaliR * 1.18, atasY + pitaTinggi * .25),
      pitaTinggi * .16,
      Colors.white.withValues(alpha: .92),
    );
    if (ornamen.tingkat >= 1) {
      _kilauEmpat(
        canvas,
        Offset((cx + medaliR + bahuKanan) * .54, bawahY - pitaTinggi * .04),
        pitaTinggi * .13,
        Colors.white.withValues(alpha: .85),
      );
    }

    // Mahkota di puncak medali (tingkat ≥2 / mewah, bukan level ≥200).
    if (ornamen.mahkota) {
      final lebarM = medaliR * .82;
      final dasarY = cy - medaliR * .82;
      final puncakY = math.max(h * .015, cy - medaliR * 1.22);
      final tinggiM = dasarY - puncakY;
      final p = Path()
        ..moveTo(cx - lebarM * .78, dasarY)
        ..lineTo(cx - lebarM * .92, puncakY + tinggiM * .26)
        ..lineTo(cx - lebarM * .34, dasarY - tinggiM * .32)
        ..lineTo(cx, puncakY)
        ..lineTo(cx + lebarM * .34, dasarY - tinggiM * .32)
        ..lineTo(cx + lebarM * .92, puncakY + tinggiM * .26)
        ..lineTo(cx + lebarM * .78, dasarY)
        ..close();
      canvas.drawPath(
        p,
        Paint()
          ..shader =
              LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: ornamen.tingkat >= 3
                    ? const [emasTerang, emasUtama, emasTua]
                    : const [Colors.white, perakTerang, perakTua],
              ).createShader(
                Rect.fromLTRB(cx - lebarM, puncakY, cx + lebarM, dasarY),
              ),
      );
    }

    // Medali: bayangan, ornamen style, cincin (berputar untuk rarity
    // tinggi/tingkat ≥3), inti gelap, motif emblem.
    canvas.drawCircle(
      pusat,
      medaliR * 1.06,
      Paint()..color = const Color(0xAA07060E),
    );
    _gambarOrnamen(canvas, pusat, medaliR, medaliR * 1.18, levelOrnamen, fase);
    final rectMedali = Rect.fromCircle(center: pusat, radius: medaliR);
    final Shader shaderCincin;
    if (ornamen.imortal || ornamen.mythic || ornamen.legendaris) {
      shaderCincin = SweepGradient(
        colors: ornamen.imortal
            ? const [
                Color(0xFF7DF9FF),
                Color(0xFFB06BFF),
                emasTerang,
                Color(0xFFFF4D6D),
                Color(0xFF7DF9FF),
              ]
            : ornamen.mythic
            ? const [
                Color(0xFFFF4D6D),
                emasTerang,
                Color(0xFFB06BFF),
                Color(0xFF7DF9FF),
                Color(0xFFFF4D6D),
              ]
            : const [
                emasTerang,
                emasUtama,
                Colors.white,
                emasUtama,
                emasTua,
                emasTerang,
              ],
      ).createShader(rectMedali);
    } else {
      shaderCincin = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: ornamen.tingkat >= 3
            ? const [emasTerang, emasUtama, emasTua, emasTerang]
            : ornamen.tingkat >= 1
            ? [Colors.white, warnaTerang, perakTua]
            : [warnaTerang, warnaDasar],
      ).createShader(rectMedali);
    }
    if (ornamen.cincinBerputar) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(fase * 2 * math.pi);
      canvas.translate(-cx, -cy);
      canvas.drawCircle(pusat, medaliR, Paint()..shader = shaderCincin);
      canvas.restore();
    } else {
      canvas.drawCircle(pusat, medaliR, Paint()..shader = shaderCincin);
    }
    canvas.drawCircle(
      pusat,
      medaliR * .83,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(warnaDasar, const Color(0xFF1A162D), .58)!,
            const Color(0xFF120F20),
          ],
        ).createShader(Rect.fromCircle(center: pusat, radius: medaliR * .86)),
    );
    _gambarMotif(
      canvas,
      motif,
      pusat,
      medaliR * .66,
      Color.lerp(warnaDasar, Colors.white, .18)!,
      denyut,
    );
  }

  @override
  bool shouldRepaint(_PlatClanPainter o) =>
      o.indeksStyle != indeksStyle ||
      o.levelOrnamen != levelOrnamen ||
      o.motif != motif ||
      o.warnaDasar != warnaDasar ||
      o.gaya != gaya ||
      o.ornamen != ornamen ||
      o.ekstraKiri != ekstraKiri ||
      o.fase != fase;
}

/// Kartu tanpa garis tepi (DESIGN.md Kyora: pisahkan lewat jarak dan permukaan).
class KartuClan extends StatelessWidget {
  const KartuClan({super.key, required this.child, this.padding = 16});
  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: const Color(0x0DFFFFFF),
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}

class BarClan extends StatelessWidget {
  const BarClan(this.nilai, {super.key, this.warna = emasClan});
  final double nilai;
  final Color warna;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: nilai.isFinite ? nilai.clamp(0.0, 1.0) : 0,
    color: warna,
    backgroundColor: K.muted.withValues(alpha: .22),
    minHeight: 8,
    borderRadius: BorderRadius.circular(8),
  );
}

/// Gaya tombol sekunder: isi lembut, tanpa garis tepi.
final tombolLembut = FilledButton.styleFrom(
  backgroundColor: const Color(0x1FFFFFFF),
  foregroundColor: K.text,
  shape: const StadiumBorder(),
);

/// Judul kartu dengan lencana ikon beraksen.
class IkonClan extends StatelessWidget {
  const IkonClan(this.ikon, {super.key, this.warna});
  final IconData ikon;
  final Color? warna;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: (warna ?? K.accent).withValues(alpha: .18),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(ikon, size: 19, color: warna ?? K.accent),
  );
}
