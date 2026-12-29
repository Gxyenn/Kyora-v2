import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Ikon perkakas tukang, satu per style badge level (tiap 50 level), dalam
/// bidang 24×24. Tiap path diisi sendiri.
const ikonTukangClan = <List<String>>[
  // Dasar: paku
  ['M6 4 H18 V7 H6 Z', 'M10.5 7 H13.5 V17 L12 22 L10.5 17 Z'],
  // Perisai: sekrup
  [
    'M7 6 C7 2 17 2 17 6 V7 H7 Z',
    'M10 7 H14 V9 L16 10 V11.5 L14 11 V13 L16 14 V15.5 L14 15 V17 L12 22 '
        'L10 17 V16 L8 16.5 V15 L10 14 V12 L8 12.5 V11 L10 10 Z',
  ],
  // Bintang: obeng
  [
    'M9 2 H15 L16 4 V10 L14 12 H10 L8 10 V4 Z',
    'M11 12 H13 V18 L14 19 L13 22 H11 L10 19 L11 18 Z',
  ],
  // Kristal: palu
  ['M4 4 H16 L21 9 L19 11 L16 9 H4 Z', 'M9.5 9 H13.5 V22 H9.5 Z'],
  // Imperial: tang
  [
    'M7 2 L11 4 V10 L13 13 L10 15 L7 9 Z',
    'M17 2 L13 4 V10 L11 13 L14 15 L17 9 Z',
    'M9 14 L12 13 L9 23 L5.5 21.5 Z',
    'M15 14 L12 13 L15 23 L18.5 21.5 Z',
  ],
  // Safir: kunci pas
  [
    'M8 2 C3 4 3 10 9 12 V18 C5 19 6 23 12 23 C18 23 19 19 15 18 V12 '
        'C21 10 21 4 16 2 V7 L12 9 L8 7 Z',
  ],
  // Zamrud: gergaji
  [
    'M2 8 H16 V15 L14 17 L12 15 L10 17 L8 15 L6 17 L4 15 L2 16 Z',
    'M16 6 H21 Q23 6 23 9 V15 Q23 18 20 18 H16 Z M18 10 V14 H20.5 V10 Z',
  ],
  // Rubi: meteran
  [
    'M3 5 Q3 3 5 3 H16 Q19 3 19 6 V19 Q19 21 16 21 H5 Q3 21 3 19 Z '
        'M11 8 A4 4 0 1 0 11 16 A4 4 0 1 0 11 8 Z',
    'M19 17 H23 V21 H19 Z',
  ],
  // Topaz: kuas
  [
    'M10.5 2 H13.5 V9 H10.5 Z',
    'M6 9 H18 V13 H6 Z',
    'M6 14 H18 V19 L16 22 L14 19 L12 22 L10 19 L8 22 L6 19 Z',
  ],
  // Opal: sekop
  [
    'M8 2 H16 V5 H13.5 V12 H10.5 V5 H8 Z',
    'M6 12 H18 V16 Q18 20 12 23 Q6 20 6 16 Z',
  ],
  // Kobalt: kapak
  ['M11 2 H14 V22 H11 Z', 'M14 4 Q22 3 22 10 Q22 16 14 13 Z', 'M7 5 H11 V11 H7 Z'],
  // Giok: beliung
  ['M2 10 Q12 -1 22 10 L20 11 Q12 5 4 11 Z', 'M10.5 6 H13.5 V23 H10.5 Z'],
  // Amber: bor
  [
    'M3 5 H15 L17 7 V11 L15 13 H12 L11 21 H5 L7 13 H3 Z',
    'M17 8 H19 V10 H17 Z',
    'M19 8.4 H23 V9.6 H19 Z',
  ],
  // Obsidian: helm proyek
  [
    'M4 17 Q4 8 10 6 V12 H11.5 V4 H12.5 V12 H14 V6 Q20 8 20 17 Z',
    'M2 18 H22 V21 H2 Z',
  ],
  // Aurora: roda gigi
  [
    'M10 2 H14 L14.6 5 L17 6 L19.5 4.3 L22 7 L20 9.5 L21 12 L23 12.5 V15 '
        'L20 15.5 L19 17.5 L20.5 20 L17.5 22 L15.5 20 L13.5 21 L13 23 H10 '
        'L9.5 20.5 L7.5 19.7 L5 21.5 L2.5 18.5 L4.5 16.3 L3.5 14 L1 13.5 '
        'V10.5 L4 10 L5 7.7 L3.5 5.3 L6.5 3 L8.7 5 L9.6 4.6 Z '
        'M12 8.5 A4 4 0 1 0 12 16.5 A4 4 0 1 0 12 8.5 Z',
  ],
  // Nova: landasan tempa
  [
    'M2 6 H22 V10 Q17 10 15 13 V16 L19 19 V21 H5 V19 L9 16 V13 Q7 10 2 8 Z',
  ],
  // Galaksi: palu dan kunci bersilang
  [
    'M3 6 L7 2 L12 4 L10 6 L21 18 L18 21 L8 8 L6 10 Z',
    'M21 3 L18 4 V7 L20 8 L22 6 Q23 11 18 11 L7 22 Q4 23 3 20 L13 9 '
        'Q13 2 21 3 Z',
  ],
  // Petir: jangka arsitek
  [
    'M10.5 2 H13.5 V5 H10.5 Z',
    'M12 4 A3 3 0 1 0 12 10 A3 3 0 1 0 12 4 Z',
    'M9.5 9 L11.5 10.5 L7 20 L4 23 L5 19 Z',
    'M14.5 9 L12.5 10.5 L17 20 L20 23 L19 19 Z',
    'M7.5 14 H16.5 V15.5 H7.5 Z',
  ],
  // Fajar: palu godam di atas roda gigi
  [
    'M5 3 H19 V10 H5 Z',
    'M10.5 10 H13.5 V23 H10.5 Z',
    'M2 4 H4 V9 H2 Z',
    'M20 4 H22 V9 H20 Z',
    'M3 16 L6 14 L9 16 V20 L6 22 L3 20 Z',
    'M15 16 L18 14 L21 16 V20 L18 22 L15 20 Z',
  ],
  // Abadi: mahkota sang maestro dengan palu
  [
    'M3 4 L8 9 L12 2 L16 9 L21 4 L19 13 H5 Z',
    'M7 14 H17 V18 H7 Z',
    'M10.5 18 H13.5 V23 H10.5 Z',
  ],
];

