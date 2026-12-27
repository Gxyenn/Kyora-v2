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
Future<String?> pilihMode(BuildContext context, String kini) =>
    showKyoraSheet<String>(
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
              // Baris info sheet: diam KacaSedang, terpilih pilihanBrush.
              child: KyoraBarisAksi(
                ikon: ikon,
                judul: label,
                subjudul: ket,
                terpilih: id == kini,
                latar: id == kini ? K.pilihanBrush : K.kacaSedang,
                akhir: id == kini
                    ? Icon(KyoraIcons.checkCircle, size: 19, color: K.accent)
                    : null,
                onTap: () => Navigator.pop(sheet, id),
              ),
            ),
        ],
      ),
    );
