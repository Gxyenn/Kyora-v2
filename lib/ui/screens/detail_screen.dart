import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/download_service.dart';
import '../../data/models.dart';
import '../../data/unduh_komik.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'browse_screen.dart';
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

  String _tandaTerunduh = '';

  @override
  void dispose() {
    DownloadManager.instance.removeListener(_segarkanPenandaUnduh);
    _gulir.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _tandaTerunduh = _hitungTandaTerunduh();
    DownloadManager.instance.addListener(_segarkanPenandaUnduh);
    _future = _load();
  }

  String _hitungTandaTerunduh() => DownloadManager.instance.tasks
      .where((t) => t.done)
      .map((t) => t.episodeSlug)
      .join(',');

  void _segarkanPenandaUnduh() {
    final tanda = _hitungTandaTerunduh();
    if (tanda != _tandaTerunduh && mounted) {
      setState(() => _tandaTerunduh = tanda);
    }
  }

  Set<String> get _sudahTerunduh => DownloadManager.instance.tasks
      .where((t) => t.done)
      .map((t) => t.episodeSlug)
      .toSet();

  Future<AnimeDetail> _load() async {
    final api = context.read<AppState>().catalog;
    final detail = await api.detail(widget.slug);
    // Relasi/rekomendasi lewat saringan payload yang sama dengan daftar
    // katalog (tanpa fetch detail per judul).
    _related = api.filter(detail.related);
    _recommendations = api.filter(detail.recommendations);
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
              isian(
                _kepalaEpisode(detail, semua.length, kata.isNotEmpty, lanjut),
              ),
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
                    padding: EdgeInsets.only(top: 2),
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
    final jepang = detail.japaneseTitle;
    final studio = detail.studio.trim();
    // Rilis hero persis Kotlin: dirapikan, hanya bila <= 28 karakter.
    final rilis = detail.aired.replaceAll(RegExp(r'\s+'), ' ').trim();
    final lain = [
      anime.type,
      anime.status,
      if (rilis.isNotEmpty && rilis.length <= 28) rilis,
    ].where((s) => s.isNotEmpty).join('  |  ');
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
                  for (final g in genre)
                    _Pil(
                      g.name,
                      onTap: () => openPage(
                        context,
                        GenreBrowseScreen(initialSlug: g.slug),
                      ),
                    ),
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
                SizedBox(width: 8),
                _Pil('${daftar.length}', aksen: true),
                Spacer(),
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

  Widget _kepalaEpisode(
    AnimeDetail detail,
    int cocok,
    bool mencari,
    Episode? lanjut,
  ) {
    // Tombol bulat 40dp kepala episode — port `EpisodeAksi` Kotlin.
    Widget tombol(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool aktif = false,
      bool penanda = false,
      bool putar = false,
    }) => Stack(
      children: [
        IconButton(
          tooltip: label,
          onPressed: onTap,
          style: IconButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: aktif
                ? K.accent.withValues(alpha: .34)
                : K.surface,
            fixedSize: const Size(40, 40),
            minimumSize: const Size(40, 40),
            padding: EdgeInsets.zero,
          ),
          icon: Transform.scale(
            scaleY: putar ? -1 : 1,
            child: Icon(icon, size: 20),
          ),
        ),
        if (penanda)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                gradient: K.primaryBrush,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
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
              if (detail.episodes.isNotEmpty) ...[
                tombol(
                  KyoraIcons.download,
                  'Download ${unit.toLowerCase()}s',
                  () => unawaited(_bukaUnduh(detail, lanjut)),
                  penanda: detail.episodes.any(
                    (e) => _sudahTerunduh.contains(e.slug),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              tombol(
                KyoraIcons.apps,
                _kisi ? 'List view' : 'Tampilan kisi',
                () => setState(() => _kisi = !_kisi),
                aktif: _kisi,
              ),
              const SizedBox(width: 8),
              tombol(
                Icons.sort_rounded,
                _newest ? 'Sort by oldest' : 'Sort by newest',
                () => setState(() => _newest = !_newest),
                putar: _newest,
              ),
            ],
          ),
          if (total > 12) ...[
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(
                hintText: 'Cari ${unit.toLowerCase()}…',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _episodeQuery = v),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _bukaUnduh(AnimeDetail detail, Episode? lanjut) async {
    final pesan = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (_) => _SheetUnduh(
        detail: detail,
        awal: lanjut ?? detail.episodes.firstOrNull,
        sudahTerunduh: _sudahTerunduh,
      ),
    );
    if (pesan != null && mounted) message(context, AppFailure(pesan));
  }

  /// Lembar info — port `AnimeInfoSheet` Kotlin: chip ringkas
  /// Tipe/Status/Skor/Kualitas, lalu daftar Detail bergaris kiri dengan
  /// urutan Studio, Season, Rilis, Total Episode, Durasi, Negara, Adaptasi,
  /// Demographic, Theme, Rating Usia, Fans, Credit. Kosong disembunyikan.
  void _showInfo(AnimeDetail detail) {
    final rows = barisInfoDetail(detail);
    const ringkasLabel = {'Tipe', 'Status', 'Skor', 'Kualitas'};
    final ringkas = rows.where((r) => ringkasLabel.contains(r.$1)).toList();
    const urutan = [
      'Studio',
      'Season',
      'Rilis',
      'Total Episode',
      'Durasi',
      'Negara',
      'Adaptasi',
      'Demographic',
      'Theme',
      'Rating Usia',
      'Fans',
      'Credit',
    ];
    final sisa = rows.where((r) => !ringkasLabel.contains(r.$1)).toList()
      ..sort((a, b) {
        int idx(String label) {
          final i = urutan.indexOf(label);
          return i < 0 ? 99 : i;
        }

        return idx(a.$1).compareTo(idx(b.$1));
      });
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _KepalaSheet(
                judul: 'Informasi',
                subjudul: judul(detail.anime),
                ikon: KyoraIcons.info,
              ),
              if (rows.isEmpty)
                const Text(
                  'Data informasi belum tersedia.',
                  style: TextStyle(color: K.muted, fontSize: 12),
                )
              else ...[
                if (ringkas.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (label, nilai) in ringkas)
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: K.elevated,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                label,
                                style: const TextStyle(
                                  color: Color(0x8CFFFFFF),
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                nilai,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],
                if (sisa.isNotEmpty) ...[
                  const Text(
                    'Detail',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < sisa.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            width: 2,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .22),
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sisa[i].$1,
                                  style: const TextStyle(
                                    color: Color(0x80FFFFFF),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  sisa[i].$2,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    height: 19 / 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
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
          color: aksen ? K.violetSoft : const Color(0xE0FFFFFF),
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

/// Kepala sheet — port `SheetHeader` Kotlin: lencana ikon 34 radius 12
/// gradien aksen, judul 15 ExtraBold, subjudul 10.5 redup, X 36 opsional.
class _KepalaSheet extends StatelessWidget {
  const _KepalaSheet({
    required this.judul,
    required this.subjudul,
    required this.ikon,
    this.onTutup,
  });
  final String judul, subjudul;
  final IconData ikon;
  final VoidCallback? onTutup;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            gradient: K.primaryBrush,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(ikon, color: Colors.white, size: 17),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                judul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subjudul,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: K.muted, fontSize: 10.5),
              ),
            ],
          ),
        ),
        if (onTutup != null) ...[
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTutup,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: K.elevated,
                shape: BoxShape.circle,
              ),
              child: const Icon(KyoraIcons.close, color: K.text, size: 18),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Pemilih unduhan — port `DownloadPickerSheet` Kotlin: resolusi dari
/// stream episode acuan (komik: Tajam/Sedang/Hemat), episode/chapter
/// dipilih ketuk atau tahan-geser rentang, yang sudah terunduh tidak
/// bisa dipilih lagi. Antrean lewat [DownloadManager] yang sama;
/// isi chapter komik diambil segar saat tugasnya benar-benar jalan.
class _SheetUnduh extends StatefulWidget {
  const _SheetUnduh({
    required this.detail,
    required this.awal,
    required this.sudahTerunduh,
  });
  final AnimeDetail detail;
  final Episode? awal;
  final Set<String> sudahTerunduh;
  @override
  State<_SheetUnduh> createState() => _SheetUnduhState();
}

class _SheetUnduhState extends State<_SheetUnduh> {
  late final List<Episode> _tersedia;
  late Set<String> _terpilih;
  List<String> _pilihan = const [];
  String _kualitas = '';
  bool _memuatKualitas = true;
  bool _mengantre = false;
  EpisodeVideo? _videoAcuan;
  final ScrollController _scroll = ScrollController();

  bool get _komik => slugKomikUnduh(widget.detail.anime.slug);
  String get _satuan => _komik ? 'chapter' : 'episode';

  // Seleksi rentang tahan-geser (ala galeri, seperti Kotlin).
  int _jangkar = -1;
  int _posisi = -1;
  Set<String> _awalRentang = const {};
  bool _modePilih = true;

  @override
  void initState() {
    super.initState();
    _tersedia = widget.detail.episodes
        .where((e) => !widget.sudahTerunduh.contains(e.slug))
        .toList();
    _terpilih = {
      if (widget.awal != null &&
          _tersedia.any((e) => e.slug == widget.awal!.slug))
        widget.awal!.slug,
    };
    unawaited(_muatKualitas());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _muatKualitas() async {
    if (_komik) {
      // Chapter komik tidak punya stream: kualitasnya Tajam/Sedang/Hemat.
      _pilihan = pilihanKualitasKomik;
      _kualitas = _pilihan.first;
      _memuatKualitas = false;
      return;
    }
    final slug = widget.awal?.slug ?? _tersedia.firstOrNull?.slug;
    if (slug == null || slug.isEmpty) {
      if (mounted) setState(() => _memuatKualitas = false);
      return;
    }
    final app = context.read<AppState>();
    try {
      final video = await app.catalog.episode(slug);
      _videoAcuan = video;
      final streams = semuaStreamUnduh(video, app.serverUtama);
      if (!mounted) return;
      setState(() {
        _pilihan = pilihanKualitasUnduh(streams);
        _kualitas = _pilihan.firstOrNull ?? '';
        _memuatKualitas = false;
      });
    } catch (_) {
      if (mounted) setState(() => _memuatKualitas = false);
    }
  }

  Future<void> _konfirmasi() async {
    if (_mengantre) return;
    setState(() => _mengantre = true);
    final app = context.read<AppState>();
    final anime = widget.detail.anime;
    final dipilih = _tersedia.where((e) => _terpilih.contains(e.slug)).toList();
    var masuk = 0;
    if (_komik) {
      // Isi chapter diambil segar oleh antrean saat tugas jalan;
      // di sini cukup catat chapter + kualitas pilihan.
      for (final e in dipilih) {
        final task = await DownloadManager.instance.enqueueKomik(
          episodeSlug: e.slug,
          animeSlug: anime.slug,
          animeTitle: judul(anime),
          episodeTitle: e.title.isEmpty ? 'Chapter ${e.label}' : e.title,
          episodeNumber: e.label == '—' ? '' : e.label,
          poster: anime.poster,
          quality: _kualitas,
        );
        if (task != null) masuk++;
      }
      if (!mounted) return;
      Navigator.pop(
        context,
        masuk > 0 ? 'Downloading $masuk chapters' : 'Already on this phone',
      );
      return;
    }
    for (final e in dipilih) {
      try {
        final video =
            (e.slug == (widget.awal?.slug ?? _tersedia.firstOrNull?.slug) &&
                _videoAcuan != null)
            ? _videoAcuan!
            : await app.catalog.episode(e.slug);
        final streams = urutStreamUnduh(
          semuaStreamUnduh(video, app.serverUtama),
          _kualitas,
        );
        final task = await DownloadManager.instance.enqueue(
          episodeSlug: e.slug,
          animeSlug: anime.slug,
          animeTitle: judul(anime),
          episodeTitle: 'Episode ${e.label}',
          poster: anime.poster,
          episodeNumber: e.label == '—' ? '' : e.label,
          sources: [
            for (final st in streams)
              DownloadSource(
                quality: _kualitas.isEmpty ? st.quality : _kualitas,
                host: st.provider.isEmpty ? 'Stream utama' : st.provider,
                url: st.url,
                headers: video.headersFor(st),
              ),
          ],
        );
        if (task != null) masuk++;
      } catch (_) {
        // Episode lain tetap dicoba; ringkasan di pesan akhir.
      }
    }
    if (!mounted) return;
    Navigator.pop(
      context,
      masuk > 0 ? 'Downloading $masuk episodes' : 'Already on this phone',
    );
  }

  int _indeksDariY(double y) {
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    // Baris 66 + jarak 8.
    return ((y + offset) / 74).floor();
  }

  void _terapkanRentang() {
    if (_jangkar < 0 || _posisi < 0) return;
    final dari = _jangkar < _posisi ? _jangkar : _posisi;
    final sampai = _jangkar < _posisi ? _posisi : _jangkar;
    final rentang = {
      for (var i = dari; i <= sampai && i < _tersedia.length; i++)
        _tersedia[i].slug,
    };
    setState(() {
      _terpilih = _modePilih
          ? {..._awalRentang, ...rentang}
          : _awalRentang.difference(rentang);
    });
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final semua = _terpilih.length == _tersedia.length && _tersedia.isNotEmpty;
    final aktif =
        _terpilih.isNotEmpty &&
        !_memuatKualitas &&
        !_mengantre &&
        _pilihan.contains(_kualitas);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .8,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _KepalaSheet(
                judul: 'Unduh',
                subjudul: judul(detail.anime),
                ikon: KyoraIcons.download,
                onTutup: () => Navigator.pop(context),
              ),
              if (_tersedia.isEmpty)
                Text(
                  detail.episodes.isEmpty
                      ? 'Belum ada $_satuan.'
                      : 'Semua $_satuan sudah tersimpan di perangkat.',
                  style: TextStyle(color: K.muted, fontSize: 12),
                )
              else ...[
                Row(
                  children: [
                    Icon(KyoraIcons.highQuality, color: K.accent, size: 18),
                    const SizedBox(width: 8),
                    const Text(
                      'Resolusi',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10),
                if (_memuatKualitas)
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: K.accent,
                    ),
                  )
                else if (_pilihan.isEmpty)
                  const Text(
                    '—',
                    style: TextStyle(color: K.muted, fontSize: 14),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final q in _pilihan) ...[
                          _PilKualitas(
                            label: q,
                            aktif: q == _kualitas,
                            onTap: () => setState(() => _kualitas = q),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                if (_komik) ...[
                  const SizedBox(height: 4),
                  Text(
                    keteranganKualitasKomik(_kualitas),
                    style: const TextStyle(color: K.muted, fontSize: 11),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _komik ? 'Chapter' : 'Episode',
                        style: TextStyle(
                          color: K.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        _terpilih = semua
                            ? {}
                            : _tersedia.map((e) => e.slug).toSet();
                      }),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          semua ? 'Batal' : 'Pilih semua',
                          style: TextStyle(
                            color: K.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: GestureDetector(
                    onLongPressStart: (d) {
                      final i = _indeksDariY(d.localPosition.dy);
                      if (i < 0 || i >= _tersedia.length) return;
                      _jangkar = i;
                      _posisi = i;
                      _awalRentang = {..._terpilih};
                      _modePilih = !_awalRentang.contains(_tersedia[i].slug);
                      HapticFeedback.heavyImpact();
                      _terapkanRentang();
                    },
                    onLongPressMoveUpdate: (d) {
                      if (_jangkar < 0) return;
                      // Ambang 35% baris berikutnya, seperti Kotlin.
                      final y =
                          d.localPosition.dy +
                          (_scroll.hasClients ? _scroll.offset : 0);
                      var baru = _posisi;
                      while (baru < _tersedia.length - 1 &&
                          y > (baru + 1) * 74 + 74 * .35) {
                        baru++;
                      }
                      while (baru > 0 && y < baru * 74 - 74 * .35) {
                        baru--;
                      }
                      if (baru != _posisi) {
                        _posisi = baru;
                        HapticFeedback.selectionClick();
                        _terapkanRentang();
                      }
                    },
                    onLongPressEnd: (_) => _jangkar = _posisi = -1,
                    onLongPressCancel: () => _jangkar = _posisi = -1,
                    child: ListView.builder(
                      controller: _scroll,
                      shrinkWrap: true,
                      itemExtent: 74,
                      itemCount: _tersedia.length,
                      itemBuilder: (context, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _BarisPilihUnduh(
                          komik: _komik,
                          episode: _tersedia[i],
                          poster: detail.anime.poster,
                          aktif: _terpilih.contains(_tersedia[i].slug),
                          onTap: () => setState(() {
                            final slug = _tersedia[i].slug;
                            if (!_terpilih.remove(slug)) _terpilih.add(slug);
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: aktif ? () => unawaited(_konfirmasi()) : null,
                  child: Container(
                    height: 56,
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      gradient: aktif ? K.primaryBrush : null,
                      color: aktif ? null : K.elevated,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          KyoraIcons.download,
                          color: aktif ? Colors.white : K.muted,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _terpilih.isNotEmpty
                                ? 'Unduh ${_terpilih.length} $_satuan'
                                : 'Unduh',
                            maxLines: 1,
                            style: TextStyle(
                              color: aktif ? Colors.white : K.muted,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_memuatKualitas || _mengantre)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: K.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pil kualitas — port `PillTab` Kotlin di atas latar KyoraSecondary:
/// min 44, padding 18/11, terpilih gradien + titik putih 7, font 13.
class _PilKualitas extends StatelessWidget {
  const _PilKualitas({
    required this.label,
    required this.aktif,
    required this.onTap,
  });
  final String label;
  final bool aktif;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      constraints: BoxConstraints(minHeight: 44),
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      decoration: BoxDecoration(
        gradient: aktif ? K.primaryBrush : null,
        color: aktif ? null : K.elevated,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (aktif) ...[
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: aktif ? Colors.white : K.muted,
              fontSize: 13,
              fontWeight: aktif ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Baris episode pemilih unduh — persis Kotlin: tinggi 66, radius 16,
/// padding 6, miniatur 16:10 radius 11 + label EP, lingkaran cek 24.
class _BarisPilihUnduh extends StatelessWidget {
  const _BarisPilihUnduh({
    required this.komik,
    required this.episode,
    required this.poster,
    required this.aktif,
    required this.onTap,
  });
  final bool komik;
  final Episode episode;
  final String poster;
  final bool aktif;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: AnimatedContainer(
      duration: Duration(milliseconds: 140),
      height: 66,
      padding: EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: aktif ? K.accent.withValues(alpha: .18) : K.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Poster(poster),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0x99000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 7,
                    bottom: 5,
                    child: Text(
                      '${komik ? 'CH' : 'EP'} ${episode.label}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              episode.title.isEmpty
                  ? '${komik ? 'Chapter' : 'Episode'} ${episode.label}'
                  : episode.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontSize: 12.5,
                height: 17 / 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(width: 8),
          Container(
            width: 24,
            height: 24,
            margin: EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              gradient: aktif ? K.primaryBrush : null,
              color: aktif ? null : K.elevated,
              shape: BoxShape.circle,
            ),
            child: aktif
                ? const Icon(
                    KyoraIcons.checkCircle,
                    color: Colors.white,
                    size: 15,
                  )
                : null,
          ),
        ],
      ),
    ),
  );
}
