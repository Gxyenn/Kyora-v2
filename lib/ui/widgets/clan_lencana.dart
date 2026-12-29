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

double ruangSayapClan(double tinggi, int style) => style < 2
    ? tinggi * .012
    : tinggi * (.14 + .24 * style.clamp(0, 19) / 19);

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

/// Bentuk pita utama, seluruhnya lengkung. Keluarga ujung berganti tiap 4
/// style (kapsul, ekor walet, daun, hati, lidah api) dan lengkungnya makin
/// dalam di setiap style dalam keluarga itu.
Path pitaClan({
  required int style,
  required double kiri,
  required double ujung,
  required double cy,
  required double tinggi,
}) {
  final h = tinggi;
  final e = ujung;
  final a = cy - h / 2;
  final b = cy + h / 2;
  final d = h * .45;
  final q = (style % 4) / 3;
  final p = Path()..moveTo(kiri, a);
  switch (math.min(style ~/ 4, 4)) {
    case 0:
      final c = d * (.45 - .25 * q);
      final v = h * (.28 - .16 * q);
      p
        ..lineTo(e - d, a)
        ..cubicTo(e - c, a, e, cy - v, e, cy)
        ..cubicTo(e, cy + v, e - c, b, e - d, b);
    case 1:
      final t = d * (.75 + .3 * q);
      p
        ..lineTo(e - d * .35, a)
        ..quadraticBezierTo(e, a, e, a + h * .12)
        ..cubicTo(e - t * .5, a + h * .24, e - t, cy - h * .16, e - t, cy)
        ..cubicTo(e - t, cy + h * .16, e - t * .5, b - h * .24, e, b - h * .12)
        ..quadraticBezierTo(e, b, e - d * .35, b);
    case 2:
      final l = d * (1.35 + .15 * q);
      final w = h * (.06 + .1 * q);
      p
        ..lineTo(e - l, a)
        ..cubicTo(e - d * .55, a, e - d * .55, cy - w, e, cy)
        ..cubicTo(e - d * .55, cy + w, e - d * .55, b, e - l, b);
    case 3:
      final n = d * (.3 + .25 * q);
      p
        ..lineTo(e - d * .7, a)
        ..quadraticBezierTo(e, a, e, a + h * .27)
        ..quadraticBezierTo(e, cy - h * .04, e - n, cy)
        ..quadraticBezierTo(e, cy + h * .04, e, b - h * .27)
        ..quadraticBezierTo(e, b, e - d * .7, b);
    default:
      final f = h * (.05 + .09 * q);
      p
        ..lineTo(e - d * 1.35, a)
        ..cubicTo(e - d * .8, a, e - d * .55, a - f * .2, e - d * .05, a - f)
        ..quadraticBezierTo(e - d * .55, cy - h * .17, e, cy)
        ..quadraticBezierTo(e - d * .55, cy + h * .17, e - d * .05, b + f)
        ..cubicTo(e - d * .55, b + f * .2, e - d * .8, b, e - d * 1.35, b);
  }
  return p
    ..lineTo(kiri, b)
    ..close();
}

/// Lapisan ekor di belakang pita, mulai style ke-4.
void gambarEkorClan(
  Canvas canvas, {
  required int style,
  required double kiri,
  required double ujung,
  required double cy,
  required double tinggi,
  required Color warna,
}) {
  if (style < 3) return;
  // Ekor mengulang lengkung pita utama, sedikit lebih panjang di belakangnya.
  final ekor = pitaClan(
    style: style,
    kiri: kiri,
    ujung: ujung + tinggi * .26,
    cy: cy,
    tinggi: tinggi * .7,
  );
  canvas.drawPath(ekor, Paint()..color = _gelap(warna));
  canvas.drawPath(ekor, _garis(_terang(warna), tinggi * .035));
}

/// Kilap lengkung, garis tepi, garis dalam, dan permata pita.
void gambarHiasanPitaClan(
  Canvas canvas, {
  required int style,
  required Path pita,
  required double kiri,
  required double ujung,
  required double cy,
  required double tinggi,
  required Color warna,
}) {
  final atas = cy - tinggi / 2;
  canvas.save();
  canvas.clipPath(pita);
  canvas.drawPath(
    Path()
      ..moveTo(kiri, atas - tinggi * .1)
      ..lineTo(ujung, atas - tinggi * .1)
      ..lineTo(ujung, cy - tinggi * .22)
      ..quadraticBezierTo(
        (kiri + ujung) / 2,
        cy + tinggi * .06,
        kiri,
        cy - tinggi * .02,
      )
      ..close(),
    Paint()..color = Colors.white.withValues(alpha: .15),
  );
  canvas.restore();
  if (style >= 2) {
    canvas.drawPath(pita, _garis(_terang(warna), tinggi * .06));
  }
  if (style >= 8) {
    canvas.drawPath(
      pitaClan(
        style: style,
        kiri: kiri,
        ujung: ujung - tinggi * .16,
        cy: cy,
        tinggi: tinggi * .74,
      ),
      _garis(_terang(warna).withValues(alpha: .6), tinggi * .028),
    );
  }
  if (style >= 6) {
    _permata(
      canvas,
      // Ekor walet bertakik dalam: permata digeser ke dalam takik.
      Offset(ujung - tinggi * (style ~/ 4 == 1 ? .66 : .4), cy),
      tinggi * (style >= 16 ? .18 : .14),
      warna,
    );
  }
}

