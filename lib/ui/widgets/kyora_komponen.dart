import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'podium_papan.dart';

/// Komponen bersama Kyora — port `KyoraPopup.kt`, `Sheets.kt`,
/// `ModifierExt.kt`, dan `ListSkeletons.kt`/`KyoraSkeleton` (Common.kt).
/// Area lain: pakai API di sini, jangan bikin dialog/sheet/skeleton sendiri.

/// Pegangan kecil di puncak popup & sheet: 44x4, putih 22%, radius 50%.
class KyoraDragHandle extends StatelessWidget {
  const KyoraDragHandle({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Container(
      width: 44,
      height: 4,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(50),
      ),
    ),
  );
}

/// Panel kaca gelap Kyora — dasar semua kartu, sheet, popup, dan navbar.
/// Tanpa border bawaan; [bordered] hanya untuk kasus khusus (fokus/outline).
/// [blur] dipakai pada permukaan overlay (sheet/popup/navbar), bukan daftar
/// panjang agar tetap ringan.
class KyoraGlassPanel extends StatelessWidget {
  const KyoraGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = K.radiusKartu,
    this.borderRadius,
    this.blur = false,
    this.strong = false,
    this.bordered = false,
    this.gradient,
    this.boxShadow,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding, margin;
  final double radius;
  final BorderRadius? borderRadius;
  final bool blur, strong, bordered;
  final Gradient? gradient;
  final List<BoxShadow>? boxShadow;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final bentuk = borderRadius ?? BorderRadius.circular(radius);
    final dekorasi = BoxDecoration(
      gradient: gradient ?? (strong ? K.glassSheetGradient : K.glassGradient),
      color: strong ? null : K.kartuTipis,
      borderRadius: bentuk,
      border: bordered ? Border.all(color: K.borderKhusus, width: 1) : null,
      boxShadow: boxShadow ?? (strong ? K.bayanganPopup : null),
    );
    Widget isi = DecoratedBox(
      decoration: dekorasi,
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
    if (blur) {
      isi = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: isi,
      );
    }
    final berklip = ClipRRect(
      borderRadius: bentuk,
      clipBehavior: clipBehavior,
      child: isi,
    );
    return margin == null ? berklip : Padding(padding: margin!, child: berklip);
  }
}

/// Kartu kaca yang bisa diketuk dengan ripple transparan dan press-scale.
class KyoraGlassCard extends StatelessWidget {
  const KyoraGlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = K.radiusKartu,
    this.blur = false,
    this.strong = false,
    this.bordered = false,
    this.onTap,
    this.onLongPress,
    this.gradient,
    this.boxShadow,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding, margin;
  final double radius;
  final bool blur, strong, bordered;
  final VoidCallback? onTap, onLongPress;
  final Gradient? gradient;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final panel = KyoraGlassPanel(
      padding: padding,
      margin: margin,
      radius: radius,
      blur: blur,
      strong: strong,
      bordered: bordered,
      gradient: gradient,
      boxShadow: boxShadow,
      child: onTap == null && onLongPress == null
          ? child
          : Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                borderRadius: BorderRadius.circular(radius),
                child: child,
              ),
            ),
    );
    return panel;
  }
}

/// Tombol ikon kaca seragam: bulat/kotak membulat, tanpa border, ikon
/// KyoraIcons. Aktif memakai gradien aksen + pendar halus.
class KyoraGlassIconButton extends StatelessWidget {
  const KyoraGlassIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 44,
    this.iconSize = K.ikonAksi,
    this.aktif = false,
    this.bulat = true,
    this.color,
    this.gradient,
    this.badge,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size, iconSize;
  final bool aktif, bulat;
  final Color? color;
  final Gradient? gradient;
  final Widget? badge;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      child: KyoraClickable(
        tight: true,
        enabled: onTap != null,
        onTap: onTap,
        borderRadius: BorderRadius.circular(bulat ? 50 : 16),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: bulat ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: bulat ? null : BorderRadius.circular(16),
            color: gradient == null && !aktif ? (color ?? K.kacaIsi) : null,
            gradient: gradient ?? (aktif ? K.primaryBrush : null),
            boxShadow: aktif ? K.bayanganAksen : null,
          ),
          alignment: Alignment.center,
          child:
              badge ??
              Icon(
                icon,
                size: iconSize,
                color: onTap == null
                    ? K.muted.withValues(alpha: .45)
                    : (color == null && !aktif ? K.text : Colors.white),
              ),
        ),
      ),
    ),
  );
}

