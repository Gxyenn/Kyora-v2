import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Ikon gambar sendiri untuk Beranda dan Profil.
enum IkonKyora {
  obrolan,
  lonceng,
  tukar,
  teman,
  family,
  pasangan,
  pesan,
  kyroom,
  koleksi,
  unduhan,
  keluar,
  transaksi,
  masukan,
  profil,
  pensil,
  gerigi,
}

/// Sebahasa dengan ikon navbar: garis membulat, isian lembut, kilau khas
/// Kyora, dan satu gerakan saat tampil.
class GambarIkonKyora extends StatelessWidget {
  const GambarIkonKyora(
    this.jenis, {
    super.key,
    this.size = 24,
    this.warna = Colors.white,
    this.isi,
  });

  final IkonKyora jenis;
  final double size;
  final Color warna;

  /// Warna isian; bawaan aksen aktif.
  final Color? isi;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 900),
    builder: (context, g, _) => CustomPaint(
      size: Size.square(size),
      painter: _PelukisKyora(
        jenis,
        g,
        warna,
        isi ?? K.accent.withValues(alpha: .65),
      ),
    ),
  );
}

/// Digambar pada bidang 24x24.
class _PelukisKyora extends CustomPainter {
  const _PelukisKyora(this.jenis, this.g, this.warna, this.warnaIsi);

  final IkonKyora jenis;
  final double g;
  final Color warna, warnaIsi;

  // Dua lapis seperti ikon navbar aktif: dasar aksen, lalu bentuk putih yang
  // detailnya berlubang sehingga tampak berwarna aksen.
  @override
  void paint(Canvas canvas, Size size) {
    _gambar(canvas, size, true);
    _gambar(canvas, size, false);
  }

  void _gambar(Canvas canvas, Size size, bool dasar) {
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = dasar ? Colors.transparent : warna
      ..blendMode = dasar ? BlendMode.srcOver : BlendMode.xor;
    final isi = Paint()..color = dasar ? K.action : warna;
    final tepi = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..color = dasar ? Colors.transparent : warna;
    final titik = Paint()
      ..color = dasar ? Colors.transparent : warna
      ..blendMode = dasar ? BlendMode.srcOver : BlendMode.xor;
    final goyang = math.sin(g * math.pi * 3) * (1 - g);
    final muncul = Curves.easeOutBack.transform(g);

    void bentuk(Path p) {
      canvas.drawPath(p, isi);
      canvas.drawPath(p, tepi);
    }

    void bulat(Offset c, double r) {
      canvas.drawCircle(c, r, isi);
      canvas.drawCircle(c, r, tepi);
    }

    void kilau(Offset c, double r) {
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
          ..close(),
        titik,
      );
    }

    // Kepala dan bahu satu orang.
    void orang(Offset c, double s) {
      bulat(c, 3.2 * s);
      bentuk(
        Path()
          ..moveTo(c.dx - 5.2 * s, c.dy + 11 * s)
          ..cubicTo(
            c.dx - 5.2 * s,
            c.dy + 3.6 * s,
            c.dx + 5.2 * s,
            c.dy + 3.6 * s,
            c.dx + 5.2 * s,
            c.dy + 11 * s,
          )
          ..close(),
      );
    }

    Path hati(Offset c, double s) => Path()
      ..moveTo(c.dx, c.dy + 6 * s)
      ..cubicTo(
        c.dx - 10 * s,
        c.dy - 1 * s,
        c.dx - 4 * s,
        c.dy - 9 * s,
        c.dx,
        c.dy - 3 * s,
      )
      ..cubicTo(
        c.dx + 4 * s,
        c.dy - 9 * s,
        c.dx + 10 * s,
        c.dy - 1 * s,
        c.dx,
        c.dy + 6 * s,
      )
      ..close();

