import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Ikon navbar.
enum NavIkon { rumah, jelajah, jadwal, pustaka, profil }

/// Ikon navbar gambar sendiri: garis saat diam, terisi saat aktif, dengan satu
/// gerakan khas tiap kali tabnya dipilih.
class KyoraNavIcon extends StatefulWidget {
  const KyoraNavIcon({
    super.key,
    required this.jenis,
    required this.aktif,
    required this.size,
  });

  final NavIkon jenis;
  final bool aktif;
  final double size;

  @override
  State<KyoraNavIcon> createState() => _KyoraNavIconState();
}

class _KyoraNavIconState extends State<KyoraNavIcon>
    with TickerProviderStateMixin {
  /// 0 = garis, 1 = terisi.
  late final AnimationController _isi;

  /// Gerakan sekali jalan saat dipilih.
  late final AnimationController _gerak;

  @override
  void initState() {
    super.initState();
    _isi = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: widget.aktif ? 1 : 0,
    );
    _gerak = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(KyoraNavIcon lama) {
    super.didUpdateWidget(lama);
    if (lama.aktif == widget.aktif) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _isi.value = widget.aktif ? 1 : 0;
      _gerak.value = 1;
    } else if (widget.aktif) {
      _isi.forward();
      _gerak.forward(from: 0);
    } else {
      _isi.reverse();
      _gerak.value = 1;
    }
  }

  @override
  void dispose() {
    _isi.dispose();
    _gerak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: CustomPaint(
      painter: _PelukisIkon(widget.jenis, _isi, _gerak),
    ),
  );
}

/// Digambar pada bidang 24x24.
class _PelukisIkon extends CustomPainter {
  _PelukisIkon(this.jenis, this.isi, this.gerak)
    : super(repaint: Listenable.merge([isi, gerak]));

  final NavIkon jenis;
  final Animation<double> isi;
  final Animation<double> gerak;

  @override
  void paint(Canvas canvas, Size size) {
    final a = isi.value;
    final g = gerak.value;
    final warna = Color.lerp(K.muted, Colors.white, a)!;
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = warna;
    final penuh = Paint()..color = warna.withValues(alpha: a);
    // Detail di atas bidang terisi memakai warna aksen.
    final lubang = Paint()..color = K.action.withValues(alpha: a);
    // Lompatan kecil yang meredam.
    final lompat = math.sin(g * math.pi * 2) * (1 - g);

    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    switch (jenis) {
      case NavIkon.rumah:
        _rumah(canvas, g, a, lompat, garis, penuh, lubang);
      case NavIkon.jelajah:
        _jelajah(canvas, g, a, garis, penuh);
      case NavIkon.jadwal:
        _jadwal(canvas, g, a, lompat, garis, penuh, lubang);
      case NavIkon.pustaka:
        _pustaka(canvas, g, a, garis, penuh, lubang);
      case NavIkon.profil:
        _profil(canvas, g, lompat, garis, penuh);
    }
    canvas.restore();
  }

  void _bentuk(Canvas canvas, Path p, Paint garis, Paint penuh) {
    canvas.drawPath(p, penuh);
    canvas.drawPath(p, garis);
  }

