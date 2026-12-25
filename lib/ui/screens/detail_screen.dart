import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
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

  void _watch(AnimeDetail detail, Episode episode) =>
      openPage(context, WatchScreen(detail: detail, initialEpisode: episode));
  @override
  Widget build(BuildContext context) => Scaffold(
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
        final detail = snapshot.data!;
        final anime = detail.anime;
        final app = context.watch<AppState>();
        final resume = app.resumeFor(anime.slug);
        final resumeEpisodes = detail.episodes.where(
          (e) => e.slug == resume?.episodeSlug,
        );
        final start = resumeEpisodes.isNotEmpty
            ? resumeEpisodes.first
            : detail.episodes.firstOrNull;
        final episodes = (_newest ? detail.episodes.reversed : detail.episodes)
            .where(
              (e) => '${e.title} ${e.label}'.toLowerCase().contains(
                _episodeQuery.toLowerCase(),
              ),
            )
            .toList();
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                height: 440,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Poster(anime.poster, label: anime.title),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0x88000000),
                            const Color(0x00000000),
                            K.background,
                          ],
                          stops: [0, .32, 1],
                        ),
                      ),
                    ),
                    SafeArea(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Row(
                            children: [
                              _roundButton(
                                Icons.arrow_back_rounded,
                                'Kembali',
                                () => Navigator.pop(context),
                              ),
                              const Spacer(),
                              _roundButton(
                                app.isBookmarked(anime.slug)
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_border_rounded,
                                app.isBookmarked(anime.slug)
                                    ? 'Hapus bookmark'
                                    : 'Simpan bookmark',
                                _bookmarkBusy
                                    ? null
                                    : () async {
                                        setState(() => _bookmarkBusy = true);
                                        try {
                                          await app.toggleBookmark(anime);
                                        } catch (e) {
                                          if (context.mounted) {
                                            message(context, e);
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(
                                              () => _bookmarkBusy = false,
                                            );
                                          }
                                        }
                                      },
                              ),
                              const SizedBox(width: 8),
                              _roundButton(
                                Icons.info_outline_rounded,
                                'Informasi anime',
                                () => _showInfo(detail),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (anime.type.isNotEmpty)
                                Tag(anime.type, accent: true),
                              if (anime.score.isNotEmpty)
                                Tag(
                                  'Skor ${anime.score}',
                                  icon: Icons.star_rounded,
                                ),
                              if (anime.status.isNotEmpty) Tag(anime.status),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            anime.title,
                            style: Theme.of(
                              context,
                            ).textTheme.headlineLarge?.copyWith(fontSize: 30),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            [
                              textOf(detail.metadata['studio']),
                              textOf(detail.metadata['season']),
                              textOf(detail.metadata['duration']),
                            ].where((s) => s.isNotEmpty).join('  ·  '),
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: start == null
                        ? null
                        : () => _watch(detail, start),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      start == null
                          ? 'Episode belum tersedia'
                          : resumeEpisodes.isNotEmpty
                          ? 'Lanjutkan · Episode ${start.label}'
                          : 'Mulai menonton',
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Di balik ceritanya',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      detail.synopsis.isEmpty
                          ? 'Sinopsis belum tersedia untuk judul ini.'
                          : detail.synopsis.replaceAll(RegExp(r'<[^>]*>'), ''),
                      maxLines: _expanded ? null : 4,
                      overflow: _expanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.muted,
                        fontSize: 14,
                        height: 1.8,
                      ),
                    ),
                    if (detail.synopsis.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => _expanded = !_expanded),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        child: Text(
                          _expanded ? 'Ringkas sinopsis' : 'Baca selengkapnya',
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: detail.genres
                          .map((g) => Chip(label: Text(g.name)))
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SectionTitle(
                'Pilih episode',
                subtitle: '${detail.episodes.length} episode tersedia',
                action: _newest ? 'Terbaru' : 'Terlama',
                onTap: () => setState(() => _newest = !_newest),
              ),
            ),
            if (detail.episodes.length > 12)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'Cari nomor episode',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (v) => setState(() => _episodeQuery = v),
                  ),
                ),
              ),
            if (episodes.isEmpty)
              const SliverToBoxAdapter(
                child: StatusPanel(
                  title: 'Belum ada episode',
                  subtitle: 'Coba lagi nanti atau ubah pencarian episode.',
                  icon: Icons.video_library_outlined,
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SliverList.builder(
                itemCount: episodes.length,
                itemBuilder: (context, i) {
                  final episode = episodes[i];
                  final entry = app.entryFor(episode.slug);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: entry == null
                          ? K.surface
                          : K.accent.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _watch(detail, episode),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: K.elevated,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  episode.label,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: K.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Episode ${episode.label}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                    Text(
                                      entry == null
                                          ? 'Siap untuk ditonton'
                                          : entry.completed
                                          ? 'Sudah ditonton'
                                          : 'Lanjutkan tontonan',
                                      style: const TextStyle(
                                        color: K.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                    if (entry != null && !entry.completed) ...[
                                      const SizedBox(height: 7),
                                      LinearProgressIndicator(
                                        value: entry.progress,
                                        minHeight: 2,
                                        backgroundColor: K.border,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Icon(
                                entry?.completed == true
                                    ? Icons.check_circle_rounded
                                    : Icons.play_arrow_rounded,
                                color: entry?.completed == true
                                    ? K.success
                                    : K.accent,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_related.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SectionTitle('Masih satu dunia')),
              SliverToBoxAdapter(
                child: AnimeRail(
                  _related,
                  onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
                ),
              ),
            ],
            if (_recommendations.isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: SectionTitle('Cerita berikutnya'),
              ),
              SliverToBoxAdapter(
                child: AnimeRail(
                  _recommendations,
                  onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        );
      },
    ),
  );
  Widget _roundButton(IconData icon, String label, VoidCallback? onTap) =>
      IconButton.filled(
        tooltip: label,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: .65),
          foregroundColor: Colors.white,
        ),
        icon: Icon(icon, size: 21),
      );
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
