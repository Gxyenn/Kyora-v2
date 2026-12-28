import 'dart:math' as math;

import 'package:flutter/material.dart';

const _tau = math.pi * 2;

/// Animasi plat clan: tiap style (0–19) punya gerak bertema sesuai namanya,
/// dan style tinggi mendapat lapisan tambahan supaya terasa lebih mewah.
///
/// [belakang] digambar di belakang medali, selain itu di depan pita. Semua
/// gerak memakai kelipatan bulat [fase] 0..1 sehingga putarannya mulus.
void efekTierClan(
  Canvas canvas,
  Size size, {
  required bool belakang,
  required int style,
  required Offset pusat,
  required double r,
  required double fase,
  required Color warna,
}) {
  final e = _Efek(canvas, size, pusat, r, fase, warna);
  if (belakang) {
    // Style 12+: sinar berputar; 19 (Abadi) dua lapis berlawanan arah.
    if (style >= 12) e.sinar(8, 1.55, 1, e.terang);
    if (style == 19) e.sinar(8, 1.42, -1, const Color(0xFFFFE07D));
    // Sayap cahaya untuk Fajar ke atas.
    if (style >= 18) e.kipas();
    return;
  }
  switch (style) {
    case 0: // Dasar: kilau tunggal yang berkedip.
      e.kerlip(1);
    case 1: // Perisai: busur penjaga berputar.
      e.busur(2, 1.14, 1);
    case 2: // Bintang: bintang berkelip di sepanjang pita.
      e.kerlip(4);
    case 3: // Kristal: pecahan permata mengorbit.
      e.permata(3, 1);
    case 4: // Imperial: debu emas naik.
      e.naik(5, const Color(0xFFFFE07D));
      e.busur(1, 1.14, 1, const Color(0xFFFFE07D));
    case 5: // Safir: riak air.
      e.riak(2);
    case 6: // Zamrud: daun melayang.
      e.daun(5);
    case 7: // Rubi: bara api naik.
      e.naik(8, const Color(0xFFFFA24D));
    case 8: // Topaz: kilatan matahari.
      e.busur(4, 1.18, 2, const Color(0xFFFFE07D));
      e.kerlip(3);
    case 9: // Opal: orbit pelangi.
      e.orbit(6, 1, pelangi: true);
    case 10: // Kobalt: dua cincin berlawanan.
      e.busur(3, 1.1, 1);
      e.busur(3, 1.24, -1);
    case 11: // Giok: riak dan daun.
      e.riak(2);
      e.daun(4);
    case 12: // Amber: komet madu.
      e.komet(2, 1);
      e.naik(4, const Color(0xFFFFC53D));
    case 13: // Obsidian: retakan bara dan komet gelap.
      e.komet(3, -1, const Color(0xFFFF4D6D));
      e.naik(6, const Color(0xFFFF4D6D));
    case 14: // Aurora: tirai cahaya.
      e.aurora();
      e.kerlip(3);
    case 15: // Nova: ledakan bintang.
      e.ledakan(10);
      e.orbit(3, 2);
    case 16: // Galaksi: spiral bintang.
      e.spiral(14);
      e.kerlip(4);
    case 17: // Petir: sambaran listrik.
      e.petir(3);
      e.busur(2, 1.2, 3, const Color(0xFFFFF27A));
    case 18: // Fajar: komet kembar dan debu fajar.
      e.komet(3, 1, const Color(0xFFFFD1A8));
      e.naik(9, const Color(0xFFFFD98A));
      e.riak(1);
    default: // Abadi: gabungan orbit pelangi, komet, ledakan, dan kerlip.
      e.orbit(8, 1, pelangi: true);
      e.komet(2, -2, const Color(0xFFFFE07D));
      e.ledakan(8);
      e.kerlip(5);
  }
}

