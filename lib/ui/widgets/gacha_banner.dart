import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'gacha_ui.dart';
import 'warna_nama.dart';

/// Banner gacha: Border (`BannerGacha.kt`), Warna Nama
/// (`BannerGachaWarna.kt`), dan Altar Clan (`BannerAltarClan` di
/// `ClanGacha.kt`). Semua 200dp (altar 232dp), radius 26 (warna 28),
/// partikel tersedot saat mengisi, gelombang + bintang saat meledak.

const _tau = math.pi * 2;

Offset _arah(double sudut, double jari) =>
    Offset(math.cos(sudut) * jari, math.sin(sudut) * jari);

void _kilau(Canvas canvas, Offset c, double r, Color warna) {
  if (r <= 0) return;
  canvas.drawPath(
    Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close(),
    Paint()..color = warna,
  );
}

/// Penggerak banner: putaran latar linear berulang, daya mengisi, ledakan.
mixin _PenggerakBanner<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  late final AnimationController putaran;
  late final AnimationController daya;
  late final AnimationController ledak;

  void siapkanPenggerak({
    required int putaranMs,
    required int dayaMs,
    required int ledakMs,
  }) {
    putaran = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: putaranMs),
    );
    daya = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: dayaMs),
    );
    ledak = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: ledakMs),
    );
  }

  void sinkronPenggerak({required bool mengisi, required bool meledak}) {
    if (MediaQuery.disableAnimationsOf(context)) {
      putaran.stop();
    } else if (!putaran.isAnimating) {
      putaran.repeat();
    }
    if (mengisi) {
      if (!daya.isAnimating && daya.value < 1) daya.forward();
    } else if (daya.value != 0) {
      daya.value = 0;
    }
    if (meledak) {
      if (!ledak.isAnimating && ledak.value < 1) ledak.forward();
    } else if (ledak.value != 0) {
      ledak.value = 0;
    }
  }

  Listenable get gabungan => Listenable.merge([putaran, daya, ledak]);

  void buangPenggerak() {
    putaran.dispose();
    daya.dispose();
    ledak.dispose();
  }
}

// ---------------------------------------------------------------------------
// Banner Border: logo Kyora 3D di tengah cincin berkilau.
// ---------------------------------------------------------------------------

class BannerGacha extends StatefulWidget {
  const BannerGacha({
    super.key,
    required this.mengisi,
    required this.meledak,
    required this.warnaLedak,
    this.aksen,
  });
  final bool mengisi, meledak;
  final Color warnaLedak;
  final Color? aksen;

  @override
  State<BannerGacha> createState() => _BannerGachaState();
}

class _BannerGachaState extends State<BannerGacha>
    with TickerProviderStateMixin, _PenggerakBanner {
  @override
  void initState() {
    super.initState();
    siapkanPenggerak(putaranMs: 12000, dayaMs: 1700, ledakMs: 650);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sinkronPenggerak(mengisi: widget.mengisi, meledak: widget.meledak);
  }

  @override
  void didUpdateWidget(BannerGacha old) {
    super.didUpdateWidget(old);
    sinkronPenggerak(mengisi: widget.mengisi, meledak: widget.meledak);
  }

  @override
  void dispose() {
    buangPenggerak();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(K.radiusKartu),
    child: SizedBox(
      width: double.infinity,
      height: 200,
      child: AnimatedBuilder(
        animation: gabungan,
        builder: (_, _) => CustomPaint(
          painter: _BannerBorderPainter(
            t: putaran.value,
            d: daya.value,
            l: ledak.value,
            aksen: widget.aksen ?? K.accent,
            warnaLedak: widget.warnaLedak,
          ),
        ),
      ),
    ),
  );
}

