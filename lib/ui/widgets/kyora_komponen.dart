import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'kyora_surface.dart';

export 'kyora_surface.dart';

/// Komponen bersama Kyora — fondasi redesign ui-konsisten (Glass).
/// Area lain: pakai API di sini, jangan bikin permukaan/dialog/sheet/
/// tombol/chip/baris daftar sendiri. Permukaan lewat [KyoraSurface].

/// Pegangan sheet: 44x4, radius pil.
class KyoraDragHandle extends StatelessWidget {
  const KyoraDragHandle({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Container(
      width: 44,
      height: 4,
      decoration: BoxDecoration(
        color: K.textMuted.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(K.radiusPil),
      ),
    ),
  );
}

/// Tombol X bulat popup/sheet: 36–40, isian surface2, ikon 18.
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
        decoration: BoxDecoration(color: K.surface2, shape: BoxShape.circle),
        child: Icon(KyoraIcons.close, size: 18, color: K.textPrimary),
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

  double get _target =>
      widget.scaleTo ?? (widget.tight ? K.skalaTekanKetat : K.skalaTekan);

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

/// Popup Kyora (skill §7.3): permukaan modal (blur 32, fallback Basic),
/// radius 28, maks lebar 420, margin 24. Tanpa [labelKonfirmasi] =
/// popup info, tutup lewat X kanan atas (tanpa tombol "Tutup" bawah).
/// Keputusan = dua tombol: sekunder lalu utama/bahaya/premium. Maksud
/// ditunjukkan ikon + warna tombol, permukaan tidak ditint per tipe.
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

  /// Konfirmasi premium/reward: tombol premium, teks onPremium.
  final bool emas;
  final IconData? ikon;
  final Color? warnaIkon;
  final VoidCallback? onKonfirmasi;