  /// Rumah melompat dan memipih saat mendarat; pintunya membuka.
  void _rumah(
    Canvas canvas,
    double g,
    double a,
    double lompat,
    Paint garis,
    Paint penuh,
    Paint lubang,
  ) {
    canvas.translate(12, 21 - math.max(0.0, lompat) * 5);
    canvas.scale(1 - lompat * .14, 1 + lompat * .18);
    canvas.translate(-12, -21);
    _bentuk(
      canvas,
      Path()
        ..moveTo(3.5, 10.5)
        ..lineTo(12, 3.5)
        ..lineTo(20.5, 10.5)
        ..lineTo(20.5, 20.5)
        ..lineTo(3.5, 20.5)
        ..close(),
      garis,
      penuh,
    );
    final buka = Curves.easeOutBack.transform(g);
    final pintu = Rect.fromLTRB(9.5, 20.5 - 6.5 * buka, 14.5, 20.5);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        pintu,
        topLeft: const Radius.circular(2.5),
        topRight: const Radius.circular(2.5),
      ),
      a > 0 ? lubang : garis,
    );
  }

  /// Empat ubin muncul bergantian; ubin kanan atas berputar jadi wajik.
  void _jelajah(
    Canvas canvas,
    double g,
    double a,
    Paint garis,
    Paint penuh,
  ) {
    const pusat = [
      Offset(7, 7),
      Offset(17, 7),
      Offset(17, 17),
      Offset(7, 17),
    ];
    for (var i = 0; i < 4; i++) {
      final p = Interval(i * .12, .55 + i * .12).transform(g);
      final skala = .4 + .6 * Curves.easeOutBack.transform(p);
      canvas.save();
      canvas.translate(pusat[i].dx, pusat[i].dy);
      if (i == 1) canvas.rotate(a * math.pi / 4 + (1 - p) * math.pi);
      canvas.scale(skala);
      _bentuk(
        canvas,
        Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromCircle(center: Offset.zero, radius: i == 1 ? 3 : 3.4),
            const Radius.circular(1.8),
          ),
        ),
        garis,
        penuh,
      );
      canvas.restore();
    }
  }

  /// Kalender bergoyang seperti digantung; titik tanggal muncul satu per satu.
  void _jadwal(
    Canvas canvas,
    double g,
    double a,
    double lompat,
    Paint garis,
    Paint penuh,
    Paint lubang,
  ) {
    canvas.translate(12, 4);
    canvas.rotate(lompat * .35);
    canvas.translate(-12, -4);
    _bentuk(
      canvas,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(3.5, 5, 20.5, 20.5),
          const Radius.circular(4),
        ),
      ),
      garis,
      penuh,
    );
    canvas.drawLine(const Offset(8, 2.8), const Offset(8, 6.2), garis);
    canvas.drawLine(const Offset(16, 2.8), const Offset(16, 6.2), garis);
    canvas.drawLine(
      const Offset(4.5, 10),
      const Offset(19.5, 10),
      Paint()
        ..strokeWidth = 1.6
        ..color = a > .5 ? lubang.color : garis.color,
    );
    for (var i = 0; i < 3; i++) {
      final p = Interval(.2 + i * .18, .6 + i * .18).transform(g);
      canvas.drawCircle(
        Offset(8 + i * 4, 15),
        1.3 * Curves.easeOutBack.transform(p),
        Paint()..color = a > .5 ? lubang.color : garis.color,
      );
    }
  }

  /// Penanda buku jatuh dari atas lalu memantul; bintangnya berputar masuk.
  void _pustaka(
    Canvas canvas,
    double g,
    double a,
    Paint garis,
    Paint penuh,
    Paint lubang,
  ) {
    final jatuh = Curves.bounceOut.transform(g);
    canvas.translate(0, -7 * (1 - jatuh));
    _bentuk(
      canvas,
      Path()
        ..moveTo(6, 5.5)
        ..quadraticBezierTo(6, 3.5, 8, 3.5)
        ..lineTo(16, 3.5)
        ..quadraticBezierTo(18, 3.5, 18, 5.5)
        ..lineTo(18, 20.5)
        ..lineTo(12, 16.5)
        ..lineTo(6, 20.5)
        ..close(),
      garis,
      penuh,
    );
    if (a <= 0) return;
    canvas.translate(12, 9.5);
    canvas.rotate((1 - Curves.easeOutCubic.transform(g)) * math.pi * 2);
    final bintang = Path();
    for (var i = 0; i < 8; i++) {
      final r = i.isEven ? 3.4 : 1.2;
      final s = i * math.pi / 4 - math.pi / 2;
      final titik = Offset(math.cos(s) * r, math.sin(s) * r);
      i == 0
          ? bintang.moveTo(titik.dx, titik.dy)
          : bintang.lineTo(titik.dx, titik.dy);
    }
    canvas.drawPath(bintang..close(), lubang);
  }

  /// Kepala mengangguk, bahu mengembang.
  void _profil(
    Canvas canvas,
    double g,
    double lompat,
    Paint garis,
    Paint penuh,
  ) {
    final kepala = Offset(12 + lompat * 2.5, 7.8 - lompat.abs() * 3);
    canvas.drawCircle(kepala, 4.2, penuh);
    canvas.drawCircle(kepala, 4.2, garis);
    final lebar = .7 + .3 * Curves.easeOutBack.transform(g);
    _bentuk(
      canvas,
      Path()
        ..moveTo(12 - 8 * lebar, 20.5)
        ..cubicTo(
          12 - 8 * lebar,
          13.2,
          12 + 8 * lebar,
          13.2,
          12 + 8 * lebar,
          20.5,
        )
        ..close(),
      garis,
      penuh,
    );
  }

  @override
  bool shouldRepaint(_PelukisIkon old) => old.jenis != jenis;
}
