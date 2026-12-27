import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'podium_papan.dart';

/// Komponen bersama Kyora (overhaul): kartu besar radius 28-32 permukaan
/// solid, tombol/chip/baris pill, judul besar w800, label kapital
/// letter-spaced, press-scale halus 200-300 ms, hormat reduced motion.
/// Area lain: pakai API di sini, jangan bikin dialog/sheet/skeleton sendiri.

/// Pegangan kecil di puncak popup & sheet: 48x5 pill putih 28%.
class KyoraDragHandle extends StatelessWidget {
  const KyoraDragHandle({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 12),
    child: Container(
      width: 48,
      height: 5,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(K.radiusPil),
      ),
    ),
  );
}

/// Tombol X bulat popup/sheet: 40, isian solid [K.secondary], ikon 20.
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
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: K.secondary,
          shape: BoxShape.circle,
        ),
        child: const Icon(KyoraIcons.close, size: 20, color: K.text),
      ),
    ),
  );
}

/// Press-scale halus: mengecil 0.97 (tight 0.94 untuk chip/ikon) lalu
/// memantul lembut dengan pegas. Ripple tetap jalan; reduced motion =
/// skala langsung tanpa animasi.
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

  double get _target => widget.scaleTo ?? (widget.tight ? 0.94 : 0.97);

  void _ke(double tujuan) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _skala.value = tujuan;
      return;
    }
    _skala.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 350, damping: 22),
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

/// Dialog keputusan Kyora: permukaan sheet solid, radius 32, margin 20,
/// maks lebar 420, judul 20 w800, isi 14,5, tombol pill tinggi 54 —
/// batal [K.secondary], konfirmasi ungu elektrik (merah bila [bahaya]).
/// Tanpa label konfirmasi = popup info, tutup lewat X kanan atas.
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
      backgroundColor: K.sheetSurface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(K.radiusPopup),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 26 / 20,
                        letterSpacing: -0.3,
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
                const SizedBox(height: 10),
                Text(
                  isi!,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 21 / 14.5,
                    color: K.secondaryText,
                  ),
                ),
              ],
              if (anak != null) ...[const SizedBox(height: 16), anak!],
              if (keputusan) ...[
                const SizedBox(height: 24),
                Row(
                  spacing: 12,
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
      constraints: const BoxConstraints(minHeight: K.tinggiTombol),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(K.radiusPil),
        boxShadow: latar == K.secondary ? null : K.bayanganAksen,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    ),
  );
}

/// Tampilkan [KyoraAlertDialog]; scrim ungu-navy pekat.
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
  barrierColor: const Color(0xA60B0620),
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

