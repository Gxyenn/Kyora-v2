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

/// Progres lingkaran badge dalam satu style (50 level): buletnya
/// tidak full — busurnya memanjang mengikuti level, penuh tepat
/// sebelum naik style berikutnya.
double progresLingkaranClan(int level) =>
    level <= 1 ? .04 : (((level - 1) % 50) + 1) / 50;

/// Ruang kecil di kiri medali supaya cincinnya tidak terpotong.
double ruangSayapClan(double tinggi, int style) =>
    tinggi * (style >= 19 ? .14 : .02);

/// Panjang pita tambahan di kanan tag; naik sedikit tiap style.
double ekorPitaClan(double tinggi, int style) =>
    tinggi * (.12 + .18 * style.clamp(0, 19) / 19);

Color _terang(Color w) => Color.lerp(w, Colors.white, .65)!;
Color _gelap(Color w) => Color.lerp(w, Colors.black, .5)!;
Color _pekat(Color w) => Color.lerp(w, Colors.black, .82)!;

Paint _garis(Color warna, double tebal) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = tebal
  ..color = warna;

/// Ujung pita tiap style: titik awal lalu segmen (2 angka garis, 4 angka
/// lengkung), relatif ke ujung kanan dan tengah pita, satuan tinggi pita.
const _ujungPita = <List<List<double>>>[
  [[-.5, -.5], [0, -.5, 0, 0], [0, .5, -.5, .5]],
  [[-.24, -.5], [0, -.5, 0, -.26], [0, 0], [0, .26], [0, .5, -.24, .5]],
  [[-.1, -.5], [.04, -.5, -.02, -.36], [-.3, .36], [-.34, .5, -.48, .5]],
  [[-.48, -.5], [-.34, -.5, -.3, -.36], [-.02, .36], [.04, .5, -.1, .5]],
  [[-.08, -.5], [.02, -.48, -.06, -.36], [-.26, -.08], [-.31, 0, -.26, 0], [-.31, 0, -.26, .08], [-.06, .36], [.02, .48, -.08, .5]],
  [[-.14, -.5], [.04, -.5, -.04, -.34], [-.46, 0], [-.04, .34], [.04, .5, -.14, .5]],
  [[-.34, -.5], [-.02, -.46, -.1, -.24], [-.16, -.08, 0, 0], [-.16, .08, -.1, .24], [-.02, .46, -.34, .5]],
  [[-.16, -.5], [.08, -.38, -.1, -.2], [.08, 0, -.02, 0], [.08, 0, -.1, .2], [.08, .38, -.16, .5]],
  [[-.14, -.5], [.08, -.34, -.12, -.17], [.1, 0, 0, 0], [.1, 0, -.12, .17], [.08, .34, -.14, .5]],
  [[-.34, -.5], [-.22, -.5, -.14, -.34], [.02, -.04, 0, 0], [.02, .04, -.14, .34], [-.22, .5, -.34, .5]],
  [[-.62, -.5], [-.3, -.18, 0, 0], [-.3, .18, -.62, .5]],
  [[-.34, -.5], [-.26, -.5, -.22, -.42], [0, -.16], [.02, -.1, .02, 0], [.02, .1, 0, .16], [-.22, .42], [-.26, .5, -.34, .5]],
  [[-.3, -.5], [0, -.22], [-.2, 0], [0, .22], [-.3, .5]],
  [[-.3, -.5], [-.18, -.5, -.18, -.38], [-.18, -.22, -.06, -.2], [.04, -.18, .02, 0], [.04, .18, -.06, .2], [-.18, .22, -.18, .38], [-.18, .5, -.3, .5]],
  [[-.02, -.5], [-.36, -.24, 0, 0], [-.36, .24, -.02, .5]],
  [[0, -.5], [-.06, -.22, -.3, -.06], [-.4, .04, -.3, .18], [-.14, .4, -.56, .5]],
  [[-.6, -.5], [-.2, -.5, -.26, -.22], [-.2, -.04, .06, 0], [-.2, .04, -.26, .22], [-.2, .5, -.6, .5]],
  [[-.44, -.5], [-.1, -.38], [-.24, -.2, -.16, -.16], [.06, 0], [-.16, .16], [-.24, .2, -.1, .38], [-.44, .5]],
  [[-.02, -.5], [-.1, -.3, -.34, -.24], [-.14, -.12, .08, 0], [-.14, .12, -.34, .24], [-.1, .3, -.02, .5]],
  [[-.5, -.5], [-.34, -.42, -.16, -.46], [-.2, -.24, -.04, -.2], [-.08, -.08, .12, 0], [-.08, .08, -.04, .2], [-.2, .24, -.16, .46], [-.34, .42, -.5, .5]],
];