/// Chip/pil kaca seragam: aktif bergradien aksen, idle kaca transparan.
class KyoraGlassPill extends StatelessWidget {
  const KyoraGlassPill({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    this.fontSize = 12.5,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final isi = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: selected ? K.primaryBrush : K.glassGradient,
        color: selected ? null : K.kartuTipis,
        borderRadius: BorderRadius.circular(K.radiusPil),
        boxShadow: selected ? K.bayanganAksen : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : K.secondaryText,
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? Colors.white : K.secondaryText,
              fontSize: fontSize,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return isi;
    return KyoraClickable(
      tight: true,
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusPil),
      child: isi,
    );
  }
}

/// Tombol X bulat popup/sheet: 36, isian KyoraSecondary, ikon 18.
class KyoraTombolTutup extends StatelessWidget {
  const KyoraTombolTutup({
    super.key,
    required this.onTap,
    this.label = 'Tutup',
  });
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: KyoraClickable(
      tight: true,
      onTap: onTap,
      borderRadius: BorderRadius.circular(50),
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(
          color: K.kacaIsi,
          shape: BoxShape.circle,
        ),
        child: const Icon(KyoraIcons.close, size: 18, color: K.text),
      ),
    ),
  );
}

/// Press-scale `kyoraClickable` Kotlin: mengecil 0.96 (tight 0.93 untuk
/// chip/ikon) lalu memantul dengan pegas DampingRatioMediumBouncy (0.5) +
/// StiffnessMediumLow (400). Ripple tetap jalan.
class KyoraClickable extends StatefulWidget {
  const KyoraClickable({
    super.key,
    required this.child,
    required this.onTap,
    this.tight = false,
    this.scaleTo,
    this.enabled = true,
    this.borderRadius,
    this.onLongPress,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool tight;
  final double? scaleTo;
  final bool enabled;
  final BorderRadius? borderRadius;

  @override
  State<KyoraClickable> createState() => _KyoraClickableState();
}

class _KyoraClickableState extends State<KyoraClickable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _skala = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  double get _target => widget.scaleTo ?? (widget.tight ? 0.93 : 0.96);

  void _ke(double tujuan) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _skala.value = tujuan;
      return;
    }
    _skala.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 400, damping: 20),
        _skala.value,
        tujuan,
        0,
      ),
    );
  }

  @override
  void dispose() {
    _skala.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aktif = widget.enabled && widget.onTap != null;
    return AnimatedBuilder(
      animation: _skala,
      builder: (_, child) => Transform.scale(scale: _skala.value, child: child),
      child: Material(
        color: Colors.transparent,
        borderRadius: widget.borderRadius,
        clipBehavior: widget.borderRadius == null ? Clip.none : Clip.antiAlias,
        child: InkWell(
          onTap: aktif ? widget.onTap : null,
          onLongPress: aktif ? widget.onLongPress : null,
          onTapDown: aktif ? (_) => _ke(_target) : null,
          onTapUp: aktif ? (_) => _ke(1) : null,
          onTapCancel: aktif ? () => _ke(1) : null,
          borderRadius: widget.borderRadius,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Dialog keputusan Kyora (`KyoraAlertDialog`): permukaan solid #141319,
/// radius 28, margin 24, maks lebar 420, padding 22/22/20, drag handle,
/// judul 15 bold, isi 12/18 redup, tombol pil tinggi min 48 jarak 10 —
/// batal KyoraSecondary, konfirmasi KyoraBiruPopup (merah #DC2626 bila
/// [bahaya]). Tanpa label konfirmasi = popup info, tutup lewat X kanan atas.
class KyoraAlertDialog extends StatelessWidget {
  const KyoraAlertDialog({
    super.key,
    required this.judul,
    this.isi,
    this.anak,
    this.labelBatal = 'Batal',
    this.labelKonfirmasi,
    this.bahaya = false,
    this.onKonfirmasi,
    this.konfirmasiAktif = true,
  });

  final String judul;
  final String? isi;
  final Widget? anak;
  final String? labelBatal;
  final String? labelKonfirmasi;
  final bool bahaya;
  final VoidCallback? onKonfirmasi;

  /// `false` = tombol konfirmasi redup & tidak bisa diketuk (mis. isian
  /// dialog belum sah / sedang menyimpan).
  final bool konfirmasiAktif;

  @override
  Widget build(BuildContext context) {
    final keputusan = labelKonfirmasi != null;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: KyoraGlassPanel(
          strong: true,
          blur: true,
          radius: K.radiusPopup,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: KyoraDragHandle()),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      judul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: K.text,
                      ),
                    ),
                  ),
                  if (!keputusan) ...[
                    const SizedBox(width: 8),
                    KyoraTombolTutup(
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ],
              ),
              if (isi != null) ...[
                const SizedBox(height: 12),
                Text(
                  isi!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 19 / 12.5,
                    color: K.muted,
                  ),
                ),
              ],
              if (anak != null) ...[const SizedBox(height: 12), anak!],
              if (keputusan) ...[
                const SizedBox(height: 20),
                Row(
                  spacing: 10,
                  children: [
                    if (labelBatal != null)
                      Expanded(
                        child: _TombolPopup(
                          latar: K.secondary,
                          label: labelBatal!,
                          onTap: () => Navigator.of(context).maybePop(false),
                        ),
                      ),
                    Expanded(
                      child: Opacity(
                        opacity: konfirmasiAktif ? 1 : 0.45,
                        child: _TombolPopup(
                          latar: bahaya ? K.destructiveDeep : K.biruPopup,
                          label: labelKonfirmasi!,
                          onTap: konfirmasiAktif
                              ? onKonfirmasi ??
                                    () => Navigator.of(context).maybePop(true)
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TombolPopup extends StatelessWidget {
  const _TombolPopup({
    required this.latar,
    required this.label,
    required this.onTap,
  });
  final Color latar;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => KyoraClickable(
    tight: true,
    onTap: onTap,
    borderRadius: BorderRadius.circular(50),
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        gradient: latar == K.biruPopup ? K.primaryBrush : null,
        color: latar == K.biruPopup ? null : latar,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    ),
  );
}

/// Tampilkan [KyoraAlertDialog]; scrim hitam 60% seperti Kotlin.
Future<T?> showKyoraDialog<T>(
  BuildContext context, {
  required String judul,
  String? isi,
  Widget? anak,
  String? labelBatal = 'Batal',
  String? labelKonfirmasi,
  bool bahaya = false,
  bool bisaDitutup = true,
  VoidCallback? onKonfirmasi,
  bool konfirmasiAktif = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: bisaDitutup,
  barrierColor: Colors.black.withValues(alpha: 0.6),
  builder: (_) => PopScope(
    canPop: bisaDitutup,
    child: KyoraAlertDialog(
      judul: judul,
      isi: isi,
      anak: anak,
      labelBatal: labelBatal,
      labelKonfirmasi: labelKonfirmasi,
      bahaya: bahaya,
      onKonfirmasi: onKonfirmasi,
      konfirmasiAktif: konfirmasiAktif,
    ),
  ),
);

/// Judul standar sheet (`SheetHeader`): lencana ikon 34 radius 12 gradien
/// aksen + ikon putih 17, judul 15 ExtraBold, subjudul 10.5 redup, X opsional.
class KyoraSheetHeader extends StatelessWidget {
  const KyoraSheetHeader({
    super.key,
    required this.judul,
    this.subjudul,
    this.ikon = KyoraIcons.info,
    this.onClose,
  });

  final String judul;
  final String? subjudul;
  final IconData ikon;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            gradient: K.primaryBrush,
            borderRadius: BorderRadius.circular(13),
            boxShadow: K.bayanganAksen,
          ),
          child: Icon(ikon, size: 17, color: Colors.white),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: K.text,
                ),
              ),
              if (subjudul != null) ...[
                const SizedBox(height: 1),
                Text(
                  subjudul!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, color: K.muted),
                ),
              ],
            ],
          ),
        ),
        if (onClose != null) ...[
          const SizedBox(width: 8),
          KyoraTombolTutup(onTap: onClose!),
        ],
      ],
    ),
  );
}

