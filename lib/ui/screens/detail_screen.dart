import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'reader_screen.dart';
import 'watch_screen.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.slug});
  final String slug;
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late Future<AnimeDetail> _future;
  List<Anime> _related = [], _recommendations = [];
  String _episodeQuery = '';
  bool _expanded = false, _newest = false, _bookmarkBusy = false;
  bool _kisi = false, _semuaEpisode = false, _semuaGenre = false;
  bool _relatedBuka = true, _rekomendasiBuka = true;

  /// 0 = hero utuh, 1 = bilah atas sudah solid.
  final ValueNotifier<double> _gulir = ValueNotifier(0);

  @override
  void dispose() {
    _gulir.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<AnimeDetail> _load() async {
    final api = context.read<AppState>().catalog;
    final detail = await api.detail(widget.slug);
    // Related rails pass through the same content filter as all catalogue lists.
    final lists = await Future.wait([
      api.filter(detail.related),
      api.filter(detail.recommendations),
    ]);
    _related = lists[0];
    _recommendations = lists[1];
    return detail;
  }

  void _watch(AnimeDetail detail, Episode episode) {
    final slug = episode.slug.isNotEmpty ? episode.slug : detail.anime.slug;
    if (slug.startsWith('mg--') ||
        slug.startsWith('mw--') ||
        slug.startsWith('mh--')) {
      openPage(
        context,
        ReaderScreen(slug: slug, title: judul(detail.anime), detail: detail),
      );
      return;
    }
    openPage(context, WatchScreen(detail: detail, initialEpisode: episode));
  }

  @override
  Widget build(BuildContext context) => KyoraBackdrop(
    child: Scaffold(
      body: FutureBuilder<AnimeDetail>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(onPressed: () => Navigator.pop(context)),
                  ),
                  Expanded(
                    child: StatusPanel(
                      title: friendlyError(snapshot.error!),
                      onRetry: () => setState(() => _future = _load()),
                    ),
                  ),
                ],
              ),
            );
          }
          if (!snapshot.hasData) return const SafeArea(child: LoadingPage());
          return _isi(context, snapshot.data!);
        },
      ),
    ),
  );

  Widget _isi(BuildContext context, AnimeDetail detail) {
    final anime = detail.anime;
    final app = context.watch<AppState>();
    final unit = app.catalog.komik ? 'Chapter' : 'Episode';
    final resume = app.resumeFor(anime.slug);
    final resumeEpisodes = detail.episodes.where(
      (e) => e.slug == resume?.episodeSlug,
    );
    final lanjut = resumeEpisodes.firstOrNull;
    final start = lanjut ?? detail.episodes.firstOrNull;
    final sinopsis = detail.synopsis.replaceAll(RegExp(r'<[^>]*>'), '').trim();

    final kata = _episodeQuery.trim().toLowerCase();
    final semua = (_newest ? detail.episodes.reversed : detail.episodes)
        .where((e) => '${e.title} ${e.label}'.toLowerCase().contains(kata))
        .toList();
    final batas = _kisi ? 30 : 12;
    final tampil = kata.isNotEmpty || _semuaEpisode
        ? semua
        : semua.take(batas).toList();

    Widget isian(Widget child) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverToBoxAdapter(child: child),
    );

    return Stack(
      children: [
        NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.depth == 0) {
              _gulir.value = (n.metrics.pixels / 300).clamp(0.0, 1.0);
            }
            return false;
          },
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _hero(context, detail)),
              if (start != null)
                isian(
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: lanjut != null
                        ? _KartuLanjut(
                            poster: anime.poster,
                            episode: '$unit ${lanjut.label}',
                            progres: app.entryFor(lanjut.slug)?.progress,
                            onTap: () => _watch(detail, lanjut),
                          )
                        : _TombolTonton(onTap: () => _watch(detail, start)),
                  ),
                ),
              if (sinopsis.isNotEmpty)
                isian(
                  Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: _kartuSinopsis(sinopsis),
                  ),
                ),
              if (_related.isNotEmpty)
                SliverToBoxAdapter(
                  child: _seksiRail(
                    'Anime terkait',
                    _related,
                    _relatedBuka,
                    () => setState(() => _relatedBuka = !_relatedBuka),
                  ),
                ),
              if (_recommendations.isNotEmpty)
                SliverToBoxAdapter(
                  child: _seksiRail(
                    'Rekomendasi',
                    _recommendations,
                    _rekomendasiBuka,
                    () => setState(() => _rekomendasiBuka = !_rekomendasiBuka),
                  ),
                ),
              isian(_kepalaEpisode(detail, semua.length, kata.isNotEmpty)),
              if (semua.isEmpty)
                SliverToBoxAdapter(
                  child: StatusPanel(
                    title: 'Belum ada $unit',
                    subtitle: 'Coba lagi nanti atau ubah pencarian $unit.',
                    icon: Icons.video_library_outlined,
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: _kisi
                    ? SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 5,
                              mainAxisExtent: 46,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                            ),
                        itemCount: tampil.length,
                        itemBuilder: (context, i) => _PetakEpisode(
                          episode: tampil[i],
                          entry: app.entryFor(tampil[i].slug),
                          terakhir: tampil[i].slug == lanjut?.slug,
                          onTap: () => _watch(detail, tampil[i]),
                        ),
                      )
                    : SliverList.builder(
                        itemCount: tampil.length,
                        itemBuilder: (context, i) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _BarisEpisode(
                            poster: anime.poster,
                            episode: tampil[i],
                            entry: app.entryFor(tampil[i].slug),
                            terakhir: tampil[i].slug == lanjut?.slug,
                            onTap: () => _watch(detail, tampil[i]),
                          ),
                        ),
                      ),
              ),
              if (kata.isEmpty && semua.length > batas)
                isian(
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: K.accent.withValues(alpha: .12),
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () =>
                          setState(() => _semuaEpisode = !_semuaEpisode),
                      child: Text(
                        _semuaEpisode
                            ? 'Tampilkan lebih sedikit'
                            : 'Lihat semua · ${semua.length - batas} episode lagi',
                      ),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: _bilahAtas(context, detail, app),
        ),
      ],
    );
  }

  Widget _bilahAtas(BuildContext context, AnimeDetail detail, AppState app) {
    final anime = detail.anime;
    final tersimpan = app.isBookmarked(anime.slug);
    Future<void> simpan() async {
      setState(() => _bookmarkBusy = true);
      try {
        await app.toggleBookmark(anime);
      } catch (e) {
        if (context.mounted) message(context, e);
      } finally {
        if (mounted) setState(() => _bookmarkBusy = false);
      }
    }

    return ValueListenableBuilder<double>(
      valueListenable: _gulir,
      builder: (context, p, _) => ColoredBox(
        color: K.latarAtas.withValues(alpha: p),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Kembali',
                  color: Colors.white,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    judul(anime),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.text.withValues(alpha: p),
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: tersimpan
                        ? K.accent.withValues(alpha: .34)
                        : const Color(0x24FFFFFF),
                    minimumSize: const Size(48, 40),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _bookmarkBusy ? null : simpan,
                  icon: Icon(
                    tersimpan
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 20,
                  ),
                  label: Text(tersimpan ? 'Tersimpan' : 'Simpan'),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Informasi anime',
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0x24FFFFFF),
                  ),
                  onPressed: () => _showInfo(detail),
                  icon: const Icon(Icons.info_outline_rounded, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _hero(BuildContext context, AnimeDetail detail) {
    final anime = detail.anime;
    final jepang = textOf(detail.metadata['japanese_title']);
    final studio = textOf(detail.metadata['studio']);
    final lain = [
      anime.type,
      anime.status,
      textOf(detail.metadata['aired']),
    ].where((s) => s.isNotEmpty && s.length <= 28).join('  |  ');
    final genre = _semuaGenre ? detail.genres : detail.genres.take(3).toList();
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 60, 16, 18),
        child: Column(
          children: [
            FractionallySizedBox(
              widthFactor: .42,
              child: AspectRatio(
                aspectRatio: .66,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: Poster(anime.poster, label: judul(anime)),
                    ),
                    if (anime.score.isNotEmpty)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Tag(
                          anime.score,
                          icon: Icons.star_rounded,
                          iconColor: K.gold,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              judul(anime),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                height: 28 / 22,
              ),
            ),
            if (jepang.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                jepang,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0x8CFFFFFF), fontSize: 11),
              ),
            ],
            if (studio.isNotEmpty || lain.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    if (studio.isNotEmpty)
                      TextSpan(
                        text: studio,
                        style: TextStyle(
                          color: K.tagTeks,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (studio.isNotEmpty && lain.isNotEmpty)
                      const TextSpan(text: '  |  '),
                    TextSpan(text: lain),
                  ],
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xB8FFFFFF),
                  fontSize: 13.5,
                ),
              ),
            ],
            if (detail.genres.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in genre) _Pil(g.name),
                  if (detail.genres.length > 3)
                    _Pil(
                      _semuaGenre
                          ? 'Sembunyikan'
                          : '+${detail.genres.length - 3}',
                      aksen: true,
                      onTap: () => setState(() => _semuaGenre = !_semuaGenre),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kartuSinopsis(String teks) {
    final panjang = teks.length > 160;
    Widget isi = Text(
      teks,
      maxLines: _expanded ? null : 4,
      overflow: TextOverflow.clip,
      style: const TextStyle(
        color: Color(0xD9FFFFFF),
        fontSize: 14.5,
        height: 22 / 14.5,
      ),
    );
    if (panjang && !_expanded) {
      isi = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [.5, 1],
          colors: [Colors.black, Colors.transparent],
        ).createShader(r),
        child: isi,
      );
    }
    return Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: panjang ? () => setState(() => _expanded = !_expanded) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sinopsis',
                  style: TextStyle(
                    color: K.text,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                isi,
                if (panjang) ...[
                  const SizedBox(height: 10),
                  Text(
                    _expanded ? 'Sembunyikan' : 'Lihat selengkapnya',
                    style: TextStyle(
                      color: K.tagTeks,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _seksiRail(
    String judul,
    List<Anime> daftar,
    bool buka,
    VoidCallback onToggle,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      children: [
        InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 5,
                  height: 24,
                  decoration: BoxDecoration(
                    gradient: K.primaryBrush,
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  judul,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                _Pil('${daftar.length}', aksen: true),
                const Spacer(),
                Icon(
                  buka
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.chevron_right_rounded,
                  color: K.accent,
                ),
              ],
            ),
          ),
        ),
        if (buka)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: AnimeRail(
              daftar,
              onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
            ),
          ),
      ],
    ),
  );

  Widget _kepalaEpisode(AnimeDetail detail, int cocok, bool mencari) {
    Widget tombol(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool aktif = false,
    }) => IconButton(
      tooltip: label,
      onPressed: onTap,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: aktif ? K.accent.withValues(alpha: .34) : K.surface,
      ),
      icon: Icon(icon, size: 20),
    );
    final total = detail.episodes.length;
    final unit = context.read<AppState>().catalog.komik ? 'Chapter' : 'Episode';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mencari ? '$unit ($cocok/$total)' : '$unit ($total)',
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              tombol(
                Icons.apps_rounded,
                _kisi ? 'Tampilan daftar' : 'Tampilan kisi',
                () => setState(() => _kisi = !_kisi),
                aktif: _kisi,
              ),
              const SizedBox(width: 8),
              tombol(
                Icons.sort_rounded,
                _newest ? 'Urutkan terlama' : 'Urutkan terbaru',
                () => setState(() => _newest = !_newest),
                aktif: _newest,
              ),
            ],
          ),
          if (total > 12) ...[
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Cari ${unit.toLowerCase()}…',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _episodeQuery = v),
            ),
          ],
        ],
      ),
    );
  }

  void _showInfo(AnimeDetail detail) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tentang anime',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 18),
            for (final pair in {
              'japanese_title': 'Judul Jepang',
              'studio': 'Studio',
              'type': 'Tipe',
              'status': 'Status',
              'episodes_total': 'Total episode',
              'season': 'Musim',
              'aired': 'Tayang',
              'duration': 'Durasi',
              'age_rating': 'Rating usia',
            }.entries)
              if (textOf(detail.metadata[pair.key]).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 120,
                        child: Text(
                          pair.value,
                          style: const TextStyle(color: K.muted),
                        ),
                      ),
                      Expanded(child: Text(textOf(detail.metadata[pair.key]))),
                    ],
                  ),
                ),
          ],
        ),
      ),
    ),
  );
}