/// Bingkai bulat tiap style: jumlah sisi, kedalaman lengkung, putaran.
const _bingkai = <(int, double, int)>[
  (0, 0, 0),
  (0, 0, 0),
  (0, 0, 0),
  (0, 0, 0),
  (4, .045, 1),
  (4, .045, 0),
  (6, .035, 0),
  (6, .035, 1),
  (8, .025, 1),
  (8, .025, 0),
  (6, .06, 0),
  (8, .05, 0),
  (0, 0, 0),
  (10, .04, 0),
  (12, .038, 0),
  (4, .075, 0),
  (0, 0, 0),
  (6, .05, 0),
  (8, .055, 0),
  (16, .028, 0),
];

/// Bentuk pita utama: tiap style punya ujung sendiri.
Path pitaClan({
  required int style,
  required double kiri,
  required double ujung,
  required double cy,
  required double tinggi,
}) {
  final bentuk = _ujungPita[style.clamp(0, 19)];
  double x(double v) => ujung + v * tinggi;
  double y(double v) => cy + v * tinggi;
  final p = Path()
    ..moveTo(kiri, cy - tinggi / 2)
    ..lineTo(x(bentuk.first[0]), y(bentuk.first[1]));
  for (final t in bentuk.skip(1)) {
    if (t.length == 2) {
      p.lineTo(x(t[0]), y(t[1]));
    } else {
      p.quadraticBezierTo(x(t[0]), y(t[1]), x(t[2]), y(t[3]));
    }
  }
  return p
    ..lineTo(kiri, cy + tinggi / 2)
    ..close();
}

/// Garis luar bingkai, dimulai dari puncak supaya busur progres rapi.
Path _garisBingkai(Offset pusat, double r, int style) {
  final (n, dalam, putar) = _bingkai[style];
  final p = Path();
  for (var i = 0; i <= 96; i++) {
    final a = i * math.pi * 2 / 96;
    final jari = n == 0
        ? r
        : r * (1 - dalam + dalam * math.cos(n * a + putar * math.pi));
    final o = pusat + Offset.fromDirection(a - math.pi / 2, jari);
    i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
  }
  return p..close();
}

/// Bingkai bulat badge: bentuk dan hiasannya berbeda di tiap style, makin
/// tinggi makin kaya, seluruhnya satu warna mengikuti [warna].
void gambarBingkaiClan(
  Canvas canvas, {
  required Offset pusat,
  required double r,
  required int style,
  required Color warna,
  int level = 0,
}) {
  final s = style.clamp(0, 19);
  final terang = _terang(warna);
  final pekat = _pekat(warna);
  final kotak = Rect.fromCircle(center: pusat, radius: r);
  Offset kutub(double derajat, double jari) =>
      pusat + Offset.fromDirection((derajat - 90) * math.pi / 180, r * jari);
  void titik(double derajat, double jari, double besar) =>
      canvas.drawCircle(kutub(derajat, jari), r * besar, Paint()..color = terang);
  void busur(double derajat, double lebar, double jari, double tebal) =>
      canvas.drawArc(
        Rect.fromCircle(center: pusat, radius: r * jari),
        (derajat - 90 - lebar / 2) * math.pi / 180,
        lebar * math.pi / 180,
        false,
        _garis(terang.withValues(alpha: .9), r * tebal),
      );

  final luar = _garisBingkai(pusat, r * .94, s);
  // Pendar lembut di belakang dua style teratas.
  if (s >= 18) {
    canvas.drawPath(
      luar,
      _garis(terang.withValues(alpha: s == 19 ? .75 : .45), r * .26)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .2),
    );
  }
  canvas.drawPath(
    luar,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -.35),
        colors: [Color.lerp(warna, Colors.black, .55)!, pekat],
      ).createShader(kotak),
  );
  // Cincin: tipis di style awal, menebal pelan-pelan.
  final tebal = r * (s == 0 ? .09 : .13);
  canvas.drawPath(
    luar,
    _garis(terang.withValues(alpha: level > 0 ? .28 : 1), tebal),
  );
  if (level > 0) {
    final kilau = SweepGradient(
      colors: [terang, warna, Colors.white, terang],
      transform: const GradientRotation(-math.pi / 2),
    ).createShader(kotak);
    for (final ukuran in luar.computeMetrics()) {
      canvas.drawPath(
        ukuran.extractPath(0, ukuran.length * progresLingkaranClan(level)),
        _garis(Colors.white, tebal)..shader = kilau,
      );
    }
  }
  // Cincin dalam.
  if (const {2, 3, 7, 9, 11, 12, 14, 15, 17, 18, 19}.contains(s)) {
    canvas.drawPath(
      _garisBingkai(pusat, r * .72, s),
      _garis(terang.withValues(alpha: .5), r * .045),
    );
  } else {
    busur(-38, 70, .73, .06);
  }
  // Titik permata kecil.
  if (s == 3 || s == 8 || s == 9) {
    for (var i = 0; i < 4; i++) {
      titik(i * 90.0, .72, .065);
    }
  }
  // Busur samping di luar cincin.
  if (s == 12 || s == 17 || s == 19) {
    busur(90, 70, 1.13, .07);
    busur(270, 70, 1.13, .07);
  }
  // Busur bawah seperti daun laurel.
  if (s == 13 || s == 16 || s == 18) {
    busur(140, 56, 1.13, .08);
    busur(220, 56, 1.13, .08);
    titik(180, 1.13, .08);
  }
  if (s == 15 || s == 19) {
    for (final d in const [45.0, 135.0, 225.0, 315.0]) {
      titik(d, 1.12, .07);
    }
  }
  // Puncak: lapisan busur kedua dan liontin permata.
  if (s == 19) {
    busur(90, 40, 1.29, .055);
    busur(270, 40, 1.29, .055);
  }
  // Mahkota kecil sewarna badge, untuk empat style teratas.
  if (s >= 16) {
    Offset di(double x, double y) => pusat + Offset(x * r, y * r);
    final t = (s - 16) * .04;
    final mahkota = Path()
      ..addPolygon(
        s == 19
            ? [
                di(-.46, -.86),
                di(-.66, -1.26),
                di(-.36, -1.1),
                di(-.24, -1.38),
                di(-.11, -1.12),
                di(0, -1.5),
                di(.11, -1.12),
                di(.24, -1.38),
                di(.36, -1.1),
                di(.66, -1.26),
                di(.46, -.86),
              ]
            : [
                di(-.42, -.88),
                di(-.54, -1.18 - t),
                di(-.22, -1.05),
                di(0, -1.26 - t),
                di(.22, -1.05),
                di(.54, -1.18 - t),
                di(.42, -.88),
              ],
        true,
      );
    final logam = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Color.lerp(warna, Colors.white, .35)!],
      ).createShader(mahkota.getBounds());
    canvas.drawPath(mahkota, logam);
    if (s == 19) {
      for (final (y, b) in const [(-1.0, .13), (1.08, .19)]) {
        final permata = Path()
          ..addPolygon([
            di(0, y - b * 1.3),
            di(b, y),
            di(0, y + b * 1.3),
            di(-b, y),
          ], true);
        canvas.drawPath(permata, Paint()..color = warna);
        canvas.drawPath(permata, _garis(Colors.white, r * .05));
      }
    }
  }
}

