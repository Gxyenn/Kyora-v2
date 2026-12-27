import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../kyora_icons.dart';
import '../theme.dart';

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
          color: K.secondary,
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
  });

  final String judul;
  final String? isi;
  final Widget? anak;
  final String? labelBatal;
  final String? labelKonfirmasi;
  final bool bahaya;
  final VoidCallback? onKonfirmasi;

  @override
  Widget build(BuildContext context) {
    final keputusan = labelKonfirmasi != null;
    return Dialog(
      backgroundColor: K.sheetSurface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(K.radiusPopup),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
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
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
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
                    fontSize: 12,
                    height: 18 / 12,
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
                      child: _TombolPopup(
                        latar: bahaya ? K.destructiveDeep : K.biruPopup,
                        label: labelKonfirmasi!,
                        onTap:
                            onKonfirmasi ??
                            () => Navigator.of(context).maybePop(true),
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
  final VoidCallback onTap;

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
        color: latar,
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
            borderRadius: BorderRadius.circular(12),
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
                  fontSize: 15,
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
  isDismissible: bisaDitutup,
  enableDrag: bisaDitutup,
  barrierColor: Colors.black.withValues(alpha: 0.6),
  backgroundColor: K.sheetSurface,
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const KyoraDragHandle(),
            Flexible(child: isi),
          ],
        ),
      ),
    );
  },
);

/// Blok skeleton shimmer (`KyoraSkeleton`): dasar putih 10% (0x1AFFFFFF),
/// radius bawaan 10, sapuan kilau aksen 10% + tepi putih 3% periode 1,5 dtk,
/// fase diselaraskan jam dinding supaya semua balok serempak.
class KyoraSkeleton extends StatefulWidget {
  const KyoraSkeleton({
    super.key,
    this.width,
    this.height,
    this.radius = 10,
    this.dasar = const Color(0x1AFFFFFF),
  });

  final double? width;
  final double? height;
  final double radius;
  final Color dasar;

  @override
  State<KyoraSkeleton> createState() => _KyoraSkeletonState();
}

class _KyoraSkeletonState extends State<KyoraSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    value: (DateTime.now().millisecondsSinceEpoch % 1500) / 1500,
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
          painter: _PelukisSkeleton(_fase.value, widget.radius, widget.dasar),
          size: Size.infinite,
        ),
      ),
    ),
  );
}

class _PelukisSkeleton extends CustomPainter {
  _PelukisSkeleton(this.fase, this.radius, this.dasar);
  final double fase;
  final double radius;
  final Color dasar;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = dasar);
    canvas.save();
    canvas.clipRRect(rrect);
    // Sapuan Kotlin: x = (-1 + 3*fase) * lebar, pita selebar 0.8*lebar diagonal.
    final x = (-1 + 3 * fase) * size.width;
    final kilau = const Color(0xFF7052E8).withValues(alpha: 0.10);
    final tepi = Colors.white.withValues(alpha: 0.03);
    final rect = Rect.fromLTWH(
      x - size.width * 0.4,
      0,
      math.max(size.width * 0.8, 1),
      size.height,
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.transparent, kilau, tepi, kilau, Colors.transparent],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisSkeleton old) =>
      old.fase != fase || old.radius != radius || old.dasar != dasar;
}

/// Satu baris skeleton daftar (`AnimeListRowSkeleton`): kartu radius 22
/// kartuTipis, poster 116x176, chip 48/62x18, judul 70% h20, dst.
class KyoraListRowSkeleton extends StatelessWidget {
  const KyoraListRowSkeleton({super.key, this.tepi = 13});
  final double tepi;

  @override
  Widget build(BuildContext context) => Padding(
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    const Row(
                      spacing: 6,
                      children: [
                        KyoraSkeleton(width: 48, height: 18, radius: 9),
                        KyoraSkeleton(width: 62, height: 18, radius: 9),
                      ],
                    ),
                    const FractionallySizedBox(
                      widthFactor: 0.7,
                      child: KyoraSkeleton(height: 20, radius: 5),
                    ),
                    const KyoraSkeleton(width: 56, height: 18, radius: 9),
                    const FractionallySizedBox(
                      widthFactor: 0.5,
                      child: KyoraSkeleton(height: 14, radius: 5),
                    ),
                    const KyoraSkeleton(height: 14, radius: 5),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Daftar skeleton baris (`AnimeListSkeleton` Kotlin): jarak antarbaris 10.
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

/// Grid skeleton 3 kolom (`AnimeGridSkeleton`): poster 2:3 radius 14,
/// judul dua baris + sub, jarak kolom 13 antarbaris 16.
class KyoraGridSkeleton extends StatelessWidget {
  const KyoraGridSkeleton({super.key, this.count = 6, this.columns = 3});
  final int count;
  final int columns;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var awal = 0; awal < count; awal += columns)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 13,
            children: [
              for (var i = 0; i < columns; i++)
                Expanded(
                  child: awal + i < count
                      ? const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AspectRatio(
                              aspectRatio: 2 / 3,
                              child: KyoraSkeleton(radius: 14),
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FractionallySizedBox(
                                    widthFactor: 0.92,
                                    child: KyoraSkeleton(height: 12, radius: 4),
                                  ),
                                  SizedBox(height: 6),
                                  FractionallySizedBox(
                                    widthFactor: 0.58,
                                    child: KyoraSkeleton(height: 12, radius: 4),
                                  ),
                                  SizedBox(height: 8),
                                  FractionallySizedBox(
                                    widthFactor: 0.38,
                                    child: KyoraSkeleton(height: 10, radius: 4),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
    ],
  );
}
