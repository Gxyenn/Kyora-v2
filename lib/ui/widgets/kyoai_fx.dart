import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Warna khas Kyoai: ungu ke biru toska, di atas token tema aplikasi.
const kyoaiUngu = Color(0xFF8B5CF6);
const kyoaiToska = Color(0xFF22D3EE);
const kyoaiGradasi = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kyoaiUngu, Color(0xFF4F6BF0), kyoaiToska],
);

/// Denyut berulang yang berhenti bila pengguna mematikan animasi.
class _Putar extends StatefulWidget {
  const _Putar({required this.lama, required this.builder, this.child});
  final Duration lama;
  final Widget Function(double t, Widget? child) builder;
  final Widget? child;

  @override
  State<_Putar> createState() => _PutarState();
}

class _PutarState extends State<_Putar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.lama,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) => widget.builder(_c.value, child),
  );
}

/// Latar cahaya yang bergerak pelan di belakang chat.
class LatarKyoai extends StatelessWidget {
  const LatarKyoai({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: _Putar(
            lama: const Duration(seconds: 18),
            builder: (t, _) => CustomPaint(painter: _Cahaya(t)),
          ),
        ),
      ),
      child,
    ],
  );
}

class _Cahaya extends CustomPainter {
  const _Cahaya(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final a = t * 2 * math.pi;
    void bola(Offset pusat, double r, Color warna) {
      final kotak = Rect.fromCircle(center: pusat, radius: r);
      canvas.drawCircle(
        pusat,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [warna, warna.withValues(alpha: 0)],
          ).createShader(kotak),
      );
    }

    final w = size.width, h = size.height;
    bola(
      Offset(w * (.2 + .15 * math.sin(a)), h * (.18 + .06 * math.cos(a))),
      w * .75,
      kyoaiUngu.withValues(alpha: .16),
    );
    bola(
      Offset(w * (.85 - .15 * math.sin(a)), h * (.7 + .08 * math.sin(a * 2))),
      w * .7,
      kyoaiToska.withValues(alpha: .10),
    );
  }

  @override
  bool shouldRepaint(_Cahaya lama) => lama.t != t;
}

/// Avatar Kyoai: bola gradasi berputar; berdenyut saat sedang berpikir.
class BolaKyoai extends StatelessWidget {
  const BolaKyoai({super.key, this.ukuran = 30, this.sibuk = false});
  final double ukuran;
  final bool sibuk;

  @override
  Widget build(BuildContext context) => _Putar(
    lama: const Duration(seconds: 4),
    child: Icon(
      Icons.auto_awesome_rounded,
      color: Colors.white,
      size: ukuran * .52,
    ),
    builder: (t, ikon) {
      final denyut = sibuk ? math.sin(t * 8 * math.pi).abs() : 0.0;
      return Container(
        width: ukuran,
        height: ukuran,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(
            colors: const [kyoaiUngu, kyoaiToska, kyoaiUngu],
            transform: GradientRotation(t * 2 * math.pi),
          ),
          boxShadow: [
            BoxShadow(
              color: kyoaiUngu.withValues(alpha: .35 + .3 * denyut),
              blurRadius: ukuran * (.35 + .3 * denyut),
            ),
          ],
        ),
        child: ikon,
      );
    },
  );
}

/// Permukaan solid gelembung dan kolom ketik.
Color get permukaanKyoai =>
    Color.alphaBlend(kyoaiUngu.withValues(alpha: .10), K.latarTengah);