  @override
  Widget build(BuildContext context) {
    final keputusan = labelKonfirmasi != null;
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: KyoraSurface(
          level: KyoraSurfaceLevel.modal,
          borderRadius: BorderRadius.circular(K.radiusPopup),
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (ikon != null) ...[
                    Icon(
                      ikon,
                      size: 20,
                      color:
                          warnaIkon ??
                          (bahaya
                              ? K.dangerText
                              : emas
                              ? K.premiumText
                              : K.accentText),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      judul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KyoraTeks.judulPopup,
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
                  style: TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    color: K.textMuted,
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
                        child: KyoraTombol(
                          label: labelBatal!,
                          jenis: KyoraJenisTombol.sekunder,
                          lebarPenuh: true,
                          onTap: () => Navigator.of(context).maybePop(false),
                        ),
                      ),
                    Expanded(
                      child: KyoraTombol(
                        label: labelKonfirmasi!,
                        jenis: bahaya
                            ? KyoraJenisTombol.bahaya
                            : emas
                            ? KyoraJenisTombol.emas
                            : KyoraJenisTombol.utama,
                        ikon: bahaya ? KyoraIcons.info : null,
                        lebarPenuh: true,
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

/// Tampilkan [KyoraAlertDialog]; scrim modal hitam 50% (35% terang).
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
  barrierColor: K.modalScrim,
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

/// Judul standar sheet: lencana ikon 34 radius 12 isian aksen + ikon
/// onAccent 17, judul popup, subjudul muted, X opsional.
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
            color: K.accent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(ikon, size: 17, color: K.onAccent),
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
                style: KyoraTeks.judulPopup,
              ),
              if (subjudul != null) ...[
                const SizedBox(height: 1),
                Text(
                  subjudul!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: K.textMuted),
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

/// Bottom sheet Kyora (skill §7.4): permukaan modal, sudut atas 30,
/// drag handle, scrim modal, ikut naik saat keyboard. [tinggiMaks]
/// (0–1, lazim 0.5–0.75 untuk daftar panjang) membatasi + bisa digulir.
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
  barrierColor: K.modalScrim,
  backgroundColor: Colors.transparent,
  elevation: 0,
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
        child: KyoraSurface(
          level: KyoraSurfaceLevel.modal,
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

/// Jenis tombol Kyora (skill §7.1).
enum KyoraJenisTombol { utama, sekunder, emas, bahaya, teks }

/// Tombol bersama: pil, tinggi min 48, press 0.96. Utama = accent/
/// onAccent solid, sekunder = surface2/textPrimary, emas = premium/
/// onPremium, bahaya = danger/onDanger, teks = transparan accentText.
/// Nonaktif: surface2 + muted. [memuat]: spinner di atas label yang
/// disembunyikan, lebar tetap. Satu tombol utama per area visual.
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
    final nonaktif = onTap == null && !memuat;
    final (Color latar, Color warna) = nonaktif
        ? (K.surface2, K.textMuted)
        : switch (jenis) {
            KyoraJenisTombol.utama => (K.accent, K.onAccent),
            KyoraJenisTombol.sekunder => (K.surface2, K.textPrimary),
            KyoraJenisTombol.emas => (K.premium, K.onPremium),
            KyoraJenisTombol.bahaya => (K.danger, K.onDanger),
            KyoraJenisTombol.teks => (Colors.transparent, K.accentText),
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
            style: KyoraTeks.tombol.copyWith(color: warna),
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
        borderRadius: BorderRadius.circular(K.radiusPil),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          width: lebarPenuh ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: latar,
            borderRadius: BorderRadius.circular(K.radiusPil),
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

/// Tombol ikon saja (skill §7.1): isian surface2 atau transparan
/// ([terisi] false, ikon muted), target sentuh min 40 (bawaan 48),
/// press ketat 0.93. [label] wajib untuk pembaca layar.
class KyoraTombolIkon extends StatelessWidget {
  const KyoraTombolIkon({
    super.key,
    required this.ikon,
    required this.onTap,
    required this.label,
    this.terisi = true,
    this.ukuran = 48,
    this.ukuranIkon = 20,
    this.warnaIkon,
  });

  final IconData ikon;
  final VoidCallback? onTap;
  final String label;
  final bool terisi;
  final double ukuran;
  final double ukuranIkon;
  final Color? warnaIkon;

  @override
  Widget build(BuildContext context) {
    final aktif = onTap != null;
    return Semantics(
      button: true,
      enabled: aktif,
      label: label,
      child: KyoraClickable(
        tight: true,
        onTap: onTap,
        enabled: aktif,
        borderRadius: BorderRadius.circular(K.radiusPil),
        child: Container(
          width: ukuran,
          height: ukuran,
          decoration: BoxDecoration(
            color: terisi ? K.surface2 : Colors.transparent,
            shape: BoxShape.circle,
          ),
          child: Icon(
            ikon,
            size: ukuranIkon,
            color:
                warnaIkon ??
                (!aktif
                    ? K.textMuted
                    : terisi
                    ? K.textPrimary
                    : K.textMuted),
          ),
        ),
      ),
    );
  }
}

/// Chip filter (skill §7.2) — satu gaya terpilih di seluruh app:
/// diam surface2, terpilih accentTint + ikon centang. Pil, tinggi 36,
/// press ketat 0.93.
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
    final warna = terpilih ? K.textPrimary : K.textSecondary;
    return Semantics(
      button: true,
      selected: terpilih,
      label: label,
      child: KyoraClickable(
        tight: true,
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.radiusPil),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: terpilih ? K.accentTint : K.surface2,
            borderRadius: BorderRadius.circular(K.radiusPil),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (terpilih) ...[
                Icon(KyoraIcons.checkCircle, size: 16, color: K.accentText),
                const SizedBox(width: 6),
              ] else if (ikon != null) ...[
                Icon(ikon, size: 16, color: warna),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12.5,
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

/// Kolom teks bersama (skill §7.2): isian surface2, radius 14, tinggi
/// min 48, tanpa garis saat diam, ring fokus aksen 1.5, kursor aksen.
/// [galat] menampilkan ikon + teks dangerText di bawah kolom.
/// [diPopup] dipertahankan untuk kompatibilitas; isian sama (surface2).
class KyoraKolom extends StatelessWidget {
  const KyoraKolom({
    super.key,
    this.controller,
    this.hint,
    this.label,
    this.diPopup = false,
    this.ikonAwal,
    this.ikonAkhir,
    this.galat,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.autofocus = false,
    this.maxLength,
    this.minLines = 1,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enableSuggestions = true,
  });

  final TextEditingController? controller;
  final String? hint;
  final String? label;
  final bool diPopup;
  final IconData? ikonAwal;
  final Widget? ikonAkhir;

  /// Pesan galat; null = tidak ada galat.
  final String? galat;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool autofocus;

  /// Batas karakter; penghitung disembunyikan (label form yang
  /// menampilkan hitungan, mis. "12/24").
  final int? maxLength;

  /// Baris teks: >1 untuk bio/masukan panjang.
  final int minLines;
  final int maxLines;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final bool enableSuggestions;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder garis([Color? warna]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(K.radiusInput),
      borderSide: warna == null
          ? BorderSide.none
          : BorderSide(color: warna, width: 1.5),
    );
    final kolom = TextField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      autofocus: autofocus,
      maxLength: maxLength,
      minLines: minLines,
      maxLines: maxLines,
      textCapitalization: textCapitalization,
      autocorrect: autocorrect,
      enableSuggestions: enableSuggestions,
      cursorColor: K.accentText,
      style: TextStyle(fontSize: 14, color: K.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        labelText: label,
        counterText: '',
        labelStyle: TextStyle(color: K.textMuted),
        floatingLabelStyle: TextStyle(color: K.accentText),
        hintStyle: TextStyle(color: K.textMuted, fontSize: 14),
        filled: true,
        fillColor: K.surface2,
        prefixIcon: ikonAwal == null
            ? null
            : Icon(ikonAwal, size: 19, color: K.textMuted),
        suffixIcon: ikonAkhir,
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: garis(),
        enabledBorder: garis(galat == null ? null : K.danger),
        focusedBorder: garis(galat == null ? K.accent : K.danger),
        disabledBorder: garis(),
      ),
    );
    if (galat == null) return kolom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        kolom,
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(KyoraIcons.info, size: 14, color: K.dangerText),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                galat!,
                style: TextStyle(fontSize: 11.5, color: K.dangerText),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Tab dalam (skill §9): trek pil surface1, terpilih surface3, label
/// saja tanpa ikon. Untuk 2–4 tab; label panjang elipsis.
class KyoraTabDalam extends StatelessWidget {
  const KyoraTabDalam({
    super.key,
    required this.label,
    required this.terpilih,
    required this.onPilih,
    this.titik,
  });

  final List<String> label;
  final int terpilih;
  final ValueChanged<int> onPilih;

  /// Titik penanda belum dibaca per tab (opsional, sejajar [label]).
  final List<bool>? titik;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return KyoraSurface(
      level: KyoraSurfaceLevel.surface1,
      borderRadius: BorderRadius.circular(K.radiusPil),
      padding: const EdgeInsets.all(4),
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
                  borderRadius: BorderRadius.circular(K.radiusPil),
                  child: AnimatedContainer(
                    duration: diam
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minHeight: 40),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: i == terpilih ? K.surface3 : Colors.transparent,
                      borderRadius: BorderRadius.circular(K.radiusPil),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            label[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: i == terpilih
                                  ? K.textPrimary
                                  : K.textMuted,
                            ),
                          ),
                        ),
                        if (titik != null &&
                            i < titik!.length &&
                            titik![i]) ...[
                          const SizedBox(width: 5),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: K.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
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

/// Jenis baris daftar (skill §8): menentukan trailing + perilaku ketuk.
enum KyoraJenisBaris {
  /// Chevron; ketuk membuka layar.
  navigasi,

  /// Nilai + chevron; ketuk membuka sheet pilihan (centang di terpilih).
  pilihan,

  /// Sakelar; ketuk baris membalik sakelar.
  sakelar,

  /// Tanpa trailing; ketuk menjalankan aksi lalu toast.
  aksi,

  /// Nilai saja; tidak bisa diketuk.
  info,

  /// Ikon+judul danger, tanpa trailing; grup sendiri di bawah,
  /// dikonfirmasi popup keputusan.
  merusak,
}

/// Satu baris daftar §8: min 56, padding 16×12, seluruh baris bisa
/// diketuk, ikon awal 20, judul 14 SemiBold satu baris, subjudul muted
/// maks dua baris, satu kontrol trailing. Divider digambar
/// [KyoraListGroup] sejajar judul (bukan setelah baris terakhir).
/// [terpilih] = latar accentTint (rencana paywall §11, pilihan, mode
/// pilih); [leading] menggantikan ikon untuk media (poster/avatar,
/// lebarnya di [leadingLebar] supaya divider tetap sejajar judul);
/// [judulWidget] untuk judul berwarna dari data (warna nama);
/// [anak] isi terbuka di bawah baris (detail benefit §7.2).
class KyoraListRow extends StatelessWidget {
  const KyoraListRow({
    super.key,
    required this.judul,
    this.subjudul,
    this.ikon,
    this.jenis = KyoraJenisBaris.navigasi,
    this.nilai,
    this.sakelar,
    this.onSakelar,
    this.onTap,
    this.trailing,
    this.warnaIkon,
    this.dividerBawah = false,
    this.terpilih = false,
    this.leading,
    this.leadingLebar,
    this.judulWidget,
    this.anak,
    this.onLongPress,
  });

  final String judul;
  final String? subjudul;
  final IconData? ikon;
  final KyoraJenisBaris jenis;

  /// Nilai trailing untuk [KyoraJenisBaris.pilihan]/[KyoraJenisBaris.info].
  final String? nilai;

  /// Nilai sakelar untuk [KyoraJenisBaris.sakelar].
  final bool? sakelar;
  final ValueChanged<bool>? onSakelar;
  final VoidCallback? onTap;

  /// Timpa trailing bawaan jenis (tetap satu kontrol).
  final Widget? trailing;
  final Color? warnaIkon;

  /// Digambar grup; jangan isi manual di dalam grup.
  final bool dividerBawah;

  /// Latar accentTint + semantics terpilih (centang di trailing).
  final bool terpilih;

  /// Pengganti ikon awal (poster/avatar/dot warna); null = pakai [ikon].
  final Widget? leading;

  /// Lebar [leading] untuk indent divider/anak; bawaan 40 bila ada.
  final double? leadingLebar;

  /// Pengganti teks judul (tetap satu baris dari pemanggil).
  final Widget? judulWidget;

  /// Isi terbuka di bawah baris, sejajar judul.
  final Widget? anak;
  final VoidCallback? onLongPress;

  KyoraListRow denganDivider(bool tampil) => KyoraListRow(
    key: key,
    judul: judul,
    subjudul: subjudul,
    ikon: ikon,
    jenis: jenis,
    nilai: nilai,
    sakelar: sakelar,
    onSakelar: onSakelar,
    onTap: onTap,
    trailing: trailing,
    warnaIkon: warnaIkon,
    dividerBawah: tampil,
    terpilih: terpilih,
    leading: leading,
    leadingLebar: leadingLebar,
    judulWidget: judulWidget,
    anak: anak,
    onLongPress: onLongPress,
  );

  @override
  Widget build(BuildContext context) {
    final merusak = jenis == KyoraJenisBaris.merusak;
    final bisaKetuk =
        jenis != KyoraJenisBaris.info &&
        (onTap != null ||
            onLongPress != null ||
            (jenis == KyoraJenisBaris.sakelar && onSakelar != null));
    final lebarAwal = leading != null
        ? (leadingLebar ?? 40)
        : ikon != null
        ? 20.0
        : 0.0;
    final indentJudul = lebarAwal == 0 ? 16.0 : 16 + lebarAwal + 12;
    void ketuk() {
      if (jenis == KyoraJenisBaris.sakelar && onSakelar != null) {
        onSakelar!(!(sakelar ?? false));
      } else {
        onTap?.call();
      }
    }

    final Widget? akhir =
        trailing ??
        switch (jenis) {
          KyoraJenisBaris.navigasi => Icon(
            KyoraIcons.chevronRight,
            size: 18,
            color: K.textMuted,
          ),
          KyoraJenisBaris.pilihan => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (nilai != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    nilai!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 13, color: K.textSecondary),
                  ),
                ),
              const SizedBox(width: 4),
              Icon(KyoraIcons.chevronRight, size: 18, color: K.textMuted),
            ],
          ),
          KyoraJenisBaris.sakelar => Switch(
            value: sakelar ?? false,
            onChanged: onSakelar,
          ),
          KyoraJenisBaris.info =>
            nilai == null
                ? null
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      nilai!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 13, color: K.textSecondary),
                    ),
                  ),
          KyoraJenisBaris.aksi || KyoraJenisBaris.merusak => null,
        };
    final isi = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 12),
            ] else if (ikon != null) ...[
              Icon(
                ikon,
                size: 20,
                color: warnaIkon ?? (merusak ? K.dangerText : K.textSecondary),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  judulWidget ??
                      Text(
                        judul,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KyoraTeks.judulBaris.copyWith(
                          color: merusak ? K.dangerText : K.textPrimary,
                        ),
                      ),
                  if (subjudul != null)
                    Text(
                      subjudul!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: KyoraTeks.caption,
                    ),
                ],
              ),
            ),
            if (akhir != null) ...[const SizedBox(width: 12), akhir],
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: bisaKetuk,
          selected: terpilih,
          toggled: jenis == KyoraJenisBaris.sakelar ? sakelar : null,
          label: judul,
          child: KyoraClickable(
            onTap: bisaKetuk ? ketuk : null,
            onLongPress: onLongPress,
            enabled: bisaKetuk,
            child: terpilih ? ColoredBox(color: K.accentTint, child: isi) : isi,
          ),
        ),
        if (anak != null)
          Padding(
            padding: EdgeInsets.fromLTRB(indentJudul, 0, 16, 12),
            child: anak,
          ),
        if (dividerBawah)
          Padding(
            // Sejajar judul: padding 16 + awal + jarak 12.
            padding: EdgeInsets.only(left: indentJudul),
            child: Divider(height: 1, thickness: 1, color: K.divider),
          ),
      ],
    );
  }
}

