import 'package:flutter/material.dart';

import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';

/// Posisi sebuah judul relatif terhadap yang sedang dibuka: -1 sebelumnya,
/// 1 lanjutan, 2 relasi lain.
int urutanRelasi(String relasi) {
  final r = relasi.toLowerCase();
  if (r.contains('prequel')) return -1;
  if (r.contains('sequel')) return 1;
  return 2;
}

String labelRelasi(String relasi) => switch (urutanRelasi(relasi)) {
  -1 => 'Sebelumnya',
  1 => 'Lanjutan',
  _ => relasi.trim(),
};

/// Kartu "Series terkait": prequel, judul yang sedang dibuka, lalu sisanya.
class SeriesTerkait extends StatelessWidget {
  const SeriesTerkait({
    super.key,
    required this.sekarang,
    required this.terkait,
    required this.aksen,
    required this.onOpen,
  });
  final Anime sekarang;
  final List<Anime> terkait;
  final Color aksen;
  final ValueChanged<Anime> onOpen;

  @override
  Widget build(BuildContext context) {
    final lain = terkait.where((a) => a.slug != sekarang.slug).toList();
    final daftar = [
      ...lain.where((a) => urutanRelasi(a.relation) < 0),
      sekarang,
      ...lain.where((a) => urutanRelasi(a.relation) == 1),
      ...lain.where((a) => urutanRelasi(a.relation) == 2),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                const Text(
                  'Series terkait',
                  style: TextStyle(
                    color: K.text,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: aksen.withValues(alpha: .2),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    '${daftar.length}',
                    style: TextStyle(
                      color: aksen,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 186,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              itemCount: daftar.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final a = daftar[i];
                final aktif = a.slug == sekarang.slug;
                return _KartuSeri(
                  anime: a,
                  aktif: aktif,
                  label: aktif ? 'Sedang dilihat' : labelRelasi(a.relation),
                  aksen: aksen,
                  onTap: aktif ? null : () => onOpen(a),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuSeri extends StatelessWidget {
  const _KartuSeri({
    required this.anime,
    required this.aktif,
    required this.label,
    required this.aksen,
    required this.onTap,
  });
  final Anime anime;
  final bool aktif;
  final String label;
  final Color aksen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 124,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: aktif ? aksen : const Color(0x33FFFFFF),
          width: aktif ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Poster(anime.poster, width: 124, label: judul(anime)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [.5, 1],
                  colors: [Colors.transparent, Color(0xE6000000)],
                ),
              ),
            ),
            if (label.isNotEmpty)
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: aktif ? aksen : const Color(0xB3000000),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!aktif && urutanRelasi(anime.relation) == 1) ...[
                          Icon(KyoraIcons.playArrow, size: 12, color: aksen),
                          const SizedBox(width: 3),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: aktif
                                  ? const Color(0xE6000000)
                                  : Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Text(
                judul(anime),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
