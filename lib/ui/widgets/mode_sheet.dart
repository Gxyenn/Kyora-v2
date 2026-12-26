import 'package:flutter/material.dart';

import '../theme.dart';

const modeKonten = [
  ('anime', 'Anime', 'Nonton anime', Icons.movie_creation_outlined),
  ('donghua', 'Donghua', 'Nonton animasi Tiongkok', Icons.live_tv_outlined),
  ('manga', 'Manga', 'Baca komik Jepang', Icons.image_outlined),
  ('manhwa', 'Manhwa', 'Baca komik Korea', Icons.image_outlined),
  ('manhua', 'Manhua', 'Baca komik Tiongkok', Icons.image_outlined),
];

/// Popup ganti mode, sama isinya dengan PopupGantiMode di Kyora Kotlin.
Future<String?> pilihMode(BuildContext context, String kini) =>
    showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: K.sheetSurface,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              Text('Ganti mode', style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              for (final (id, label, ket, ikon) in modeKonten)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: id == kini
                        ? K.accent.withValues(alpha: .28)
                        : K.surface,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
                      leading: Icon(ikon),
                      title: Text(label),
                      subtitle: Text(ket),
                      trailing: id == kini
                          ? const Icon(Icons.check_circle)
                          : null,
                      onTap: () => Navigator.pop(sheet, id),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