/// Ukiran gelap di atas ikon (alur, sekrup, pegangan), satu per style.
const ukiranTukangClan = <List<String>>[
  ['M7.5 5 H16.5 V5.8 H7.5 Z', 'M11.6 9 H12.4 V16 H11.6 Z'],
  [
    'M11 3.6 H13 V6.4 H11 Z',
    'M10 12.3 L14 11 V11.8 L10 13.1 Z',
    'M10 16.3 L14 15 V15.8 L10 17.1 Z',
  ],
  ['M10 4 H10.9 V10 H10 Z', 'M13.1 4 H14 V10 H13.1 Z'],
  [
    'M8.6 4 H9.6 V9 H8.6 Z',
    'M9.5 15 H13.5 V16 H9.5 Z',
    'M9.5 17.5 H13.5 V18.5 H9.5 Z',
  ],
  ['M12 11.5 A1.3 1.3 0 1 0 12 14.1 A1.3 1.3 0 1 0 12 11.5 Z'],
  ['M11.3 13 H12.7 V18 H11.3 Z'],
  ['M3.5 10 H14.5 V10.9 H3.5 Z', 'M17 8 H18 V9 H17 Z', 'M17 15 H18 V16 H17 Z'],
  ['M11 10.5 A1.5 1.5 0 1 0 11 13.5 A1.5 1.5 0 1 0 11 10.5 Z'],
  [
    'M6 10.6 H18 V11.4 H6 Z',
    'M9.6 14 H10.3 V18 H9.6 Z',
    'M13.7 14 H14.4 V18 H13.7 Z',
  ],
  ['M11.5 13 H12.5 V19 H11.5 Z'],
  ['M11 17 H14 V18 H11 Z', 'M11 19 H14 V20 H11 Z'],
  ['M10.5 8 H13.5 V9 H10.5 Z', 'M10.5 19 H13.5 V20 H10.5 Z'],
  ['M6 7 H9 V8 H6 Z', 'M6 9.5 H9 V10.5 H6 Z'],
  ['M5 14.5 H19 V15.5 H5 Z'],
  [
    'M12 6.5 A6 6 0 1 0 12 18.5 A6 6 0 1 0 12 6.5 Z '
        'M12 7.3 A5.2 5.2 0 1 0 12 17.7 A5.2 5.2 0 1 0 12 7.3 Z',
  ],
  ['M5 7.2 H19 V8 H5 Z'],
  [
    'M18 17.5 A1 1 0 1 0 18 19.5 A1 1 0 1 0 18 17.5 Z',
    'M6 18 A1 1 0 1 0 6 20 A1 1 0 1 0 6 18 Z',
  ],
  ['M12 5.8 A1.2 1.2 0 1 0 12 8.2 A1.2 1.2 0 1 0 12 5.8 Z'],
  ['M8 3 H9 V10 H8 Z', 'M15 3 H16 V10 H15 Z'],
  ['M7 15.5 H17 V16.3 H7 Z', 'M12 6 L13.2 8 L12 10 L10.8 8 Z'],
];

