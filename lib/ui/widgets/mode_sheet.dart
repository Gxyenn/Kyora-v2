import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../kyora_icons.dart';
import 'kyora_komponen.dart';

/// (id, label, keterangan, huruf hias, dua warna kartu)
const modeKonten = [
  ('anime', 'Anime', 'Watch Japanese', 'ア', Color(0xFF8B5CF6), Color(0xFF4C1D95)),
  ('donghua', 'Donghua', 'Watch Chinese', '动', Color(0xFFF43F5E), Color(0xFF881337)),
  ('manga', 'Manga', 'Japan', '漫', Color(0xFF38BDF8), Color(0xFF0C4A6E)),
  ('manhwa', 'Manhwa', 'Korea', '만', Color(0xFF34D399), Color(0xFF064E3B)),
  ('manhua', 'Manhua', 'China', '画', Color(0xFFFBBF24), Color(0xFF78350F)),
];

/// Popup ganti mode: dua kartu besar untuk nonton, tiga untuk baca.
Future<String?> pilihMode(BuildContext context, String kini) =>
    showKyoraSheet<String>(
      context,
      tinggiMaks: 0.92,
      builder: (sheet) {
        Widget baris(int dari, int sampai, double tinggi) => Row(
          spacing: 10,
          children: [
            for (var i = dari; i < sampai; i++)
              Expanded(
                child: _KartuMode(
                  urutan: i,
                  aktif: modeKonten[i].$1 == kini,
                  tinggi: tinggi,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(sheet, modeKonten[i].$1);
                  },
                ),
              ),
          ],
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KyoraSheetHeader(
              judul: 'Ganti mode',
              ikon: KyoraIcons.apps,
              onClose: () => Navigator.pop(sheet),
            ),
            const _Judul('Watch'),
            baris(0, 2, 156),
            const SizedBox(height: 16),
            const _Judul('Read'),
            baris(2, 5, 128),
          ],
        );
      },
    );

class _Judul extends StatelessWidget {
  const _Judul(this.teks);
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      teks,
      style: const TextStyle(
        color: K.muted,
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _KartuMode extends StatefulWidget {
  const _KartuMode({
    required this.urutan,
    required this.aktif,
    required this.tinggi,
    required this.onTap,
  });

  final int urutan;
  final bool aktif;
  final double tinggi;
  final VoidCallback onTap;

  @override
  State<_KartuMode> createState() => _KartuModeState();
}

class _KartuModeState extends State<_KartuMode> {
  bool _ditekan = false;

  @override
  Widget build(BuildContext context) {
    final (_, label, ket, huruf, terang, gelap) = modeKonten[widget.urutan];
    final diam = MediaQuery.disableAnimationsOf(context);
    final aktif = widget.aktif;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: diam ? 1 : 0, end: 1),
      // Kartu muncul bergiliran.
      duration: diam
          ? Duration.zero
          : Duration(milliseconds: 320 + widget.urutan * 70),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 28 * (1 - t)),
          child: child,
        ),
      ),
      child: Semantics(
        button: true,
        selected: aktif,
        child: AnimatedScale(
          scale: _ditekan ? .95 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            height: widget.tinggi,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: aktif
                    ? [terang, gelap]
                    : [gelap.withValues(alpha: .55), K.surface],
              ),
              boxShadow: [
                if (aktif)
                  BoxShadow(
                    color: terang.withValues(alpha: .4),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                onHighlightChanged: (v) => setState(() => _ditekan = v),
                child: Stack(
                  children: [
                    Positioned(
                      right: -8,
                      top: -12,
                      child: ExcludeSemantics(
                        child: Text(
                          huruf,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: (aktif ? Colors.white : terang).withValues(
                              alpha: aktif ? .28 : .35,
                            ),
                            fontSize: widget.tinggi * .62,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    if (aktif)
                      const Positioned(
                        left: 12,
                        top: 12,
                        child: Icon(
                          KyoraIcons.checkCircle,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                    Positioned(
                      left: 14,
                      right: 10,
                      bottom: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            ket,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .7),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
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