/// Bottom sheet Kyora (`KyoraSheet`): solid #141319, sudut atas 30, scrim
/// hitam 60%, drag handle, padding 20/2/20/30, ikut naik saat keyboard.
/// [tinggiMaks] (0–1) membatasi tinggi + isi bisa digulir.
Future<T?> showKyoraSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double tinggiMaks = 0,
  bool bisaDitutup = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  showDragHandle: false,
  isDismissible: bisaDitutup,
  enableDrag: bisaDitutup,
  barrierColor: Colors.black.withValues(alpha: 0.64),
  backgroundColor: Colors.transparent,
  elevation: 0,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(K.radiusSheet)),
  ),
  builder: (ctx) {
    final maks = tinggiMaks > 0
        ? MediaQuery.sizeOf(ctx).height * tinggiMaks
        : double.infinity;
    Widget isi = Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 30),
      child: Builder(builder: builder),
    );
    if (tinggiMaks > 0) {
      isi = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maks),
        child: SingleChildScrollView(child: isi),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: KyoraGlassPanel(
          strong: true,
          blur: true,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(K.radiusSheet),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const KyoraDragHandle(),
              Flexible(child: isi),
            ],
          ),
        ),
      ),
    );
  },
);

/// Blok skeleton shimmer (`KyoraSkeleton`): dasar putih 10% (0x1AFFFFFF),
/// radius bawaan 10. Sapuan kilau putih sangat tipis (puncak alpha 5,5%)
/// satu arah kiri→kanan, periode 1,6 dtk, fase diselaraskan jam dinding
/// supaya semua balok di layar bergerak serempak sebagai satu permukaan.
/// Gerakan dimatikan (balok diam) bila reduced-motion aktif.
class KyoraSkeleton extends StatefulWidget {
  const KyoraSkeleton({
    super.key,
    this.width,
    this.height,
    this.radius = 10,
    this.borderRadius,
    this.dasar = const Color(0x1AFFFFFF),
  });