/// Ruang tambahan di kiri medali; sayap makin panjang tiap style.
/// Style awal belum bersayap: yang menjorok hanya bingkai medali
/// (1,03r), jadi ruangnya kecil supaya badge tidak terlihat
/// menjorok masuk dari sisi kiri baris identitas.
/// Progres lingkaran badge dalam satu style (50 level): buletnya
/// tidak full — busurnya memanjang mengikuti level, penuh tepat
/// sebelum naik style berikutnya.
double progresLingkaranClan(int level) =>
    level <= 1 ? .04 : (((level - 1) % 50) + 1) / 50;

double ruangSayapClan(double tinggi, int style) => style < 12
    ? tinggi * .14
    : tinggi * (.24 + .14 * (style.clamp(12, 19) - 12) / 7);

/// Panjang pita tambahan di kanan tag; bertambah tiap style.
double ekorPitaClan(double tinggi, int style) =>
    tinggi * (.2 + .6 * style.clamp(0, 19) / 19);

Color _terang(Color w) => Color.lerp(w, Colors.white, .65)!;
Color _gelap(Color w) => Color.lerp(w, Colors.black, .5)!;
Color _pekat(Color w) => Color.lerp(w, Colors.black, .82)!;

Paint _garis(Color warna, double tebal) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = tebal
  ..color = warna;

Path _ketupat(Offset o, double lebar, double tinggi) => Path()
  ..addPolygon([
    o.translate(0, -tinggi),
    o.translate(lebar, 0),
    o.translate(0, tinggi),
    o.translate(-lebar, 0),
  ], true);

/// Permata dua sisi: terang di kiri, gelap di kanan.
void _permata(Canvas canvas, Offset o, double r, Color warna) {
  final bentuk = _ketupat(o, r * .75, r);
  canvas.drawPath(bentuk, Paint()..color = _gelap(warna));
  canvas.drawPath(
    Path()..addPolygon([
      o.translate(0, -r),
      o.translate(0, r),
      o.translate(-r * .75, 0),
    ], true),
    Paint()..color = _terang(warna),
  );
  canvas.drawPath(bentuk, _garis(Colors.white, r * .14));
}

