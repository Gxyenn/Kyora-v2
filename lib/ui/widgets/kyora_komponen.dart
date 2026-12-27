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
    this.emas = false,
    this.ikon,
    this.warnaIkon,
    this.onKonfirmasi,
  });

  final String judul;
  final String? isi;
  final Widget? anak;
  final String? labelBatal;
  final String? labelKonfirmasi;
  final bool bahaya;

  /// Konfirmasi premium/reward: tombol emas, teks #241A00 (DESIGN.md §7).
  final bool emas;

  /// Ikon maksud di kepala popup; permukaan tetap solid, tak ditint per tipe.
  final IconData? ikon;
  final Color? warnaIkon;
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
                  if (ikon != null) ...[
                    Icon(
                      ikon,
                      size: 20,
                      color:
                          warnaIkon ??
                          (bahaya
                              ? K.rose
                              : emas
                              ? K.gold
                              : K.accent),
                    ),
                    const SizedBox(width: 8),
                  ],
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
                        latar: bahaya
                            ? K.destructiveDeep
                            : emas
                            ? K.gold
                            : K.biruPopup,
                        warnaTeks: emas && !bahaya
                            ? const Color(0xFF241A00)
                            : Colors.white,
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
    this.warnaTeks = Colors.white,
  });
  final Color latar;
  final Color warnaTeks;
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
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: warnaTeks,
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
  bool emas = false,
  IconData? ikon,
  Color? warnaIkon,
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
      emas: emas,
      ikon: ikon,
      warnaIkon: warnaIkon,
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
  // Pegangan sudah digambar di bawah; matikan bawaan tema agar tidak dobel.
  showDragHandle: false,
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

/// Jenis tombol Kyora (DESIGN.md §7 tabel Buttons).
enum KyoraJenisTombol { utama, sekunder, emas, bahaya, teks }

/// Tombol bersama: pil radius 50%, tinggi min 48, press 0.96.
/// Utama = [K.primaryBrush], sekunder = KacaSedang, emas = [K.gold]
/// (teks #241A00), bahaya = #DC2626, teks = transparan aksen.
/// Nonaktif: isian sekunder + teks redup. [memuat] menampilkan spinner
/// 18 di atas label yang disembunyikan, jadi lebar tidak berubah.
class KyoraTombol extends StatelessWidget {
  const KyoraTombol({
    super.key,
    required this.label,
    required this.onTap,
    this.jenis = KyoraJenisTombol.utama,
    this.ikon,
    this.memuat = false,
    this.lebarPenuh = false,
  });

  final String label;
  final VoidCallback? onTap;
  final KyoraJenisTombol jenis;
  final IconData? ikon;
  final bool memuat;
  final bool lebarPenuh;

