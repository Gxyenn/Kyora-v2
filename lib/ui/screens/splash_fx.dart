import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/kyora_logo.dart';

/// Efek di sekeliling logo splash.
///
/// Urutan (milidetik sejak masuk):
///   0–720    dua komet melesat dari sudut berlawanan
///   720      tabrakan: kilat, gelombang kejut, serpihan
///   720–1470 garis bilah ditempa lalu terisi (digambar `KyoraMark`)
///   950+     orbit miring mengitari logo
///
/// Kanvasnya seukuran logo dan sengaja menggambar keluar batas.
const double kSplashMasukMs = 2200;
const double _tabrak = 720;
const double _duaPi = math.pi * 2;

/// Kemajuan 0..1 untuk jendela waktu [mulai]..[mulai]+[lama].
double _fase(double t, double mulai, double lama) =>
    ((t - mulai) / lama).clamp(0.0, 1.0);

double _keluarHalus(double p) => Curves.easeOutCubic.transform(p);

/// Acak semu yang tetap: nilai sama untuk indeks sama di tiap frame.
double _acak(int i, int garam) {
  final v = math.sin(i * 12.9898 + garam * 78.233) * 43758.547;
  return v - v.floorToDouble();
}

Color _terang(Color c, double f) => Color.lerp(c, Colors.white, f)!;

void _serpih(Canvas canvas, Offset c, double r, Color warna) {
  final p = Path()
    ..moveTo(c.dx, c.dy - r * 1.7)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx, c.dy + r * 1.7)
    ..lineTo(c.dx - r, c.dy)
    ..close();
  canvas.drawPath(p, Paint()..color = warna);
}

/// Cahaya radial lembut.
void _pendar(Canvas canvas, Offset c, double r, Color warna) {
  final kotak = Rect.fromCircle(center: c, radius: r);
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [warna, warna.withValues(alpha: 0)],
      ).createShader(kotak),
  );
}

/// Orbit miring. Separuh belakang digambar di bawah logo, separuh depan di atas.
void _orbit(
  Canvas canvas,
  Offset pusat,
  double sisi,
  double t,
  double ulang,
  Color aksen, {
  required bool depan,
}) {
  final masuk = _keluarHalus(_fase(t, 950, 800));
  if (masuk <= 0) return;
  final rx = sisi * .8 * (.7 + .3 * masuk);
  final ry = rx * .27;
  const miring = -.36;
  Offset titik(double a) {
    final x = math.cos(a) * rx;
    final y = math.sin(a) * ry;
    return pusat +
        Offset(
          x * math.cos(miring) - y * math.sin(miring),
          x * math.sin(miring) + y * math.cos(miring),
        );
  }

  final warna = _terang(aksen, .5);
  // Dua pelari berseberangan, dua putaran penuh per siklus supaya tanpa sambungan.
  for (var pelari = 0; pelari < 2; pelari++) {
    final kepala = ulang * _duaPi * 2 + masuk * 2 + pelari * math.pi;
    const ruas = 30;
    for (var i = ruas; i >= 1; i--) {
      final a = kepala - i * .055;
      // sin > 0 berarti berada di sisi depan.
      if ((math.sin(a) > 0) != depan) continue;
      final kuat = 1 - i / (ruas + 1);
      canvas.drawLine(
        titik(a),
        titik(a + .06),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = .6 + 2.2 * kuat
          ..color = warna.withValues(
            alpha: masuk * kuat * (depan ? .95 : .4),
          ),
      );
    }
    if ((math.sin(kepala) > 0) == depan) {
      _serpih(
        canvas,
        titik(kepala),
        depan ? 3.6 : 2.6,
        Colors.white.withValues(alpha: masuk),
      );
    }
  }
}

/// Lapisan belakang: debu cahaya, pendar, komet, gelombang, orbit belakang.
class SplashLatarPainter extends CustomPainter {
  SplashLatarPainter({
    required this.masuk,
    required this.ulang,
    required this.layar,
    required this.aksen,
  });

  /// 0..1 gerakan masuk.
  final double masuk;

  /// 0..1 siklus berulang.
  final double ulang;
  final Size layar;
  final Color aksen;

  @override
  void paint(Canvas canvas, Size size) {
    final t = masuk * kSplashMasukMs;
    final pusat = size.center(Offset.zero);
    _debu(canvas, pusat, t);

    final nyala = _fase(t, _tabrak - 80, 160);
    if (nyala > 0) {
      final kilat = 1 - _fase(t, _tabrak, 650);
      final napas = .5 + .5 * math.sin(ulang * _duaPi * 2);
      _pendar(
        canvas,
        pusat,
        size.height * (1.2 + .55 * kilat),
        aksen.withValues(alpha: nyala * (.2 + .05 * napas + .45 * kilat)),
      );
    }

    _komet(canvas, pusat, t, 1);
    _komet(canvas, pusat, t, -1);
    _gelombang(canvas, pusat, size.height, t);
    _orbit(canvas, pusat, size.height, t, ulang, aksen, depan: false);
  }

