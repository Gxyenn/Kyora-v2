import 'package:flutter/material.dart';

import '../theme.dart';
import '../kyora_icons.dart';
import 'kyora_komponen.dart';

const modeKonten = [
  ('anime', 'Anime', 'Nonton anime', KyoraIcons.movieCreation),
  ('donghua', 'Donghua', 'Nonton animasi Tiongkok', KyoraIcons.liveTv),
  ('manga', 'Manga', 'Baca komik Jepang', KyoraIcons.image),
  ('manhwa', 'Manhwa', 'Baca komik Korea', KyoraIcons.image),
  ('manhua', 'Manhua', 'Baca komik Tiongkok', KyoraIcons.image),
];

/// Sheet ganti mode overhaul: baris kartu radius 24 permukaan solid,
/// mode aktif pill ungu elektrik penuh dengan centang, press-scale halus.
Future<String?> pilihMode(BuildContext context, String kini) =>
    showKyoraSheet<String>(
      context,
      tinggiMaks: 0.92,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KyoraSheetHeader(
            judul: 'Ganti mode',
            subjudul: 'Pilih jenis konten yang ingin kamu jelajahi',
            ikon: KyoraIcons.apps,
            onClose: () => Navigator.pop(sheet),
          ),
          for (final (id, label, ket, ikon) in modeKonten)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _BarisMode(
                label: label,
                keterangan: ket,
                ikon: ikon,
                aktif: id == kini,
                onTap: () => Navigator.pop(sheet, id),
              ),
            ),
        ],
      ),
    );

class _BarisMode extends StatelessWidget {
  const _BarisMode({
    required this.label,
    required this.keterangan,
    required this.ikon,
    required this.aktif,
    required this.onTap,
  });
  final String label;
  final String keterangan;
  final IconData ikon;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: aktif,
    label: '$label, $keterangan',
    excludeSemantics: true,
    child: KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusBaris),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : K.motionCepat,
        curve: K.kurva,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: aktif ? K.action : K.kartuTipis,
          borderRadius: BorderRadius.circular(K.radiusBaris),
          boxShadow: aktif ? K.bayanganAksen : null,
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: aktif
                    ? Colors.white.withValues(alpha: 0.22)
                    : K.secondary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                ikon,
                size: 24,
                color: aktif ? Colors.white : K.accent,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 21 / 16,
                      color: aktif ? Colors.white : K.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    keterangan,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: aktif
                          ? Colors.white.withValues(alpha: 0.82)
                          : K.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (aktif) ...[
              const SizedBox(width: 10),
              const Icon(KyoraIcons.checkCircle, size: 26, color: Colors.white),
            ],
          ],
        ),
      ),
    ),
  );
}