/// Pita berbentuk bilah kunci. Gerigi di tepi bawah berbeda tiap style:
/// jumlahnya bertambah tiap 4 style, bentuknya bergilir kotak, gergaji,
/// trapesium, dan bertingkat. Mulai style 12 tepi atas ikut bergerigi.
Path pitaClan({
  required int style,
  required double kiri,
  required double ujung,
  required double cy,
  required double tinggi,
}) {
  final h = tinggi;
  final a = cy - h * .46;
  final b = cy + h * .34;
  final n = math.min(2 + style ~/ 4, 6);
  final x0 = kiri + h * .8;
  final slot = (ujung - h * .42 - x0) / n;
  const pola = [1.0, .55, .8, .45, .95];
  final p = Path()..moveTo(kiri, a);
  if (style >= 12) {
    for (var i = 0; i < n; i++) {
      final x = x0 + i * slot;
      p
        ..lineTo(x, a)
        ..lineTo(x + slot * .18, a - h * .11)
        ..lineTo(x + slot * .48, a - h * .11)
        ..lineTo(x + slot * .66, a);
    }
  }
  p
    ..lineTo(ujung - h * .28, a)
    ..lineTo(ujung, cy - h * .14)
    ..lineTo(ujung, cy + h * .04)
    ..lineTo(ujung - h * .3, b);
  for (var i = n - 1; i >= 0; i--) {
    final xr = x0 + (i + 1) * slot - slot * .17;
    final w = slot * .66;
    final dalam =
        b + h * .3 * pola[(i + style) % 5] * (.75 + .25 * style / 19);
    p.lineTo(xr, b);
    switch (style % 4) {
      case 0:
        p
          ..lineTo(xr, dalam)
          ..lineTo(xr - w, dalam);
      case 1:
        p.lineTo(xr - w * .2, dalam);
      case 2:
        p
          ..lineTo(xr - w * .22, dalam)
          ..lineTo(xr - w * .78, dalam);
      default:
        final tengah = (b + dalam) / 2;
        p
          ..lineTo(xr, dalam)
          ..lineTo(xr - w * .5, dalam)
          ..lineTo(xr - w * .5, tengah)
          ..lineTo(xr - w, tengah);
    }
    p.lineTo(xr - w, b);
  }
  return p
    ..lineTo(kiri, b)
    ..close();
}

/// Kilap, garis tepi, dan alur bilah kunci.
void gambarHiasanPitaClan(
  Canvas canvas, {
  required Path pita,
  required double kiri,
  required double ujung,
  required double cy,
  required double tinggi,
  required Color warna,
}) {
  canvas.save();
  canvas.clipPath(pita);
  canvas.drawRect(
    Rect.fromLTRB(kiri, cy - tinggi, ujung, cy - tinggi * .18),
    Paint()..color = Colors.white.withValues(alpha: .15),
  );
  canvas.restore();
  canvas.drawPath(pita, _garis(_terang(warna), tinggi * .055));
  canvas.drawLine(
    Offset(kiri, cy + tinggi * .23),
    Offset(ujung - tinggi * .3, cy + tinggi * .23),
    _garis(_gelap(warna), tinggi * .05),
  );
}

