import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'level.dart';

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
    final naik = gain.naikLevel;
    final tierBaru =
        naik && indeksTier(gain.level) > indeksTier(gain.levelSebelum);
    final tier = daftarTier[indeksTier(gain.level)];
    final sisa = gain.total % xpPerLevel;
    final diam = MediaQuery.disableAnimationsOf(context);
    return Positioned.fill(
      child: Material(
        // Scrim popup 60% (DESIGN.md §7).
        color: Colors.black.withValues(alpha: 0.6),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: diam ? Duration.zero : K.motion,
              curve: Curves.easeOutBack,
              builder: (_, t, child) => Opacity(
                opacity: t.clamp(0, 1),
                child: Transform.scale(scale: .92 + .08 * t, child: child),
              ),
              child: Container(
                width: 250,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                decoration: BoxDecoration(
                  color: K.sheetSurface,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmblemLevel(
                      level: gain.level,
                      ukuran: tierBaru ? 92 : (naik ? 80 : 58),
                      bergerak: !diam,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tierBaru
                          ? 'Tier baru'
                          : naik
                          ? 'Naik level'
                          : '+${gain.gained} XP',
                      style: TextStyle(
                        color: tier.warna,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      tierBaru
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
                          color: K.gold.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              KyoraIcons.star,
                              size: 14,
                              color: K.gold,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '+${gain.kyrstal} Kyrstal',
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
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