  @override
  Widget build(BuildContext context) {
    final aktif = onTap != null && !memuat;
    // Memuat tetap berwarna aktif; hanya nonaktif murni yang redup.
    final nonaktif = onTap == null && !memuat;
    final (Gradient? gradien, Color? latar, Color warna) = nonaktif
        ? (null, K.kacaSedang, K.muted)
        : switch (jenis) {
            KyoraJenisTombol.utama => (K.primaryBrush, null, Colors.white),
            KyoraJenisTombol.sekunder => (null, K.kacaSedang, K.text),
            KyoraJenisTombol.emas => (null, K.gold, const Color(0xFF241A00)),
            KyoraJenisTombol.bahaya => (null, K.destructiveDeep, Colors.white),
            KyoraJenisTombol.teks => (null, Colors.transparent, K.accent),
          };
    final isi = Row(
      mainAxisSize: lebarPenuh ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (ikon != null) ...[
          Icon(ikon, size: 18, color: warna),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: warna,
            ),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: aktif,
      label: label,
      child: KyoraClickable(
        onTap: aktif ? onTap : null,
        enabled: aktif,
        borderRadius: BorderRadius.circular(50),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          width: lebarPenuh ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: gradien,
            color: latar,
            borderRadius: BorderRadius.circular(50),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(opacity: memuat ? 0 : 1, child: isi),
              if (memuat)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: warna,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chip pilihan: diam KacaSedang, terpilih [K.pilihanBrush], pil 50%,
/// tinggi 36, press tight 0.93 (DESIGN.md §7 Inputs & Chips).
class KyoraChip extends StatelessWidget {
  const KyoraChip({
    super.key,
    required this.label,
    required this.terpilih,
    required this.onTap,
    this.ikon,
  });

  final String label;
  final bool terpilih;
  final VoidCallback? onTap;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    final warna = terpilih ? K.text : K.secondaryText;
    return Semantics(
      button: true,
      selected: terpilih,
      label: label,
      child: KyoraClickable(
        tight: true,
        onTap: onTap,
        borderRadius: BorderRadius.circular(50),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: terpilih ? K.pilihanBrush : K.kacaSedang,
            borderRadius: BorderRadius.circular(50),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ikon != null) ...[
                Icon(ikon, size: 16, color: warna),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: warna,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kolom teks bersama: layar = KacaSedang, di dalam popup/sheet =
/// [K.kolomPopup]; radius 14, tinggi 48, tanpa border, kursor aksen.
class KyoraKolom extends StatelessWidget {
  const KyoraKolom({
    super.key,
    this.controller,
    this.hint,
    this.label,
    this.diPopup = false,
    this.ikonAwal,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.autofocus = false,
  });

  final TextEditingController? controller;
  final String? hint;
  final String? label;
  final bool diPopup;
  final IconData? ikonAwal;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    obscureText: obscureText,
    autofocus: autofocus,
    cursorColor: K.accent,
    style: const TextStyle(fontSize: 14, color: K.text),
    decoration: InputDecoration(
      hintText: hint,
      labelText: label,
      labelStyle: const TextStyle(color: K.muted),
      floatingLabelStyle: TextStyle(color: K.accent),
      hintStyle: const TextStyle(color: K.muted, fontSize: 14),
      filled: true,
      fillColor: diPopup ? K.kolomPopup : K.kacaSedang,
      prefixIcon: ikonAwal == null
          ? null
          : Icon(ikonAwal, size: 19, color: K.muted),
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(K.radiusInput),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(K.radiusInput),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(K.radiusInput),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

/// Tab dalam (inner tabs): trek pil KacaTipis, terpilih KacaKuat,
/// label saja, radius 50% (DESIGN.md §7 Navigation & Headers).
class KyoraTabDalam extends StatelessWidget {
  const KyoraTabDalam({
    super.key,
    required this.label,
    required this.terpilih,
    required this.onPilih,
  });

  final List<String> label;
  final int terpilih;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: K.kacaTipis,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        children: [
          for (var i = 0; i < label.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == terpilih,
                label: label[i],
                child: KyoraClickable(
                  tight: true,
                  onTap: () => onPilih(i),
                  borderRadius: BorderRadius.circular(50),
                  child: AnimatedContainer(
                    duration: diam
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minHeight: 40),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: i == terpilih ? K.kacaKuat : Colors.transparent,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      label[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: i == terpilih ? K.text : K.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Baris aksi menu: KacaTipis radius 18, ikon awal 19 wajib (DESIGN.md
/// §5), judul 13.5 + subjudul opsional, chevron/aksi akhir opsional.
/// [bahaya] mewarnai ikon+judul rose. Terpilih = [K.pilihanBrush].
class KyoraBarisAksi extends StatelessWidget {
  const KyoraBarisAksi({
    super.key,
    required this.ikon,
    required this.judul,
    this.subjudul,
    this.onTap,
    this.akhir,
    this.bahaya = false,
    this.terpilih = false,
    this.latar,
  });

  final IconData ikon;
  final String judul;
  final String? subjudul;
  final VoidCallback? onTap;
  final Widget? akhir;
  final bool bahaya;
  final bool terpilih;

  /// Timpa isian (mis. baris info sheet = KacaSedang).
  final Color? latar;

  @override
  Widget build(BuildContext context) {
    final warnaIkon = bahaya
        ? K.rose
        : terpilih
        ? K.accent
        : K.muted;
    return Semantics(
      button: onTap != null,
      selected: terpilih,
      label: judul,
      child: KyoraClickable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.radiusBaris),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: latar ?? (terpilih ? K.pilihanBrush : K.kacaTipis),
            borderRadius: BorderRadius.circular(K.radiusBaris),
          ),
          child: Row(
            children: [
              Icon(ikon, size: 19, color: warnaIkon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: bahaya ? K.rose : K.text,
                      ),
                    ),
                    if (subjudul != null)
                      Text(
                        subjudul!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: K.muted),
                      ),
                  ],
                ),
              ),
              if (akhir != null) ...[const SizedBox(width: 8), akhir!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner ringkas status: solid #141319 radius 16, lencana ikon 30,
/// pesan singkat, X 36 untuk menutup (DESIGN.md §7 Banners).
class KyoraBannerRingkas extends StatelessWidget {
  const KyoraBannerRingkas({
    super.key,
    required this.ikon,
    required this.judul,
    this.pesan,
    this.onTap,
    this.onTutup,
    this.aksi,
  });

  final IconData ikon;
  final String judul;
  final String? pesan;
  final VoidCallback? onTap;
  final VoidCallback? onTutup;

  /// Pil aksi opsional di kanan sebelum X (mis. "Unduhan").
  final Widget? aksi;

  @override
  Widget build(BuildContext context) => KyoraClickable(
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
      decoration: BoxDecoration(
        color: K.sheetSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(ikon, color: Colors.white, size: 15),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (pesan != null)
                  Text(
                    pesan!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 10.5),
                  ),
              ],
            ),
          ),
          if (aksi != null) ...[const SizedBox(width: 6), aksi!],
          if (onTutup != null) KyoraTombolTutup(onTap: onTutup!),
        ],
      ),
    ),
  );
}

/// Banner promo/fitur: satu-satunya permukaan kaca bertint aksen —
/// radius 22, gradien horizontal aksen 18%→4%, tanpa border, padding 14,
/// tinggi 88–112, karya seni di kanan tidak di belakang teks.
class KyoraBannerPromo extends StatelessWidget {
  const KyoraBannerPromo({
    super.key,
    required this.judul,
    this.pesan,
    this.onTap,
    this.karya,
    this.warna,
  });

  final String judul;
  final String? pesan;
  final VoidCallback? onTap;
  final Widget? karya;

  /// Warna dasar gradien; bawaan aksen aktif.
  final Color? warna;

  @override
  Widget build(BuildContext context) {
    final dasar = warna ?? K.accent;
    return KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusKartu),
      child: Container(
        constraints: const BoxConstraints(minHeight: 88, maxHeight: 112),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              dasar.withValues(alpha: 0.18),
              dasar.withValues(alpha: 0.04),
            ],
          ),
          borderRadius: BorderRadius.circular(K.radiusKartu),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (pesan != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      pesan!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            if (karya != null) ...[const SizedBox(width: 12), karya!],
          ],
        ),
      ),
    );
  }
}

/// Satu slot dok aksi.
class KyoraSlotDok {
  const KyoraSlotDok({
    required this.ikon,
    required this.label,
    required this.onTap,
    this.aktif = false,
  });
  final IconData ikon;
  final String label;
  final VoidCallback onTap;
  final bool aktif;
}

/// Dok aksi melayang (DESIGN.md §7 Action dock): pil solid #141319
/// radius 50% tanpa border, maks 5 slot ikon, slot aktif melebar dengan
/// label + brush utama. Sembunyi/tampil geser+fade 200ms lewat
/// [terlihat]; padding isi tetap tanggung jawab layar pemanggil.
/// Jangan dipakai di layar bertab-dalam, jangan ditumpuk dengan navbar.
class KyoraDokAksi extends StatelessWidget {
  const KyoraDokAksi({super.key, required this.slot, this.terlihat = true})
    : assert(slot.length <= 5, 'Dok aksi maks 5 slot');

  final List<KyoraSlotDok> slot;
  final bool terlihat;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    final durasi = diam ? Duration.zero : const Duration(milliseconds: 200);
    return IgnorePointer(
      ignoring: !terlihat,
      child: AnimatedSlide(
        offset: terlihat ? Offset.zero : const Offset(0, 1.6),
        duration: durasi,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: terlihat ? 1 : 0,
          duration: durasi,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: K.sheetSurface,
              borderRadius: BorderRadius.circular(50),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final s in slot)
                      Semantics(
                        button: true,
                        selected: s.aktif,
                        label: s.label,
                        child: KyoraClickable(
                          tight: true,
                          onTap: s.onTap,
                          borderRadius: BorderRadius.circular(50),
                          child: AnimatedContainer(
                            duration: durasi,
                            curve: Curves.easeOutCubic,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: s.aktif ? 16 : 12,
                            ),
                            decoration: BoxDecoration(
                              gradient: s.aktif ? K.primaryBrush : null,
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  s.ikon,
                                  size: 21,
                                  color: s.aktif ? Colors.white : K.muted,
                                ),
                                if (s.aktif) ...[
                                  const SizedBox(width: 7),
                                  Text(
                                    s.label,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Blok skeleton shimmer (`KyoraSkeleton`): dasar KacaSedang,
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
    this.dasar = K.kacaSedang,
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

/// Banner podium kerangka — geometri `BannerTiga` gaya tenang: kartu datar
/// radius [K.radiusKartu], padding 16/16/16/12, kepala 17, jarak 16, kolom
/// 2·1·3 flex 92/112/92 jarak 8, avatar 48/60 dalam ring +8, nama/nilai/
/// keterangan tiga baris, balok 42/56/32 radius atas 12.
class KyoraPodiumSkeleton extends StatelessWidget {
  const KyoraPodiumSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _kerangka(
    Container(
      padding: const EdgeInsets.fromLTRB(
        K.space16,
        K.space16,
        K.space16,
        K.space12,
      ),
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(K.radiusKartu),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 19,
            child: Row(
              children: [
                _barisTeks(kotak: 19, bar: 12, lebar: 44),
                const SizedBox(width: 8),
                const KyoraSkeleton(width: 64, height: 19, radius: 50),
              ],
            ),
          ),
          const SizedBox(height: K.space16),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: K.space8,
            children: [
              Expanded(flex: 92, child: _KolomPodiumSkeleton(posisi: 2)),
              Expanded(flex: 112, child: _KolomPodiumSkeleton(posisi: 1)),
              Expanded(flex: 92, child: _KolomPodiumSkeleton(posisi: 3)),
            ],
          ),
        ],
      ),
    ),
  );
}

class _KolomPodiumSkeleton extends StatelessWidget {
  const _KolomPodiumSkeleton({required this.posisi});
  final int posisi;

  @override
  Widget build(BuildContext context) {
    final juara = posisi == 1;
    final avatar = juara ? 60.0 : 48.0;
    final balok = switch (posisi) {
      1 => 56.0,
      2 => 42.0,
      _ => 32.0,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          width: avatar + 8,
          height: avatar + 8,
          child: Center(
            child: KyoraSkeleton(width: avatar, height: avatar, radius: 50),
          ),
        ),
        const SizedBox(height: K.space8),
        _barisTeks(
          kotak: juara ? 19 : 18,
          bar: juara ? 13.5 : 12.5,
          faktor: 0.7,
          tengah: true,
        ),
        const SizedBox(height: 2),
        _barisTeks(
          kotak: juara ? 14.4 : 13.2,
          bar: juara ? 12.5 : 11.5,
          faktor: 0.45,
          tengah: true,
        ),
        _barisTeks(kotak: 13.65, bar: 10.5, faktor: 0.55, tengah: true),
        const SizedBox(height: K.space8),
        KyoraSkeleton(
          height: balok,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        ),
      ],
    );
  }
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
                color: K.kacaTipis,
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
                      child: Container(height: 1, color: K.kacaTipis),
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
