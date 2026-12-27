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
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Series terkait',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.4,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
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
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 214,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18),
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

class _KartuSeri extends StatefulWidget {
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
  State<_KartuSeri> createState() => _KartuSeriState();
}

class _KartuSeriState extends State<_KartuSeri> {
  bool _ditekan = false;

  @override
  Widget build(BuildContext context) {
    final anime = widget.anime;
    final aktif = widget.aktif;
    final label = widget.label;
    final aksen = widget.aksen;
    final diam = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: widget.onTap != null,
      selected: aktif,
      label: judul(anime),
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _ditekan = true),
        onTapUp: widget.onTap == null
            ? null
            : (_) => setState(() => _ditekan = false),
        onTapCancel: widget.onTap == null
            ? null
            : () => setState(() => _ditekan = false),
        child: AnimatedScale(
          scale: _ditekan && !diam ? .97 : 1,
          duration: diam ? Duration.zero : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: Container(
            width: 138,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: aktif ? Border.all(color: aksen, width: 2.5) : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Poster(anime.poster, width: 138, label: judul(anime)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [.45, 1],
                        colors: [Colors.transparent, Color(0xE6000000)],
                      ),
                    ),
                  ),
                  if (label.isNotEmpty)
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 10,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: aktif ? aksen : const Color(0xB3000000),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!aktif &&
                                  urutanRelasi(anime.relation) == 1) ...[
                                Icon(
                                  KyoraIcons.playArrow,
                                  size: 12,
                                  color: aksen,
                                ),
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
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Text(
                      judul(anime),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
