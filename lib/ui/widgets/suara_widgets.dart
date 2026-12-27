import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Bar equalizer hidup mengikuti intensitas suara
/// (port `GelombangSuara` PapanCaturScreen.kt).
class GelombangSuara extends StatefulWidget {
  const GelombangSuara({
    super.key,
    required this.level,
    required this.warna,
    this.jumlahBar = 5,
    this.tinggiMax = 16,
    this.lebarBar = 2.5,
  });

  final double level;
  final Color warna;
  final int jumlahBar;
  final double tinggiMax;
  final double lebarBar;

  @override
  State<GelombangSuara> createState() => _GelombangSuaraState();
}

class _GelombangSuaraState extends State<GelombangSuara>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fase;
  bool _diam = false;

  @override
  void initState() {
    super.initState();
    _fase = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
    _aturFase();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _diam = MediaQuery.disableAnimationsOf(context);
    _aturFase();
  }

  @override
  void didUpdateWidget(covariant GelombangSuara oldWidget) {
    super.didUpdateWidget(oldWidget);
    _aturFase();
  }

  /// Fase hanya berputar saat ada suara (dan gerak tidak dikurangi):
  /// ticker abadi membakar frame dan membuat layar tidak pernah diam.
  void _aturFase() {
    final aktif = widget.level > 0.02 && !_diam;
    if (aktif && !_fase.isAnimating) _fase.repeat();
    if (!aktif && _fase.isAnimating) _fase.stop();
  }

  @override
  void dispose() {
    _fase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _fase,
    builder: (_, _) {
      final fase = _diam ? 0.0 : _fase.value * 2 * math.pi;
      return SizedBox(
        height: widget.tinggiMax,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.jumlahBar; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Builder(
                builder: (_) {
                  final bobotTengah =
                      1 -
                      (i - (widget.jumlahBar - 1) / 2).abs() /
                          (widget.jumlahBar / 1.6);
                  final ombak = (math.sin(fase + i * 1.15) + 1) * 0.5;
                  final fraksi =
                      (0.24 +
                              (0.28 + 0.72 * ombak) *
                                  widget.level.clamp(0.15, 1.0) *
                                  math.max(bobotTengah, 0.45))
                          .clamp(0.2, 1.0);
                  return Container(
                    width: widget.lebarBar,
                    height: widget.tinggiMax * fraksi,
                    decoration: BoxDecoration(
                      color: widget.warna,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Dua cincin gelombang bicara di sekitar avatar mengikuti volume suara
/// (port `GelombangSuara` KyroomScreen.kt).
class CincinBicara extends StatefulWidget {
  const CincinBicara({super.key, required this.level, required this.ukuran});

  final double level;
  final double ukuran;

  @override
  State<CincinBicara> createState() => _CincinBicaraState();
}

class _CincinBicaraState extends State<CincinBicara>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fase;
  bool _diam = false;

  @override
  void initState() {
    super.initState();
    _fase = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _aturFase();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _diam = MediaQuery.disableAnimationsOf(context);
    _aturFase();
  }

  @override
  void didUpdateWidget(covariant CincinBicara oldWidget) {
    super.didUpdateWidget(oldWidget);
    _aturFase();
  }

  /// Fase hanya berputar saat ada suara (dan gerak tidak dikurangi):
  /// ticker abadi membakar frame dan membuat layar tidak pernah diam.
  void _aturFase() {
    final aktif = widget.level > 0.02 && !_diam;
    if (aktif && !_fase.isAnimating) _fase.repeat();
    if (!aktif && _fase.isAnimating) _fase.stop();
  }

  @override
  void dispose() {
    _fase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.level <= 0.02) return SizedBox.square(dimension: widget.ukuran);
    return AnimatedBuilder(
      animation: _fase,
      builder: (_, _) => CustomPaint(
        size: Size.square(widget.ukuran),
        painter: _CincinPainter(
          level: widget.level.clamp(0.0, 1.0),
          fase: _diam ? 0 : _fase.value,
          warna: K.accent,
        ),
      ),
    );
  }
}

class _CincinPainter extends CustomPainter {
  const _CincinPainter({
    required this.level,
    required this.fase,
    required this.warna,
  });

  final double level;
  final double fase;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2;
    // Cincin lembut permanen di tepi avatar selama berbicara.
    canvas.drawCircle(
      pusat,
      r * (1.02 + 0.06 * level) * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = warna.withValues(alpha: 0.24 + 0.36 * level),
    );
    // Dua gelombang memancar keluar mengikuti intensitas suara.
    for (var i = 0; i < 2; i++) {
      final t = (fase + i * 0.5) % 1;
      canvas.drawCircle(
        pusat,
        r * (1.06 + t * (0.45 + 0.45 * level)) * 0.64,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = warna.withValues(alpha: (1 - t) * (0.35 + 0.55 * level)),
      );
    }
  }

  @override
  bool shouldRepaint(_CincinPainter old) =>
      old.level != level || old.fase != fase || old.warna != warna;
}

/// Tombol panggilan bulat Kyroom: ikon 50dp + label di bawahnya
/// (port `TombolPanggilan` KyroomScreen.kt).
class TombolPanggilan extends StatelessWidget {
  const TombolPanggilan({
    super.key,
    required this.ikon,
    required this.label,
    required this.aktif,
    required this.onTap,
    this.warna,
    this.lencana = 0,
  });

  final IconData ikon;
  final String label;
  final bool aktif;
  final VoidCallback onTap;
  final Color? warna;
  final int lencana;

  @override
  Widget build(BuildContext context) {
    final w = warna ?? K.accent;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              onTap: onTap,
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: aktif && warna == null ? K.primaryBrush : null,
                  color: aktif
                      ? (warna == null ? null : w.withValues(alpha: 0.22))
                      : K.surface,
                  border: Border.all(
                    color: aktif ? w.withValues(alpha: 0.55) : K.hairlineSoft,
                  ),
                ),
                child: Icon(
                  ikon,
                  size: 24,
                  color: aktif && warna == null
                      ? Colors.white
                      : aktif
                      ? w
                      : K.text,
                ),
              ),
            ),
            if (lencana > 0)
              Positioned(
                right: -4,
                top: -3,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: K.gold,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    lencana > 99 ? '99+' : '$lencana',
                    style: const TextStyle(
                      color: Color(0xFF241A00),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: aktif ? K.text : K.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
      ],
    );
  }
}