class _Pil extends StatelessWidget {
  const _Pil(this.teks, {this.aksen = false, this.onTap});
  final String teks;
  final bool aksen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        teks,
        style: TextStyle(
          color: aksen ? K.tagTeks : const Color(0xE0FFFFFF),
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}

class _TombolTonton extends StatelessWidget {
  const _TombolTonton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Ink(
      height: 56,
      decoration: BoxDecoration(
        gradient: K.primaryBrush,
        borderRadius: BorderRadius.circular(22),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.play_arrow_rounded, color: Colors.white),
            SizedBox(width: 8),
            Text(
              'Tonton Sekarang',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Gambar mini episode dengan scrim dan garis progres.
class _Mini extends StatelessWidget {
  const _Mini({
    required this.poster,
    required this.width,
    required this.height,
    required this.progres,
  });
  final String poster;
  final double width, height;
  final double? progres;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Poster(poster, width: width, height: height),
          const ColoredBox(color: Color(0x4D000000)),
          const Center(
            child: CircleAvatar(
              radius: 14,
              backgroundColor: Color(0x99000000),
              child: Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
          if (progres != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: LinearProgressIndicator(
                value: progres,
                minHeight: 3,
                color: K.action,
                backgroundColor: const Color(0x40FFFFFF),
              ),
            ),
        ],
      ),
    ),
  );
}

class _KartuLanjut extends StatelessWidget {
  const _KartuLanjut({
    required this.poster,
    required this.episode,
    required this.progres,
    required this.onTap,
  });
  final String poster, episode;
  final double? progres;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            _Mini(poster: poster, width: 96, height: 60, progres: progres),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Lanjutkan Menonton',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    episode,
                    style: const TextStyle(
                      color: Color(0x9EFFFFFF),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: K.primaryBrush,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BarisEpisode extends StatelessWidget {
  const _BarisEpisode({
    required this.poster,
    required this.episode,
    required this.entry,
    required this.terakhir,
    required this.onTap,
  });
  final String poster;
  final Episode episode;
  final WatchEntry? entry;
  final bool terakhir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final keterangan = e == null
        ? 'Belum ditonton'
        : e.completed
        ? 'Sudah ditonton'
        : terakhir
        ? 'Terakhir ditonton'
        : 'Lanjutkan tontonan';
    return Material(
      color: e != null || terakhir
          ? K.accent.withValues(alpha: .10)
          : K.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              _Mini(
                poster: poster,
                width: 124,
                height: 74,
                progres: e == null ? null : (e.completed ? 1 : e.progress),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 20 / 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      keterangan,
                      style: TextStyle(
                        color: e == null ? const Color(0x80FFFFFF) : K.tagTeks,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PetakEpisode extends StatelessWidget {
  const _PetakEpisode({
    required this.episode,
    required this.entry,
    required this.terakhir,
    required this.onTap,
  });
  final Episode episode;
  final WatchEntry? entry;
  final bool terakhir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: entry != null ? K.accent.withValues(alpha: .22) : K.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: terakhir
          ? BorderSide(color: K.accent, width: 1.5)
          : BorderSide.none,
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Center(
        child: Text(
          episode.label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}