/// Judul standar sheet: lencana ikon bulat 44 gradien aksen + ikon putih
/// 22, judul 19 w800, subjudul 13 redup, X opsional.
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
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: K.primaryBrush,
            shape: BoxShape.circle,
            boxShadow: K.bayanganAksen,
          ),
          child: Icon(ikon, size: 22, color: Colors.white),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 24 / 19,
                  letterSpacing: -0.3,
                  color: K.text,
                ),
              ),
              if (subjudul != null) ...[
                const SizedBox(height: 2),
                Text(
                  subjudul!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    color: K.muted,
                  ),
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

/// Bottom sheet Kyora: permukaan solid, sudut atas 32, scrim ungu-navy,
/// drag handle, padding 22/2/22/32, ikut naik saat keyboard.
/// [tinggiMaks] (0–1) membatasi tinggi + isi bisa digulir.
Future<T?> showKyoraSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double tinggiMaks = 0,
  bool bisaDitutup = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  // Pegangan sudah digambar di bawah; matikan bawaan tema agar tidak dobel.
  showDragHandle: false,
  isDismissible: bisaDitutup,
  enableDrag: bisaDitutup,
  barrierColor: const Color(0xA60B0620),
  backgroundColor: K.sheetSurface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(K.radiusSheet)),
  ),
  builder: (ctx) {
    final maks = tinggiMaks > 0
        ? MediaQuery.sizeOf(ctx).height * tinggiMaks
        : double.infinity;
    Widget isi = Padding(
      padding: const EdgeInsets.fromLTRB(22, 2, 22, 32),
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

/// Label kapital letter-spaced abu-ungu (mis. "STATISTIK", "LEVEL").
class KyoraLabelKapital extends StatelessWidget {
  const KyoraLabelKapital(this.teks, {super.key, this.warna});
  final String teks;
  final Color? warna;

  @override
  Widget build(BuildContext context) => Text(
    teks.toUpperCase(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: K.gayaLabelKapital.copyWith(color: warna),
  );
}

/// Kartu besar overhaul: radius 28, permukaan solid sedikit lebih terang
/// dari latar, bayangan lembut, tanpa border keras. [onTap] memberi
/// press-scale halus.
class KyoraKartu extends StatelessWidget {
  const KyoraKartu({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.warna = K.kartuTipis,
    this.radius = K.radiusKartu,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color warna;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isi = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: warna,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: K.bayanganKartu,
      ),
      child: child,
    );
    if (onTap == null) return isi;
    return KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: isi,
    );
  }
}

/// Gaya [KyoraTombol]: utama ungu elektrik, sekunder solid terangkat,
/// oranye untuk hadiah/gift, bahaya merah, hantu transparan.
enum KyoraGayaTombol { utama, sekunder, oranye, bahaya, hantu }

/// Tombol pill besar satu bahasa: tinggi 54, teks 15 w800, ikon filled
/// opsional, press-scale, keadaan memuat & nonaktif.
class KyoraTombol extends StatelessWidget {
  const KyoraTombol({
    super.key,
    required this.label,
    required this.onTap,
    this.ikon,
    this.gaya = KyoraGayaTombol.utama,
    this.memuat = false,
    this.lebarPenuh = false,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData? ikon;
  final KyoraGayaTombol gaya;
  final bool memuat;
  final bool lebarPenuh;

  @override
  Widget build(BuildContext context) {
    final aktif = onTap != null && !memuat;
    final (Color latar, Color teks) = switch (gaya) {
      KyoraGayaTombol.utama => (K.action, Colors.white),
      KyoraGayaTombol.sekunder => (K.secondary, K.text),
      KyoraGayaTombol.oranye => (K.oranye, const Color(0xFF2A1400)),
      KyoraGayaTombol.bahaya => (K.destructiveDeep, Colors.white),
      KyoraGayaTombol.hantu => (Colors.transparent, K.accent),
    };
    final tombol = KyoraClickable(
      tight: true,
      enabled: aktif,
      onTap: aktif ? onTap : null,
      borderRadius: BorderRadius.circular(K.radiusPil),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : K.motionCepat,
        curve: K.kurva,
        constraints: const BoxConstraints(minHeight: K.tinggiTombol),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: latar,
          borderRadius: BorderRadius.circular(K.radiusPil),
          boxShadow: aktif && gaya == KyoraGayaTombol.utama
              ? K.bayanganAksen
              : null,
        ),
        child: Row(
          mainAxisSize: lebarPenuh ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (memuat) ...[
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: teks),
              ),
              const SizedBox(width: 10),
            ] else if (ikon != null) ...[
              Icon(ikon, size: 22, color: teks),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: teks,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: aktif,
      label: label,
      excludeSemantics: true,
      child: Opacity(opacity: aktif ? 1 : 0.45, child: tombol),
    );
  }
}

/// Chip pill: idle permukaan solid terangkat, terpilih ungu elektrik
/// penuh. Transisi warna 200 ms + press-scale.
class KyoraChip extends StatelessWidget {
  const KyoraChip({
    super.key,
    required this.label,
    this.terpilih = false,
    this.ikon,
    this.onTap,
  });
  final String label;
  final bool terpilih;
  final IconData? ikon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isi = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : K.motionCepat,
      curve: K.kurva,
      constraints: const BoxConstraints(minHeight: K.tinggiChip),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: terpilih ? K.action : K.secondary,
        borderRadius: BorderRadius.circular(K.radiusPil),
        boxShadow: terpilih ? K.bayanganAksen : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: 18, color: terpilih ? Colors.white : K.muted),
            const SizedBox(width: 7),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: terpilih ? Colors.white : K.secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return isi;
    return Semantics(
      button: true,
      selected: terpilih,
      label: label,
      excludeSemantics: true,
      child: KyoraClickable(
        tight: true,
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.radiusPil),
        child: isi,
      ),
    );
  }
}