/// Dua bilah monogram Kyora, dinormalkan ke titik tengah (ikon aplikasi).
const _bilah = <List<Offset>>[
  [
    Offset((662 - 627.5) / 154.5, (218 - 372.5) / 154.5),
    Offset((662 - 627.5) / 154.5, (313 - 372.5) / 154.5),
    Offset((552 - 627.5) / 154.5, (408 - 372.5) / 154.5),
    Offset((552 - 627.5) / 154.5, (313 - 372.5) / 154.5),
  ],
  [
    Offset((628 - 627.5) / 154.5, (369 - 372.5) / 154.5),
    Offset((703 - 627.5) / 154.5, (432 - 372.5) / 154.5),
    Offset((703 - 627.5) / 154.5, (527 - 372.5) / 154.5),
    Offset((571 - 627.5) / 154.5, (419 - 372.5) / 154.5),
  ],
];

class _BannerBorderPainter extends CustomPainter {
  const _BannerBorderPainter({
    required this.t,
    required this.d,
    required this.l,
    required this.aksen,
    required this.warnaLedak,
  });
  final double t, d, l;
  final Color aksen, warnaLedak;

  void _logo3d(Canvas canvas, Offset c, double r, double yaw, double nyala) {
    const lapisan = 18, tebal = .22;
    Offset proyeksi(Offset p, double z) {
      final x = p.dx * math.cos(yaw) + z * math.sin(yaw);
      final dalam = -p.dx * math.sin(yaw) + z * math.cos(yaw);
      final f = 5 / (5 + dalam);
      return Offset(c.dx + x * r * f, c.dy + p.dy * r * f);
    }

    var urutan = [
      for (var i = 0; i <= lapisan; i++) tebal - 2 * tebal * i / lapisan,
    ];
    if (math.cos(yaw) < 0) urutan = urutan.reversed.toList();
    for (var i = 0; i < urutan.length; i++) {
      final depan = i == urutan.length - 1;
      for (final bilah in _bilah) {
        final titik = [for (final p in bilah) proyeksi(p, urutan[i])];
        final jalur = Path()..moveTo(titik[0].dx, titik[0].dy);
        for (final p in titik.skip(1)) {
          jalur.lineTo(p.dx, p.dy);
        }
        jalur.close();
        if (depan) {
          canvas.drawPath(
            jalur,
            Paint()
              ..shader =
                  LinearGradient(
                    colors: [
                      Color.lerp(
                        Color.lerp(aksen, Colors.white, .72)!,
                        Colors.white,
                        nyala,
                      )!,
                      aksen,
                      Color.lerp(aksen, Colors.black, .28)!,
                    ],
                  ).createShader(
                    Rect.fromPoints(
                      Offset(c.dx - r, c.dy - r),
                      Offset(c.dx + r, c.dy + r),
                    ),
                  ),
          );
          canvas.drawPath(
            jalur,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = r * .018
              ..color = Colors.white.withValues(alpha: .85),
          );
        } else {
          canvas.drawPath(
            jalur,
            Paint()
              ..color = Color.lerp(
                Color.lerp(aksen, Colors.black, .72)!,
                Color.lerp(aksen, Colors.black, .28)!,
                i / lapisan,
              )!,
          );
        }
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final c = Offset(w / 2, h * .52);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            aksen.withValues(alpha: .30 + .30 * d),
            aksen.withValues(alpha: .08),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: c, radius: w * .6)),
    );
    final jari = h * .33 * (1 - .18 * d);
    final sudut = t * _tau + d * d * _tau * 3;
    canvas.drawCircle(
      c,
      jari,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * .004
        ..color = aksen.withValues(alpha: .35),
    );
    for (var i = 0; i < 8; i++) {
      _kilau(
        canvas,
        c + _arah(sudut + i * _tau / 8, jari),
        h * (i.isEven ? .028 : .015),
        aksen.withValues(alpha: .95),
      );
    }
    if (d > 0) {
      for (var i = 0; i < 28; i++) {
        final maju = (d * 4 + i * .137) % 1;
        final a = i * 2.4;
        final luar = h * .6 * (1 - maju);
        canvas.drawLine(
          c + _arah(a, luar),
          c + _arah(a, luar + h * .05),
          Paint()
            ..strokeWidth = h * .006
            ..color = Color.lerp(
              aksen,
              Colors.white,
              .8,
            )!.withValues(alpha: maju * d),
        );
      }
    }
    final melayang = Offset(0, math.sin(t * _tau * 3) * h * .016 * (1 - d));
    _logo3d(
      canvas,
      c + melayang,
      h * .19 * (1 + .15 * d),
      math.sin(t * _tau * 2) * .6 * (1 - d) + d * d * _tau * 2,
      d,
    );
    _kilau(
      canvas,
      c + melayang + Offset(h * .14, -h * .17),
      h * .04 * (.6 + .4 * math.sin(t * _tau * 5)),
      Colors.white,
    );
    if (l > 0 && l < 1) {
      for (var i = 0; i < 30; i++) {
        final pusat = c + _arah(i * 2.4, w * .7 * l * (.5 + (i % 5) * .14));
        _kilau(
          canvas,
          pusat,
          h * .04 * (1 - l),
          i % 3 == 0 ? Colors.white : warnaLedak,
        );
      }
      for (var k = 0; k <= 2; k++) {
        final maju = (l * 1.5 - k * .18).clamp(0.0, 1.0);
        canvas.drawCircle(
          c,
          w * maju,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * .05 * (1 - maju)
            ..color = warnaLedak.withValues(alpha: 1 - maju),
        );
      }
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = Colors.white.withValues(alpha: math.max(0, 1 - l * 2.2)),
      );
    }
  }

  @override
  bool shouldRepaint(_BannerBorderPainter old) =>
      old.t != t ||
      old.d != d ||
      old.l != l ||
      old.aksen != aksen ||
      old.warnaLedak != warnaLedak;
}

