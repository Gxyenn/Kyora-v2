import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'mode_ringan.dart';

/// Efek saat badge/tombol diketuk: membal, cincin warna menyebar, kilau
/// menyapu, dan percikan. Memakai [Listener] sehingga tidak merebut gestur
/// milik widget di dalam maupun di sekitarnya. Diam total saat tidak diketuk.
class EfekKetuk extends StatefulWidget {
  const EfekKetuk({
    super.key,
    required this.warna,
    required this.child,
    this.percikan = true,
    this.membal = .14,
  });
  final Color warna;
  final bool percikan;
  final double membal;
  final Widget child;

  /// Jeda sebelum pindah halaman supaya efeknya sempat terlihat.
  static void lalu(BuildContext context, VoidCallback aksi) {
    if (MediaQuery.disableAnimationsOf(context)) return aksi();
    Future<void>.delayed(const Duration(milliseconds: 200), () {
      if (context.mounted) aksi();
    });
  }

  @override
  State<EfekKetuk> createState() => _EfekKetukState();
}

class _EfekKetukState extends State<EfekKetuk>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );
  Offset? _turun;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _naik(PointerUpEvent e) {
    final turun = _turun;
    _turun = null;
    // Geser daftar bukan ketukan.
    if (turun == null || (e.position - turun).distance > 18) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final penuh = widget.percikan && !ModeRingan.aktifDi(context);
    return Listener(
      onPointerDown: (e) => _turun = e.position,
      onPointerCancel: (_) => _turun = null,
      onPointerUp: _naik,
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = _c.isAnimating ? _c.value : 0.0;
          final pop = math.sin(t * math.pi);
          final goyang = math.sin(t * math.pi * 3) * (1 - t) * .045;
          return CustomPaint(
            foregroundPainter: penuh && t > 0
                ? _PelukisLedakan(t, widget.warna)
                : null,
            child: Transform.rotate(
              angle: goyang,
              child: Transform.scale(
                scale: 1 + widget.membal * pop,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PelukisLedakan extends CustomPainter {
  _PelukisLedakan(this.t, this.warna);
  final double t;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final keluar = Curves.easeOutCubic.transform(t);
    final kotak = RRect.fromRectAndRadius(
      (Offset.zero & size).inflate(9 * keluar),
      Radius.circular(size.height / 2 + 9 * keluar),
    );
    canvas.drawRRect(
      kotak,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * (1 - t) + .4
        ..color = warna.withValues(alpha: 1 - t),
    );

    // Kilau menyapu badan badge.
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ),
    );
    final x = -size.height + (size.width + size.height * 2) * keluar;
    canvas.drawLine(
      Offset(x + size.height * .4, -2),
      Offset(x - size.height * .4, size.height + 2),
      Paint()
        ..strokeWidth = size.height * .35
        ..color = Colors.white.withValues(alpha: .4 * (1 - t)),
    );
    canvas.restore();

    final pusat = size.center(Offset.zero);
    final titik = Paint()
      ..color = Color.lerp(warna, Colors.white, .35)!.withValues(alpha: 1 - t);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + .35;
      canvas.drawCircle(
        pusat +
            Offset(
              math.cos(a) * (size.width / 2 + 13 * keluar),
              math.sin(a) * (size.height / 2 + 13 * keluar),
            ),
        2.2 * (1 - t),
        titik,
      );
    }
  }

  @override
  bool shouldRepaint(_PelukisLedakan old) => old.t != t || old.warna != warna;
}