    dasar ? canvas.save() : canvas.saveLayer(Offset.zero & size, Paint());
    canvas.scale(size.width / 24, size.height / 24);
    switch (jenis) {
      case IkonKyora.obrolan:
        // Gelembung berwajah yang mengedip.
        bentuk(
          Path()
            ..moveTo(12, 3.5)
            ..cubicTo(24, 3.5, 24, 19, 12, 19)
            ..quadraticBezierTo(10, 19, 8.5, 18.6)
            ..lineTo(3.5, 21)
            ..lineTo(5, 16.5)
            ..cubicTo(0, 11, 3, 3.5, 12, 3.5)
            ..close(),
        );
        canvas.drawCircle(const Offset(8.8, 10.5), 1.4, titik);
        final kedip = math.sin(g * math.pi);
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(15.2, 10.5),
            width: 2.8,
            height: 2.8 * (1 - kedip * .8),
          ),
          titik,
        );
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12.6), radius: 2.6),
          math.pi * .2,
          math.pi * .6,
          false,
          garis,
        );
      case IkonKyora.lonceng:
        // Lonceng bertelinga kucing yang berayun.
        canvas.translate(12, 3);
        canvas.rotate(goyang * .55);
        canvas.translate(-12, -3);
        bentuk(
          Path()
            ..moveTo(4, 17.5)
            ..quadraticBezierTo(6, 15.5, 6, 11)
            ..lineTo(6.2, 3)
            ..lineTo(10, 5.6)
            ..quadraticBezierTo(12, 5.1, 14, 5.6)
            ..lineTo(17.8, 3)
            ..lineTo(18, 11)
            ..quadraticBezierTo(18, 15.5, 20, 17.5)
            ..close(),
        );
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 19), radius: 2.4),
          0,
          math.pi,
          false,
          garis,
        );
        canvas.drawCircle(const Offset(9.5, 11.5), 1.1, titik);
        canvas.drawCircle(const Offset(14.5, 11.5), 1.1, titik);
      case IkonKyora.tukar:
        // Dua panah yang saling menyalip.
        final x = 4 * (1 - muncul);
        canvas.drawPath(
          Path()
            ..moveTo(4 - x, 8)
            ..lineTo(19 - x, 8)
            ..moveTo(15 - x, 4)
            ..lineTo(19 - x, 8)
            ..lineTo(15 - x, 12),
          garis,
        );
        canvas.drawPath(
          Path()
            ..moveTo(20 + x, 16)
            ..lineTo(5 + x, 16)
            ..moveTo(9 + x, 12.5)
            ..lineTo(5 + x, 16)
            ..lineTo(9 + x, 20),
          garis,
        );
        kilau(const Offset(5, 3.8), 2.4 * muncul);
      case IkonKyora.teman:
        // Dua orang yang saling mendekat.
        final jauh = 3 * (1 - muncul);
        orang(Offset(16 + jauh, 8.5), .85);
        orang(Offset(8.5 - jauh, 9), 1);
      case IkonKyora.family:
        // Rumah berisi hati.
        bentuk(
          Path()
            ..moveTo(3, 11)
            ..lineTo(12, 3)
            ..lineTo(21, 11)
            ..lineTo(19, 11)
            ..lineTo(19, 21)
            ..lineTo(5, 21)
            ..lineTo(5, 11)
            ..close(),
        );
        canvas.drawPath(hati(const Offset(12, 14.5), .55 * muncul), titik);
      case IkonKyora.pasangan:
        // Dua hati bertaut yang berdetak.
        final detak = 1 + goyang.abs() * .25;
        bentuk(hati(const Offset(9.5, 10.5), .95 * detak));
        bentuk(hati(const Offset(16, 15), .7 * detak));
      case IkonKyora.pesan:
        // Surat yang meluncur dengan hati kecil.
        canvas.translate(-4 * (1 - muncul), 0);
        final amplop = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTRB(3, 6, 21, 19),
              const Radius.circular(3.5),
            ),
          );
        bentuk(amplop);
        canvas.drawPath(
          Path()
            ..moveTo(4, 7.5)
            ..lineTo(12, 13.5)
            ..lineTo(20, 7.5),
          garis,
        );
        canvas.drawPath(hati(const Offset(19, 4.5), .4 * muncul), titik);
      case IkonKyora.kyroom:
        // Headphone dengan gelombang suara.
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 8.5),
          math.pi,
          math.pi,
          false,
          garis,
        );
        for (final x in const [2.8, 16.7]) {
          bentuk(
            Path()
              ..addRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(x, 12, 4.5, 8),
                  const Radius.circular(2.2),
                ),
              ),
          );
        }
        for (var i = 0; i < 3; i++) {
          final t = 1.5 + (i == 1 ? 2.5 : 1) * (1 + goyang);
          canvas.drawLine(
            Offset(9.8 + i * 2.2, 16 - t),
            Offset(9.8 + i * 2.2, 16 + t),
            garis,
          );
        }
      case IkonKyora.koleksi:
        // Buku terbuka dengan penanda.
        bentuk(
          Path()
            ..moveTo(12, 7)
            ..quadraticBezierTo(8, 3.5, 3, 5)
            ..lineTo(3, 18.5)
            ..quadraticBezierTo(8, 17, 12, 20.5)
            ..quadraticBezierTo(16, 17, 21, 18.5)
            ..lineTo(21, 5)
            ..quadraticBezierTo(16, 3.5, 12, 7)
            ..close(),
        );
        canvas.drawLine(const Offset(12, 7), const Offset(12, 20), garis);
        final turun = 9 * muncul;
        canvas.drawPath(
          Path()
            ..moveTo(15, 4.4)
            ..lineTo(18, 4.4)
            ..lineTo(18, 4.4 + turun)
            ..lineTo(16.5, 2.8 + turun)
            ..lineTo(15, 4.4 + turun)
            ..close(),
          titik,
        );
      case IkonKyora.unduhan:
        // Panah yang jatuh ke nampan.
        final y = -6 * (1 - Curves.bounceOut.transform(g));
        bentuk(
          Path()
            ..moveTo(9.5, 3 + y)
            ..lineTo(14.5, 3 + y)
            ..lineTo(14.5, 9 + y)
            ..lineTo(18, 9 + y)
            ..lineTo(12, 15.5 + y)
            ..lineTo(6, 9 + y)
            ..lineTo(9.5, 9 + y)
            ..close(),
        );
        canvas.drawPath(
          Path()
            ..moveTo(3.5, 16)
            ..quadraticBezierTo(3.5, 20.5, 8, 20.5)
            ..lineTo(16, 20.5)
            ..quadraticBezierTo(20.5, 20.5, 20.5, 16),
          garis,
        );
      case IkonKyora.keluar:
        // Pintu dengan panah melangkah keluar.
        bentuk(
          Path()
            ..moveTo(4, 4.5)
            ..lineTo(13, 3)
            ..lineTo(13, 21)
            ..lineTo(4, 19.5)
            ..close(),
        );
        final maju = 3 * (muncul - 1);
        canvas.drawPath(
          Path()
            ..moveTo(11 + maju, 12)
            ..lineTo(21 + maju, 12)
            ..moveTo(17.5 + maju, 8.5)
            ..lineTo(21 + maju, 12)
            ..lineTo(17.5 + maju, 15.5),
          garis,
        );
      case IkonKyora.transaksi:
        // Struk bergerigi.
        bentuk(
          Path()
            ..moveTo(5, 3)
            ..lineTo(19, 3)
            ..lineTo(19, 21)
            ..lineTo(16.7, 19)
            ..lineTo(14.3, 21)
            ..lineTo(12, 19)
            ..lineTo(9.7, 21)
            ..lineTo(7.3, 19)
            ..lineTo(5, 21)
            ..close(),
        );
        canvas.drawLine(const Offset(8.5, 8), Offset(8.5 + 7 * g, 8), garis);
        canvas.drawLine(const Offset(8.5, 12), Offset(8.5 + 5 * g, 12), garis);
        kilau(const Offset(19, 4), 2.6 * muncul);
      case IkonKyora.masukan:
        // Kotak masuk.
        bentuk(
          Path()
            ..moveTo(3, 13)
            ..lineTo(6, 5)
            ..lineTo(18, 5)
            ..lineTo(21, 13)
            ..lineTo(21, 20)
            ..lineTo(3, 20)
            ..close(),
        );
        canvas.drawPath(
          Path()
            ..moveTo(3, 13)
            ..lineTo(8.5, 13)
            ..quadraticBezierTo(12, 18, 15.5, 13)
            ..lineTo(21, 13),
          garis,
        );
        kilau(Offset(12, 4 + 5.5 * muncul), 2.6);
      case IkonKyora.profil:
        // Kartu identitas.
        bentuk(
          Path()
            ..addRRect(
              RRect.fromRectAndRadius(
                const Rect.fromLTRB(3, 4.5, 21, 19.5),
                const Radius.circular(4),
              ),
            ),
        );
        canvas.drawCircle(const Offset(8.8, 10), 2.2 * muncul, titik);
        canvas.drawArc(
          const Rect.fromLTRB(5.6, 13.4, 12, 18.6),
          math.pi,
          math.pi,
          false,
          garis,
        );
        canvas.drawLine(const Offset(14.5, 9.5), const Offset(17.8, 9.5), garis);
        canvas.drawLine(const Offset(14.5, 14), const Offset(17.8, 14), garis);
      case IkonKyora.pensil:
        // Pensil yang menulis garis.
        canvas.drawLine(const Offset(4, 21), Offset(4 + 16 * g, 21), garis);
        canvas.translate(goyang * 2, 0);
        bentuk(
          Path()
            ..moveTo(5, 17.5)
            ..lineTo(6, 13)
            ..lineTo(15.5, 3.5)
            ..quadraticBezierTo(17, 2, 18.5, 3.5)
            ..quadraticBezierTo(21, 5.5, 19, 7.5)
            ..lineTo(9.5, 16.5)
            ..close(),
        );
      case IkonKyora.gerigi:
        // Roda bunga yang berputar.
        canvas.translate(12, 12);
        canvas.rotate(Curves.easeOutCubic.transform(g) * math.pi);
        final roda = Path();
        for (var i = 0; i <= 48; i++) {
          final s = i * math.pi / 24;
          final r = 8 + 1.6 * math.cos(s * 6);
          final p = Offset(math.cos(s), math.sin(s)) * r;
          i == 0 ? roda.moveTo(p.dx, p.dy) : roda.lineTo(p.dx, p.dy);
        }
        bentuk(roda..close());
        canvas.drawCircle(Offset.zero, 3, garis);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisKyora old) =>
      old.g != g ||
      old.jenis != jenis ||
      old.warna != warna ||
      old.warnaIsi != warnaIsi;
}