/// Baris daftar besar: kartu radius 32, lencana ikon bulat 48, judul
/// 15,5 w700, subjudul 13 redup, ekor opsional (chevron bila [onTap]).
class KyoraBarisDaftar extends StatelessWidget {
  const KyoraBarisDaftar({
    super.key,
    required this.judul,
    this.subjudul,
    this.ikon,
    this.warnaIkon,
    this.ekor,
    this.onTap,
  });
  final String judul;
  final String? subjudul;
  final IconData? ikon;
  final Color? warnaIkon;
  final Widget? ekor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isi = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(K.radiusBaris),
      ),
      child: Row(
        children: [
          if (ikon != null) ...[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: (warnaIkon ?? K.accent).withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(ikon, size: 24, color: warnaIkon ?? K.accent),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    height: 21 / 15.5,
                    color: K.text,
                  ),
                ),
                if (subjudul != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subjudul!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: K.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (ekor != null) ...[const SizedBox(width: 10), ekor!],
          if (ekor == null && onTap != null) ...[
            const SizedBox(width: 10),
            const Icon(KyoraIcons.chevronRight, size: 22, color: K.muted),
          ],
        ],
      ),
    );
    if (onTap == null) return isi;
    return KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusBaris),
      child: isi,
    );
  }
}

/// Judul seksi overhaul: label kapital opsional di atas judul 21 w800,
/// aksi pill kecil di kanan. Padding tepi mengikuti padding layar.
class KyoraJudulSeksi extends StatelessWidget {
  const KyoraJudulSeksi({
    super.key,
    required this.judul,
    this.labelKapital,
    this.subjudul,
    this.aksiLabel,
    this.onAksi,
  });
  final String judul;
  final String? labelKapital;
  final String? subjudul;
  final String? aksiLabel;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 32, pad, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (labelKapital != null) ...[
                  KyoraLabelKapital(labelKapital!),
                  const SizedBox(height: 6),
                ],
                Text(
                  judul,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: K.gayaJudulSeksi,
                ),
                if (subjudul != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subjudul!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: K.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onAksi != null) ...[
            const SizedBox(width: 12),
            KyoraChip(label: aksiLabel ?? 'Lihat semua', onTap: onAksi),
          ],
        ],
      ),
    );
  }
}

/// Angka statistik: nilai 22 w800 di atas label kapital kecil.
class KyoraAngkaStat extends StatelessWidget {
  const KyoraAngkaStat({
    super.key,
    required this.nilai,
    required this.label,
    this.warnaNilai,
    this.tengah = true,
  });
  final String nilai;
  final String label;
  final Color? warnaNilai;
  final bool tengah;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: tengah
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      Text(
        nilai,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: tengah ? TextAlign.center : TextAlign.start,
        style: K.gayaAngkaStat.copyWith(color: warnaNilai),
      ),
      const SizedBox(height: 4),
      KyoraLabelKapital(label),
    ],
  );
}

