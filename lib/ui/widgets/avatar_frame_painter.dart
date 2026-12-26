// Port `Pelukis` dari BingkaiAvatar.kt (Kyora Kotlin). Semua ukuran turunan radius foto.
part of 'avatar_frame.dart';

class _Pelukis {
  _Pelukis(this.canvas, this.g, this.w, this.c, this.r, this.t, this.wings);
  final Canvas canvas;
  final AvatarFrameStyle g;
  final List<Color> w;
  final Offset c;
  final double r, t;
  final bool wings;

  Color get a => w[0];
  Color get b => w[1];
  Color get e => w[2];
  int get efek => g.id.startsWith('gi') ? 2 : (g.id.startsWith('gm') ? 1 : 0);

  double ayun(num kali, [double geser = 0]) =>
      math.sin(2 * math.pi * (t * kali + geser));
  double fase(num kali, [double geser = 0]) => (t * kali + geser) % 1;
  double rad(double derajat) => derajat * math.pi / 180;
  Offset titik(double s, double j) =>
      c + Offset(math.cos(rad(s)), math.sin(rad(s))) * (r * j);
  Offset xy(double x, double y) => c + Offset(x, y) * r;
  Color alfa(Color col, double o) => col.withValues(alpha: o.clamp(0.0, 1.0));
  Color campur(Color x, Color y, double k) => Color.lerp(x, y, k)!;

