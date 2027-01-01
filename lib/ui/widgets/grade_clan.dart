import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/clan.dart';
import 'mode_ringan.dart';

/// Lencana Grade donasi clan (I–XXX). Tujuh tingkat; tiap naik tingkat
/// warnanya makin mewah dan lambangnya berubah bentuk:
/// I–V Besi (titik), VI–X Perunggu (belah ketupat), XI–XV Perak (perisai),
/// XVI–XX Emas (bintang), XXI–XXV Zamrud (bintang bersayap),
/// XXVI–XXIX Ruby (bintang bersayap + kilau), XXX Mahkota (mahkota + kilau).

/// Indeks tingkat 0..6 untuk [grade].
int tingkatGradeClan(int grade) {
  if (grade >= 30) return 6;
  if (grade >= 26) return 5;
  return ((grade - 1) ~/ 5).clamp(0, 4);
}

class _Gaya {
  const _Gaya(this.latar, this.lambang, this.teks);
  final List<Color> latar;
  final Color lambang, teks;
}

const _gaya = <_Gaya>[
  _Gaya(
    [Color(0xFF3A3D46), Color(0xFF2C2E36)],
    Color(0xFFB9BECB),
    Color(0xFFD5D8E0),
  ),
  _Gaya(
    [Color(0xFF6B4027), Color(0xFF3E2619)],
    Color(0xFFF0A46B),
    Color(0xFFFFD9BC),
  ),
  _Gaya(
    [Color(0xFF5C6F8C), Color(0xFF34415A)],
    Color(0xFFE3EEFF),
    Colors.white,
  ),
  _Gaya(
    [Color(0xFFB8860B), Color(0xFF6E4A05)],
    Color(0xFFFFE58A),
    Color(0xFFFFF6D6),
  ),
  _Gaya(
    [Color(0xFF0F9F7A), Color(0xFF0A4F66)],
    Color(0xFF9CFFE0),
    Colors.white,
  ),
  _Gaya(
    [Color(0xFFE11D48), Color(0xFF6D1B7B)],
    Color(0xFFFFD0DC),
    Colors.white,
  ),
  _Gaya(
    [Color(0xFF7C3AED), Color(0xFFDB2777), Color(0xFFF59E0B)],
    Color(0xFFFFF1A8),
    Colors.white,
  ),
];

class LencanaGradeClan extends StatefulWidget {
  const LencanaGradeClan(this.grade, {super.key});
  final int grade;

  @override
  State<LencanaGradeClan> createState() => _LencanaGradeClanState();
}

