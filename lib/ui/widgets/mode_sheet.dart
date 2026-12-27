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

/// Lembar ganti mode konten (skill §9.2): daftar grup §8, mode aktif
/// bercentang aksen. Terjangkau dari Home dan semua layar mode.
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
          KyoraListGroup(
            jarakBawah: 0,
            baris: [
              for (final (id, label, ket, ikon) in modeKonten)
                KyoraListRow(
                  judul: label,
                  subjudul: ket,
                  ikon: ikon,
                  jenis: KyoraJenisBaris.pilihan,
                  trailing: id == kini
                      ? Icon(
                          KyoraIcons.checkCircle,
                          size: 20,
                          color: K.accentText,
                        )
                      : const SizedBox(width: 20),
                  onTap: () => Navigator.pop(sheet, id),
                ),
            ],
          ),
        ],
      ),
    );
