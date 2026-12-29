import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'clan_aliran.dart';

import '../../data/lencana_pengguna.dart';
import '../theme.dart';
import 'clan_emblem_data.dart';
import 'clan_lencana.dart';
import 'clan_gaya.dart';

const emasClan = Color(0xFFF5B301);

/// Aksen halaman clan: selalu ikut tema aktif.
Color get biruClan => K.accent;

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
        level,
      ),
    );
  }
}

class _Medali extends CustomPainter {
  _Medali(this.motif, this.warna, this.mahkota, this.level);
  final String motif;
  final Color warna;
  final bool mahkota;
  final int level;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final pusat = Offset(s / 2, size.height - s / 2);
    canvas.drawCircle(
      pusat,
      s * .48,
      Paint()..color = Color.lerp(warna, Colors.black, .68)!,
    );
    // Buletnya tidak full: jalur redup + busur terang sepanjang
    // progres level dalam style ini (50 level per style).
    final kotakLingkaran = Rect.fromCircle(center: pusat, radius: s * .46);
    Paint garisLingkaran(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * .075
      ..color = c;
    canvas.drawArc(
      kotakLingkaran,
      0,
      math.pi * 2,
      false,
      garisLingkaran(
        Color.lerp(warna, Colors.white, .5)!.withValues(alpha: .18),
      ),
    );
    canvas.drawArc(
      kotakLingkaran,
      -math.pi / 2,
      math.pi * 2 * progresLingkaranClan(level),
      false,
      garisLingkaran(Color.lerp(warna, Colors.white, .5)!),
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
      o.motif != motif ||
      o.warna != warna ||
      o.mahkota != mahkota ||
      o.level != level;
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
class PlatClan extends StatelessWidget {
  const PlatClan({
    super.key,
    required this.tag,
    required this.emblem,
    required this.warna,
    required this.level,
    this.tinggi = 56,
    this.tier = '',
    this.warnaHex,
    this.mentokKiri = false,
  });
  final String tag, emblem, tier;
  final Color warna;
  final String? warnaHex;
  final int level;
  final double tinggi;

  /// Badan medali mentok sisi kiri kotak (sayap/ornamen boleh meluber
  /// ke padding di sebelahnya), supaya deretan badge rata dengan
  /// badge peran di atasnya seperti di chat/komentar.
  final bool mentokKiri;

  int get _indeksStyle => tier.trim().isEmpty
      ? indeksStyleClanDariLevel(level)
      : indeksStyleClanDariKode(tier);


  _GayaWarna? get _gaya => _gayaWarnaClan[warnaHex?.trim().toUpperCase()];

  Color get _warnaDasar {
    final hex = warnaHex;
    if (hex != null) {
      return warnaHexClan(hex, warnaTierClan(_indeksStyle));
    }
    // Pemanggil lama: warna cadangan ungu/slate dari `warnaHexClan` berarti
    // belum ada warna gacha, jadi pakai warna tier.
    if (warna == const Color(0xFF7052E8) || warna == const Color(0xFF64748B)) {
      return warnaTierClan(_indeksStyle);
    }
    return warna;
  }

  /// Logo gacha yang terpasang; kode tier/kosong berarti tanpa logo.
  String get _logo {
    final kode = emblem.trim().toLowerCase();
    return kode.isEmpty || kodeTierClan.contains(kode) ? '' : kode;
  }

  _PlatClanPainter _pelukis(double? fase) => _PlatClanPainter(
    style: _indeksStyle,
    level: level,
    logo: _logo.isEmpty ? '' : _motifEmblem(_logo, _indeksStyle),
    warnaDasar: _warnaDasar,
    gaya: _gaya,
    fase: fase ?? 0,
  );

  @override
  Widget build(BuildContext context) {
    final tagTampil = tag.trim().toUpperCase();
    final teks = (tagTampil.isEmpty ? 'CLAN' : tagTampil).substring(
      0,
      math.min(6, tagTampil.isEmpty ? 4 : tagTampil.length),
    );
    final diameter = tinggi * .8;
    final ekstraKiri = ruangSayapClan(tinggi, _indeksStyle);
    final ekor = ekorPitaClan(tinggi, _indeksStyle);
    final jarakTag = tinggi * .01;
    // Lebar pita pas isi: diukur dari teks tag yang benar-benar tampil,
    // bukan perkiraan per huruf yang menyisakan ruang kosong di kanan
    // tag (membuat badge terlihat renggang dari elemen di sebelahnya).
    final pengukur = TextPainter(
      text: TextSpan(
        text: teks,
        style: TextStyle(
          fontSize: math.max(8.5, tinggi * .37),
          height: 1,
          fontWeight: FontWeight.w900,
          letterSpacing: .5,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final lebarTeks = math.max(tinggi * .72, pengukur.width);
    final lebarTotal =
        ekstraKiri + diameter + jarakTag + lebarTeks + tinggi * .44 + ekor;
    final plat = SizedBox(
      width: lebarTotal,
      height: tinggi,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Hanya warna Legendaris/Mythic yang bergerak; medalinya tetap diam.
          Positioned.fill(
            child: RepaintBoundary(
              child: _gaya == null
                  ? CustomPaint(painter: _pelukis(null))
                  : DetakClan(
                      durasi: Duration(milliseconds: _gaya!.durasiMs),
                      builder: (_, detak) => AnimatedBuilder(
                        animation: detak,
                        builder: (_, _) =>
                            CustomPaint(painter: _pelukis(detak.value)),
                      ),
                    ),
            ),
          ),
          Positioned(
            left: ekstraKiri + diameter + jarakTag + tinggi * .04,
            right: tinggi * .28 + ekor,
            top: 0,
            bottom: 0,
            child: Center(
              child: Text(
                teks,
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
    if (!mentokKiri) return plat;
    // Lebar tata letak tidak memuat ruang sayap: badan medali mentok
    // sisi kiri baris, sayapnya meluber ke padding sebelahnya.
    // OverflowBox menjaga lukisan sayap tidak terpotong batas widget.
    return SizedBox(
      width: lebarTotal - ekstraKiri,
      height: tinggi,
      child: OverflowBox(
        alignment: Alignment.centerRight,
        maxWidth: lebarTotal,
        child: plat,
      ),
    );
  }
}

class _PlatClanPainter extends CustomPainter {
  _PlatClanPainter({
    required this.style,
    required this.level,
    required this.logo,
    required this.warnaDasar,
    required this.gaya,
    required this.fase,
  });
  final int style;
  final int level;
  final String logo;
  final Color warnaDasar;
  final _GayaWarna? gaya;
  final double fase;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, w = size.width;
    final r = h * .4;
    final cx = ruangSayapClan(h, style) + r;
    final cy = h * .5;
    final pusat = Offset(cx, cy);

    final tinggiPita = h * .58;
    final atas = cy - tinggiPita / 2;
    // Sisakan tempat untuk lapisan ekor di kanan.
    final ujung = w - h * .2;
    final pita = pitaClan(
      style: style,
      kiri: cx,
      ujung: ujung,
      cy: cy,
      tinggi: tinggiPita,
    );
    gambarEkorClan(
      canvas,
      style: style,
      kiri: cx,
      ujung: ujung,
      cy: cy,
      tinggi: tinggiPita,
      warna: warnaDasar,
    );
    final g = gaya;
    final panjang = math.max(1.0, ujung - cx);
    final isi = Paint()
      ..shader = g != null
          // Warna mengalir: geser tepat satu periode cermin per putaran.
          ? LinearGradient(
              colors: g.warna,
              tileMode: TileMode.mirror,
            ).createShader(
              Rect.fromLTWH(cx + fase * panjang * 2, atas, panjang, tinggiPita),
            )
          : LinearGradient(
              colors: [
                Color.lerp(warnaDasar, Colors.black, .3)!,
                warnaDasar,
                Color.lerp(warnaDasar, Colors.white, .28)!,
              ],
            ).createShader(Rect.fromLTWH(cx, atas, panjang, tinggiPita));
    canvas.drawPath(pita, isi);
    gambarHiasanPitaClan(
      canvas,
      style: style,
      pita: pita,
      kiri: cx,
      ujung: ujung,
      cy: cy,
      tinggi: tinggiPita,
      warna: warnaDasar,
    );
    if (g != null) {
      if (g.denyut) {
        final denyut = math.sin(fase * 2 * math.pi) * .5 + .5;
        canvas.drawPath(
          pita,
          Paint()..color = Colors.white.withValues(alpha: .04 + .14 * denyut),
        );
      }
      final kedip = math.sin((fase * 2 + .15) * 2 * math.pi) * .5 + .5;
      _kilauEmpat(
        canvas,
        Offset(cx + panjang * .72, atas + tinggiPita * .2),
        tinggiPita * (.08 + .1 * kedip),
        g.kilau.withValues(alpha: .35 + .65 * kedip),
      );
    }

    gambarMedaliLevel(
      canvas,
      pusat: pusat,
      r: r,
      style: style,
      level: level,
      warna: warnaDasar,
      bacaPath: bacaPath,
      isiTengah: logo.isEmpty
          ? null
          : () => _gambarMotif(canvas, logo, pusat, r * .52, warnaDasar, 0),
    );
  }

  @override
  bool shouldRepaint(_PlatClanPainter o) =>
      o.style != style ||
      o.level != level ||
      o.logo != logo ||
      o.warnaDasar != warnaDasar ||
      o.gaya != gaya ||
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
    decoration: GayaClan.kartu(),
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
      borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
    ),
    child: Icon(ikon, size: 19, color: warna ?? K.accent),
  );
}
