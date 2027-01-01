import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'mode_ringan.dart';

/// Detak 0..1 berulang untuk warna bergerak Clan. Diam bila animasi
/// dimatikan di perangkat atau lewat [aktif].
class DetakClan extends StatefulWidget {
  const DetakClan({
    super.key,
    required this.builder,
    this.durasi = const Duration(seconds: 5),
  });
  final Duration durasi;
  final Widget Function(BuildContext context, Animation<double> fase) builder;

  /// Sakelar global, dipakai test agar `pumpAndSettle` bisa selesai.
  static bool aktif = true;

  @override
  State<DetakClan> createState() => _DetakClanState();
}

class _DetakClanState extends State<DetakClan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _jam = AnimationController(
    vsync: this,
    duration: widget.durasi,
    value: .12,
  );

  @override
  void didUpdateWidget(DetakClan old) {
    super.didUpdateWidget(old);
    if (old.durasi == widget.durasi) return;
    _jam.duration = widget.durasi;
    if (_jam.isAnimating) _jam.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DetakClan.aktif && hiasanBergerak(context)) {
      if (!_jam.isAnimating) _jam.repeat();
    } else {
      _jam.stop();
    }
  }

  @override
  void dispose() {
    _jam.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _jam);
}

/// Latar kartu clan: gelombang warna badge yang menyebar dari posisi badge
/// ([asal]) ke seluruh kartu.
class AliranWarnaClan extends StatelessWidget {
  const AliranWarnaClan({
    super.key,
    required this.warna,
    required this.child,
    this.asal = Alignment.centerLeft,
    this.pudar = false,
  });

  /// `true`: warna memudar ke bawah (hero tanpa kartu).
  final bool pudar;
  final Color warna;
  final Alignment asal;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      // Lapisan gerak dipisah: isi kartu (banner, avatar, teks) tidak
      // ikut digambar ulang di setiap frame.
      Positioned.fill(
        child: RepaintBoundary(
          child: DetakClan(
            builder: (_, fase) => CustomPaint(
              painter: _PelukisAliran(fase, warna, asal, pudar),
            ),
          ),
        ),
      ),
      RepaintBoundary(child: child),
    ],
  );
}

class _PelukisAliran extends CustomPainter {
  _PelukisAliran(this.fase, this.warna, this.asal, this.pudar)
    : super(repaint: fase);
  final bool pudar;
  final Animation<double> fase;
  final Color warna;
  final Alignment asal;

  Color _geser(double derajat) {
    final h = HSLColor.fromColor(warna);
    return h.withHue((h.hue + derajat) % 360).toColor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final kotak = Offset.zero & size;
    final pusat = asal.withinRect(kotak);
    final jauh = math.sqrt(size.width * size.width + size.height * size.height);
    // saveLayer mahal; hanya perlu untuk efek memudar.
    if (pudar) canvas.saveLayer(kotak, Paint());
    canvas.save();
    canvas.clipRect(kotak);
    canvas.drawRect(
      kotak,
      Paint()
        ..shader = RadialGradient(
          colors: [warna.withValues(alpha: .46), warna.withValues(alpha: .08)],
        ).createShader(Rect.fromCircle(center: pusat, radius: jauh)),
    );
    for (final (i, derajat) in const [0.0, 32.0, -32.0].indexed) {
      final t = (fase.value + i / 3) % 1;
      final radius = jauh * (.12 + t * .95);
      // Muncul pelan dari badge, lalu memudar di tepi.
      final alpha = math.sin(t * math.pi) * .42;
      final c = _geser(derajat);
      canvas.drawCircle(
        pusat,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              c.withValues(alpha: 0),
              c.withValues(alpha: alpha),
              c.withValues(alpha: 0),
            ],
            stops: const [.45, .78, 1],
          ).createShader(Rect.fromCircle(center: pusat, radius: radius)),
      );
    }
    if (pudar) {
      canvas.drawRect(
        kotak,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Colors.white, Colors.transparent],
            stops: [0, .55, 1],
          ).createShader(kotak),
      );
    }
    canvas.restore();
    if (pudar) canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisAliran o) =>
      o.warna != warna || o.asal != asal || o.pudar != pudar;
}
