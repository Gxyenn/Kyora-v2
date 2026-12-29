import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../state/kyroom_session.dart';
import '../../state/mini_player.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'level.dart';

/// Lapisan popup XP di level aplikasi (di atas Navigator, seperti
/// MiniPlayerOverlay): tampil di halaman mana pun, termasuk di atas
/// pemutar saat pindah episode. Sekalian melaporkan keadaan mini
/// player/nobar ke AppState untuk syarat tampil popup.
class XpPopupLapisan extends StatefulWidget {
  const XpPopupLapisan({super.key, required this.child});
  final Widget child;

  @override
  State<XpPopupLapisan> createState() => _XpPopupLapisanState();
}

class _XpPopupLapisanState extends State<XpPopupLapisan> {
  AppState? _app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app ??= context.read<AppState>();
  }

  @override
  void initState() {
    super.initState();
    MiniPlayerSession.instance.addListener(_keadaanPemutar);
    KyroomSession.instance.addListener(_keadaanPemutar);
  }

  @override
  void dispose() {
    MiniPlayerSession.instance.removeListener(_keadaanPemutar);
    KyroomSession.instance.removeListener(_keadaanPemutar);
    super.dispose();
  }

  void _keadaanPemutar() {
    final app = _app;
    if (app == null) return;
    final mini = MiniPlayerSession.instance;
    app.tandaiMiniTampil(mini.visible && mini.controller != null);
    app.tandaiNobarAktif(KyroomSession.instance.nobarAktif);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Stack(
      children: [
        widget.child,
        if (app.xpPopup != null)
          XpPopupOverlay(
            key: ValueKey(app.xpPopup),
            gain: app.xpPopup!,
            onClose: app.clearXpPopup,
          ),
      ],
    );
  }
}

/// Popup XP / naik level setelah keluar dari pemutar — port `PopupXp` di `Level.kt`.
/// Hilang sendiri, atau diketuk untuk menutup.
class XpPopupOverlay extends StatefulWidget {
  const XpPopupOverlay({super.key, required this.gain, required this.onClose});
  final XpGain gain;
  final VoidCallback onClose;

  @override
  State<XpPopupOverlay> createState() => _XpPopupOverlayState();
}

class _XpPopupOverlayState extends State<XpPopupOverlay> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final gain = widget.gain;
    final durasi = gain.naikLevel
        ? (gain.levelNaik > 0 &&
                  indeksTier(gain.level) > indeksTier(gain.levelSebelum)
              ? 4200
              : 3200)
        : 3000;
    _timer = Timer(Duration(milliseconds: durasi), () {
      if (mounted) widget.onClose();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gain = widget.gain;
    // Hanya popup_xp hidup: tanpa perayaan naik level.
    final naik = gain.naikLevel && gain.rayakanLevel;
    final tierBaru =
        naik && indeksTier(gain.level) > indeksTier(gain.levelSebelum);
    final tier = daftarTier[indeksTier(gain.level)];
    final sisa = gain.total % xpPerLevel;
    final diam = MediaQuery.disableAnimationsOf(context);
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: naik ? .4 : .25),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: diam
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              curve: Curves.easeOutBack,
              builder: (_, t, child) => Opacity(
                opacity: t.clamp(0, 1),
                child: Transform.scale(scale: .72 + .28 * t, child: child),
              ),
              child: Container(
                width: 240,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                decoration: BoxDecoration(
                  color: K.sheetSurface,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (gain.dariGift) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: K.gold.withValues(alpha: .18),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: const Text(
                          'BONUS GIVEAWAY',
                          style: TextStyle(
                            color: K.gold,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        if (naik && !diam)
                          _PartikelNaikLevel(
                            warna: tier.warna,
                            warnaKedua: tierBaru
                                ? daftarTier[indeksTier(gain.levelSebelum)]
                                      .warna
                                : null,
                            jumlah: tierBaru ? 40 : 24,
                          ),
                        EmblemLevel(
                          level: gain.level,
                          ukuran: tierBaru ? 100 : (naik ? 84 : 60),
                          bergerak: !diam,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tierBaru
                          ? 'TIER BARU!'
                          : naik
                          ? 'NAIK LEVEL!'
                          : '+${gain.gained} XP',
                      style: TextStyle(
                        color: tier.warna,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      gain.dariGift && gain.levelNaik > 1
                          ? 'Level ${gain.level} · +${gain.levelNaik} Level (+${gain.gained} XP)'
                          : tierBaru
                          ? '${tier.nama} · Level ${gain.level}'
                          : naik
                          ? 'Level ${gain.level} · +${gain.gained} XP'
                          : 'Level ${gain.level}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(50),
                      child: LinearProgressIndicator(
                        value: sisa / xpPerLevel,
                        minHeight: 7,
                        backgroundColor: K.elevated,
                        color: tier.warna,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$sisa / $xpPerLevel XP',
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                    if (gain.kyrstal > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: K.accent.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(KyoraIcons.star, size: 14, color: K.accent),
                            const SizedBox(width: 5),
                            TweenAnimationBuilder<int>(
                              tween: IntTween(begin: 0, end: gain.kyrstal),
                              duration: diam
                                  ? Duration.zero
                                  : const Duration(milliseconds: 900),
                              curve: Curves.easeOutCubic,
                              builder: (_, nilai, _) => Text(
                                '+$nilai Kyrstal',
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

/// Partikel melingkar ringan saat naik level: titik-titik menyebar
/// keluar dari emblem lalu memudar. Tier baru: 40 titik dua warna.
class _PartikelNaikLevel extends StatelessWidget {
  const _PartikelNaikLevel({
    required this.warna,
    required this.jumlah,
    this.warnaKedua,
  });
  final Color warna;
  final Color? warnaKedua;
  final int jumlah;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (_, t, _) => CustomPaint(
        size: const Size(150, 150),
        painter: _PelukisPartikel(
          t: t,
          warna: warna,
          warnaKedua: warnaKedua,
          jumlah: jumlah,
        ),
      ),
    );
  }
}

class _PelukisPartikel extends CustomPainter {
  _PelukisPartikel({
    required this.t,
    required this.warna,
    required this.jumlah,
    this.warnaKedua,
  });
  final double t;
  final Color warna;
  final Color? warnaKedua;
  final int jumlah;

  @override
  void paint(Canvas canvas, Size size) {
    final tengah = size.center(Offset.zero);
    for (var i = 0; i < jumlah; i++) {
      final sudut = i / jumlah * 2 * math.pi;
      // Jarak bervariasi deterministik supaya tidak kaku seragam.
      final jauh = 46 + (i % 5) * 9.0;
      final r = jauh * t;
      final pos = tengah + Offset(math.cos(sudut) * r, math.sin(sudut) * r);
      final cat = Paint()
        ..color = (i.isEven || warnaKedua == null ? warna : warnaKedua!)
            .withValues(alpha: (1 - t) * .9);
      canvas.drawCircle(pos, 2.6 - t * 1.2, cat);
    }
  }

  @override
  bool shouldRepaint(_PelukisPartikel lama) => lama.t != t;
}