/// Grup daftar §8: label 11.5 SemiBold muted 8 di atas kartu surface1
/// radius 18; divider antarbaris sejajar judul, tidak setelah terakhir;
/// jarak antargrup 16 ([jarakBawah], nolkan di grup terakhir).
/// [lebarMaks] untuk pengaturan/form: `K.lebarMaksPengaturan` (600).
/// [baris] lazim [KyoraListRow]; widget lain yang mengembalikan
/// KyoraListRow (mis. baris berstatus async) juga diterima.
class KyoraListGroup extends StatelessWidget {
  const KyoraListGroup({
    super.key,
    this.label,
    required this.baris,
    this.jarakBawah = 16,
    this.lebarMaks,
  });

  final String? label;
  final List<Widget> baris;
  final double jarakBawah;
  final double? lebarMaks;

  @override
  Widget build(BuildContext context) {
    Widget isi = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(label!, style: KyoraTeks.labelGrup),
          ),
          const SizedBox(height: 8),
        ],
        KyoraSurface(
          level: KyoraSurfaceLevel.surface1,
          borderRadius: BorderRadius.circular(K.radiusBaris),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < baris.length; i++)
                if (baris[i] case final KyoraListRow r)
                  r.denganDivider(i < baris.length - 1)
                else
                  baris[i],
            ],
          ),
        ),
      ],
    );
    if (lebarMaks != null) {
      isi = Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: lebarMaks!),
          child: isi,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: jarakBawah),
      child: isi,
    );
  }
}

