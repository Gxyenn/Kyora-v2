import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Satu pintu permukaan Kyora (skill §3.3 `AppSurface`): clip radius →
/// blur belakang (hanya bar/modal) → isian token → hairline 1px →
/// bayangan lembut (bar/modal). Fallback Basic solid tanpa blur/hairline
/// bila sakelar transparansi user mati, atau sistem meminta kontras
/// tinggi / warna terbalik (`MediaQuery.highContrast`/`invertColors`;
/// Flutter tidak mengekspos reduced-transparency). Maks dua permukaan
/// blur bersamaan secara desain: bar + modal.
class KyoraSurface extends StatelessWidget {
  const KyoraSurface({
    super.key,
    required this.level,
    required this.child,
    this.borderRadius,
    this.padding,
    this.margin,
  });

  final KyoraSurfaceLevel level;
  final Widget child;

  /// Bawaan per level: surface1 18, surface2/3 14, bar 28, modal 28.
  /// Pil navbar/dok dan sheet meneruskan radiusnya sendiri.
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  BorderRadius get _radius =>
      borderRadius ??
      BorderRadius.circular(switch (level) {
        KyoraSurfaceLevel.surface1 => K.radiusBaris,
        KyoraSurfaceLevel.surface2 ||
        KyoraSurfaceLevel.surface3 => K.radiusInput,
        KyoraSurfaceLevel.bar || KyoraSurfaceLevel.modal => K.radiusPopup,
      });

  /// Resolusi gaya untuk konteks ini (dipakai test & permukaan khusus).
  static KyoraSurfaceStyle resolve(
    BuildContext context,
    KyoraSurfaceLevel level,
  ) {
    final media = MediaQuery.maybeOf(context);
    final paksaBasic =
        (media?.highContrast ?? false) || (media?.invertColors ?? false);
    return gayaPermukaan(
      level,
      brightness: K.brightness,
      transparansi: K.transparansi && !paksaBasic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final gaya = resolve(context, level);
    final radius = _radius;
    Widget isi = padding == null
        ? child
        : Padding(padding: padding!, child: child);
    isi = DecoratedBox(
      decoration: BoxDecoration(
        color: gaya.color,
        borderRadius: radius,
        border: gaya.edgeColor == null
            ? null
            : Border.all(color: gaya.edgeColor!, width: 1),
      ),
      child: isi,
    );
    if (gaya.blur) {
      isi = BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: gaya.blurSigma,
          sigmaY: gaya.blurSigma,
        ),
        child: isi,
      );
    }
    isi = ClipRRect(borderRadius: radius, child: isi);
    if (gaya.shadow.isNotEmpty) {
      isi = DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: gaya.shadow),
        child: isi,
      );
    }
    if (margin != null) isi = Padding(padding: margin!, child: isi);
    return isi;
  }
}
