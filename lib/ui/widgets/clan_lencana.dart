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

/// Logam bingkai, naik tiap 4 style: besi, tembaga, perak, emas, platina.
const _logam = <(Color, Color, Color)>[
  (Color(0xFFD5DAE1), Color(0xFF8B93A1), Color(0xFF4B5261)),
  (Color(0xFFF6C9A0), Color(0xFFC07A45), Color(0xFF71401F)),
  (Color(0xFFFFFFFF), Color(0xFFBCC7D8), Color(0xFF66748C)),
  (Color(0xFFFFEFA8), Color(0xFFEDAE1C), Color(0xFF8F5607)),
  (Color(0xFFFFFFFF), Color(0xFFFFD766), Color(0xFF8C6BE0)),
];

/// Medali badge level: statis, tanpa animasi. Medali bulat dengan sayap di
/// kiri dan mahkota di puncak; makin tinggi style, helai sayap, ujung
/// mahkota, dan logamnya (tiap 4 style) makin mewah. [peringkat] I–V tampil
/// sebagai titik. [isiTengah] menggantikan ikon perkakas (logo gacha).
void gambarMedaliLevel(
  Canvas canvas, {
  required Offset pusat,
  required double r,
  required int style,
  required int peringkat,
  required Color warna,
  required Path Function(String) bacaPath,
  void Function()? isiTengah,
}) {
  final s = style.clamp(0, 19);
  final (terang, tengah, gelap) = _logam[s ~/ 4];
  final kotak = Rect.fromCircle(center: pusat, radius: r * 1.25);
  Paint logam([bool balik = false]) => Paint()
    ..shader = LinearGradient(
      begin: balik ? Alignment.bottomRight : Alignment.topLeft,
      end: balik ? Alignment.topLeft : Alignment.bottomRight,
      colors: [terang, tengah, gelap],
    ).createShader(kotak);
  Offset di(double x, double y) => pusat + Offset(x * r, y * r);

  // Sayap melengkung di kiri: 0 sampai 4 helai.
  final helai = s < 2 ? 0 : (s < 6 ? 2 : (s < 12 ? 3 : 4));
  for (var i = 0; i < helai; i++) {
    final y = -.5 + i * (1.2 / math.max(1, helai - 1));
    final panjang = 1.3 - i * .06;
    canvas.drawPath(
      Path()
        ..moveTo(di(-.6, y - .2).dx, di(-.6, y - .2).dy)
        ..quadraticBezierTo(
          di(-1.2, y - .1).dx,
          di(-1.2, y - .1).dy,
          di(-panjang, y - .42).dx,
          di(-panjang, y - .42).dy,
        )
        ..quadraticBezierTo(
          di(-panjang, y + .24).dx,
          di(-panjang, y + .24).dy,
          di(-.6, y + .26).dx,
          di(-.6, y + .26).dy,
        )
        ..close(),
      logam(),
    );
  }

  canvas.drawCircle(pusat, r * 1.04, logam());
  canvas.drawCircle(pusat, r * .9, logam(true));
  canvas.drawCircle(
    pusat,
    r * .78,
    Paint()
      ..shader = RadialGradient(
        colors: [
          Color.lerp(warna, const Color(0xFF1A162D), .55)!,
          const Color(0xFF110E1C),
        ],
      ).createShader(kotak),
  );

  // Mahkota: mulai style ke-2, lima ujung mulai style 10.
  if (s >= 1) {
    final ujung = s >= 9 ? 5 : 3;
    final lebar = s >= 9 ? .82 : .66;
    const dasar = -.74, puncak = -1.25, lembah = -.95;
    final titik = <Offset>[di(-lebar * .8, dasar)];
    for (var i = 0; i < ujung; i++) {
      final x = -lebar + i * 2 * lebar / (ujung - 1);
      titik.add(di(x, i == ujung ~/ 2 ? puncak : puncak + .12));
      if (i < ujung - 1) titik.add(di(x + lebar / (ujung - 1), lembah));
    }
    titik.add(di(lebar * .8, dasar));
    canvas.drawPath(Path()..addPolygon(titik, true), logam());
    if (s >= 4) {
      canvas.drawCircle(
        di(0, -.9),
        r * .09,
        Paint()..color = const Color(0xFFE5484D),
      );
    }
  }

  if (isiTengah != null) {
    isiTengah();
  } else {
    final sisi = r * 1.16;
    canvas.save();
    canvas.translate(pusat.dx - sisi / 2, pusat.dy - sisi / 2);
    canvas.scale(sisi / 24);
    final isi = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Color.lerp(warna, Colors.white, .45)!],
      ).createShader(const Rect.fromLTWH(0, 0, 24, 24));
    for (final d in ikonTukangClan[s]) {
      canvas.drawPath(bacaPath(d), isi);
    }
    canvas.restore();
  }

  // Titik peringkat I–V di tepi bawah bingkai.
  final n = peringkat.clamp(1, 5);
  for (var i = 0; i < n; i++) {
    final a = math.pi / 2 - (i - (n - 1) / 2) * .34;
    final o = pusat + Offset.fromDirection(a, r * 1.02);
    canvas.drawCircle(o, r * .12, Paint()..color = const Color(0xFF110E1C));
    canvas.drawCircle(o, r * .075, Paint()..color = terang);
  }
}