/// Toast Kyora (skill §7.5): permukaan bar radius 16, satu baris pendek,
/// ikon makna opsional. Tampilkan lewat [tampilkanToastKyora].
class KyoraToast extends StatelessWidget {
  const KyoraToast({super.key, required this.pesan, this.ikon, this.warna});

  final String pesan;
  final IconData? ikon;

  /// Warna makna ikon (mis. K.success); teks tetap textPrimary.
  final Color? warna;

  @override
  Widget build(BuildContext context) => KyoraSurface(
    level: KyoraSurfaceLevel.bar,
    borderRadius: BorderRadius.circular(16),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ikon != null) ...[
          Icon(
            ikon,
            size: 18,
            color: warna == null ? K.textPrimary : K.teksMakna(warna!),
          ),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            pesan,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: K.textPrimary),
          ),
        ),
      ],
    ),
  );
}

/// Tampilkan toast satu baris; menggantikan SnackBar mentah di kode baru.
void tampilkanToastKyora(
  BuildContext context,
  String pesan, {
  IconData? ikon,
  Color? warna,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        content: KyoraToast(pesan: pesan, ikon: ikon, warna: warna),
      ),
    );
}

/// Baris aksi menu mandiri (di luar grup §8): surface1 radius 18, ikon
/// awal 20, judul 14 SemiBold, subjudul muted maks dua baris.
/// [bahaya] = dangerText. Terpilih = accentTint + centang.
/// Untuk pengaturan pakai [KyoraListGroup]/[KyoraListRow].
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

  /// Timpa isian (mis. baris info sheet = surface2).
  final Color? latar;

  @override
  Widget build(BuildContext context) {
    final warnaIkon = bahaya
        ? K.dangerText
        : terpilih
        ? K.accentText
        : K.textSecondary;
    return Semantics(
      button: onTap != null,
      selected: terpilih,
      label: judul,
      child: KyoraClickable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.radiusBaris),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: latar ?? (terpilih ? K.accentTint : K.surface1),
            border: latar == null && !terpilih && K.edge != null
                ? Border.all(color: K.edge!)
                : null,
            borderRadius: BorderRadius.circular(K.radiusBaris),
          ),
          child: Row(
            children: [
              Icon(ikon, size: 20, color: warnaIkon),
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
                      style: KyoraTeks.judulBaris.copyWith(
                        color: bahaya ? K.dangerText : K.textPrimary,
                      ),
                    ),
                    if (subjudul != null)
                      Text(
                        subjudul!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: KyoraTeks.caption,
                      ),
                  ],
                ),
              ),
              if (akhir != null) ...[
                const SizedBox(width: 8),
                akhir!,
              ] else if (terpilih) ...[
                const SizedBox(width: 8),
                Icon(KyoraIcons.checkCircle, size: 18, color: K.accentText),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner status ringkas (skill §7.5): permukaan bar radius 18, satu
/// pesan + satu aksi, lencana ikon 30 warna [warna] (bawaan aksen),
/// X untuk menutup bila [onTutup].
class KyoraBannerRingkas extends StatelessWidget {
  const KyoraBannerRingkas({
    super.key,
    required this.ikon,
    required this.judul,
    this.pesan,
    this.onTap,
    this.onTutup,
    this.aksi,
    this.warna,
  });

  final IconData ikon;
  final String judul;
  final String? pesan;
  final VoidCallback? onTap;
  final VoidCallback? onTutup;

  /// Isian lencana ikon (warna makna/blok); ikon = onColor(warna).
  final Color? warna;

  /// Pil aksi opsional di kanan sebelum X (mis. "Unduhan").
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final isiLencana = warna ?? K.accent;
    return KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusBannerStatus),
      child: KyoraSurface(
        level: KyoraSurfaceLevel.bar,
        borderRadius: BorderRadius.circular(K.radiusBannerStatus),
        padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: isiLencana,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(ikon, color: onColor(isiLencana), size: 15),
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
                    style: TextStyle(
                      color: K.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (pesan != null)
                    Text(
                      pesan!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: K.textMuted, fontSize: 11.5),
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
}

/// Banner promo (skill §7.5): blok warna gradien [warna] 18%→4% radius
/// 22, padding 14, tinggi 88–112, karya seni di kanan tidak di belakang
/// teks. Blok warna penuh/gradien kuat juga boleh (skill §2.3) selama
/// teks mengikuti onColor/scrim.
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
                    style: TextStyle(
                      color: K.textPrimary,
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
                      style: TextStyle(color: K.textMuted, fontSize: 12),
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

/// Dok aksi melayang (skill §9.1): pil permukaan bar, maks 5 slot ikon,
/// slot aktif melebar dengan label isian accent/onAccent. Sembunyi/
/// tampil geser+fade 200ms lewat [terlihat]; padding isi tetap tanggung
/// jawab layar pemanggil. Jangan ditumpuk dengan navbar/dok lain.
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
                              color: s.aktif ? K.accent : null,
                              borderRadius: BorderRadius.circular(K.radiusPil),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  s.ikon,
                                  size: 21,
                                  color: s.aktif ? K.onAccent : K.textMuted,
                                ),
                                if (s.aktif) ...[
                                  const SizedBox(width: 7),
                                  Text(
                                    s.label,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: K.onAccent,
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

/// Blok skeleton shimmer (`KyoraSkeleton`): dasar surface2,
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
    this.dasar,
  });

  final double? width;
  final double? height;

  /// Radius semua sudut; diabaikan bila [borderRadius] diisi.
  final double radius;

  /// Radius per sudut (mis. balok podium: hanya sudut atas membulat).
  final BorderRadius? borderRadius;

  /// Bawaan surface2.
  final Color? dasar;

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
            widget.dasar ?? K.surface2,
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
/// 16, padding teks 4/8, judul 13sp dua baris (kotak 36), subjudul 11sp
/// (kotak 14) berjarak 2. Lebar 130 → tinggi total 263, sama dengan aslinya.
class KyoraAnimeCardSkeleton extends StatelessWidget {
  const KyoraAnimeCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => _kerangka(
    const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(aspectRatio: 2 / 3, child: KyoraSkeleton(radius: 16)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Judul 13sp dua baris: dua kotak 18, balok 13.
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
  Widget build(BuildContext context) {
    final kotak = MediaQuery.textScalerOf(context).scale(18);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _barisTeks(kotak: kotak, bar: 13, faktor: 0.92),
        _barisTeks(kotak: kotak, bar: 13, faktor: 0.58),
      ],
    );
  }
}

class _SubjudulKartu extends StatelessWidget {
  const _SubjudulKartu();

  @override
  Widget build(BuildContext context) =>
      _barisTeks(kotak: 14, bar: 11, faktor: 0.38);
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

/// Rel kartu anime kerangka — geometri `AnimeRail`: tinggi 263, kartu lebar
/// 130, jarak 12, padding tepi selebar padding layar. Tidak bisa digulir.
class KyoraRailSkeleton extends StatelessWidget {
  const KyoraRailSkeleton({super.key, this.count = 4, this.tepi});
  final int count;

  /// Padding tepi; bawaan padding layar dari [KyoraDimensScope].
  final double? tepi;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 211 + MediaQuery.textScalerOf(context).scale(52),
    child: ListView.separated(
      padding: EdgeInsets.symmetric(
        horizontal: tepi ?? KyoraDimensScope.of(context).paddingLayar,
      ),
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      // Kartu setinggi 263 persis `AnimeRail` asli.
      itemBuilder: (context, _) => SizedBox(
        width: 130,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: 211 + MediaQuery.textScalerOf(context).scale(52),
            child: const KyoraAnimeCardSkeleton(),
          ),
        ),
      ),
    ),
  );
}