class _LencanaGradeClanState extends State<LencanaGradeClan>
    with SingleTickerProviderStateMixin {
  AnimationController? _kilau;

  /// Hanya dua tingkat teratas yang berkilau bergerak, agar daftar anggota
  /// tetap ringan.
  void _sinkron() {
    final gerak =
        tingkatGradeClan(widget.grade) >= 5 && hiasanBergerak(context);
    if (gerak) {
      final c = _kilau ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2600),
      );
      if (!c.isAnimating) c.repeat();
    } else {
      _kilau?.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sinkron();
  }

  @override
  void didUpdateWidget(LencanaGradeClan old) {
    super.didUpdateWidget(old);
    _sinkron();
  }

  @override
  void dispose() {
    _kilau?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tingkat = tingkatGradeClan(widget.grade);
    final g = _gaya[tingkat];
    return RepaintBoundary(
      child: CustomPaint(
      painter: _LatarGrade(g, tingkat, _kilau),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 3, 11, 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: Size(tingkat >= 4 ? 24 : 16, 16),
              painter: _LambangGrade(tingkat, g.lambang),
            ),
            const SizedBox(width: 4),
            Text(
              'Grade ${romawiGradeClan(widget.grade)}',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: g.teks,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                shadows: const [
                  Shadow(color: Color(0x99000000), blurRadius: 3),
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

/// Pil bergradasi; tingkat Emas ke atas berpendar, dua teratas disapu kilau.
class _LatarGrade extends CustomPainter {
  _LatarGrade(this.gaya, this.tingkat, this.kilau) : super(repaint: kilau);
  final _Gaya gaya;
  final int tingkat;
  final Animation<double>? kilau;

  @override
  void paint(Canvas canvas, Size size) {
    final kotak = Offset.zero & size;
    final pil = RRect.fromRectAndRadius(kotak, const Radius.circular(50));
    if (tingkat >= 3) {
      canvas.drawRRect(
        pil,
        Paint()
          ..color = gaya.latar.first.withValues(alpha: .55)
          ..maskFilter = MaskFilter.blur(BlurStyle.outer, tingkat - 1.0),
      );
    }
    canvas.drawRRect(
      pil,
      Paint()
        ..shader = LinearGradient(colors: gaya.latar).createShader(kotak),
    );
    canvas.save();
    canvas.clipRRect(pil);
    // Pantulan cahaya di paruh atas (mulai Perak).
    if (tingkat >= 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height * .45),
        Paint()..color = Colors.white.withValues(alpha: .14),
      );
    }
    final fase = kilau?.value;
    if (tingkat >= 5 && fase != null) {
      final x = -24 + (size.width + 48) * fase;
      canvas.drawPath(
        Path()
          ..moveTo(x, 0)
          ..lineTo(x + 10, 0)
          ..lineTo(x + 2, size.height)
          ..lineTo(x - 8, size.height)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: .38),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LatarGrade old) =>
      old.tingkat != tingkat || old.kilau != kilau;
}

class _LambangGrade extends CustomPainter {
  const _LambangGrade(this.tingkat, this.warna);
  final int tingkat;
  final Color warna;

  Path _bintang(Offset c, double r, int sudut, double dalam) {
    final p = Path();
    for (var i = 0; i < sudut * 2; i++) {
      final a = -math.pi / 2 + i * math.pi / sudut;
      final jari = i.isEven ? r : r * dalam;
      final t = c + Offset(math.cos(a), math.sin(a)) * jari;
      i == 0 ? p.moveTo(t.dx, t.dy) : p.lineTo(t.dx, t.dy);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final isi = Paint()..color = warna;
    switch (tingkat) {
      case 0:
        canvas.drawCircle(c, 4, isi);
      case 1:
        canvas.drawPath(_bintang(c, 7, 2, .75), isi);
      case 2:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - 6, c.dy - 6)
            ..lineTo(c.dx + 6, c.dy - 6)
            ..lineTo(c.dx + 6, c.dy)
            ..quadraticBezierTo(c.dx + 5, c.dy + 5, c.dx, c.dy + 7.5)
            ..quadraticBezierTo(c.dx - 5, c.dy + 5, c.dx - 6, c.dy)
            ..close(),
          isi,
        );
      case 3:
        canvas.drawPath(_bintang(c, 8, 5, .45), isi);
      case 4:
      case 5:
        // Dua helai sayap di tiap sisi bintang.
        for (final s in const [-1.0, 1.0]) {
          for (var i = 0; i < 2; i++) {
            final y = c.dy - 4 + i * 5.0;
            canvas.drawPath(
              Path()
                ..moveTo(c.dx + s * 4, y)
                ..quadraticBezierTo(
                  c.dx + s * 9,
                  y - 1,
                  c.dx + s * (12 - i * 2),
                  y - 4,
                )
                ..quadraticBezierTo(c.dx + s * 10, y + 3, c.dx + s * 4, y + 3)
                ..close(),
              Paint()..color = warna.withValues(alpha: .85 - i * .2),
            );
          }
        }
        canvas.drawPath(_bintang(c, 7.5, 5, .48), isi);
        if (tingkat == 5) {
          canvas.drawPath(
            _bintang(c + const Offset(9, -5), 3, 4, .3),
            Paint()..color = Colors.white,
          );
        }
      default:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - 10, c.dy + 4)
            ..lineTo(c.dx - 11, c.dy - 5)
            ..lineTo(c.dx - 4.5, c.dy - 1)
            ..lineTo(c.dx, c.dy - 8)
            ..lineTo(c.dx + 4.5, c.dy - 1)
            ..lineTo(c.dx + 11, c.dy - 5)
            ..lineTo(c.dx + 10, c.dy + 4)
            ..close(),
          isi,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(c.dx - 10, c.dy + 5, 20, 3),
            const Radius.circular(1.5),
          ),
          isi,
        );
        canvas.drawCircle(
          c + const Offset(0, .5),
          1.8,
          Paint()..color = const Color(0xFFDB2777),
        );
    }
  }

  @override
  bool shouldRepaint(_LambangGrade old) =>
      old.tingkat != tingkat || old.warna != warna;
}