  final double? width;
  final double? height;

  /// Radius semua sudut; diabaikan bila [borderRadius] diisi.
  final double radius;

  /// Radius per sudut (mis. balok podium: hanya sudut atas membulat).
  final BorderRadius? borderRadius;
  final Color dasar;

  @override
  State<KyoraSkeleton> createState() => _KyoraSkeletonState();
}

class _KyoraSkeletonState extends State<KyoraSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
    value: (DateTime.now().millisecondsSinceEpoch % 1600) / 1600,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fase.stop();
    } else if (!_fase.isAnimating) {
      _fase.repeat();
    }
  }

  @override
  void dispose() {
    _fase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sedang memuat',
    child: SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _fase,
        builder: (_, _) => CustomPaint(
          painter: _PelukisSkeleton(
            _fase.value,
            widget.borderRadius ?? BorderRadius.circular(widget.radius),
            widget.dasar,
          ),
          size: Size.infinite,
        ),
      ),
    ),
  );
}

class _PelukisSkeleton extends CustomPainter {
  _PelukisSkeleton(this.fase, this.radius, this.dasar);
  final double fase;
  final BorderRadius radius;
  final Color dasar;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rrect = radius.toRRect(Offset.zero & size);
    canvas.drawRRect(rrect, Paint()..color = dasar);
    canvas.save();
    canvas.clipRRect(rrect);
    // Satu pita kilau selebar 55% balok melintas kiri→kanan lalu jeda
    // sebentar di luar balok sebelum putaran berikutnya.
    final lebarPita = math.max(size.width * 0.55, 1.0);
    final x = -lebarPita + (size.width + lebarPita * 1.6) * fase;
    final rect = Rect.fromLTWH(x, 0, lebarPita, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.055),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisSkeleton old) =>
      old.fase != fase || old.radius != radius || old.dasar != dasar;
}

/// Bungkus varian skeleton: satu label aksesibilitas untuk seluruh kerangka,
/// balok-balok di dalamnya tidak diumumkan satu per satu.
Widget _kerangka(Widget child) => Semantics(
  container: true,
  label: 'Sedang memuat',
  child: ExcludeSemantics(child: child),
);

/// Baris teks kerangka: kotak setinggi kotak baris teks asli ([kotak] =
/// tinggi baris PlusJakartaSans pada ukuran font komponen aslinya), balok
/// setinggi [bar] di tengahnya — posisi & tinggi total persis teks asli,
/// jadi tidak ada lompatan saat data datang.
Widget _barisTeks({
  required double kotak,
  required double bar,
  double? lebar,
  double? faktor,
  bool tengah = false,
  bool kanan = false,
  double radius = 4,
}) => SizedBox(
  height: kotak,
  child: Align(
    alignment: tengah
        ? Alignment.center
        : kanan
        ? Alignment.centerRight
        : Alignment.centerLeft,
    child: faktor != null
        ? FractionallySizedBox(
            widthFactor: faktor,
            child: KyoraSkeleton(height: bar, radius: radius),
          )
        : KyoraSkeleton(width: lebar, height: bar, radius: radius),
  ),
);

