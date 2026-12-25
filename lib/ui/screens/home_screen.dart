import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';
import 'global_chat_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';

const int _heroSlides = 3;
const Duration _heroInterval = Duration(milliseconds: 5200);

/// Beranda Kyora — port `HomeScreen.kt`.
///
/// Header akun (avatar + nama + angka riwayat/bookmark), kolom pencarian pil
/// dengan tombol "Cari", hero populer bergiliran (`FeaturedBrowseCard`),
/// lanjutkan tontonan, pil genre + lembar semua genre, seksi Update Terbaru
/// (`ongoing`), dan daftar Selesai Tayang (`completed`).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onSearch,
    required this.onProfile,
  });
  final VoidCallback onSearch, onProfile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Anime> _ongoing = [];
  List<Anime> _completed = [];
  List<Genre> _genres = [];
  bool _loadingOngoing = true;
  bool _loadingCompleted = true;
  String? _errorOngoing;
  String? _errorCompleted;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) async {
    final api = context.read<AppState>().catalog;
    if (!refresh) {
      setState(() {
        if (_ongoing.isEmpty) _loadingOngoing = true;
        if (_completed.isEmpty) _loadingCompleted = true;
        _errorOngoing = null;
        _errorCompleted = null;
      });
    }
    await Future.wait([
      () async {
        try {
          final res = await api.list('ongoing', refresh: refresh);
          if (!mounted) return;
          setState(() {
            _ongoing = res.items;
            _errorOngoing = null;
            _loadingOngoing = false;
          });
        } catch (e) {
          if (!mounted) return;
          setState(() {
            if (_ongoing.isEmpty) _errorOngoing = friendlyError(e);
            _loadingOngoing = false;
          });
        }
      }(),
      () async {
        try {
          final res = await api.list('completed', refresh: refresh);
          if (!mounted) return;
          setState(() {
            _completed = res.items;
            _errorCompleted = null;
            _loadingCompleted = false;
          });
        } catch (e) {
          if (!mounted) return;
          setState(() {
            if (_completed.isEmpty) _errorCompleted = friendlyError(e);
            _loadingCompleted = false;
          });
        }
      }(),
      () async {
        try {
          final g = await api.genres();
          if (!mounted) return;
          setState(() => _genres = g);
        } catch (_) {}
      }(),
    ]);
  }

  void _open(Anime anime) => openPage(context, DetailScreen(slug: anime.slug));

  void _openChat() => openPage(context, const GlobalChatScreen());

  void _openGenre(Genre g) => openPage(
    context,
    CatalogScreen(
      action: 'genre/${Uri.encodeComponent(g.slug)}',
      title: g.name,
    ),
  );

  void _showAllGenres() {
    if (_genres.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      builder: (sheetCtx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              Text(
                'Semua Genre',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                '${_genres.length} genre tersedia',
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  for (final g in _genres)
                    _GenrePill(
                      label: g.name,
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _openGenre(g);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final resumeMap = <String, WatchEntry>{};
    for (final entry in app.history.where(
      (h) => !h.completed && h.positionMs > 0,
    )) {
      resumeMap.putIfAbsent(entry.animeSlug, () => entry);
    }
    final heroItems = _ongoing.take(_heroSlides).toList();
    final ongoingUnik = {for (final a in _ongoing) a.slug: a}.values.toList();
    final selesaiUnik = {
      for (final a in _completed) a.slug: a,
    }.values.take(10).toList();

    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView(
        key: const PageStorageKey('home'),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 16),
            child: _HomeHeader(
              user: app.user,
              historyCount: app.history.map((e) => e.animeSlug).toSet().length,
              bookmarkCount: app.bookmarks.length,
              onProfile: widget.onProfile,
              onCollection: () => openPage(context, const CollectionScreen()),
              onChat: _openChat,
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
            child: _KyoraSearchBar(onTap: widget.onSearch),
          ),
          if (heroItems.isNotEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: _PopularHeroCarousel(items: heroItems, onOpen: _open),
            )
          else if (_loadingOngoing)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: const Skeleton(height: 212),
            ),
          if (resumeMap.isNotEmpty) ...[
            SectionTitle(
              'Lanjutkan tontonan',
              action: 'Riwayat',
              onTap: () =>
                  openPage(context, const CollectionScreen(history: true)),
            ),
            SizedBox(
              height: 118,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: resumeMap.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final entry = resumeMap.values.elementAt(index);
                  return SizedBox(
                    width: 288,
                    child: Material(
                      color: K.surface,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _open(entry.anime),
                        child: Row(
                          children: [
                            Poster(
                              entry.poster,
                              width: 78,
                              height: 118,
                              label: entry.animeTitle,
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      entry.animeTitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      entry.episodeTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: K.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: entry.progress,
                                        minHeight: 3.5,
                                        color: K.accent,
                                        backgroundColor: K.border,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Icon(
                                Icons.play_circle_fill_rounded,
                                color: K.accent,
                                size: 26,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          if (_genres.isNotEmpty) ...[
            SectionTitle('Genre', action: 'Semua', onTap: _showAllGenres),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  _GenrePill(
                    label: 'Semua Genre',
                    unggulan: true,
                    icon: Icons.grid_view_rounded,
                    onTap: _showAllGenres,
                  ),
                  for (final g in _genres.take(8))
                    _GenrePill(label: g.name, onTap: () => _openGenre(g)),
                ],
              ),
            ),
          ],
          SectionTitle(
            'Update Terbaru',
            onTap: () => openPage(
              context,
              const CatalogScreen(action: 'ongoing', title: 'Update Terbaru'),
            ),
          ),
          if (_loadingOngoing && ongoingUnik.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: const Row(
                children: [
                  Expanded(child: Skeleton(height: 230)),
                  SizedBox(width: 14),
                  Expanded(child: Skeleton(height: 230)),
                ],
              ),
            )
          else if (_errorOngoing != null && ongoingUnik.isEmpty)
            StatusPanel(
              title: _errorOngoing!,
              onRetry: () => _load(refresh: true),
            )
          else if (ongoingUnik.isEmpty)
            const StatusPanel(
              title: 'Belum ada data',
              icon: Icons.movie_outlined,
            )
          else
            AnimeRail(ongoingUnik.take(18).toList(), onOpen: _open),
          SectionTitle(
            'Selesai Tayang',
            onTap: () => openPage(
              context,
              const CatalogScreen(action: 'completed', title: 'Selesai Tayang'),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: _loadingCompleted && selesaiUnik.isEmpty
                ? const AnimeListSkeleton(count: 4)
                : _errorCompleted != null && selesaiUnik.isEmpty
                ? StatusPanel(
                    title: _errorCompleted!,
                    onRetry: () => _load(refresh: true),
                  )
                : selesaiUnik.isEmpty
                ? const StatusPanel(
                    title: 'Belum ada data',
                    icon: Icons.movie_outlined,
                  )
                : Column(
                    children: [
                      for (final anime in selesaiUnik)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AnimeListRow(
                            anime: anime,
                            onTap: () => _open(anime),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Header beranda — port `HomeHeader` di `HomeScreen.kt`.
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.user,
    required this.historyCount,
    required this.bookmarkCount,
    required this.onProfile,
    required this.onCollection,
    required this.onChat,
  });

  final UserProfile? user;
  final int historyCount;
  final int bookmarkCount;
  final VoidCallback onProfile;
  final VoidCallback onCollection;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final nama = (user?.name.trim().isNotEmpty ?? false)
        ? user!.name.trim()
        : 'Kyora';
    final punyaFoto = user?.avatar.isNotEmpty ?? false;

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onProfile,
            child: Row(
              children: [
                punyaFoto
                    ? CircleAvatar(
                        radius: 19,
                        backgroundColor: K.elevated,
                        backgroundImage: NetworkImage(user!.avatar),
                      )
                    : const KyoraFaceAvatar(size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          _MiniStat(
                            icon: Icons.history_rounded,
                            label: '$historyCount',
                          ),
                          const SizedBox(width: 10),
                          _MiniStat(
                            icon: Icons.bookmark_rounded,
                            label: '$bookmarkCount',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Obrolan global',
          onPressed: onChat,
          icon: const Icon(
            Icons.forum_outlined,
            size: 21,
            color: K.text,
          ),
        ),
        IconButton(
          tooltip: 'Koleksi tersimpan',
          onPressed: onCollection,
          icon: const Icon(Icons.bookmarks_outlined, size: 21, color: K.text),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 12, color: K.muted),
      const SizedBox(width: 3),
      Text(
        label,
        style: const TextStyle(
          color: K.muted,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

/// Kolom pencarian beranda — port `KyoraSearchBar` di `HomeScreen.kt`.
class _KyoraSearchBar extends StatelessWidget {
  const _KyoraSearchBar({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Cari anime, genre, atau judul',
    child: Material(
      color: const Color(0x14FFFFFF),
      borderRadius: BorderRadius.circular(50),
      child: InkWell(
        borderRadius: BorderRadius.circular(50),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.only(left: 18, right: 6, top: 6, bottom: 6),
          child: Row(
            children: [
              Icon(Icons.search_rounded, color: K.accent, size: 20),
              const SizedBox(width: 11),
              const Expanded(
                child: Text(
                  'Cari anime, genre, atau judul…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: K.muted, fontSize: 13),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: K.primaryBrush,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Text(
                  'Cari',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Satu pil genre — port `GenrePill` di `HomeScreen.kt`.
class _GenrePill extends StatelessWidget {
  const _GenrePill({
    required this.label,
    required this.onTap,
    this.icon,
    this.unggulan = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool unggulan;

  @override
  Widget build(BuildContext context) {
    final warna = unggulan ? K.accent : K.text.withValues(alpha: 0.95);
    return Material(
      color: const Color(0x12FFFFFF),
      borderRadius: BorderRadius.circular(50),
      child: InkWell(
        borderRadius: BorderRadius.circular(50),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 11, 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: K.accent),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: warna,
                  fontSize: 12.5,
                  fontWeight: unggulan ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 14,
                color: unggulan
                    ? K.accent.withValues(alpha: 0.85)
                    : K.muted.withValues(alpha: 0.85),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hero bergiliran — port `PopularHeroCarousel` & `FeaturedBrowseCard` Kotlin.
class _PopularHeroCarousel extends StatefulWidget {
  const _PopularHeroCarousel({required this.items, required this.onOpen});
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;

  @override
  State<_PopularHeroCarousel> createState() => _PopularHeroCarouselState();
}

class _PopularHeroCarouselState extends State<_PopularHeroCarousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;
  bool _tickerAktif = true;
  bool _ruteAktif = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerAktif = TickerMode.of(context);
    _ruteAktif = ModalRoute.of(context)?.isCurrent ?? false;
    _timer?.cancel();
    if (!MediaQuery.disableAnimationsOf(context) && widget.items.length > 1) {
      _timer = Timer.periodic(_heroInterval, (_) {
        if (_controller.hasClients && mounted && _tickerAktif && _ruteAktif) {
          _controller.animateToPage(
            (_index + 1) % widget.items.length,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeInOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 212,
        child: PageView.builder(
          controller: _controller,
          itemCount: widget.items.length,
          onPageChanged: (v) => setState(() => _index = v),
          itemBuilder: (context, i) {
            final anime = widget.items[i];
            return _FeaturedBrowseCard(
              anime: anime,
              label: 'BARU #${i + 1}',
              onTap: () => widget.onOpen(anime),
            );
          },
        ),
      ),
      if (widget.items.length > 1) ...[
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.items.length, (i) {
            final active = i == _index;
            return GestureDetector(
              onTap: () => _controller.animateToPage(
                i,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
              ),
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 360),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active ? K.accent : K.muted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            );
          }),
        ),
      ],
    ],
  );
}

class _FeaturedBrowseCard extends StatelessWidget {
  const _FeaturedBrowseCard({
    required this.anime,
    required this.label,
    required this.onTap,
  });

  final Anime anime;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Material(
      color: K.latarTengah,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (anime.poster.isNotEmpty)
              Opacity(
                opacity: 0.45,
                child: Transform.scale(
                  scale: 1.15,
                  child: Poster(anime.poster, label: anime.title),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.25),
                    Colors.black.withValues(alpha: 0.62),
                    Colors.black.withValues(alpha: 0.90),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 120,
                      height: 184,
                      child: Poster(
                        anime.poster,
                        width: 120,
                        height: 184,
                        label: anime.title,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: K.gold.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            label,
                            style: const TextStyle(
                              color: K.gold,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          anime.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            height: 22 / 17,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (anime.episode.isNotEmpty)
                              Tag(
                                anime.episode.toLowerCase().contains('ep')
                                    ? anime.episode
                                    : 'Ep ${anime.episode}',
                                accent: true,
                              ),
                            if (anime.score.isNotEmpty)
                              Tag(anime.score, icon: Icons.star_rounded),
                            if (anime.type.isNotEmpty) Tag(anime.type),
                          ],
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: K.primaryBrush,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Tonton',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