// ---------------------------------------------------------------------------
// Banner Warna Nama: nama sendiri berganti gaya warna acak di tengah.
// ---------------------------------------------------------------------------

class BannerGachaWarna extends StatefulWidget {
  const BannerGachaWarna({
    super.key,
    required this.mengisi,
    required this.meledak,
    required this.warnaLedak,
    this.nama = 'Namamu',
  });
  final bool mengisi, meledak;
  final Color warnaLedak;
  final String nama;

  @override
  State<BannerGachaWarna> createState() => _BannerGachaWarnaState();
}

class _BannerGachaWarnaState extends State<BannerGachaWarna>
    with TickerProviderStateMixin, _PenggerakBanner {
  final _acak = math.Random();
  int _indeks = katalogWarnaNama.length - 1;
  Timer? _timer;

  List<MapEntry<String, (String, List<Color>)>> get _semua =>
      katalogWarnaNama.entries.toList();

  @override
  void initState() {
    super.initState();
    siapkanPenggerak(putaranMs: 14000, dayaMs: 1700, ledakMs: 700);
    _jadwalGanti();
  }

  void _jadwalGanti() {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: widget.mengisi ? 240 : 2600), () {
      if (!mounted) return;
      setState(() => _indeks = _acak.nextInt(_semua.length));
      _jadwalGanti();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sinkronPenggerak(mengisi: widget.mengisi, meledak: widget.meledak);
  }

  @override
  void didUpdateWidget(BannerGachaWarna old) {
    super.didUpdateWidget(old);
    sinkronPenggerak(mengisi: widget.mengisi, meledak: widget.meledak);
    if (old.mengisi != widget.mengisi) _jadwalGanti();
  }

  @override
  void dispose() {
    _timer?.cancel();
    buangPenggerak();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gaya = _semua[_indeks.clamp(0, _semua.length - 1)];
    final wakil = gaya.value.$2.first;
    return ClipRRect(
      borderRadius: BorderRadius.circular(K.radiusKartu),
      child: SizedBox(
        width: double.infinity,
        height: 200,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: wakil),
          duration: Duration(milliseconds: widget.mengisi ? 200 : 260),
          builder: (_, aksen, _) => Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: gabungan,
                  builder: (_, _) => CustomPaint(
                    painter: _BannerWarnaPainter(
                      t: putaran.value,
                      d: daya.value,
                      l: ledak.value,
                      aksen: aksen ?? wakil,
                      palet: gaya.value.$2,
                      warnaLedak: widget.warnaLedak,
                    ),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: Duration(milliseconds: widget.mengisi ? 160 : 240),
                child: Column(
                  key: ValueKey(_indeks),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: NamaWarna(
                        widget.nama,
                        id: gaya.key,
                        ukuran: 38,
                        berat: FontWeight.w900,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${gaya.value.$1} · '
                        '${labelRaritasKode(raritasWarnaNama(gaya.key))}',
                        style: const TextStyle(
                          // Di atas artwork banner gelap: putih penuh
                          // agar kontras caption lolos (§2.3).
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BannerWarnaPainter extends CustomPainter {
  const _BannerWarnaPainter({
    required this.t,
    required this.d,
    required this.l,
    required this.aksen,
    required this.palet,
    required this.warnaLedak,
  });
  final double t, d, l;
  final Color aksen, warnaLedak;
  final List<Color> palet;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pusat = Offset(w / 2, h * .52);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            aksen.withValues(alpha: .30 + .30 * d),
            aksen.withValues(alpha: .08),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: pusat, radius: w * .62)),
    );
    final jari = h * .36 * (1 - .16 * d);
    final sudut = t * _tau * 2 + d * d * _tau * 3;
    canvas.drawCircle(
      pusat,
      jari,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * .004
        ..color = Colors.white.withValues(alpha: .22),
    );
    for (var i = 0; i < 8; i++) {
      _kilau(
        canvas,
        pusat + _arah(sudut + i * _tau / 8, jari),
        h * (i.isEven ? .026 : .014),
        palet[i % palet.length].withValues(alpha: .95),
      );
    }
    if (d > 0) {
      for (var i = 0; i < 28; i++) {
        final maju = (d * 4 + i * .137) % 1;
        final a = i * 2.4;
        final luar = h * .62 * (1 - maju);
        canvas.drawLine(
          pusat + _arah(a, luar),
          pusat + _arah(a, luar + h * .05),
          Paint()
            ..strokeWidth = h * .006
            ..color = palet[i % palet.length].withValues(alpha: maju * d),
        );
      }
    }
    if (l > 0 && l < 1) {
      for (var i = 0; i < 30; i++) {
        final p = pusat + _arah(i * 2.4, w * .7 * l * (.5 + (i % 5) * .14));
        _kilau(
          canvas,
          p,
          h * .04 * (1 - l),
          i % 3 == 0 ? Colors.white : warnaLedak,
        );
      }
      for (var k = 0; k <= 2; k++) {
        final maju = (l * 1.5 - k * .18).clamp(0.0, 1.0);
        canvas.drawCircle(
          pusat,
          w * maju,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * .05 * (1 - maju)
            ..color = warnaLedak.withValues(alpha: 1 - maju),
        );
      }
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = Colors.white.withValues(
            alpha: math.max(0, .5 * (1 - l * 2.2)),
          ),
      );
    }
    _kilau(
      canvas,
      pusat + Offset(w * .30, -h * .20),
      h * .035 * (.6 + .4 * math.sin(t * _tau * 5)),
      Colors.white,
    );
    _kilau(
      canvas,
      pusat + Offset(-w * .32, h * .17),
      h * .025 * (.6 + .4 * math.sin(t * _tau * 4 + 1).abs()),
      aksen.withValues(alpha: .95),
    );
  }

  @override
  bool shouldRepaint(_BannerWarnaPainter old) =>
      old.t != t ||
      old.d != d ||
      old.l != l ||
      old.aksen != aksen ||
      old.palet != palet ||
      old.warnaLedak != warnaLedak;
}

// ---------------------------------------------------------------------------
// Banner Altar Clan: segel segi enam, perisai crest + mahkota, chip pity L.
// ---------------------------------------------------------------------------

class BannerAltarClan extends StatefulWidget {
  const BannerAltarClan({
    super.key,
    required this.mengisi,
    required this.meledak,
    required this.warnaLedak,
    required this.warnaAksen,
    required this.pityLeg,
    required this.maxLeg,
    required this.pityMyth,
    required this.maxMyth,
  });
  final bool mengisi, meledak;
  final Color warnaLedak, warnaAksen;
  final int pityLeg, maxLeg, pityMyth, maxMyth;

  @override
  State<BannerAltarClan> createState() => _BannerAltarClanState();
}

class _BannerAltarClanState extends State<BannerAltarClan>
    with TickerProviderStateMixin, _PenggerakBanner {
  @override
  void initState() {
    super.initState();
    siapkanPenggerak(putaranMs: 14000, dayaMs: 1600, ledakMs: 600);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sinkronPenggerak(mengisi: widget.mengisi, meledak: widget.meledak);
  }

  @override
  void didUpdateWidget(BannerAltarClan old) {
    super.didUpdateWidget(old);
    sinkronPenggerak(mengisi: widget.mengisi, meledak: widget.meledak);
  }

  @override
  void dispose() {
    buangPenggerak();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(K.radiusKartu),
    child: SizedBox(
      width: double.infinity,
      height: 220,
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: gabungan,
              builder: (_, _) => CustomPaint(
                painter: _AltarClanPainter(
                  t: putaran.value,
                  d: daya.value,
                  l: ledak.value,
                  warnaAksen: widget.warnaAksen,
                  warnaLedak: widget.warnaLedak,
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ChipPityKecil(
                  teks: 'L ${widget.pityLeg}/${widget.maxLeg}',
                  warna: K.premium,
                ),
                const SizedBox(width: 6),
                ChipPityKecil(
                  teks: 'M ${widget.pityMyth}/${widget.maxMyth}',
                  warna: warnaRarityClan('M'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Path _segiEnam(Offset pusat, double jari, double putar) {
  final path = Path();
  for (var i = 0; i < 6; i++) {
    final a = putar + i * _tau / 6 - math.pi / 2;
    final titik = pusat + Offset(math.cos(a) * jari, math.sin(a) * jari);
    if (i == 0) {
      path.moveTo(titik.dx, titik.dy);
    } else {
      path.lineTo(titik.dx, titik.dy);
    }
  }
  return path..close();
}

void _berlian(Canvas canvas, Offset pusat, double jari, Color warna) {
  if (jari <= 0) return;
  canvas.drawPath(
    Path()
      ..moveTo(pusat.dx, pusat.dy - jari)
      ..lineTo(pusat.dx + jari * .68, pusat.dy)
      ..lineTo(pusat.dx, pusat.dy + jari)
      ..lineTo(pusat.dx - jari * .68, pusat.dy)
      ..close(),
    Paint()..color = warna,
  );
}

class _AltarClanPainter extends CustomPainter {
  const _AltarClanPainter({
    required this.t,
    required this.d,
    required this.l,
    required this.warnaAksen,
    required this.warnaLedak,
  });
  final double t, d, l;
  final Color warnaAksen, warnaLedak;

  void _perisai(Canvas canvas, Offset c, double r) {
    Path perisaiPath(double skala) {
      final s = r * skala;
      return Path()
        ..moveTo(c.dx, c.dy - s * .95)
        ..lineTo(c.dx + s * .82, c.dy - s * .58)
        ..lineTo(c.dx + s * .72, c.dy + s * .22)
        ..lineTo(c.dx, c.dy + s * 1.02)
        ..lineTo(c.dx - s * .72, c.dy + s * .22)
        ..lineTo(c.dx - s * .82, c.dy - s * .58)
        ..close();
    }

    canvas.drawPath(
      perisaiPath(1.06),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white,
            K.premium,
            Color.lerp(K.premium, Colors.black, .45)!,
          ],
        ).createShader(Rect.fromLTRB(c.dx - r, c.dy - r, c.dx + r, c.dy + r)),
    );
    canvas.drawPath(
      perisaiPath(.88),
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                warnaAksen,
                warnaAksen.withValues(alpha: .55),
                K.backgroundBottom,
              ],
            ).createShader(
              Rect.fromLTRB(c.dx - r, c.dy - r * .85, c.dx + r, c.dy + r * .95),
            ),
    );
    final s = r * .88;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - s * .95)
        ..lineTo(c.dx, c.dy + s * 1.02)
        ..lineTo(c.dx - s * .72, c.dy + s * .22)
        ..lineTo(c.dx - s * .82, c.dy - s * .58)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: .16 + .18 * d),
    );
    final denyut = 1 + .12 * math.sin(t * _tau * 4) + .22 * d;
    _berlian(canvas, c, r * .36 * denyut, Colors.white.withValues(alpha: .9));
    _berlian(canvas, c, r * .23 * denyut, K.premium);
    final yMahkota = c.dy - r * (1.22 + .06 * d);
    final lebarM = r * .52, tinggiM = r * .30;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - lebarM, yMahkota + tinggiM)
        ..lineTo(c.dx - lebarM * .85, yMahkota - tinggiM * .2)
        ..lineTo(c.dx - lebarM * .35, yMahkota + tinggiM * .38)
        ..lineTo(c.dx, yMahkota - tinggiM * .65)
        ..lineTo(c.dx + lebarM * .35, yMahkota + tinggiM * .38)
        ..lineTo(c.dx + lebarM * .85, yMahkota - tinggiM * .2)
        ..lineTo(c.dx + lebarM, yMahkota + tinggiM)
        ..close(),
      Paint()
        ..shader =
            const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, K.premium],
            ).createShader(
              Rect.fromLTRB(
                c.dx - lebarM,
                yMahkota - tinggiM,
                c.dx + lebarM,
                yMahkota + tinggiM,
              ),
            ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pusat = Offset(w / 2, h * .54);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            warnaAksen.withValues(alpha: .26 + .28 * d),
            K.premium.withValues(alpha: .06 + .16 * d),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: pusat, radius: w * .62)),
    );
    final jari = h * .34 * (1 - .16 * d);
    final putar = t * _tau + d * d * _tau * 2.5;
    canvas.drawPath(
      _segiEnam(pusat, jari, putar),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * .0055
        ..color = warnaAksen.withValues(alpha: .36 + .25 * d),
    );
    for (var k = 0; k < 6; k++) {
      final a = putar + k * _tau / 6;
      _berlian(
        canvas,
        pusat + Offset(math.cos(a) * jari, math.sin(a) * jari),
        h * .02,
        warnaAksen,
      );
    }
    if (d > 0) {
      for (var i = 0; i < 24; i++) {
        final maju = (d * 3.5 + i * .17) % 1;
        final sudut = (i % 6) * _tau / 6 + (i ~/ 6) * .26 + d * 1.8;
        final jarakLuar = h * .56 * (1 - maju);
        canvas.drawLine(
          pusat + _arah(sudut, jarakLuar),
          pusat + _arah(sudut, jarakLuar + h * .055),
          Paint()
            ..strokeWidth = h * .0065
            ..color = (i.isEven ? K.premium : warnaAksen).withValues(
              alpha: maju * d,
            ),
        );
      }
    }
    final ayunY = math.sin(t * _tau * 3) * h * .016 * (1 - d);
    _perisai(canvas, pusat + Offset(0, ayunY), h * .18 * (1 + .14 * d));
    if (l > 0 && l < 1) {
      for (var k = 0; k <= 2; k++) {
        final maju = (l * 1.45 - k * .16).clamp(0.0, 1.0);
        canvas.drawPath(
          _segiEnam(pusat, w * .85 * maju, maju * .6),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * .042 * (1 - maju)
            ..color = warnaLedak.withValues(alpha: 1 - maju),
        );
      }
      for (var i = 0; i < 24; i++) {
        final a = i * _tau / 24;
        final jarak = w * .68 * l * (.45 + (i % 4) * .16);
        _berlian(
          canvas,
          pusat + Offset(math.cos(a) * jarak, math.sin(a) * jarak),
          h * .036 * (1 - l),
          i % 3 == 0 ? Colors.white : warnaLedak,
        );
      }
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = Colors.white.withValues(alpha: math.max(0, 1 - l * 2.3)),
      );
    }
  }

  @override
  bool shouldRepaint(_AltarClanPainter old) =>
      old.t != t ||
      old.d != d ||
      old.l != l ||
      old.warnaAksen != warnaAksen ||
      old.warnaLedak != warnaLedak;
}
