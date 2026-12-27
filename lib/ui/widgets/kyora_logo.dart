import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Identitas visual Kyora — port `KyoraLogo.kt`.
///
/// Monogram "K" dari dua bilah miring, sama persis dengan ikon peluncur
/// (`drawable/ic_launcher_foreground.xml`). Digambar langsung supaya tajam di
/// semua ukuran dan kedua bilahnya bisa dianimasikan sendiri-sendiri (splash).
const List<Color> kLatarIkon = [Color(0xFF1C1A24), Color(0xFF131219)];

/// Gradien bilah: periwinkle → ungu biru (sama dengan Kotlin).
const Color kBilahAwal = Color(0xFF8A70F2);
const Color kBilahAkhir = Color(0xFF7052E8);

const double _lebarDesain = 151;
const double _tinggiDesain = 309;

/// Dua bilah monogram (atas, bawah) yang dipaskan di tengah kotak [rect].
(Path, Path) bilahKyora(Rect rect) {
  final s = math.min(rect.width / _lebarDesain, rect.height / _tinggiDesain);
  final ox = rect.left + (rect.width - _lebarDesain * s) / 2;
  final oy = rect.top + (rect.height - _tinggiDesain * s) / 2;
  // Kotak asli monogram pada desain: x 552..703, y 218..527.
  Path bidang(List<(double, double)> titik) {
    final p = Path();
    for (var i = 0; i < titik.length; i++) {
      final px = ox + (titik[i].$1 - 552) * s;
      final py = oy + (titik[i].$2 - 218) * s;
      i == 0 ? p.moveTo(px, py) : p.lineTo(px, py);
    }
    return p..close();
  }

  return (
    bidang(const [(662, 218), (662, 313), (552, 408), (552, 313)]),
    bidang(const [(628, 369), (703, 432), (703, 527), (571, 419)]),
  );
}

/// Skala desain monogram untuk kotak [rect] (dipakai zoom splash).
double skalaBilah(Rect rect) =>
    math.min(rect.width / _lebarDesain, rect.height / _tinggiDesain);

/// Kemajuan fase [awal]..[akhir] dari animasi logo.
double _fase(double t, double awal, double akhir, [Curve c = Curves.linear]) =>
    c.transform(((t - awal) / (akhir - awal)).clamp(0.0, 1.0));

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.rakit, this.gambar);
  final double rakit, gambar;

  /// Animasi logo: garis digambar → diisi warna → dua bilah menyatu →
  /// gelombang hentakan → kilau menyapu.
  void _animasi(Canvas canvas, Size size) {
    final t = gambar;
    final (atas, bawah) = bilahKyora(Offset.zero & size);
    final kotak = atas.getBounds().expandToInclude(bawah.getBounds());
    final gradien = const LinearGradient(
      colors: [kBilahAwal, kBilahAkhir],
    ).createShader(kotak);
    final gores = _fase(t, 0, .42, Curves.easeInOutCubic);
    final isi = _fase(t, .34, .56, Curves.easeInOutCubic);
    final satu = _fase(t, .52, .72, Curves.easeInOutBack);
    final pisah = (1 - satu) * size.width * .2;

    final hentak = _fase(t, .70, .96, Curves.easeOutCubic);
    if (hentak > 0 && hentak < 1) {
      canvas.drawCircle(
        kotak.center,
        size.width * (.25 + .65 * hentak),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - hentak)
          ..color = kBilahAwal.withValues(alpha: .7 * (1 - hentak)),
      );
    }

    for (final (bilah, arah) in [(atas, -1.0), (bawah, 1.0)]) {
      canvas.save();
      canvas.translate(arah * pisah, arah * pisah);
      if (isi > 0) {
        // Warna naik mengisi bilah dari bawah ke atas.
        final b = bilah.getBounds();
        canvas.save();
        canvas.clipPath(bilah);
        canvas.drawRect(
          Rect.fromLTRB(b.left, b.bottom - b.height * isi, b.right, b.bottom),
          Paint()..shader = gradien,
        );
        canvas.restore();
      }
      final pena = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = kBilahAwal.withValues(alpha: 1 - _fase(t, .48, .62));
      for (final m in bilah.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * gores), pena);
        final ujung = m.getTangentForOffset(m.length * gores)?.position;
        if (ujung != null && gores > 0 && gores < 1) {
          canvas.drawCircle(
            ujung,
            3.5,
            Paint()
              ..color = Colors.white
              ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 6),
          );
        }
      }
      canvas.restore();
    }

    final kilau = _fase(t, .74, 1, Curves.easeInOut);
    if (kilau > 0 && kilau < 1) {
      canvas.save();
      canvas.clipPath(Path()..addPath(atas, Offset.zero)..addPath(bawah, Offset.zero));
      final x = kotak.left - kotak.width + kilau * kotak.width * 3;
      final pita = Rect.fromLTWH(x, kotak.top, kotak.width * .7, kotak.height);
      canvas.drawRect(
        pita,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: .65),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(pita),
      );
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (gambar < 1) {
      _animasi(canvas, size);
      return;
    }
    final (atas, bawah) = bilahKyora(Offset.zero & size);
    final a = atas.getBounds();
    final b = bawah.getBounds();
    final paint = Paint()
      ..isAntiAlias = true
      ..shader = const LinearGradient(
        colors: [kBilahAwal, kBilahAkhir],
      ).createShader(Rect.fromPoints(a.topLeft, b.bottomRight));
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
  bool shouldRepaint(_MarkPainter old) =>
      old.rakit != rakit || old.gambar != gambar;
}

/// Monogram Kyora. [rakit] 0 → 1 mempertemukan kedua bilah dari arah berlawanan.
class KyoraMark extends StatelessWidget {
  const KyoraMark({super.key, this.size = 40, this.rakit = 1, this.gambar = 1});
  final double size;
  final double rakit;

  /// 0 → 1 memutar animasi logo penuh (splash).
  final double gambar;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _MarkPainter(rakit, gambar)),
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