/// Medali badge level: statis, seluruhnya mengikuti [warna] badge. Bingkai
/// berganti tiap 4 style; sayap, mahkota, paku, dan liontin bertambah
/// bertahap. [isiTengah] menggantikan ikon perkakas (logo gacha).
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

  // Sayap: 0 sampai 5 bulu lengkung ke atas, makin panjang.
  final bulu = s < 2 ? 0 : (s < 6 ? 2 : (s < 10 ? 3 : (s < 15 ? 4 : 5)));
  final panjang = 1.32 + .55 * s / 19;
  for (var i = bulu - 1; i >= 0; i--) {
    final t = i / math.max(1, bulu - 1);
    final y = -.45 + .85 * t;
    final x = -(panjang - .34 * t);
    final ujung = di(x, y - .42);
    Path lengkung(Offset awal, Offset k1, Offset k2, Offset akhir) =>
        Path()
          ..moveTo(awal.dx, awal.dy)
          ..cubicTo(k1.dx, k1.dy, k2.dx, k2.dy, akhir.dx, akhir.dy);
    final p = lengkung(
      di(-.55, y - .2),
      di(-.95, y - .14),
      di(x + .25, y - .14),
      ujung,
    );
    final k1 = di(x + .02, y - .02);
    final k2 = di(x + .42, y + .26);
    final pangkal = di(-.55, y + .24);
    p
      ..cubicTo(k1.dx, k1.dy, k2.dx, k2.dy, pangkal.dx, pangkal.dy)
      ..close();
    canvas.drawPath(p, logam());
    canvas.drawPath(p, _garis(pekat, r * .045));
    final awalUrat = di(-.75, y + .03);
    final tengah = di(x + .35, y + .02);
    final akhirUrat = di(x + .14, y - .24);
    canvas.drawPath(
      Path()
        ..moveTo(awalUrat.dx, awalUrat.dy)
        ..quadraticBezierTo(tengah.dx, tengah.dy, akhirUrat.dx, akhirUrat.dy),
      _garis(terang, r * .035),
    );
  }

  // Bingkai: lingkaran, lalu kelopak lengkung 8, 10, 12, dan 16.
  Path kelopak(int n) {
    Offset kutub(double sudut, double jari) =>
        pusat + Offset.fromDirection(sudut, jari);
    final langkah = 2 * math.pi / n;
    final awal = kutub(-math.pi / 2, r * 1.05);
    final p = Path()..moveTo(awal.dx, awal.dy);
    for (var i = 0; i < n; i++) {
      final sudut = -math.pi / 2 + i * langkah;
      final kontrol = kutub(sudut + langkah / 2, r * 1.27);
      final akhir = kutub(sudut + langkah, r * 1.05);
      p.quadraticBezierTo(kontrol.dx, kontrol.dy, akhir.dx, akhir.dy);
    }
    return p..close();
  }

  final bingkai = switch (s ~/ 4) {
    0 => Path()..addOval(Rect.fromCircle(center: pusat, radius: r * 1.03)),
    1 => kelopak(8),
    2 => kelopak(10),
    3 => kelopak(12),
    _ => kelopak(16),
  };
  canvas.drawPath(bingkai, logam());
  canvas.drawPath(bingkai, _garis(pekat, r * .06));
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
  // Paku keling: 0, 2, 4, lalu 6 di tiap kelompok bingkai.
  final paku = (s % 4) * 2;
  for (var i = 0; i < paku; i++) {
    final o = pusat +
        Offset.fromDirection(math.pi / 2 + (i + .5) * 2 * math.pi / paku, r * .92);
    canvas.drawCircle(o, r * .085, Paint()..color = pekat);
    canvas.drawCircle(o, r * .048, Paint()..color = Colors.white);
  }

  // Liontin di bawah medali.
  if (s >= 10) {
    _permata(canvas, di(0, 1.02), r * .22, warna);
    if (s >= 15) {
      _permata(canvas, di(-.36, .98), r * .14, warna);
      _permata(canvas, di(.36, .98), r * .14, warna);
    }
  }

  // Mahkota lengkung: 3, 5, lalu 7 ujung berbutir.
  if (s >= 4) {
    final ujung = s < 8 ? 3 : (s < 14 ? 5 : 7);
    final lebar = s < 8 ? .5 : (s < 14 ? .66 : .82);
    final jarak = 2 * lebar / (ujung - 1);
    Offset puncak(int i) => di(
      -lebar + i * jarak,
      -1.27 + .16 * (i - ujung ~/ 2).abs() / (ujung ~/ 2),
    );
    final kiriBawah = di(-lebar * .82, -.8);
    final mahkota = Path()..moveTo(kiriBawah.dx, kiriBawah.dy);
    void ke(Offset kontrol, Offset akhir) => mahkota.quadraticBezierTo(
      kontrol.dx,
      kontrol.dy,
      akhir.dx,
      akhir.dy,
    );
    ke(di(-lebar * .98, -.98), puncak(0));
    for (var i = 0; i < ujung - 1; i++) {
      ke(di(-lebar + i * jarak + jarak / 2, -.82), puncak(i + 1));
    }
    ke(di(lebar * .98, -.98), di(lebar * .82, -.8));
    ke(di(0, -.93), kiriBawah);
    mahkota.close();
    canvas.drawPath(mahkota, logam());
    canvas.drawPath(mahkota, _garis(pekat, r * .045));
    for (var i = 0; i < ujung; i++) {
      canvas.drawCircle(puncak(i), r * .065, Paint()..color = terang);
    }
    if (s >= 12) _permata(canvas, di(0, -1.02), r * .15, warna);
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