/// Satu baris skeleton daftar — geometri persis `AnimeListRow`: kartu
/// radius 22 surface1 padding 12, poster 104×156 radius 16, isi judul
/// 15sp dua baris, meta 12sp, genre 12sp, sinopsis 12sp dua baris.
/// Tinggi total 180, sama dengan aslinya.
class KyoraListRowSkeleton extends StatelessWidget {
  const KyoraListRowSkeleton({super.key, this.tepi = 13});
  final double tepi;

  @override
  Widget build(BuildContext context) => _kerangka(
    Padding(
      padding: EdgeInsets.symmetric(horizontal: tepi),
      child: Container(
        height: 180,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: K.surface1,
          borderRadius: BorderRadius.circular(K.radiusKartu),
          border: K.edge == null ? null : Border.all(color: K.edge!),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const KyoraSkeleton(width: 104, height: 156, radius: 16),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _barisTeks(kotak: 20, bar: 15, faktor: 0.85, radius: 5),
                  _barisTeks(kotak: 20, bar: 15, faktor: 0.55, radius: 5),
                  const SizedBox(height: 6),
                  _barisTeks(kotak: 17, bar: 12, faktor: 0.62),
                  const SizedBox(height: 4),
                  _barisTeks(kotak: 16, bar: 12, faktor: 0.48),
                  const SizedBox(height: 8),
                  _barisTeks(kotak: 16, bar: 12, faktor: 1),
                  _barisTeks(kotak: 16, bar: 12, faktor: 0.7),
                ],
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
/// 212 radius 22 + titik indikator (jarak 10, titik 7, aktif lebar 20).
/// Tinggi total 229 bila [titik] > 1.
class KyoraHeroSkeleton extends StatelessWidget {
  const KyoraHeroSkeleton({super.key, this.titik = 5});
  final int titik;

  @override
  Widget build(BuildContext context) => _kerangka(
    Column(
      children: [
        const KyoraSkeleton(height: 212, radius: 22),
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

/// Judul seksi kerangka — geometri `SectionTitle`: padding atas 24 bawah
/// 12, tepi padding layar, judul 16sp (kotak 20); tombol aksi kanan
/// setinggi 48 membuat total 84 bila [aksi], 56 tanpa aksi.
class KyoraSectionTitleSkeleton extends StatelessWidget {
  const KyoraSectionTitleSkeleton({super.key, this.aksi = true});
  final bool aksi;

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return _kerangka(
      Padding(
        padding: EdgeInsets.fromLTRB(pad, 24, pad - 8, 12),
        child: SizedBox(
          height: aksi ? 48 : 20,
          child: Row(
            children: [
              Expanded(child: _barisTeks(kotak: 20, bar: 16, faktor: 0.42)),
              if (aksi) ...[
                const SizedBox(width: 12),
                _barisTeks(kotak: 20, bar: 13, lebar: 64),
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

/// Pil genre kerangka — geometri chip genre beranda (`KyoraChip`):
/// tinggi 36 radius pil, membungkus jarak 8. Lebar bervariasi meniru
/// label genre asli.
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
      spacing: 8,
      runSpacing: 8,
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
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final isi = _kerangka(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 68, pad, 18),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, c) => SizedBox(
                    width: (c.maxWidth * .42).clamp(0, 180),
                    child: const AspectRatio(
                      aspectRatio: .66,
                      child: KyoraSkeleton(radius: 16),
                    ),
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
                _barisTeks(kotak: 19, bar: 13, faktor: 0.56, tengah: true),
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 8,
                  children: [
                    KyoraSkeleton(width: 72, height: 36, radius: 50),
                    KyoraSkeleton(width: 84, height: 36, radius: 50),
                    KyoraSkeleton(width: 64, height: 36, radius: 50),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 14),
            child: const KyoraSkeleton(height: 48, radius: 50),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 22),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: K.surface1,
                borderRadius: BorderRadius.circular(K.radiusKartu),
                border: K.edge == null ? null : Border.all(color: K.edge!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _barisTeks(kotak: 20, bar: 16, faktor: 0.28, radius: 5),
                  const SizedBox(height: 10),
                  _barisTeks(kotak: 21, bar: 14, faktor: 1),
                  _barisTeks(kotak: 21, bar: 14, faktor: 1),
                  _barisTeks(kotak: 21, bar: 14, faktor: 1),
                  _barisTeks(kotak: 21, bar: 14, faktor: 0.62),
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
