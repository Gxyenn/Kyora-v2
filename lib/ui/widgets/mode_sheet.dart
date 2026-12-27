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
              child: Material(
                color: id == kini ? K.accent.withValues(alpha: .28) : K.surface,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  leading: Icon(ikon),
                  title: Text(label),
                  subtitle: Text(ket),
                  trailing: id == kini
                      ? const Icon(KyoraIcons.checkCircle)
                      : null,
                  onTap: () => Navigator.pop(sheet, id),
                ),
              ),
            ),
        ],
      ),
    );
