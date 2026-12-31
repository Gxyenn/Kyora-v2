import 'package:flutter/material.dart';

/// Sakelar "Kurangi animasi". Beda dengan `disableAnimations` sistem: gerak
/// yang menjawab sentuhan tetap ada, yang berhenti hanya hiasan yang jalan
/// terus (salju, bingkai, kilau) dan transisi jadi fade singkat.
class ModeRingan extends InheritedWidget {
  const ModeRingan({super.key, required this.aktif, required super.child});
  final bool aktif;

  static bool aktifDi(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ModeRingan>()?.aktif ?? false;

  @override
  bool updateShouldNotify(ModeRingan old) => old.aktif != aktif;
}

class _SedangTransisi extends InheritedWidget {
  const _SedangTransisi({required this.jalan, required super.child});
  final bool jalan;

  @override
  bool updateShouldNotify(_SedangTransisi old) => old.jalan != jalan;
}

/// `true` bila hiasan berulang boleh bergerak. `false` saat animasi sistem
/// mati, mode ringan, atau halaman masih bertransisi (supaya frame transisi
/// tidak berebut dengan puluhan bingkai/nama beranimasi).
bool hiasanBergerak(BuildContext context) {
  final transisi = context
      .dependOnInheritedWidgetOfExactType<_SedangTransisi>();
  final ringan = ModeRingan.aktifDi(context);
  return !MediaQuery.disableAnimationsOf(context) &&
      !ringan &&
      !(transisi?.jalan ?? false);
}

class _JedaHiasan extends StatefulWidget {
  const _JedaHiasan({required this.animation, required this.child});
  final Animation<double> animation;
  final Widget child;

  @override
  State<_JedaHiasan> createState() => _JedaHiasanState();
}

class _JedaHiasanState extends State<_JedaHiasan> {
  late bool _jalan = _bergerak(widget.animation.status);

  static bool _bergerak(AnimationStatus s) =>
      s == AnimationStatus.forward || s == AnimationStatus.reverse;

  void _status(AnimationStatus s) {
    final jalan = _bergerak(s);
    if (jalan != _jalan && mounted) setState(() => _jalan = jalan);
  }

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_status);
  }

  @override
  void didUpdateWidget(_JedaHiasan old) {
    super.didUpdateWidget(old);
    if (old.animation == widget.animation) return;
    old.animation.removeStatusListener(_status);
    widget.animation.addStatusListener(_status);
    _jalan = _bergerak(widget.animation.status);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_status);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SedangTransisi(jalan: _jalan, child: widget.child);
}

/// Transisi halaman: fade + geser saja (tanpa scale), isi halaman dibungkus
/// [RepaintBoundary] supaya tiap frame hanya menggeser lapisan jadi.
Widget transisiHalamanKyora(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondary,
  Widget child, {
  bool ringan = false,
}) {
  final isi = _JedaHiasan(
    animation: animation,
    child: RepaintBoundary(child: child),
  );
  final pudar = animation.drive(CurveTween(curve: Curves.easeOutCubic));
  if (ringan || ModeRingan.aktifDi(context)) {
    return FadeTransition(opacity: pudar, child: isi);
  }
  return FadeTransition(
    opacity: pudar,
    child: SlideTransition(
      position: animation.drive(
        Tween(
          begin: const Offset(.06, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
      child: SlideTransition(
        position: secondary.drive(
          Tween(
            begin: Offset.zero,
            end: const Offset(-.025, 0),
          ).chain(CurveTween(curve: Curves.easeOutCubic)),
        ),
        child: isi,
      ),
    ),
  );
}