/// Medali badge level sebagai kepala kunci: tiap style punya bingkai
/// sendiri (cincin, gerigi, segi, bintang, lidah api, pancaran), ditambah
/// mahkota mulai style 8 dan sayap mulai style 12. [isiTengah] menggantikan
/// ikon perkakas (logo gacha).
void gambarMedaliLevel(
  Canvas canvas, {
  required Offset pusat,
  required double r,
  required int style,
  required Color warna,
  required Path Function(String) bacaPath,
  int level = 0,
  void Function()? isiTengah,
}) {
  final s = style.clamp(0, 19);
  final terang = _terang(warna);
  final gelap = _gelap(warna);
  final pekat = _pekat(warna);
  final kotak = Rect.fromCircle(center: pusat, radius: r * 1.25);
  Paint logam([bool balik = false]) => Paint()
    ..shader = LinearGradient(
      begin: balik ? Alignment.bottomRight : Alignment.topLeft,
      end: balik ? Alignment.topLeft : Alignment.bottomRight,
      colors: [terang, warna, gelap],
    ).createShader(kotak);
  Offset di(double x, double y) => pusat + Offset(x * r, y * r);
  void tempa(Path p) {
    canvas.drawPath(p, logam());
    canvas.drawPath(p, _garis(pekat, r * .06));
  }

  // Sayap lengkung: 2 sampai 4 bulu pada tingkat tinggi.
  final bulu = s < 12 ? 0 : (s < 15 ? 2 : (s < 18 ? 3 : 4));
  for (var i = bulu - 1; i >= 0; i--) {
    final t = i / math.max(1, bulu - 1);
    final y = -.45 + .85 * t;
    final x = -(1.75 + .2 * (s - 12) / 7 - .3 * t);
    Offset k(double px, double py) => di(px, py);
    final p = Path()..moveTo(k(-.55, y - .2).dx, k(-.55, y - .2).dy);
    void lengkung(Offset k1, Offset k2, Offset akhir) =>
        p.cubicTo(k1.dx, k1.dy, k2.dx, k2.dy, akhir.dx, akhir.dy);
    lengkung(k(-.95, y - .14), k(x + .25, y - .14), k(x, y - .42));
    lengkung(k(x + .02, y - .02), k(x + .42, y + .26), k(-.55, y + .24));
    tempa(p..close());
  }

  Offset kutub(double sudut, double jari) =>
      pusat + Offset.fromDirection(sudut, jari * r);
  const puncakAtas = -math.pi / 2;
  Path poligon(List<Offset> titik) => Path()..addPolygon(titik, true);
  Path segi(int n, double jari, [double putar = 0]) => poligon([
    for (var i = 0; i < n; i++)
      kutub(puncakAtas + putar + i * 2 * math.pi / n, jari),
  ]);
  Path bintang(int n, double luar, double dalam, [double putar = 0]) =>
      poligon([
        for (var i = 0; i < n * 2; i++)
          kutub(puncakAtas + putar + i * math.pi / n, i.isEven ? luar : dalam),
      ]);
  Path gerigi(int n, double luar, double dalam, [double putar = 0]) {
    final langkah = 2 * math.pi / n;
    return poligon([
      for (var i = 0; i < n; i++)
        for (final (geser, jari) in [
          (-.22, luar),
          (.22, luar),
          (.34, dalam),
          (.66, dalam),
        ])
          kutub(puncakAtas + putar + (i + geser) * langkah, jari),
    ]);
  }

  Path api(int n, double luar, double dalam) {
    final langkah = 2 * math.pi / n;
    final awal = kutub(puncakAtas, dalam);
    final p = Path()..moveTo(awal.dx, awal.dy);
    for (var i = 0; i < n; i++) {
      final sudut = puncakAtas + i * langkah;
      final k1 = kutub(sudut + langkah * .25, luar * .96);
      final ujung = kutub(sudut + langkah * .95, luar);
      final k2 = kutub(sudut + langkah * .7, dalam * 1.06);
      final akhir = kutub(sudut + langkah, dalam);
      p
        ..quadraticBezierTo(k1.dx, k1.dy, ujung.dx, ujung.dy)
        ..quadraticBezierTo(k2.dx, k2.dy, akhir.dx, akhir.dy);
    }
    return p..close();
  }

  Path bulat(double jari) =>
      Path()..addOval(Rect.fromCircle(center: pusat, radius: r * jari));
  void butir(int n, double jari, double besar, [double putar = 0]) {
    for (var i = 0; i < n; i++) {
      final o = kutub(puncakAtas + putar + i * 2 * math.pi / n, jari);
      canvas.drawCircle(o, r * besar, Paint()..color = terang);
      canvas.drawCircle(o, r * besar, _garis(pekat, r * .035));
    }
  }

  // Permata atas, bawah, dan kiri; sisi kanan milik bilah kunci.
  void permata(double jari, double besar) {
    for (final a in const [puncakAtas, math.pi / 2, math.pi]) {
      _permata(canvas, kutub(a, jari), r * besar, warna);
    }
  }

  switch (s) {
    case 0:
      tempa(bulat(1.06));
    case 1:
      tempa(bulat(1.16));
      canvas.drawPath(bulat(1.05), _garis(pekat, r * .07));
    case 2:
      tempa(bulat(1.06));
      butir(8, 1.14, .1);
    case 3:
      tempa(gerigi(4, 1.28, 1.05, math.pi / 4));
    case 4 || 5 || 6:
      tempa(gerigi(s * 2 - 2, 1.27, 1.05));
    case 7:
      tempa(gerigi(12, 1.27, 1.06));
    case 8:
      tempa(segi(6, 1.28));
      butir(6, 1.2, .07);
    case 9:
      tempa(segi(8, 1.25, math.pi / 8));
      butir(8, 1.14, .08, math.pi / 8);
    case 10:
      tempa(bintang(8, 1.36, 1.08));
    case 11:
      tempa(bintang(8, 1.22, 1.08, math.pi / 8));
      tempa(bintang(8, 1.4, 1.02));
    case 12:
      tempa(gerigi(14, 1.25, 1.08));
      permata(1.2, .2);
    case 13:
      tempa(bintang(16, 1.36, 1.08));
    case 14:
      tempa(bintang(6, 1.45, 1.1));
      butir(6, 1.32, .08);
    case 15:
      tempa(gerigi(16, 1.3, 1.1));
      tempa(bulat(1.12));
    case 16:
      tempa(api(10, 1.38, 1.06));
    case 17:
      tempa(api(14, 1.4, 1.06));
    case 18:
      tempa(bintang(20, 1.38, 1.1));
      tempa(bulat(1.12));
      permata(1.24, .2);
    default:
      tempa(bintang(24, 1.44, 1.1));
      tempa(gerigi(12, 1.24, 1.08, math.pi / 12));
      permata(1.26, .23);
  }
  canvas.drawCircle(pusat, r * .9, Paint()..color = gelap);
  canvas.drawCircle(pusat, r * .84, logam(true));
  canvas.drawCircle(
    pusat,
    r * .74,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -.35),
        colors: [Color.lerp(warna, Colors.black, .6)!, pekat],
      ).createShader(Rect.fromCircle(center: pusat, radius: r * .74)),
  );
  // Lingkaran progres level: jalur redup penuh, busur terang
  // sepanjang progres level dalam style ini (tidak selalu full).
  if (level > 0) {
    final kotakLingkaran = Rect.fromCircle(center: pusat, radius: r * .97);
    canvas.drawArc(
      kotakLingkaran,
      0,
      math.pi * 2,
      false,
      _garis(terang.withValues(alpha: .18), r * .09),
    );
    canvas.drawArc(
      kotakLingkaran,
      -math.pi / 2,
      math.pi * 2 * progresLingkaranClan(level),
      false,
      _garis(terang, r * .09),
    );
  }
  canvas.drawArc(
    Rect.fromCircle(center: pusat, radius: r * .79),
    math.pi * 1.1,
    math.pi * .55,
    false,
    _garis(Colors.white.withValues(alpha: .75), r * .045),
  );
  // Mahkota: 3, 5, lalu 7 ujung.
  if (s >= 8) {
    final ujung = s < 12 ? 3 : (s < 16 ? 5 : 7);
    final lebar = s < 12 ? .4 : (s < 16 ? .56 : .7);
    final jarak = 2 * lebar / (ujung - 1);
    Offset puncak(int i) => di(
      -lebar + i * jarak,
      -1.5 + .18 * (i - ujung ~/ 2).abs() / (ujung ~/ 2),
    );
    final kiriBawah = di(-lebar * .82, -1.05);
    final kananBawah = di(lebar * .82, -1.05);
    final lengkung = di(0, -1.16);
    final mahkota = Path()
      ..moveTo(kiriBawah.dx, kiriBawah.dy)
      ..lineTo(puncak(0).dx, puncak(0).dy);
    for (var i = 0; i < ujung - 1; i++) {
      final lembah = di(-lebar + i * jarak + jarak / 2, -1.2);
      mahkota
        ..lineTo(lembah.dx, lembah.dy)
        ..lineTo(puncak(i + 1).dx, puncak(i + 1).dy);
    }
    mahkota
      ..lineTo(kananBawah.dx, kananBawah.dy)
      ..quadraticBezierTo(
        lengkung.dx,
        lengkung.dy,
        kiriBawah.dx,
        kiriBawah.dy,
      )
      ..close();
    tempa(mahkota);
  }

  if (isiTengah != null) {
    isiTengah();
    return;
  }
  final sisi = r * 1.04;
  canvas.save();
  canvas.translate(pusat.dx - sisi / 2, pusat.dy - sisi / 2);
  canvas.scale(sisi / 24);
  canvas.save();
  canvas.translate(.8, 1.1);
  for (final d in ikonTukangClan[s]) {
    canvas.drawPath(bacaPath(d), Paint()..color = Colors.black54);
  }
  canvas.restore();
  final isi = Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.white, terang],
    ).createShader(const Rect.fromLTWH(0, 0, 24, 24));
  for (final d in ikonTukangClan[s]) {
    canvas.drawPath(bacaPath(d), isi);
  }
  for (final d in ukiranTukangClan[s]) {
    canvas.drawPath(bacaPath(d), Paint()..color = gelap);
  }
  canvas.restore();
}
