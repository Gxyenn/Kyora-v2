import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../kyora_icons.dart';

/// (id, label, keterangan, huruf hias, dua warna kartu)
const modeKonten = [
  ('anime', 'Anime', 'Watch Japanese', 'ア', Color(0xFF8B5CF6), Color(0xFF4C1D95)),
  ('donghua', 'Donghua', 'Watch Chinese', '动', Color(0xFFF43F5E), Color(0xFF881337)),
  ('film', 'Film', 'Bioskop', '映', Color(0xFFFB923C), Color(0xFF7C2D12)),
  ('manga', 'Manga', 'Japan', '漫', Color(0xFF38BDF8), Color(0xFF0C4A6E)),
  ('manhwa', 'Manhwa', 'Korea', '만', Color(0xFF34D399), Color(0xFF064E3B)),
  ('manhua', 'Manhua', 'China', '画', Color(0xFFFBBF24), Color(0xFF78350F)),
];

/// Popup ganti mode melayang di tengah layar: daftar ringkas per kelompok.
Future<String?> pilihMode(BuildContext context, String kini) =>
    showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Tutup',
      barrierColor: Colors.black.withValues(alpha: .72),
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      transitionBuilder: (_, anim, _, child) {
        final t = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: t,
          child: ScaleTransition(
            scale: Tween(begin: .92, end: 1.0).animate(t),
            child: child,
          ),
        );
      },
      pageBuilder: (dialog, _, _) => _PopupMode(kini: kini),
    );

class _PopupMode extends StatelessWidget {
  const _PopupMode({required this.kini});
  final String kini;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: K.sheetSurface,
    insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Ganti mode',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(KyoraIcons.close, color: K.muted),
                ),
              ],
            ),
            const _Judul('Watch'),
            for (var i = 0; i < 3; i++) _BarisMode(urutan: i, kini: kini),
            const SizedBox(height: 8),
            const _Judul('Read'),
            for (var i = 3; i < modeKonten.length; i++)
              _BarisMode(urutan: i, kini: kini),
          ],
        ),
      ),
    ),
  );
}

class _Judul extends StatelessWidget {
  const _Judul(this.teks);
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
    child: Text(
      teks,
      style: const TextStyle(
        color: K.muted,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _BarisMode extends StatelessWidget {
  const _BarisMode({required this.urutan, required this.kini});
  final int urutan;
  final String kini;

  @override
  Widget build(BuildContext context) {
    final (id, label, ket, huruf, terang, gelap) = modeKonten[urutan];
    final aktif = id == kini;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        button: true,
        selected: aktif,
        child: Material(
          color: aktif ? terang.withValues(alpha: .16) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.pop(context, id);
            },
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [terang, gelap],
                      ),
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        huruf,
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          ket,
                          style: const TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (aktif)
                    Icon(KyoraIcons.checkCircle, size: 22, color: terang),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
