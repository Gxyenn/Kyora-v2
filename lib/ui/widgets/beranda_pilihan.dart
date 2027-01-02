import 'package:flutter/material.dart';

import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'cahaya_soft.dart';
import 'common.dart';

/// Kartu sorotan Beranda versi Kyora: poster berpotongan miring, pita nomor
/// menggantung, lalu judul, sinopsis, dan tiga angka ringkas.
class KartuSorotan extends StatelessWidget {
  const KartuSorotan({
    super.key,
    required this.anime,
    required this.nomor,
    required this.onTap,
  });
  final Anime anime;
  final int nomor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ringkasan = anime.synopsis.isNotEmpty
        ? anime.synopsis
        : anime.genres.join(' · ');
    final meta = [
      anime.status,
      anime.type,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(K.radiusKartu),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    K.accent.withValues(alpha: .22),
                    K.sheetSurface,
                  ),
                  K.sheetSurface,
                ],
              ),
            ),
            child: LayoutBuilder(
              builder: (context, batas) {
                final lebarPoster = batas.maxWidth * .44;
                return Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: lebarPoster,
                      child: ClipPath(
                        clipper: const _PotongMiring(),
                        child: Poster(
                          anime.poster,
                          slug: anime.slug,
                          label: judul(anime),
                        ),
                      ),
                    ),
                    Positioned(left: 12, top: 0, child: _PitaNomor(nomor)),
                    Positioned(
                      left: lebarPoster + 6,
                      right: 12,
                      top: 14,
                      bottom: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            judul(anime),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                          if (meta.isNotEmpty)
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(
                              ringkasan,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'BARU #$nomor',
                              style: TextStyle(
                                color: K.accent.withValues(alpha: .45),
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            spacing: 6,
                            children: [
                              if (anime.episode.isNotEmpty)
                                Expanded(
                                  child: _Angka('EPISODE', anime.episode),
                                ),
                              if (anime.score.isNotEmpty)
                                Expanded(
                                  child: _Angka('SKOR', '★ ${anime.score}'),
                                ),
                              CahayaSoft(
                                warna: K.accent,
                                intensitas: .8,
                                sebaran: 12,
                                child: const Icon(
                                  KyoraIcons.playArrow,
                                  color: K.text,
                                  size: 24,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka(this.label, this.nilai);
  final String label, nilai;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: K.muted,
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            letterSpacing: .8,
          ),
        ),
        Text(
          nilai,
          style: const TextStyle(
            color: K.text,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

/// Sisi kanan poster dipotong miring.
class _PotongMiring extends CustomClipper<Path> {
  const _PotongMiring();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width - 18, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_PotongMiring oldClipper) => false;
}

/// Pita nomor urut yang menggantung dari tepi atas, ujungnya bertakik.
class _PitaNomor extends StatelessWidget {
  const _PitaNomor(this.nomor);
  final int nomor;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _Takik(),
    child: Container(
      width: 32,
      height: 44,
      alignment: const Alignment(0, -.25),
      color: K.action,
      child: Text(
        '$nomor',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _Takik extends CustomClipper<Path> {
  const _Takik();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(size.width / 2, size.height - 9)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_Takik oldClipper) => false;
}

typedef GayaGenre = ({IconData ikon, Color dari, Color ke});

const List<(Color, Color)> _warnaGenre = [
  (Color(0xFFFF7A59), Color(0xFFFF2D62)),
  (Color(0xFF2EC4A6), Color(0xFF0F8F7A)),
  (Color(0xFFF6C453), Color(0xFFD9981E)),
  (Color(0xFF7F97A6), Color(0xFF3F5564)),
  (Color(0xFFF472C8), Color(0xFF8B2FC9)),
  (Color(0xFF6EA8FE), Color(0xFF4361EE)),
];

const Map<String, IconData> _ikonGenre = {
  'action': Icons.local_fire_department_rounded,
  'adventure': Icons.explore_rounded,
  'award': Icons.emoji_events_rounded,
  'adult': Icons.groups_rounded,
  'avant': Icons.brush_rounded,
  'boys': Icons.male_rounded,
  'girls': Icons.female_rounded,
  'comedy': Icons.sentiment_very_satisfied_rounded,
  'drama': Icons.theater_comedy_rounded,
  'fantasy': Icons.auto_awesome_rounded,
  'romance': Icons.favorite_rounded,
  'sci': Icons.rocket_launch_rounded,
  'school': Icons.school_rounded,
  'sports': Icons.sports_soccer_rounded,
  'music': Icons.music_note_rounded,
  'mystery': Icons.search_rounded,
  'horror': Icons.nightlight_round,
  'psychological': Icons.psychology_rounded,
  'martial': Icons.sports_martial_arts_rounded,
};

GayaGenre _gayaUrutan(Genre genre, int urutan) {
  final kunci = genre.slug.toLowerCase().split('-').first;
  final (dari, ke) = _warnaGenre[urutan % _warnaGenre.length];
  return (
    ikon: _ikonGenre[kunci] ?? Icons.category_rounded,
    dari: dari,
    ke: ke,
  );
}

/// Warna + ikon genre ke-[i] pada daftar genre; sama di Beranda, lembar Semua
/// Genre, dan kepala halaman genre.
GayaGenre gayaGenre(Genre genre, int i) =>
    _gayaUrutan(genre, i ~/ 2 + (i % 2) * 3);

/// Lembar Semua Genre: ubin berwarna yang sama dengan seksi di Beranda.
Future<void> tampilkanSemuaGenre(
  BuildContext context, {
  required List<Genre> genres,
  required ValueChanged<Genre> onGenre,
}) => showKyoraSheet<void>(
  context,
  builder: (sheetCtx) => SizedBox(
    height: MediaQuery.sizeOf(sheetCtx).height * .64,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Semua Genre',
                style: TextStyle(
                  color: K.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              '${genres.length} genre',
              style: const TextStyle(color: K.muted, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent: 54,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemCount: genres.length,
            itemBuilder: (context, i) => _UbinGenre(
              genre: genres[i],
              gaya: gayaGenre(genres[i], i),
              onTap: () {
                Navigator.pop(sheetCtx);
                onGenre(genres[i]);
              },
            ),
          ),
        ),
      ],
    ),
  ),
);

/// Seksi "Genre Pilihan": kartu warna-warni dua baris yang digeser ke samping.
class GenrePilihan extends StatelessWidget {
  const GenrePilihan({
    super.key,
    required this.genres,
    required this.pad,
    required this.onGenre,
    required this.onSemua,
    this.onCobaLagi,
    this.memuat = false,
    this.jenis = 'anime',
  });
  final List<Genre> genres;
  final bool memuat;

  /// Nama mode konten aktif (anime, donghua, manga, …).
  final String jenis;
  final double pad;
  final ValueChanged<Genre> onGenre;
  final VoidCallback? onSemua;

  /// Jalan keluar bila genre kosong sesudah loading selesai.
  final VoidCallback? onCobaLagi;

  @override
  Widget build(BuildContext context) {
    final tampil = genres.take(12).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CahayaSoft(
                      warna: K.accent,
                      intensitas: .55,
                      sebaran: 18,
                      posisi: const Alignment(-.55, 0),
                      child: const Text(
                        'Genre Pilihan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: K.text,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    Text(
                      'Jelajahi $jenis sesuai selera',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Material(
                color: K.surface,
                borderRadius: BorderRadius.circular(50),
                child: InkWell(
                  onTap: onSemua,
                  borderRadius: BorderRadius.circular(50),
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(14, 9, 8, 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Semua genre',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(KyoraIcons.chevronRight, size: 18, color: K.text),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (tampil.isEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: memuat
                ? const _SkeletonGenre()
                : _GenreKosong(onCobaLagi: onCobaLagi),
          )
        else
          // Tiap baris punya gulirannya sendiri.
          for (var baris = 0; baris < 2; baris++) ...[
            if (baris == 1) const SizedBox(height: 10),
            SingleChildScrollView(
              key: PageStorageKey('genre-baris-$baris'),
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Row(
                spacing: 10,
                children: [
                  for (var i = baris; i < tampil.length; i += 2)
                    _UbinGenre(
                      genre: tampil[i],
                      gaya: gayaGenre(tampil[i], i),
                      onTap: () => onGenre(tampil[i]),
                    ),
                ],
              ),
            ),
          ],
      ],
    );
  }
}

/// Kerangka dua baris ubin genre, seukuran [_UbinGenre].
class _SkeletonGenre extends StatelessWidget {
  const _SkeletonGenre();

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      for (var i = 0; i < 3; i++)
        const Column(
          spacing: 10,
          children: [
            Skeleton(width: 144, height: 54, radius: 18),
            Skeleton(width: 144, height: 54, radius: 18),
          ],
        ),
    ],
  );
}

class _UbinGenre extends StatelessWidget {
  const _UbinGenre({
    required this.genre,
    required this.gaya,
    required this.onTap,
  });
  final Genre genre;
  final GayaGenre gaya;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 144,
          height: 54,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [gaya.dari, gaya.ke]),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -6,
                bottom: -12,
                child: Icon(
                  gaya.ikon,
                  size: 46,
                  color: Colors.white.withValues(alpha: .18),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  spacing: 8,
                  children: [
                    CahayaSoft(
                      warna: Colors.white,
                      intensitas: .7,
                      sebaran: 12,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .22),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          gaya.ikon,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        genre.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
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
  );
}


/// Genre kosong sesudah loading selesai: setinggi dua baris ubin
/// (54 + 10 + 54) supaya seksi di bawah tidak melompat, dengan
/// tombol coba lagi.
class _GenreKosong extends StatelessWidget {
  const _GenreKosong({this.onCobaLagi});
  final VoidCallback? onCobaLagi;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 118,
    // Di dalam gulir horizontal lebar tidak terbatas: paku selebar layar
    // dikurangi padding seksi (20 x 2) supaya Expanded sah.
    width: MediaQuery.sizeOf(context).width - 40,
    child: Row(
      children: [
        const Icon(Icons.category_rounded, size: 22, color: K.muted),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'Genre belum bisa dimuat',
            style: TextStyle(color: K.muted, fontSize: 13),
          ),
        ),
        if (onCobaLagi != null)
          TextButton.icon(
            onPressed: onCobaLagi,
            icon: const Icon(KyoraIcons.refresh, size: 18),
            label: const Text('Coba lagi'),
          ),
      ],
    ),
  );
}