class _Efek {
  _Efek(this.c, this.size, this.pusat, this.r, this.fase, this.warna)
    : terang = Color.lerp(warna, Colors.white, .55)!;
  final Canvas c;
  final Size size;
  final Offset pusat;
  final double r, fase;
  final Color warna, terang;

  double get _awal => pusat.dx + r;
  double get _lebar => size.width - _awal - size.height * .15;
  Offset _kutub(double a, double jari) =>
      pusat + Offset(math.cos(a), math.sin(a)) * jari;
  Paint _isi(Color w) => Paint()..color = w;
  Paint _garis(Color w, double tebal) => Paint()
    ..color = w
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = math.max(.8, tebal);

  void _bintang(Offset o, double s, Color w) {
    if (s <= 0) return;
    final t = s * .22;
    c.drawPath(
      Path()
        ..moveTo(o.dx, o.dy - s)
        ..lineTo(o.dx + t, o.dy - t)
        ..lineTo(o.dx + s, o.dy)
        ..lineTo(o.dx + t, o.dy + t)
        ..lineTo(o.dx, o.dy + s)
        ..lineTo(o.dx - t, o.dy + t)
        ..lineTo(o.dx - s, o.dy)
        ..lineTo(o.dx - t, o.dy - t)
        ..close(),
      _isi(w),
    );
  }

  void kerlip(int n) {
    for (var i = 0; i < n; i++) {
      final k = math.sin((fase + i / n) * _tau).clamp(0.0, 1.0);
      _bintang(
        Offset(
          _awal + _lebar * ((i + .5) / n),
          size.height * (i.isEven ? .22 : .76),
        ),
        size.height * .15 * k,
        Colors.white.withValues(alpha: k),
      );
    }
  }

  void busur(int n, double jari, int arah, [Color? w]) {
    final kotak = Rect.fromCircle(center: pusat, radius: r * jari);
    for (var i = 0; i < n; i++) {
      c.drawArc(
        kotak,
        (fase * arah + i / n) * _tau,
        _tau / n * .45,
        false,
        _garis(w ?? terang, r * .12),
      );
    }
  }

  void permata(int n, int arah) {
    for (var i = 0; i < n; i++) {
      final o = _kutub((fase * arah + i / n) * _tau, r * 1.14);
      final s = r * .2;
      c.drawPath(
        Path()
          ..moveTo(o.dx, o.dy - s)
          ..lineTo(o.dx + s * .6, o.dy)
          ..lineTo(o.dx, o.dy + s)
          ..lineTo(o.dx - s * .6, o.dy)
          ..close(),
        _isi(i.isEven ? Colors.white : terang),
      );
    }
  }

  void naik(int n, Color w) {
    for (var i = 0; i < n; i++) {
      final t = (fase + i * .37) % 1;
      final s = size.height * .055 * math.sin(t * math.pi);
      c.drawCircle(
        Offset(
          _awal + _lebar * ((i + .5) / n) + math.sin(t * _tau + i) * s,
          size.height * (.85 - .78 * t),
        ),
        math.max(0.0, s),
        _isi(w),
      );
    }
  }

