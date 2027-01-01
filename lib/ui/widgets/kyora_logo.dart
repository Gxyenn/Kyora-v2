import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Identitas visual Kyora.
///
/// Monogram "K" berujung bulat, sama persis dengan ikon peluncur
/// (`drawable/ic_launcher_foreground.xml`). Digambar langsung supaya tajam di
/// semua ukuran dan kedua bagiannya bisa dianimasikan sendiri-sendiri (splash).
const List<Color> kLatarIkon = [Color(0xFF000000), Color(0xFF000000)];

/// Ungu logo.
const Color kUnguLogo = Color(0xFF8B5CF6);

/// Dua bagian monogram (batang + lengan atas, kaki bawah) di tengah [rect].
(Path, Path) bilahKyora(Rect rect) {
  // Kotak asli monogram pada desain: x 628.5..1304, y 322..1609.5.
  final s = math.min(rect.width / 675.5, rect.height / 1287.5);
  double x(double v) => rect.center.dx + (v - 966.25) * s;
  double y(double v) => rect.center.dy + (v - 965.75) * s;
  final atas = Path()
      ..moveTo(x(628.5), y(866))
      ..cubicTo(x(628.5), y(760), x(682), y(662), x(762), y(601))
      ..lineTo(x(1087), y(350))
      ..cubicTo(x(1111), y(332), x(1139), y(322), x(1170), y(322))
      ..cubicTo(x(1244), y(322), x(1304), y(382), x(1304), y(456))
      ..cubicTo(x(1304), y(500), x(1283), y(540), x(1250), y(566))
      ..lineTo(x(781), y(928))
      ..cubicTo(x(731), y(966), x(700), y(1025), x(700), y(1091))
      ..cubicTo(x(700), y(1156), x(730), y(1215), x(781), y(1254))
      ..lineTo(x(895.5), y(1342))
      ..lineTo(x(895.5), y(1476))
      ..cubicTo(x(895.5), y(1550), x(836), y(1609.5), x(762), y(1609.5))
      ..cubicTo(x(688), y(1609.5), x(628.5), y(1550), x(628.5), y(1476))
      ..close();
  final bawah = Path()
      ..moveTo(x(830), y(1199))
      ..cubicTo(x(796), y(1173), x(776), y(1134), x(776), y(1090))
      ..cubicTo(x(776), y(1016), x(836), y(956), x(911), y(956))
      ..cubicTo(x(941), y(956), x(970), y(966), x(995), y(985))
      ..lineTo(x(1170), y(1118))
      ..cubicTo(x(1253), y(1182), x(1304), y(1280), x(1304), y(1385))
      ..lineTo(x(1304), y(1476))
      ..cubicTo(x(1304), y(1550), x(1244), y(1609.5), x(1170), y(1609.5))
      ..cubicTo(x(1096), y(1609.5), x(1036.5), y(1550), x(1036.5), y(1476))
      ..lineTo(x(1036.5), y(1394))
      ..cubicTo(x(1036.5), y(1372), x(1027), y(1352), x(1011), y(1338))
      ..close();
  return (atas, bawah);
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.rakit);
  final double rakit;

  @override
  void paint(Canvas canvas, Size size) {
    final (atas, bawah) = bilahKyora(Offset.zero & size);
    final paint = Paint()
      ..isAntiAlias = true
      ..color = kUnguLogo;
    final t = rakit;
    final sisa = 1 - t;
    final alfa = t.clamp(0.0, 1.0);
    if (alfa <= 0) return;
    final dx = sisa * size.width * 0.5;
    final dy = sisa * size.height * 0.3;
    final berlapis = alfa < 1;
    if (berlapis) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, alfa));
    }
    canvas.save();
    canvas.translate(dx, -dy);
    canvas.drawPath(atas, paint);
    canvas.restore();
    canvas.save();
    canvas.translate(dx, dy);
    canvas.drawPath(bawah, paint);
    canvas.restore();
    if (berlapis) canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.rakit != rakit;
}

/// Monogram Kyora. [rakit] 0 → 1 mempertemukan kedua bilah dari arah berlawanan.
class KyoraMark extends StatelessWidget {
  const KyoraMark({super.key, this.size = 40, this.rakit = 1});
  final double size;
  final double rakit;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _MarkPainter(rakit)),
  );
}

/// Ubin ikon bersudut membulat — untuk layar penyambut dan login.
class KyoraMascotCard extends StatelessWidget {
  const KyoraMascotCard({super.key, required this.size, this.corner = 0.24});
  final double size;
  final double corner;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Logo Kyora',
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * corner),
        gradient: const LinearGradient(colors: kLatarIkon),
      ),
      child: KyoraMark(size: size * 0.64),
    ),
  );
}

/// Ikon bulat kecil — untuk header dan daftar.
class KyoraFaceAvatar extends StatelessWidget {
  const KyoraFaceAvatar({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(colors: kLatarIkon),
    ),
    child: KyoraMark(size: size * 0.60),
  );
}

/// Indikator memuat: monogram yang berdenyut sangat halus (skala 0,94–1,03).
class KyoraFaceLoading extends StatefulWidget {
  const KyoraFaceLoading({super.key, this.size = 34});
  final double size;

  @override
  State<KyoraFaceLoading> createState() => _KyoraFaceLoadingState();
}

class _KyoraFaceLoadingState extends State<KyoraFaceLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return KyoraMark(size: widget.size);
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final p = Curves.easeInOut.transform(_c.value);
        return Opacity(
          opacity: 0.72 + 0.28 * p,
          child: Transform.scale(scale: 0.94 + 0.09 * p, child: child),
        );
      },
      child: KyoraMark(size: widget.size),
    );
  }
}

/// Logo lengkap: ikon bulat + tulisan "Kyora".
class KyoraLogo extends StatelessWidget {
  const KyoraLogo({
    super.key,
    this.markSize = 38,
    this.titleSize = 19,
    this.subtitle,
  });
  final double markSize;
  final double titleSize;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      KyoraFaceAvatar(size: markSize),
      const SizedBox(width: 10),
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kyora',
            style: TextStyle(
              color: K.text,
              fontSize: titleSize,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.4,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: const TextStyle(color: K.muted, fontSize: 10.5),
            ),
        ],
      ),
    ],
  );
}
