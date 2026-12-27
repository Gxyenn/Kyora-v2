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

/// Popup ganti mode, sama isinya dengan PopupGantiMode di Kyora Kotlin.
Future<String?> pilihMode(
  BuildContext context,
  String kini,
) => showKyoraSheet<String>(
  context,
  tinggiMaks: 0.92,
  builder: (sheet) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      KyoraSheetHeader(
        judul: 'Ganti mode',
        ikon: KyoraIcons.apps,
        onClose: () => Navigator.pop(sheet),
      ),
      for (final (id, label, ket, ikon) in modeKonten)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: KyoraGlassCard(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            bordered: id == kini,
            onTap: () => Navigator.pop(sheet, id),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: id == kini ? K.primaryBrush : K.glassGradient,
                    color: id == kini ? null : K.kartuTipis,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    ikon,
                    size: 19,
                    color: id == kini ? Colors.white : K.secondaryText,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ket,
                        style: const TextStyle(color: K.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (id == kini)
                  Icon(KyoraIcons.checkCircle, color: K.accent, size: 20),
              ],
            ),
          ),
        ),
    ],
  ),
);