/// Kilap diagonal, garis cahaya tepi atas, dan bintang kecil pada pita.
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
  final panjang = ujung - kiri;
  // Style puncak: pendar di luar pita.
  if (style >= 19) {
    canvas.drawPath(
      pita,
      Paint()
        ..color = _terang(warna).withValues(alpha: .7)
        ..maskFilter = MaskFilter.blur(BlurStyle.outer, tinggi * .16),
    );
  }
  canvas.save();
  canvas.clipPath(pita);
  // Dua sapuan cahaya miring seperti pantulan logam.
  for (final (x, lebar, alfa) in [(.52, .42, .16), (.76, .14, .1)]) {
    final awal = kiri + panjang * x;
    canvas.drawPath(
      Path()..addPolygon([
        Offset(awal + tinggi * .55, atas),
        Offset(awal + tinggi * (.55 + lebar), atas),
        Offset(awal + tinggi * lebar, atas + tinggi),
        Offset(awal, atas + tinggi),
      ], true),
      Paint()..color = Colors.white.withValues(alpha: alfa),
    );
  }
  canvas.drawRect(
    Rect.fromLTWH(kiri, atas, panjang, tinggi * .09),
    Paint()
      ..shader = LinearGradient(
        colors: [
          _terang(warna).withValues(alpha: 0),
          _terang(warna).withValues(alpha: .85),
        ],
      ).createShader(Rect.fromLTWH(kiri, atas, panjang, tinggi)),
  );
  canvas.restore();
  // Garis dalam halus mulai style ke-9, lebih terang di style teratas.
  if (style >= 8) {
    canvas.drawPath(
      pitaClan(
        style: style,
        kiri: kiri,
        ujung: ujung - tinggi * .14,
        cy: cy,
        tinggi: tinggi * .74,
      ),
      _garis(
        _terang(warna).withValues(alpha: style >= 14 ? .65 : .35),
        tinggi * .028,
      ),
    );
  }
  if (style >= 2) {
    // Style puncak mendapat bintang kedua di tepi bawah.
    for (final (o, r) in [
      (Offset(ujung - tinggi * .34, atas + tinggi * .04), tinggi * .2),
      if (style >= 19)
        (Offset(ujung - tinggi * .9, atas + tinggi * .96), tinggi * .14),
    ]) {
      canvas.drawPath(
      Path()
        ..moveTo(o.dx, o.dy - r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: .92),
    );
    }
  }
}

/// Medali badge level: bingkai per style berisi ikon perkakas. [isiTengah]
/// menggantikan ikonnya (logo gacha).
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
  gambarBingkaiClan(
    canvas,
    pusat: pusat,
    r: r,
    style: s,
    warna: warna,
    level: level,
  );

  if (isiTengah != null) {
    isiTengah();
    return;
  }
  final sisi = r * .96;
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