/// Kartu anime kerangka — geometri persis `AnimeTile`: poster 2:3 radius
/// 14, padding teks 4/8, judul dua baris (kotak 32), subjudul 10sp
/// (kotak 14) berjarak 2. Lebar 130 → tinggi total 259, sama dengan aslinya.
class KyoraAnimeCardSkeleton extends StatelessWidget {
  const KyoraAnimeCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _kerangka(
    const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(aspectRatio: 2 / 3, child: KyoraSkeleton(radius: 14)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Judul 12,5sp dua baris: dua kotak 16, balok 12.
              _BarisJudulKartu(),
              SizedBox(height: 2),
              _SubjudulKartu(),
            ],
          ),
        ),
      ],
    ),
  );
}

class _BarisJudulKartu extends StatelessWidget {
  const _BarisJudulKartu();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _barisTeks(kotak: 16, bar: 12, faktor: 0.92),
      _barisTeks(kotak: 16, bar: 12, faktor: 0.58),
    ],
  );
}

class _SubjudulKartu extends StatelessWidget {
  const _SubjudulKartu();

  @override
  Widget build(BuildContext context) =>
      _barisTeks(kotak: 14, bar: 10, faktor: 0.38);
}

/// Grid skeleton kartu anime (`AnimeGridSkeleton`): [columns] kolom, jarak
/// kolom 13, jarak antarbaris 16 (tanpa jarak ekstra setelah baris terakhir).
class KyoraGridSkeleton extends StatelessWidget {
  const KyoraGridSkeleton({super.key, this.count = 6, this.columns = 3});
  final int count;
  final int columns;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 16,
    children: [
      for (var awal = 0; awal < count; awal += columns)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 13,
          children: [
            for (var i = 0; i < columns; i++)
              Expanded(
                child: awal + i < count
                    ? const KyoraAnimeCardSkeleton()
                    : const SizedBox.shrink(),
              ),
          ],
        ),
    ],
  );
}

/// Rel kartu anime kerangka — geometri `AnimeRail`: tinggi 259, kartu lebar
/// 130, jarak 12, padding tepi selebar padding layar. Tidak bisa digulir.
class KyoraRailSkeleton extends StatelessWidget {
  const KyoraRailSkeleton({super.key, this.count = 4, this.tepi});
  final int count;

  /// Padding tepi; bawaan padding layar dari [KyoraDimensScope].
  final double? tepi;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 259,
    child: ListView.separated(
      padding: EdgeInsets.symmetric(
        horizontal: tepi ?? KyoraDimensScope.of(context).paddingLayar,
      ),
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      // Kartu setinggi 259 di rel 257: persis `AnimeRail` asli yang
      // memotong 2px bawah kartu; OverflowBox+ClipRect meniru potongan itu
      // tanpa galat overflow.
      itemBuilder: (_, _) => const SizedBox(
        width: 130,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: 259,
            child: KyoraAnimeCardSkeleton(),
          ),
        ),
      ),
    ),
  );
}

/// Satu baris skeleton daftar — geometri persis `AnimeListRow`: kartu radius
/// 22 permukaan kartuTipis, poster 116x176, isi padding 12/5/12/8 jarak 5:
/// chip info 18, judul 17sp (kotak 21), chip genre 18, studio/skor 12sp
/// (kotak 17), sinopsis 12sp/16 tiga baris. Tinggi total 176.
class KyoraListRowSkeleton extends StatelessWidget {
  const KyoraListRowSkeleton({super.key, this.tepi = 13});
  final double tepi;