  void daun(int n) {
    for (var i = 0; i < n; i++) {
      final t = (fase + i / n) % 1;
      final s = size.height * .09 * math.sin(t * math.pi);
      c.save();
      c.translate(
        _awal + _lebar * t,
        size.height * (.2 + .6 * ((i * .41) % 1)),
      );
      c.rotate(t * _tau);
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: s * 2, height: s),
        _isi(terang),
      );
      c.restore();
    }
  }

  void riak(int n) {
    for (var i = 0; i < n; i++) {
      final t = (fase + i / n) % 1;
      c.drawCircle(
        pusat,
        r * (.95 + .5 * t),
        _garis(terang.withValues(alpha: 1 - t), r * .11 * (1 - t)),
      );
    }
  }

  void orbit(int n, int arah, {bool pelangi = false}) {
    for (var i = 0; i < n; i++) {
      c.drawCircle(
        _kutub((fase * arah + i / n) * _tau, r * 1.14),
        r * .11,
        _isi(
          pelangi
              ? HSVColor.fromAHSV(
                  1,
                  (i * 360 / n + fase * 360) % 360,
                  .55,
                  1,
                ).toColor()
              : Colors.white,
        ),
      );
    }
  }

  void komet(int n, int arah, [Color? w]) {
    for (var i = 0; i < n; i++) {
      for (var e = 0; e < 6; e++) {
        final a = (fase * arah + i / n) * _tau - e * .13 * arah.sign;
        c.drawCircle(
          _kutub(a, r * 1.14),
          r * .13 * (1 - e * .13),
          _isi((w ?? terang).withValues(alpha: 1 - e * .16)),
        );
      }
    }
  }

  void ledakan(int n) {
    final t = (fase * 2) % 1;
    for (var i = 0; i < n; i++) {
      final a = i * _tau / n;
      c.drawLine(
        _kutub(a, r * (.95 + .45 * t)),
        _kutub(a, r * (1.1 + .55 * t)),
        _garis(Colors.white.withValues(alpha: 1 - t), r * .09),
      );
    }
  }

  void spiral(int n) {
    for (var i = 0; i < n; i++) {
      final t = (i / n + fase) % 1;
      c.drawCircle(
        _kutub(t * _tau * 2 + (i.isEven ? 0 : math.pi), r * (.9 + .6 * t)),
        r * .08 * (1 - t * .5),
        _isi(
          (i % 3 == 0 ? Colors.white : terang).withValues(alpha: 1 - t * .7),
        ),
      );
    }
  }

  void aurora() {
    for (var i = 0; i < 3; i++) {
      final jalur = Path()..moveTo(_awal, size.height * (.3 + i * .2));
      for (var x = 1; x <= 8; x++) {
        jalur.lineTo(
          _awal + _lebar * x / 8,
          size.height * (.3 + i * .2) +
              math.sin(fase * _tau + x * .9 + i * 2) * size.height * .1,
        );
      }
      c.drawPath(
        jalur,
        _garis(
          const [Color(0xAA5EEAD4), Color(0xAAC084FC), Color(0xAA60A5FA)][i],
          size.height * .09,
        ),
      );
    }
  }

  void petir(int n) {
    for (var i = 0; i < n; i++) {
      final t = (fase * 3 + i / n) % 1;
      if (t > .45) continue;
      final x = _awal + _lebar * ((i + .5) / n);
      final h = size.height;
      c.drawPath(
        Path()
          ..moveTo(x + h * .08, h * .05)
          ..lineTo(x - h * .07, h * .45)
          ..lineTo(x + h * .05, h * .48)
          ..lineTo(x - h * .09, h * .95),
        _garis(const Color(0xFFFFF27A).withValues(alpha: 1 - t * 2), h * .05),
      );
    }
  }

  void sinar(int n, double panjang, int arah, Color w) {
    final cat = _isi(w.withValues(alpha: .35));
    for (var i = 0; i < n; i++) {
      final a = (i + fase * arah) * _tau / n;
      final p = r * panjang * (i.isEven ? 1 : .86);
      c.drawPath(
        Path()
          ..moveTo(pusat.dx, pusat.dy)
          ..lineTo(_kutub(a - .09, p).dx, _kutub(a - .09, p).dy)
          ..lineTo(_kutub(a + .09, p).dx, _kutub(a + .09, p).dy)
          ..close(),
        cat,
      );
    }
  }

  void kipas() {
    final kepak = math.sin(fase * _tau) * .12;
    for (final sisi in const [-1, 1]) {
      for (var i = 0; i < 3; i++) {
        final a = math.pi + sisi * (.35 + i * .28 + kepak);
        c.drawLine(
          _kutub(a, r * .9),
          _kutub(a, r * (1.65 - i * .14)),
          _garis(const Color(0xFFFFE9B0), r * .14),
        );
      }
    }
  }
}
