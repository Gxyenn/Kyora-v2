import 'dart:async';

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../screens/watch_screen.dart' show formatWaktuPlayer;
import '../theme.dart';

/// Kontrol pemutar yang dipakai bersama oleh Watch dan nobar Kyroom.

class PilJudul extends StatelessWidget {
  const PilJudul({
    super.key,required this.teks, required this.onTap});
  final String teks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Kembali',
    child: Material(
      color: Colors.black.withValues(alpha: .42),
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 136),
          padding: const EdgeInsets.fromLTRB(5, 5, 11, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  KyoraIcons.arrowBack,
                  color: Colors.white,
                  size: 14,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  teks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tombol bulat gelap di atas video — port `CircleIconButton` & `SideButton`.
class TombolPemutar extends StatelessWidget {
  const TombolPemutar({
    super.key,
    required this.label,
    required this.icon,
    required this.ukuran,
    required this.onTap,
    this.ikon,
    this.latar = true,
  });
  final String label;
  final IconData icon;
  final double ukuran;
  final double? ikon;
  final bool latar;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      backgroundColor: latar
          ? Colors.black.withValues(alpha: .42)
          : Colors.transparent,
      disabledBackgroundColor: Colors.black.withValues(alpha: .42),
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white.withValues(alpha: .22),
      minimumSize: Size.square(ukuran),
      fixedSize: Size.square(ukuran),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(icon, size: ikon ?? ukuran * .48),
  );
}

/// Pil ikon + teks di atas video.
class PilPemutar extends StatelessWidget {
  const PilPemutar({
    super.key,
    required this.label,
    required this.icon,
    required this.teks,
    required this.onTap,
    this.aktif = false,
  });
  final String label, teks;
  final IconData icon;
  final bool aktif;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: aktif
          ? K.accent.withValues(alpha: .88)
          : Colors.black.withValues(alpha: .46),
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  teks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Seekbar port `SeekBar` Kotlin: tinggi 26, rel putih 0.20, buffered
/// putih 0.30, progres aksen, tebal 4 (6 saat digeser), radius 3, thumb
/// putih 13 (18 saat digeser) dengan pendar aksen 0.22.
class SeekBarPemutar extends StatefulWidget {
  const SeekBarPemutar({
    super.key,
    required this.position,
    required this.duration,
    required this.bufferedFraction,
    required this.onSeek,
  });
  final Duration position, duration;
  final double bufferedFraction;
  final ValueChanged<Duration> onSeek;

  @override
  State<SeekBarPemutar> createState() => _SeekBarPemutarState();
}

class _SeekBarPemutarState extends State<SeekBarPemutar> {
  double _dragFraction = -1;
  // Gelembung waktu tujuan: mengikuti jari, bertahan 1200ms setelah
  // jari diangkat (GelembungWaktu Kotlin, lebar 68, offset -42).
  double? _pratinjau;
  bool _gelembungTampil = false;
  Timer? _gelembungTimer;

  @override
  void dispose() {
    _gelembungTimer?.cancel();
    super.dispose();
  }

  void _tampilPratinjau(double fraction) {
    _gelembungTimer?.cancel();
    _pratinjau = fraction;
    _gelembungTampil = true;
  }

  void _sembunyiPratinjau() {
    _gelembungTimer?.cancel();
    _gelembungTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _gelembungTampil = false);
    });
  }

  double get _progress => widget.duration.inMilliseconds > 0
      ? (widget.position.inMilliseconds / widget.duration.inMilliseconds).clamp(
          0.0,
          1.0,
        )
      : 0;

  void _seekFraction(double fraction) {
    if (widget.duration <= Duration.zero) return;
    widget.onSeek(
      Duration(
        milliseconds: (widget.duration.inMilliseconds * fraction.clamp(0, 1))
            .round(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _dragFraction >= 0 ? _dragFraction : _progress;
    final dragging = _dragFraction >= 0;
    final tebal = dragging ? 6.0 : 4.0;
    final thumb = dragging ? 18.0 : 13.0;
    return Semantics(
      slider: true,
      value: '${(shown * 100).round()}%',
      onIncrease: () => _seekFraction(shown + 0.05),
      onDecrease: () => _seekFraction(shown - 0.05),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          double fractionAt(double dx) =>
              width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _seekFraction(fractionAt(d.localPosition.dx)),
            onHorizontalDragStart: (d) => setState(() {
              _dragFraction = fractionAt(d.localPosition.dx);
              _tampilPratinjau(_dragFraction);
            }),
            onHorizontalDragUpdate: (d) => setState(() {
              _dragFraction = (_dragFraction + d.delta.dx / width).clamp(
                0.0,
                1.0,
              );
              _tampilPratinjau(_dragFraction);
            }),
            onHorizontalDragEnd: (_) {
              if (_dragFraction >= 0) _seekFraction(_dragFraction);
              setState(() => _dragFraction = -1);
              _sembunyiPratinjau();
            },
            onHorizontalDragCancel: () {
              setState(() => _dragFraction = -1);
              _sembunyiPratinjau();
            },
            child: SizedBox(
              height: 26,
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  if (_pratinjau != null && _gelembungTampil)
                    Positioned(
                      left: (_pratinjau! * width - 34).clamp(
                        0.0,
                        width - 68 < 0 ? 0.0 : width - 68,
                      ),
                      top: -42,
                      child: Container(
                        width: 68,
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .80),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          formatWaktuPlayer(
                            Duration(
                              milliseconds:
                                  (widget.duration.inMilliseconds * _pratinjau!)
                                      .round(),
                            ),
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    height: tebal,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .20),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: widget.bufferedFraction,
                    child: Container(
                      height: tebal,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .30),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: shown,
                    child: Container(
                      height: tebal,
                      decoration: BoxDecoration(
                        color: K.accent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Positioned(
                    left: (shown * width - (thumb + 10) / 2).clamp(
                      0.0,
                      width - thumb - 10 < 0 ? 0.0 : width - thumb - 10,
                    ),
                    child: Container(
                      width: thumb + 10,
                      height: thumb + 10,
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .22),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: thumb,
                        height: thumb,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