  @override
  Widget build(BuildContext context) => _kerangka(
    Padding(
      padding: EdgeInsets.symmetric(horizontal: tepi),
      child: Container(
        decoration: BoxDecoration(
          color: K.kartuTipis,
          borderRadius: BorderRadius.circular(K.radiusListCard),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const KyoraSkeleton(width: 116, height: 176, radius: 0),
            Expanded(
              child: SizedBox(
                height: 176,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 5,
                    children: [
                      const Row(
                        spacing: 5,
                        children: [
                          KyoraSkeleton(width: 48, height: 18, radius: 9),
                          KyoraSkeleton(width: 62, height: 18, radius: 9),
                          Spacer(),
                          KyoraSkeleton(width: 56, height: 18, radius: 9),
                        ],
                      ),
                      _barisTeks(kotak: 21, bar: 17, faktor: 0.7, radius: 5),
                      const Row(
                        spacing: 6,
                        children: [
                          KyoraSkeleton(width: 56, height: 18, radius: 9),
                          KyoraSkeleton(width: 64, height: 18, radius: 9),
                        ],
                      ),
                      _barisTeks(kotak: 17, bar: 12, faktor: 0.42),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _barisTeks(kotak: 16, bar: 12, faktor: 1),
                          _barisTeks(kotak: 16, bar: 12, faktor: 1),
                          _barisTeks(kotak: 16, bar: 12, faktor: 0.64),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Daftar skeleton baris (`AnimeListSkeleton` Kotlin): jarak antarbaris 10,
/// sama dengan jarak kartu asli di katalog/pencarian/beranda.
class KyoraListSkeleton extends StatelessWidget {
  const KyoraListSkeleton({super.key, this.count = 8, this.tepi = 13});
  final int count;
  final double tepi;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 10,
    children: [
      for (var i = 0; i < count; i++) KyoraListRowSkeleton(tepi: tepi),
    ],
  );
}

/// Hero beranda kerangka — geometri `_PopularHeroCarousel`: kartu tinggi
/// 212 radius 24 + titik indikator (jarak 10, titik 7, aktif lebar 20).
/// Tinggi total 229 bila [titik] > 1.
class KyoraHeroSkeleton extends StatelessWidget {
  const KyoraHeroSkeleton({super.key, this.titik = 5});
  final int titik;

  @override
  Widget build(BuildContext context) => _kerangka(
    Column(
      children: [
        const KyoraSkeleton(height: 212, radius: 24),
        if (titik > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < titik; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: KyoraSkeleton(
                    width: i == 0 ? 20 : 7,
                    height: 7,
                    radius: 4,
                  ),
                ),
            ],
          ),
        ],
      ],
    ),
  );
}

/// Judul seksi kerangka — geometri `SectionTitle`: padding atas 28 bawah
/// 14, tepi padding layar, judul 17sp (kotak 24); tombol aksi kanan setinggi
/// 48 membuat total 90 bila [aksi], 66 tanpa aksi.
class KyoraSectionTitleSkeleton extends StatelessWidget {
  const KyoraSectionTitleSkeleton({super.key, this.aksi = true});
  final bool aksi;

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return _kerangka(
      Padding(
        padding: EdgeInsets.fromLTRB(pad, 28, pad - 8, 14),
        child: SizedBox(
          height: aksi ? 48 : 24,
          child: Row(
            children: [
              Expanded(child: _barisTeks(kotak: 24, bar: 17, faktor: 0.42)),
              if (aksi) ...[
                const SizedBox(width: 12),
                _barisTeks(kotak: 24, bar: 14, lebar: 64),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Satu seksi rel beranda kerangka: judul seksi + rel kartu, siap pakai
/// menggantikan seksi seperti "Update Terbaru" selama memuat.
class KyoraRailSectionSkeleton extends StatelessWidget {
  const KyoraRailSectionSkeleton({super.key, this.count = 4, this.aksi = true});
  final int count;
  final bool aksi;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KyoraSectionTitleSkeleton(aksi: aksi),
      KyoraRailSkeleton(count: count),
    ],
  );
}

/// Pil genre kerangka — geometri `_GenrePill` beranda: tinggi 36 radius 50,
/// membungkus jarak 9. Lebar bervariasi meniru label genre asli.
class KyoraGenrePillsSkeleton extends StatelessWidget {
  const KyoraGenrePillsSkeleton({super.key, this.count = 9});
  final int count;

  static const _lebar = [
    118.0,
    84.0,
    96.0,
    76.0,
    104.0,
    88.0,
    72.0,
    98.0,
    82.0,
  ];

  @override
  Widget build(BuildContext context) => _kerangka(
    Wrap(
      spacing: 9,
      runSpacing: 9,
      children: [
        for (var i = 0; i < count; i++)
          KyoraSkeleton(
            width: _lebar[i % _lebar.length],
            height: 36,
            radius: 50,
          ),
      ],
    ),
  );
}

/// Kartu peringkat kerangka — geometri `_KartuPeringkat` leaderboard:
/// padding 12, radius 16, lencana 30, avatar 42, nama 14,5sp (kotak 20),
/// baris #id/tag 15, nilai 14,5sp + satuan 11,5sp di kanan. Tinggi 66, atau
/// 79 bila [info] (baris keterangan ketiga, papan Giveaway).
class KyoraRankCardSkeleton extends StatelessWidget {
  const KyoraRankCardSkeleton({super.key, this.info = false});
  final bool info;

  @override
  Widget build(BuildContext context) => _kerangka(
    Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const KyoraSkeleton(width: 30, height: 30, radius: 50),
          const SizedBox(width: 8),
          const KyoraSkeleton(width: 42, height: 42, radius: 50),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                _barisTeks(kotak: 20, bar: 14.5, faktor: 0.55, radius: 5),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Row(
                    spacing: 5,
                    children: [
                      _barisTeks(kotak: 15, bar: 10.5, lebar: 44),
                      const KyoraSkeleton(width: 52, height: 15, radius: 50),
                    ],
                  ),
                ),
                if (info) _barisTeks(kotak: 15, bar: 10.5, faktor: 0.62),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _barisTeks(kotak: 20, bar: 14.5, lebar: 46, kanan: true),
              _barisTeks(kotak: 16, bar: 11.5, lebar: 58, kanan: true),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Banner podium kerangka — geometri `BannerTiga`: kepala 22, jarak 12,
/// tiga kartu juara 2 · 1 · 3.
class KyoraPodiumSkeleton extends StatelessWidget {
  const KyoraPodiumSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _kerangka(
    Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(
            height: 22,
            child: Align(
              alignment: Alignment.centerLeft,
              child: KyoraSkeleton(width: 116, height: 17, radius: 50),
            ),
          ),
          const SizedBox(height: K.space12),
          SizedBox(
            height: tinggiPodiumKartu,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: K.space8,
              children: [
                for (final posisi in urutanKolomPodium)
                  Expanded(
                    flex: flexKolomPodium(posisi),
                    child: KyoraSkeleton(
                      height: tinggiKartuPodium(posisi),
                      radius: 20,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Papan peringkat kerangka utuh: banner podium + [count] kartu peringkat
/// berjarak 8 di atasnya, sama dengan susunan daftar leaderboard asli
/// (padding layar 16/18/16/40 tetap tanggung jawab layarnya).
class KyoraLeaderboardSkeleton extends StatelessWidget {
  const KyoraLeaderboardSkeleton({
    super.key,
    this.count = 5,
    this.info = false,
  });
  final int count;
  final bool info;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const KyoraPodiumSkeleton(),
      for (var i = 0; i < count; i++)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: KyoraRankCardSkeleton(info: info),
        ),
    ],
  );
}

/// Kepala profil kerangka — geometri `_IdentityCard`: kartu radius 24,
/// sampul 176, avatar 96 (bawah 12), nama 22sp (kotak 31), handle 12sp
/// padding 4, lencana 26, #id 12sp padding 2, panel angka radius 22
/// padding 14 (angka 20sp kotak 29 + label 10sp kotak 14). [level]
/// menambah baris LEVEL/EXP kedua seperti bila XP tersedia.
class KyoraProfileHeaderSkeleton extends StatelessWidget {
  const KyoraProfileHeaderSkeleton({super.key, this.level = false});
  final bool level;

  @override
  Widget build(BuildContext context) => _kerangka(
    Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          SizedBox(
            height: 176,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const KyoraSkeleton(radius: 0),
                const Positioned(
                  right: 12,
                  top: 12,
                  child: Row(
                    spacing: 8,
                    children: [
                      KyoraSkeleton(width: 40, height: 40, radius: 50),
                      KyoraSkeleton(width: 40, height: 40, radius: 50),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: KyoraSkeleton(
                      width: 96,
                      height: 96,
                      radius: 50,
                      dasar: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _barisTeks(
              kotak: 31,
              bar: 22,
              faktor: 0.46,
              tengah: true,
              radius: 6,
            ),
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _barisTeks(kotak: 17, bar: 12, lebar: 96, tengah: true),
          ),
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              KyoraSkeleton(width: 84, height: 26, radius: 50),
              KyoraSkeleton(width: 62, height: 26, radius: 50),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: _barisTeks(kotak: 17, bar: 12, lebar: 56, tengah: true),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  const Row(
                    children: [
                      Expanded(child: _AngkaSkeleton()),
                      Expanded(child: _AngkaSkeleton()),
                      Expanded(child: _AngkaSkeleton()),
                    ],
                  ),
                  if (level) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      child: Container(
                        height: 1,
                        color: const Color(0x0AFFFFFF),
                      ),
                    ),
                    const Row(
                      children: [
                        Expanded(child: _AngkaSkeleton()),
                        Expanded(child: _AngkaSkeleton()),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AngkaSkeleton extends StatelessWidget {
  const _AngkaSkeleton();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _barisTeks(kotak: 29, bar: 20, lebar: 34, tengah: true, radius: 5),
      const SizedBox(height: 3),
      _barisTeks(kotak: 14, bar: 10, lebar: 54, tengah: true),
    ],
  );
}

/// Baris pengguna kerangka — geometri baris hasil pencarian pengguna
/// (`ListTile` radius 16): avatar 42, judul 14sp (kotak 20), subjudul
/// 11,5sp (kotak 16), chevron 20, padding tepi 16. Tinggi total 72.
class KyoraUserRowSkeleton extends StatelessWidget {
  const KyoraUserRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _kerangka(
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const KyoraSkeleton(width: 42, height: 42, radius: 50),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _barisTeks(kotak: 20, bar: 14, faktor: 0.52, radius: 5),
                _barisTeks(kotak: 16, bar: 11.5, faktor: 0.34),
              ],
            ),
          ),
          const KyoraSkeleton(width: 20, height: 20, radius: 6),
        ],
      ),
    ),
  );
}

/// Daftar baris pengguna kerangka: jarak antarbaris 8, sama dengan daftar
/// hasil pencarian pengguna asli.
class KyoraUserListSkeleton extends StatelessWidget {
  const KyoraUserListSkeleton({super.key, this.count = 5});
  final int count;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [for (var i = 0; i < count; i++) const KyoraUserRowSkeleton()],
  );
}

/// Halaman detail kerangka — geometri hero `DetailScreen`: padding
/// 16/60/16/18, poster lebar 42% aspek 0,66 radius 26, judul 22sp/28 dua
/// baris, judul Jepang 11sp, meta 13,5sp, pil genre 30; lalu tombol tonton
/// 56 radius 22 dan kartu sinopsis radius 22 padding 18/16. [gulir] membuat
/// isinya bisa digulir seperti halaman aslinya.
class KyoraDetailSkeleton extends StatelessWidget {
  const KyoraDetailSkeleton({super.key, this.gulir = true});
  final bool gulir;

  @override
  Widget build(BuildContext context) {
    final isi = _kerangka(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 60, 16, 18),
            child: Column(
              children: [
                const FractionallySizedBox(
                  widthFactor: .42,
                  child: AspectRatio(
                    aspectRatio: .66,
                    child: KyoraSkeleton(radius: 26),
                  ),
                ),
                const SizedBox(height: 16),
                _barisTeks(
                  kotak: 28,
                  bar: 22,
                  faktor: 0.72,
                  tengah: true,
                  radius: 6,
                ),
                _barisTeks(
                  kotak: 28,
                  bar: 22,
                  faktor: 0.48,
                  tengah: true,
                  radius: 6,
                ),
                const SizedBox(height: 3),
                _barisTeks(kotak: 16, bar: 11, faktor: 0.34, tengah: true),
                const SizedBox(height: 8),
                _barisTeks(kotak: 19, bar: 13.5, faktor: 0.56, tengah: true),
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 8,
                  children: [
                    KyoraSkeleton(width: 64, height: 30, radius: 50),
                    KyoraSkeleton(width: 76, height: 30, radius: 50),
                    KyoraSkeleton(width: 58, height: 30, radius: 50),
                  ],
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: KyoraSkeleton(height: 56, radius: 22),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: K.kartuTipis,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _barisTeks(kotak: 27, bar: 19, faktor: 0.28, radius: 5),
                  const SizedBox(height: 10),
                  _barisTeks(kotak: 22, bar: 14.5, faktor: 1),
                  _barisTeks(kotak: 22, bar: 14.5, faktor: 1),
                  _barisTeks(kotak: 22, bar: 14.5, faktor: 1),
                  _barisTeks(kotak: 22, bar: 14.5, faktor: 0.62),
                  const SizedBox(height: 10),
                  _barisTeks(kotak: 20, bar: 14, faktor: 0.34),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return gulir ? ListView(children: [isi]) : isi;
  }
}