/// Blok skeleton shimmer: dasar permukaan terangkat solid, radius bawaan
/// 16. Sapuan kilau putih tipis (puncak alpha 8%)
/// satu arah kiri→kanan, periode 1,6 dtk, fase diselaraskan jam dinding
/// supaya semua balok di layar bergerak serempak sebagai satu permukaan.
/// Gerakan dimatikan (balok diam) bila reduced-motion aktif.
class KyoraSkeleton extends StatefulWidget {
  const KyoraSkeleton({
    super.key,
    this.width,
    this.height,
    this.radius = 16,
    this.borderRadius,
    this.dasar = K.secondary,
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
            Colors.white.withValues(alpha: 0.08),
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
/// 20, padding teks 4/10, judul dua baris (kotak 36), subjudul 11sp
/// (kotak 15) berjarak 2. Lebar 130 → tinggi total 268, sama dengan aslinya.
class KyoraAnimeCardSkeleton extends StatelessWidget {
  const KyoraAnimeCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _kerangka(
    const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(aspectRatio: 2 / 3, child: KyoraSkeleton(radius: 20)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Judul 13,5sp dua baris: dua kotak 18, balok 13.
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
      _barisTeks(kotak: 18, bar: 13, faktor: 0.92),
      _barisTeks(kotak: 18, bar: 13, faktor: 0.58),
    ],
  );
}

class _SubjudulKartu extends StatelessWidget {
  const _SubjudulKartu();

  @override
  Widget build(BuildContext context) =>
      _barisTeks(kotak: 16, bar: 11, faktor: 0.38);
}

/// Grid skeleton kartu anime (`AnimeGridSkeleton`): [columns] kolom, jarak
/// kolom 14, jarak antarbaris 18 (tanpa jarak ekstra setelah baris terakhir).
class KyoraGridSkeleton extends StatelessWidget {
  const KyoraGridSkeleton({super.key, this.count = 6, this.columns = 3});
  final int count;
  final int columns;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 18,
    children: [
      for (var awal = 0; awal < count; awal += columns)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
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

/// Rel kartu anime kerangka — geometri `AnimeRail`: tinggi 269, kartu lebar
/// 130, jarak 14, padding tepi selebar padding layar. Tidak bisa digulir.
class KyoraRailSkeleton extends StatelessWidget {
  const KyoraRailSkeleton({super.key, this.count = 4, this.tepi});
  final int count;

  /// Padding tepi; bawaan padding layar dari [KyoraDimensScope].
  final double? tepi;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 269,
    child: ListView.separated(
      padding: EdgeInsets.symmetric(
        horizontal: tepi ?? KyoraDimensScope.of(context).paddingLayar,
      ),
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (_, _) => const SizedBox(
        width: 130,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: 269,
            child: KyoraAnimeCardSkeleton(),
          ),
        ),
      ),
    ),
  );
}

/// Satu baris skeleton daftar — geometri persis `AnimeListRow`: kartu radius
/// 28 permukaan solid, poster 116, isi padding 14/10/14/12:
/// chip info 22, judul 17sp dua baris (44), chip genre 22, studio/skor,
/// sinopsis tiga baris, jarak antarbaris 7. Tinggi total 207 (baris
/// penuh; isi lebih sedikit membuat kartu asli lebih pendek).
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
            const KyoraSkeleton(width: 116, height: 207, radius: 0),
            Expanded(
              child: SizedBox(
                height: 207,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 7,
                    children: [
                      const Row(
                        spacing: 5,
                        children: [
                          KyoraSkeleton(width: 52, height: 22, radius: 50),
                          KyoraSkeleton(width: 66, height: 22, radius: 50),
                          Spacer(),
                          KyoraSkeleton(width: 60, height: 22, radius: 50),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _barisTeks(
                            kotak: 22,
                            bar: 17,
                            faktor: 0.92,
                            radius: 5,
                          ),
                          _barisTeks(
                            kotak: 22,
                            bar: 17,
                            faktor: 0.64,
                            radius: 5,
                          ),
                        ],
                      ),
                      const Row(
                        spacing: 6,
                        children: [
                          KyoraSkeleton(width: 60, height: 22, radius: 50),
                          KyoraSkeleton(width: 68, height: 22, radius: 50),
                        ],
                      ),
                      _barisTeks(kotak: 18, bar: 12.5, faktor: 0.42),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _barisTeks(kotak: 17, bar: 12.5, faktor: 1),
                          _barisTeks(kotak: 17, bar: 12.5, faktor: 1),
                          _barisTeks(kotak: 17, bar: 12.5, faktor: 0.64),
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

/// Daftar skeleton baris (`AnimeListSkeleton` Kotlin): jarak antarbaris 12, sama dengan kartu aslinya.
class KyoraListSkeleton extends StatelessWidget {
  const KyoraListSkeleton({super.key, this.count = 8, this.tepi = 13});
  final int count;
  final double tepi;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 12,
    children: [
      for (var i = 0; i < count; i++) KyoraListRowSkeleton(tepi: tepi),
    ],
  );
}

/// Hero beranda kerangka — geometri `_PopularHeroCarousel`: kartu tinggi
/// 212 radius 28 + titik indikator (jarak 10, titik 7, aktif lebar 20).
/// Tinggi total 229 bila [titik] > 1.
class KyoraHeroSkeleton extends StatelessWidget {
  const KyoraHeroSkeleton({super.key, this.titik = 5});
  final int titik;

  @override
  Widget build(BuildContext context) => _kerangka(
    Column(
      children: [
        const KyoraSkeleton(height: 212, radius: 28),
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

/// Judul seksi kerangka — geometri `SectionTitle`: padding atas 32 bawah
/// 16, tepi padding layar, judul 21sp (kotak 27); chip aksi kanan
/// setinggi 40 membuat total 88 bila [aksi], 75 tanpa aksi.
class KyoraSectionTitleSkeleton extends StatelessWidget {
  const KyoraSectionTitleSkeleton({super.key, this.aksi = true});
  final bool aksi;

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return _kerangka(
      Padding(
        padding: EdgeInsets.fromLTRB(pad, 32, pad, 16),
        child: SizedBox(
          height: aksi ? 40 : 27,
          child: Row(
            children: [
              Expanded(child: _barisTeks(kotak: 27, bar: 21, faktor: 0.42)),
              if (aksi) ...[
                const SizedBox(width: 12),
                const KyoraSkeleton(width: 96, height: 40, radius: 50),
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

/// Pil genre kerangka — geometri `_GenrePill` beranda: tinggi 40 radius pill,
/// membungkus jarak 10. Lebar bervariasi meniru label genre asli.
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
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < count; i++)
          KyoraSkeleton(
            width: _lebar[i % _lebar.length],
            height: 40,
            radius: 50,
          ),
      ],
    ),
  );
}

/// Kartu peringkat kerangka — geometri `_KartuPeringkat` leaderboard:
/// padding 16/14, radius 28, lencana 38, avatar 52, nama 17sp (kotak 24),
/// baris #id/tag 22, nilai 18sp + satuan 12,5sp di kanan. Tinggi 80, atau
/// 96 bila [info] (baris keterangan ketiga, papan Giveaway).
class KyoraRankCardSkeleton extends StatelessWidget {
  const KyoraRankCardSkeleton({super.key, this.info = false});
  final bool info;

  @override
  Widget build(BuildContext context) => _kerangka(
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          const KyoraSkeleton(width: 38, height: 38, radius: 50),
          const SizedBox(width: 8),
          const KyoraSkeleton(width: 52, height: 52, radius: 50),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                _barisTeks(kotak: 24, bar: 17, faktor: 0.55, radius: 5),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Row(
                    spacing: 5,
                    children: [
                      _barisTeks(kotak: 22, bar: 11.5, lebar: 44),
                      const KyoraSkeleton(width: 52, height: 22, radius: 50),
                    ],
                  ),
                ),
                if (info) _barisTeks(kotak: 17, bar: 11.5, faktor: 0.62),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _barisTeks(kotak: 25, bar: 18, lebar: 46, kanan: true),
              _barisTeks(kotak: 18, bar: 12.5, lebar: 58, kanan: true),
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
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(32),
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
        borderRadius: BorderRadius.circular(32),
      ),
      padding: const EdgeInsets.only(bottom: 20),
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
                color: K.secondary,
                borderRadius: BorderRadius.circular(28),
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
                      child: Container(height: 1, color: K.hairline),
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

/// Baris pengguna kerangka — geometri baris percakapan Pesan
/// radius 28: avatar 56, nama 16sp, pratinjau 13,5sp,
/// badge pill di kanan, padding 16. Tinggi 88.
class KyoraUserRowSkeleton extends StatelessWidget {
  const KyoraUserRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _kerangka(
    Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          const KyoraSkeleton(width: 56, height: 56, radius: 50),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _barisTeks(kotak: 21, bar: 16, faktor: 0.52, radius: 5),
                const SizedBox(height: 3),
                _barisTeks(kotak: 18, bar: 13.5, faktor: 0.62),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const KyoraSkeleton(width: 36, height: 24, radius: 50),
        ],
      ),
    ),
  );
}

/// Daftar baris pengguna kerangka: jarak antarbaris 10, sama dengan
/// daftar percakapan asli.
class KyoraUserListSkeleton extends StatelessWidget {
  const KyoraUserListSkeleton({super.key, this.count = 5});
  final int count;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 10,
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
                    child: KyoraSkeleton(radius: 28),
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
            child: KyoraSkeleton(height: 56, radius: 50),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: K.kartuTipis,
                borderRadius: BorderRadius.circular(28),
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