  Paint isi(Color col) => Paint()..color = col;
  Paint garis(Color col, double width, [StrokeCap cap = StrokeCap.butt]) =>
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = cap
        ..color = col;
  void bulat(Color col, double radius, [Offset? o]) =>
      canvas.drawCircle(o ?? c, radius, isi(col));
  void cincin(Color col, double radius, double width) =>
      canvas.drawCircle(c, radius, garis(col, width));
  void line(Color col, Offset x, Offset y, double width, [bool bulatUjung = false]) =>
      canvas.drawLine(x, y, garis(col, width, bulatUjung ? StrokeCap.round : StrokeCap.butt));
  void busur(Color col, double radius, double mulai, double sapu, double width) =>
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: radius),
        rad(mulai),
        rad(sapu),
        false,
        garis(col, width, StrokeCap.round),
      );
  void putar(double derajat, VoidCallback body) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(rad(derajat))
      ..translate(-c.dx, -c.dy);
    body();
    canvas.restore();
  }

  void poligon(Color col, List<Offset> p) =>
      canvas.drawPath(Path()..addPolygon(p, true), isi(col));

  void kelopak(Offset dari, Offset ke, double lebar, Color col) {
    final m = (dari + ke) / 2;
    final d = ke - dari;
    final n = Offset(-d.dy, d.dx) / math.max(1.0, d.distance) * lebar;
    canvas.drawPath(
      Path()
        ..moveTo(dari.dx, dari.dy)
        ..quadraticBezierTo(m.dx + n.dx, m.dy + n.dy, ke.dx, ke.dy)
        ..quadraticBezierTo(m.dx - n.dx, m.dy - n.dy, dari.dx, dari.dy)
        ..close(),
      isi(col),
    );
  }

  void kerlip(Offset p, double s, Color col) {
    if (s <= 0.5) return;
    bulat(alfa(col, .25), s * .8, p);
    kelopak(p - Offset(s, 0), p + Offset(s, 0), s * .28, col);
    kelopak(p - Offset(0, s), p + Offset(0, s), s * .28, col);
    bulat(Colors.white, s * .2, p);
  }

  void hati(Offset p, double h, Color col) {
    bulat(col, h * .62, p + Offset(-h * .5, -h * .3));
    bulat(col, h * .62, p + Offset(h * .5, -h * .3));
    poligon(col, [
      p + Offset(-h * 1.08, -h * .08),
      p + Offset(h * 1.08, -h * .08),
      p + Offset(0, h * 1.1),
    ]);
  }

  void bulu(double s, double dari, double ke, double lengkung, double lebar, Color col) =>
      kelopak(titik(s, dari), titik(s + lengkung, ke), r * lebar, col);

  void ekor(double ux, double uy, double x1, double y1, double x2, double y2,
      double tebal, Color ujung, bool belang, bool gembung) {
    final ayunan = ayun(2);
    final p0 = xy(.55, .88);
    final p1 = xy(x1, y1);
    final p2 = xy(x2 + ayunan * .05, y2);
    final p3 = xy(ux + ayunan * .10, uy + ayunan * .05);
    const n = 40;
    final pts = List.generate(n + 1, (i) {
      final k = i / n, m = 1 - k;
      return p0 * (m * m * m) + p1 * (3 * m * m * k) + p2 * (3 * m * k * k) + p3 * (k * k * k);
    });
    double jari(double k) =>
        r * tebal *
        (gembung ? .45 + math.sin(math.pi * math.min(1.0, k * .82 + .06)) : 1 - .25 * k);
    Color warna(int i) {
      final k = i / n;
      if (k > .78) return ujung;
      return belang && k > .25 && k < .75 && i % 8 < 3 ? e : b;
    }

    if (gembung) {
      for (var i = 6; i <= n; i++) {
        bulat(e, jari(i / n) + r * .03, pts[i]);
      }
    }
    for (var i = 6; i < n; i += 3) {
      final arah = pts[i + 1] - pts[i - 1];
      final maju = arah / math.max(1.0, arah.distance);
      final samping = Offset(-maju.dy, maju.dx);
      final th = jari(i / n);
      for (final s in [1.0, -1.0]) {
        kelopak(
          pts[i] + samping * (s * th * .5),
          pts[i] + samping * (s * th * 1.55) + maju * (th * 1.5),
          th * .35,
          warna(i),
        );
      }
    }
    for (var i = 0; i <= n; i++) {
      bulat(warna(i), jari(i / n), pts[i]);
    }
    for (var i = 8; i < n - 4; i += 5) {
      line(alfa(a, .7), pts[i], pts[i + 3], r * .018, true);
    }
  }

  void telinga(double tinggi, bool belang, Color dalam) {
    for (final s in [-1.0, 1.0]) {
      final p = -90 + s * 39;
      final kedut = ayun(3, s > 0 ? .25 : 0) * 1.5;
      final kiri = titik(p - 15, 1.04);
      final puncak = titik(p + s * 5 + kedut, tinggi);
      final kanan = titik(p + 15, 1.04);
      poligon(b, [kiri, puncak, kanan]);
      line(a, kiri, puncak, r * .035, true);
      line(a, puncak, kanan, r * .035, true);
      final dp = titik(p + s * 4 + kedut, tinggi - .14);
      poligon(dalam, [titik(p - 8, 1.09), dp, titik(p + 8, 1.09)]);
      for (final g in [-6.0, -2.0, 2.0, 6.0]) {
        bulu(p + g, 1.06, 1.24, g * .4, .025, alfa(Colors.white, .85));
      }
      for (final g in [-3.0, 3.0]) {
        kelopak(titik(p + s * 5 + kedut, tinggi - .08), titik(p + s * 5 + kedut + g, tinggi + .10), r * .02, a);
      }
      if (belang) {
        final tepi = s < 0 ? kiri : kanan;
        for (final k in [.35, .6]) {
          final dari = tepi + (puncak - tepi) * k;
          line(e, dari, (dari + dp) / 2, r * .045, true);
        }
      }
    }
  }

  void hewan(int tingkat, int jenis) {
    final napas = .5 + .5 * ayun(2);
    final belang = jenis == 2;
    final ujung = jenis == 3 ? Colors.white : a;
    if (tingkat > 1) aura();
    if (jenis == 3) {
      ekor(1.45, .10, 1.20, 1.40, 1.75, .80, .11, ujung, false, true);
    } else {
      ekor(1.30, .22, 1.25, 1.30, 1.62, .70, .085, ujung, belang, false);
    }
    telinga(jenis == 3 ? 1.72 : 1.58, belang, a);
    final pipi = jenis == 3 ? 1.40 : 1.30;
    for (final s in [1.0, -1.0]) {
      for (var i = 0; i < 5; i++) {
        final x = -8.0 + i * 11;
        bulu(s > 0 ? x : 180 - x, 1.02, pipi - (i % 2) * .08, s * 9, .06, i.isEven ? b : a);
      }
    }
    cincin(b, r * 1.05, r * .10);
    putar(t * 360, () {
      canvas.drawCircle(
        c,
        r * 1.075,
        garis(a, r * .05)
          ..shader = ui.Gradient.sweep(
            c,
            [Colors.transparent, a, Colors.transparent, a, Colors.transparent],
            [0, .25, .5, .75, 1],
          ),
      );
    });
    if (belang) {
      for (final s in [0.0, 180.0]) {
        for (final k in [-16.0, 0.0, 16.0]) {
          line(e, titik(s + k, 1.0), titik(s + k, 1.12), r * .05);
        }
      }
    }
    if (tingkat == 1) return;
    cincin(alfa(a, .45 + .25 * napas), r * 1.17, r * .018);
    for (final s in [-1.0, 1.0]) {
      for (var k = -1; k <= 1; k++) {
        line(alfa(a, .85), xy(s * .98, .22 + k * .12), xy(s * 1.38, .18 + k * .20), r * .022, true);
      }
    }
    final lonceng = xy(ayun(3) * .02, 1.11);
    bulat(const Color(0xFFFFD54A), r * .11, lonceng);
    bulat(e, r * .03, lonceng + Offset(0, r * .02));
  }

  void radial(double radius, List<Color> cols, List<double> stops) =>
      canvas.drawCircle(c, radius, Paint()..shader = ui.Gradient.radial(c, radius, cols, stops));

  void aura() {
    final napas = .5 + .5 * ayun(4);
    radial(
      r * (1.42 + .08 * napas),
      [alfa(b, .34 + .20 * napas), alfa(a, .12 + .08 * napas), Colors.transparent],
      [.55, .80, 1],
    );
    putar(t * 360, () {
      for (var i = 0; i < 8; i++) {
        final s = i * 45.0;
        poligon(alfa(a, .10 + .12 * napas), [titik(s - 5, 1.05), titik(s, 1.46), titik(s + 5, 1.05)]);
      }
    });
  }

  void sayap() {
    if (g.wing.isEmpty) return;
    final kepak = ayun(3) * 7;
    for (final sisi in [1.0, -1.0]) {
      double sd(double s) => sisi > 0 ? s : 180 - s;
      if (g.wing == 'bulu') {
        for (var lapis = 0; lapis < 3; lapis++) {
          final col = lapis == 0 ? b : (lapis == 1 ? campur(a, b, .35) : campur(a, Colors.white, .5));
          for (var i = 0; i < 7 - lapis; i++) {
            final s = -46 + i * 13 + kepak * (1 - i * .1) + lapis * 4;
            final pangkal = titik(sd(14.0 + i * 5), .86);
            final puncak = titik(sd(s), 1.66 - i * .075 - lapis * .14);
            kelopak(pangkal, puncak, r * (.13 - lapis * .015), alfa(col, .95));
            line(alfa(Colors.white, .45), pangkal, puncak, r * .012);
          }
        }
      } else if (g.wing == 'naga') {
        final akar = titik(sd(-12), .9);
        final siku = titik(sd(-50 + kepak), 1.36);
        final ujung = titik(sd(-24 + kepak), 1.70);
        final gigi = [titik(sd(kepak * .7), 1.56), titik(sd(22 + kepak * .5), 1.42), titik(sd(42), 1.18)];
        final path = Path()
          ..moveTo(akar.dx, akar.dy)
          ..lineTo(siku.dx, siku.dy)
          ..lineTo(ujung.dx, ujung.dy);
        var dari = ujung;
        for (final ke in gigi) {
          final m = (dari + ke) / 2;
          final d = m + (c - m) * .28;
          path.quadraticBezierTo(d.dx, d.dy, ke.dx, ke.dy);
          dari = ke;
        }
        path.close();
        canvas.drawPath(
          path,
          Paint()..shader = ui.Gradient.radial(c, r * 1.7, [b, campur(b, Colors.black, .45)]),
        );
        canvas.drawPath(path, garis(a, r * .028));
        for (final p in [...gigi, ujung]) {
          line(alfa(a, .85), siku, p, r * .022);
        }
        poligon(e, [siku, titik(sd(-60 + kepak), 1.50), titik(sd(-45 + kepak), 1.40)]);
      } else {
        for (var i = 0; i < 4; i++) {
          final s = -40 + i * 25 + ayun(4, i * .12) * 5;
          final u = 1.66 - i * .1;
          poligon(alfa(w[i % 3], .9), [titik(sd(s + 13), .98), titik(sd(s - 6), 1.24), titik(sd(s - 10), u), titik(sd(s + 5), 1.20)]);
          line(alfa(Colors.white, .7), titik(sd(s + 8), 1.02), titik(sd(s - 9), u - .05), r * .016);
        }
      }
    }
  }

  void sayapMegah() {
    final kepak = ayun(2) * 6;
    for (final sisi in [1.0, -1.0]) {
      double sd(double s) => sisi > 0 ? s : 180 - s;
      for (var lapis = 0; lapis < 4; lapis++) {
        final col = [w[1], campur(a, b, .45), a, Colors.white][lapis];
        for (var i = 0; i < 9 - lapis; i++) {
          final s = -74 + i * 11.5 + kepak * (1 - i * .08) + lapis * 3;
          final pangkal = titik(sd(8.0 + i * 4), .9);
          final puncak = titik(sd(s), 2.42 - i * .11 - lapis * .24);
          kelopak(pangkal, puncak, r * (.21 - lapis * .035), alfa(col, .92 - lapis * .06));
          if (lapis < 3) {
            line(alfa(Colors.white, .40), pangkal, puncak, r * .012);
            final p = fase(2, i * .09 + lapis * .21);
            bulat(alfa(Colors.white, math.sin(math.pi * p)), r * .04, pangkal + (puncak - pangkal) * p);
          }
        }
      }
      kerlip(titik(sd(-74 + kepak), 2.42), r * .20 * (.5 + .5 * ayun(4, sisi > 0 ? 0 : .5)), Colors.white);
    }
  }

  void sayapAbadi() {
    for (final sisi in [1.0, -1.0]) {
      double sd(double s) => sisi > 0 ? s : 180 - s;
      for (var lapis = 0; lapis < 5; lapis++) {
        final col = [w[2], b, campur(a, b, .5), campur(a, w[3], .35), Colors.white][lapis];
        for (var i = 0; i < 11 - lapis; i++) {
          final kepak = ayun(5, -i * .035 - lapis * .02) * 17;
          final s = -78 + i * 10 + kepak * (1 - i * .05) + lapis * 3;
          final u = 2.75 - i * .11 - lapis * .27 + .08 * ayun(5, -i * .06);
          final pangkal = titik(sd(6.0 + i * 4), .9);
          final puncak = titik(sd(s), u);
          kelopak(pangkal, puncak, r * (.22 - lapis * .03), alfa(col, .90));
          line(alfa(Colors.white, .45), pangkal, puncak, r * .012);
        }
      }
      kerlip(titik(sd(-78 + ayun(5) * 17), 2.75), r * (.20 + .10 * ayun(8)), Colors.white);
    }
  }

  void angin() {
    for (var i = 0; i < 9; i++) {
      final jari = r * (1.35 + (i % 5) * .27);
      final mulai = fase(1 + i % 3, i * .113) * 360;
      for (var k = 0; k < 3; k++) {
        canvas.drawArc(
          Rect.fromLTWH(c.dx - jari, c.dy - jari * .82, jari * 2, jari * 1.64),
          rad(mulai + k * 22),
          rad(24),
          false,
          garis(alfa(i.isEven ? Colors.white : a, .10 + k * .14), r * (.015 + k * .014), StrokeCap.round),
        );
      }
    }
  }

  void petirOrbit() {
    for (var i = 0; i < 6; i++) {
      final p = fase(8, i * .167);
      if (p >= .4) continue;
      final s = i * 60 + t * 360;
      final k = [titik(s, 1.12), titik(s + 9, 1.34), titik(s + 3, 1.42), titik(s + 14, 1.68)];
      final pudar = 1 - p * 2.2;
      for (var j = 0; j < 3; j++) {
        line(alfa(a, pudar * .5), k[j], k[j + 1], r * .08, true);
        line(alfa(Colors.white, pudar), k[j], k[j + 1], r * .025, true);
      }
    }
  }

  void buluTerbang() {
    for (var i = 0; i < 10; i++) {
      final p = fase(1 + i % 2, i * .1);
      final pos = xy(-2.3 + 4.6 * p, -1.6 + (i % 5) * .8 + .28 * ayun(4, i * .13));
      final s = rad(ayun(3, i * .21) * 40);
      final g = Offset(math.cos(s), math.sin(s)) * (r * .17);
      kelopak(pos - g, pos + g, r * .06, alfa(Colors.white, .85 * math.sin(math.pi * p)));
    }
  }

  void efekMewah() {
    final napas = .5 + .5 * ayun(3);
    radial(r * 2.3, [alfa(a, .22 + .12 * napas), alfa(b, .10), Colors.transparent], [.30, .70, 1]);
    putar(-t * 360, () {
      for (var i = 0; i < 16; i++) {
        busur(alfa(w[i % w.length], .55 + .4 * napas), r * 1.55, i * 22.5, 9, r * .05);
      }
    });
    for (var i = 0; i < 2; i++) {
      final p = fase(2, i * .5);
      cincin(alfa(Colors.white, .55 * (1 - p)), r * (1.15 + .9 * p), r * .03);
    }
    for (var i = 0; i < 6; i++) {
      kerlip(titik(t * 720 + i * 60, 1.55), r * .14 * (.6 + .4 * ayun(4, i * .17)), i.isEven ? Colors.white : a);
    }
  }

  void cincinBelakang() {
    if (g.ring == 'api') {
      for (var i = 0; i < 18; i++) {
        final s = i * 20 + t * 360;
        kelopak(titik(s - 10, 1.02), titik(s + 12, 1.30 + .14 * ayun(6, i * .37)), r * .11, alfa(w[i % 3], .9));
      }
    } else if (g.ring == 'duri') {
      putar(t * 360, () {
        for (var i = 0; i < 14; i++) {
          final s = i * (360 / 14);
          final u = i.isEven ? 1.36 + .05 * ayun(4) : 1.22;
          poligon(w[i % 3], [titik(s - 7, 1.06), titik(s, u), titik(s + 7, 1.06)]);
        }
      });
    }
  }

  void cincinUtama() {
    final radius = r * 1.08;
    cincin(alfa(a, .30), radius, r * .24);
    putar(t * 720, () {
      final cols = [...w, w.first];
      canvas.drawCircle(
        c,
        radius,
        garis(a, r * .13)
          ..shader = ui.Gradient.sweep(c, cols, [for (var i = 0; i < cols.length; i++) i / (cols.length - 1)]),
      );
    });
    for (final (k, mulai) in [t * 1440, -t * 1080 + 180].indexed) {
      final jari = radius + r * (k == 0 ? .035 : -.035);
      for (var i = 0; i < 3; i++) {
        busur(alfa(Colors.white, .30 + i * .25), jari, mulai + (k == 0 ? i * 14 : -i * 14), 16, r * .035);
      }
    }
    cincin(alfa(Colors.white, .75), r * 1.012, r * .022);
  }

  void cincinDepan() {
    switch (g.ring) {
      case 'ganda':
        cincin(alfa(e, .8), r * 1.23, r * .022);
        putar(-t * 720, () {
          for (var i = 0; i < 3; i++) {
            kerlip(titik(i * 120.0, 1.23), r * .10, a);
          }
        });
      case 'segmen':
        putar(-t * 720, () {
          for (var i = 0; i < 8; i++) {
            busur(w[i % w.length], r * 1.25, i * 45.0, 16 + 12 * (.5 + .5 * ayun(8, i * .125)), r * .065);
          }
        });
      case 'gelombang':
        for (var i = 0; i < 3; i++) {
          final p = fase(4, i / 3);
          cincin(alfa(w[i % 3], .85 * (1 - p)), r * (1.10 + .40 * p), r * .055 * (1 - p) + 1);
        }
      case 'bunga':
        for (final (k, s) in [-142.0, -112.0, 38.0, 66.0].indexed) {
          final pusat = titik(s, 1.13);
          final besar = r * (k.isEven ? .22 : .15) * (1 + .08 * ayun(4, k * .25));
          for (var i = 0; i < 5; i++) {
            final q = rad(i * 72 + t * 360);
            kelopak(pusat, pusat + Offset(math.cos(q), math.sin(q)) * besar, besar * .55, w[k % 2]);
          }
          bulat(const Color(0xFFFEF08A), besar * .22, pusat);
        }
      case 'laurel':
        for (final sisi in [-1.0, 1.0]) {
          for (var i = 0; i < 6; i++) {
            final s = 90 - sisi * (12 + i * 22);
            kelopak(titik(s, 1.10), titik(s - sisi * (16 + ayun(4, i * .08) * 4), 1.36), r * .085, i.isEven ? b : a);
          }
        }
    }
  }

  void atas() {
    final y = ayun(4) * .045;
    switch (g.top) {
      case 'halo':
        const emas = Color(0xFFFDE68A);
        for (final (col, tebal) in [(alfa(emas, .30), .20), (emas, .085), (Colors.white, .028)]) {
          final o = xy(-.60, -1.58 + y);
          canvas.drawOval(Rect.fromLTWH(o.dx, o.dy, r * 1.20, r * .34), garis(col, r * tebal));
        }
        final s = rad(t * 1440);
        kerlip(xy(.60 * math.cos(s), -1.41 + y + .17 * math.sin(s)), r * .13, Colors.white);
      case 'mahkota':
        final p = [
          for (final (x, v) in [(-.46, -1.04), (-.56, -1.46), (-.24, -1.27), (0.0, -1.62), (.24, -1.27), (.56, -1.46), (.46, -1.04)])
            xy(x, v + y),
        ];
        final path = Path()..addPolygon(p, true);
        canvas.drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(c.dx, c.dy - r * 1.6),
              Offset(c.dx, c.dy - r),
              const [Color(0xFFFEF9C3), Color(0xFFFBBF24), Color(0xFFB45309)],
              [0, .5, 1],
            ),
        );
        canvas.drawPath(path, garis(alfa(Colors.white, .8), r * .022));
        bulat(e, r * .075, xy(0, -1.22 + y));
        bulat(Colors.white, r * .025, xy(-.02, -1.24 + y));
        for (final (i, o) in [p[1], p[3], p[5]].indexed) {
          kerlip(o, r * .14 * (.5 + .5 * ayun(6, i * .33)), Colors.white);
        }
      case 'tanduk':
        for (final s in [-1.0, 1.0]) {
          kelopak(titik(-90 + s * 42, .98), titik(-90 + s * 24, 1.56), r * .19, b);
          kelopak(titik(-90 + s * 40, 1.04), titik(-90 + s * 25, 1.48), r * .075, e);
          bulat(alfa(e, .5 + .4 * ayun(6)), r * .055, titik(-90 + s * 24, 1.56));
        }
      case 'kucing':
        for (final sisi in [-1.0, 1.0]) {
          final s = -90 + sisi * 40;
          final kedut = ayun(2) * 3 * sisi;
          poligon(a, [titik(s - 21, 1.04), titik(s + kedut, 1.52), titik(s + 21, 1.04)]);
          poligon(alfa(Colors.white, .75), [titik(s - 10, 1.10), titik(s + kedut, 1.38), titik(s + 10, 1.10)]);
        }
    }
  }

  void partikel() {
    final p0 = g.particle;
    switch (p0) {
      case 'kerlip':
        for (var i = 0; i < 7; i++) {
          final nyala = math.max(0.0, ayun(4, i * .143));
          kerlip(titik(i * 51.4 + 12, 1.24 + (i % 3) * .09), r * .17 * nyala, i.isEven ? Colors.white : a);
        }
      case 'komet':
        for (final (k, mulai) in [0.0, 180.0].indexed) {
          for (var i = 0; i < 9; i++) {
            bulat(alfa(w[k * 2], 1 - i * .11), r * (.095 - i * .009), titik(t * 1080 + mulai - i * 7, 1.31));
          }
          bulat(Colors.white, r * .045, titik(t * 1080 + mulai, 1.31));
        }
      case 'bara' || 'gelembung' || 'hati':
        for (var i = 0; i < 9; i++) {
          final p = fase(3, i * .111);
          final x = (i.isEven ? 1 : -1) * (.55 + (i % 4) * .24) + .10 * ayun(6, i * .2);
          final pos = xy(x, 1.15 - 2.4 * p);
          final pudar = math.sin(math.pi * p).clamp(0.0, 1.0);
          final col = alfa(w[i % 3], pudar);
          final s = r * (.045 + (i % 3) * .022);
          if (p0 == 'hati') {
            hati(pos, s * 1.25, col);
          } else if (p0 == 'gelembung') {
            bulat(alfa(col, pudar * .35), s * 1.4, pos);
            canvas.drawCircle(pos, s * 1.4, garis(col, r * .022));
            bulat(alfa(Colors.white, pudar), s * .35, pos - Offset(s * .4, s * .4));
          } else {
            bulat(alfa(col, pudar * .35), s * 1.8, pos);
            bulat(col, s * .8, pos);
          }
        }
      case 'kelopak' || 'daun':
        for (var i = 0; i < 8; i++) {
          final p = fase(2, i * .125);
          final x = (i.isEven ? 1 : -1) * (.6 + (i % 3) * .3) + .18 * ayun(4, i * .17);
          final pos = xy(x, -1.35 + 2.6 * p);
          final q = rad(t * 1440 + i * 45);
          final g0 = Offset(math.cos(q), math.sin(q)) * (r * .12);
          kelopak(pos - g0, pos + g0, r * .075, alfa(w[i % 2], math.sin(math.pi * p)));
        }
      case 'petir':
        for (var i = 0; i < 4; i++) {
          final p = fase(6, i * .25);
          if (p >= .35) continue;
          final s = i * 90.0 + 45;
          poligon(alfa(a, 1 - p * 2), [titik(s - 4, 1.62), titik(s - 15, 1.28), titik(s - 3, 1.31), titik(s + 2, 1.06), titik(s + 11, 1.38), titik(s, 1.35)]);
        }
      case 'kristal':
        for (var i = 0; i < 6; i++) {
          final s = i * 60 + t * 360;
          final j = 1.34 + .07 * ayun(4, i * .17);
          poligon(alfa(w[i % 3], .95), [titik(s, j - .14), titik(s - 4.5, j), titik(s, j + .14), titik(s + 4.5, j)]);
          poligon(alfa(Colors.white, .7), [titik(s, j - .14), titik(s - 4.5, j), titik(s, j + .14)]);
        }
    }
  }

  void gambar() {
    if (g.id.startsWith('kb') || g.id.startsWith('ke')) {
      final jenis = g.name.startsWith('Kucing')
          ? 1
          : g.name.startsWith('Harimau')
          ? 2
          : g.name.startsWith('Serigala')
          ? 3
          : 0;
      if (jenis > 0) return hewan(g.id.startsWith('kb') ? 1 : 2, jenis);
    }
    final dev = g.premium;
    aura();
    if (efek == 2) angin();
    if (wings) {
      if (efek == 2) {
        sayapAbadi();
      } else if (dev || efek == 1) {
        sayapMegah();
      } else {
        sayap();
      }
    }
    cincinBelakang();
    cincinUtama();
    cincinDepan();
    atas();
    if (dev || efek > 0) efekMewah();
    partikel();
    if (efek > 0) petirOrbit();
    if (efek == 2) buluTerbang();
  }
}