  /// Butiran cahaya yang naik pelan.
  void _debu(Canvas canvas, Offset pusat, double t) {
    final tampil = _fase(t, 100, 900);
    final warna = _terang(aksen, .45);
    for (var i = 0; i < 34; i++) {
      // Tiap butir naik sekali per siklus; muncul dan lenyap dengan pudar,
      // jadi saat siklus mengulang tidak ada lompatan.
      final p = (ulang + _acak(i, 1)) % 1.0;
      final x = (_acak(i, 3) - .5) * layar.width;
      final y =
          (_acak(i, 2) - .5) * layar.height - p * (30 + 60 * _acak(i, 4));
      canvas.drawCircle(
        pusat + Offset(x, y),
        .6 + 1.3 * _acak(i, 5),
        Paint()
          ..color = warna.withValues(
            alpha: tampil * math.sin(p * math.pi) * .4,
          ),
      );
    }
  }

  /// Komet melengkung menuju pusat logo; ekornya ikut tersedot setelah tiba.
  void _komet(Canvas canvas, Offset pusat, double t, double arah) {
    if (t >= _tabrak + 240) return;
    final awal =
        pusat + Offset(arah * layar.width * .72, -arah * layar.height * .34);
    final tekuk =
        pusat + Offset(-arah * layar.width * .3, -arah * layar.height * .2);
    Offset titik(double p) {
      final s = 1 - p;
      return awal * (s * s) + tekuk * (2 * s * p) + pusat * (p * p);
    }

    // Makin dekat makin cepat.
    double maju(double ms) {
      final p = _fase(ms, 60, _tabrak - 60);
      return p * p * (1.6 - .6 * p);
    }

    final warna = _terang(aksen, .55);
    const ruas = 26;
    for (var i = ruas; i >= 1; i--) {
      final a = maju(t - i * 9);
      final b = maju(t - (i - 1) * 9);
      if (b - a < .0005) continue;
      final kuat = 1 - i / (ruas + 1);
      canvas.drawLine(
        titik(a),
        titik(b),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1 + 7 * kuat
          ..color = Color.lerp(aksen, warna, kuat)!.withValues(
            alpha: kuat * .9,
          ),
      );
    }
    if (t < _tabrak) {
      final kepala = titik(maju(t));
      _pendar(canvas, kepala, 22, warna.withValues(alpha: .8));
      canvas.drawCircle(kepala, 4.5, Paint()..color = Colors.white);
    }
  }

  /// Dua gelombang kejut gepeng yang melebar lalu lenyap.
  void _gelombang(Canvas canvas, Offset pusat, double sisi, double t) {
    for (var i = 0; i < 2; i++) {
      final p = _fase(t, _tabrak + i * 130, 700);
      if (p <= 0 || p >= 1) continue;
      final rx = sisi * (.2 + (1.6 + i * .3) * _keluarHalus(p));
      canvas.drawOval(
        Rect.fromCenter(center: pusat, width: rx * 2, height: rx * 1.24),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - p) + .5
          ..color = _terang(aksen, .35).withValues(alpha: (1 - p) * .55),
      );
    }
  }

  @override
  bool shouldRepaint(SplashLatarPainter old) =>
      old.masuk != masuk ||
      old.ulang != ulang ||
      old.layar != layar ||
      old.aksen != aksen;
}

/// Lapisan depan: serpihan tabrakan, kilau logo, dan orbit depan.
class SplashDepanPainter extends CustomPainter {
  SplashDepanPainter({
    required this.masuk,
    required this.ulang,
    required this.aksen,
  });

  final double masuk;
  final double ulang;
  final Color aksen;

  @override
  void paint(Canvas canvas, Size size) {
    final t = masuk * kSplashMasukMs;
    final pusat = size.center(Offset.zero);
    _serpihan(canvas, pusat, size.height, t);
    _kilau(canvas, size, t);
    _orbit(canvas, pusat, size.height, t, ulang, aksen, depan: true);
  }

  /// Belah ketupat yang terlempar saat tabrakan.
  void _serpihan(Canvas canvas, Offset pusat, double sisi, double t) {
    final p = _fase(t, _tabrak, 800);
    if (p <= 0 || p >= 1) return;
    for (var i = 0; i < 26; i++) {
      final sudut = _acak(i, 7) * _duaPi;
      final jauh = sisi * (.45 + .95 * _acak(i, 8)) * _keluarHalus(p);
      final c =
          pusat +
          Offset(
            math.cos(sudut) * jauh,
            math.sin(sudut) * jauh + sisi * .25 * p * p,
          );
      _serpih(
        canvas,
        c,
        (1.5 + 3 * _acak(i, 9)) * (1 - p),
        _terang(aksen, _acak(i, 10) * .8),
      );
    }
  }

  /// Sapuan cahaya di atas bilah: sekali saat masuk, lalu berulang.
  void _kilau(Canvas canvas, Size size, double t) {
    final double k;
    if (masuk < 1) {
      k = _fase(t, 1600, 600);
    } else {
      k = ((ulang * 2) % 1.0) / .3;
    }
    if (k <= 0 || k >= 1) return;
    final (atas, bawah) = bilahKyora(Offset.zero & size);
    canvas.save();
    canvas.clipPath(
      Path()
        ..addPath(atas, Offset.zero)
        ..addPath(bawah, Offset.zero),
    );
    final x = -size.width + 3 * size.width * k;
    final pita = Rect.fromLTWH(x, 0, size.width * .55, size.height);
    canvas.drawRect(
      pita,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: .55),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(pita),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(SplashDepanPainter old) =>
      old.masuk != masuk || old.ulang != ulang || old.aksen != aksen;
}
