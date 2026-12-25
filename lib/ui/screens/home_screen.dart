import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';
import 'search_screen.dart';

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
  final Map<String, Future<CatalogPage>> _sections = {};
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool refresh = false}) {
    final api = context.read<AppState>().catalog;
    for (final action in ['popular', 'recent-updates', 'recommended']) {
      _sections[action] = api.list(action, refresh: refresh);
      // Each section renders its own errors; attach an error listener immediately.
      _sections[action]!.then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {},
      );
    }
  }

  void _open(Anime anime) => openPage(context, DetailScreen(slug: anime.slug));
  Widget _section(
    String action,
    String title,
    String subtitle, {
    bool ranked = false,
  }) => Column(
    children: [
      SectionTitle(
        title,
        subtitle: subtitle,
        onTap: () =>
            openPage(context, CatalogScreen(action: action, title: title)),
      ),
      FutureBuilder<CatalogPage>(
        future: _sections[action],
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StatusPanel(
              title: friendlyError(snapshot.error!),
              onRetry: () => setState(() {
                _sections[action] = context.read<AppState>().catalog.list(
                  action,
                  refresh: true,
                );
              }),
            );
          }
          if (!snapshot.hasData) {
            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: KyoraDimensScope.of(context).paddingLayar,
              ),
              child: const Row(
                children: [
                  Expanded(child: Skeleton(height: 245)),
                  SizedBox(width: 14),
                  Expanded(child: Skeleton(height: 245)),
                ],
              ),
            );
          }
          if (snapshot.data!.items.isEmpty) {
            return const StatusPanel(
              title: 'Belum ada judul di sini',
              icon: Icons.movie_outlined,
              subtitle: 'Tarik halaman untuk memperbarui katalog.',
            );
          }
          return AnimeRail(snapshot.data!.items, onOpen: _open, ranked: ranked);
        },
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final history = <String, WatchEntry>{};
    for (final entry in app.history.where(
      (h) => !h.completed && h.positionMs > 0,
    )) {
      history.putIfAbsent(entry.animeSlug, () => entry);
    }
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _load(refresh: true));
        await Future.wait(
          _sections.values.map(
            (f) => f.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
          ),
        );
      },
      child: ListView(
        key: const PageStorageKey('home'),
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
            child: Row(
              children: [
                const Brand(small: true),
                const Spacer(),
                IconButton(
                  tooltip: 'Buka profil',
                  onPressed: widget.onProfile,
                  icon: CircleAvatar(
                    radius: 17,
                    backgroundColor: K.elevated,
                    backgroundImage: app.user?.avatar.isNotEmpty == true
                        ? NetworkImage(app.user!.avatar)
                        : null,
                    child: app.user?.avatar.isNotEmpty == true
                        ? null
                        : const Icon(Icons.person_outline, size: 20),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 14, pad, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selamat datang, ${app.user?.name.split(' ').first ?? 'Nakama'}',
                  style: const TextStyle(color: K.muted, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  'Mau ke dunia mana?',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 20),
                Semantics(
                  button: true,
                  label: 'Cari anime favoritmu',
                  child: InkWell(
                    onTap: widget.onSearch,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: K.input,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search_rounded, color: K.muted),
                          const SizedBox(width: 12),
                          const Text(
                            'Cari cerita favoritmu…',
                            style: TextStyle(color: K.muted, fontSize: 14),
                          ),
                          const Spacer(),
                          Icon(Icons.tune_rounded, size: 19, color: K.accent),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          FutureBuilder<CatalogPage>(
            future: _sections['popular'],
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data!.items.isEmpty) {
                return snapshot.hasError
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: EdgeInsets.symmetric(horizontal: pad),
                        child: const Skeleton(height: 360),
                      );
              }
              return _Featured(
                snapshot.data!.items.take(3).toList(),
                onOpen: _open,
              );
            },
          ),
          if (history.isNotEmpty) ...[
            const SectionTitle(
              'Lanjutkan ceritamu',
              subtitle: 'Duniamu menunggu.',
            ),
            SizedBox(
              height: 126,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: history.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final entry = history.values.elementAt(index);
                  return SizedBox(
                    width: 300,
                    child: Material(
                      color: K.surface,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _open(entry.anime),
                        child: Row(
                          children: [
                            Poster(
                              entry.poster,
                              width: 82,
                              height: 126,
                              label: entry.animeTitle,
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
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
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      entry.episodeTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: K.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: LinearProgressIndicator(
                                        value: entry.progress,
                                        minHeight: 3,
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
          _section(
            'recent-updates',
            'Baru saja hadir',
            'Episode segar untuk harimu',
          ),
          _section(
            'popular',
            'Sedang jadi favorit',
            'Cerita yang ramai ditonton',
            ranked: true,
          ),
          _section(
            'recommended',
            'Temukan cerita lain',
            'Pilihan dari katalog Kyora',
          ),
          const SizedBox(height: 32),
          const Center(
            child: Text(
              'Selalu ada cerita berikutnya',
              style: TextStyle(color: K.muted, fontSize: 11),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _Featured extends StatefulWidget {
  const _Featured(this.items, {required this.onOpen});
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;
  @override
  State<_Featured> createState() => _FeaturedState();
}

class _FeaturedState extends State<_Featured> {
  final controller = PageController(viewportFraction: .9);
  Timer? timer;
  int index = 0;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    timer?.cancel();
    if (!MediaQuery.disableAnimationsOf(context)) {
      timer = Timer.periodic(const Duration(seconds: 7), (_) {
        if (controller.hasClients &&
            widget.items.length > 1 &&
            mounted &&
            TickerMode.of(context) &&
            (ModalRoute.of(context)?.isCurrent ?? false)) {
          controller.animateToPage(
            (index + 1) % widget.items.length,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 360,
        child: PageView.builder(
          controller: controller,
          itemCount: widget.items.length,
          onPageChanged: (v) => setState(() => index = v),
          itemBuilder: (context, i) {
            final anime = widget.items[i];
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Poster(anime.poster, label: anime.title),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x10000000),
                            Color(0x50000000),
                            Color(0xFF16151D),
                          ],
                          stops: [0, .35, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 20,
                      left: 20,
                      child: Row(
                        children: [
                          const Tag('Pilihan Kyora', accent: true),
                          const SizedBox(width: 8),
                          if (anime.score.isNotEmpty)
                            Tag(
                              'Skor ${anime.score}',
                              icon: Icons.star_rounded,
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 24,
                      left: 22,
                      right: 22,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${anime.type.isEmpty ? 'Anime' : anime.type} · Sub Indo',
                            style: TextStyle(
                              color: K.secondaryText,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Text(
                            anime.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              height: 1.18,
                              letterSpacing: -.8,
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: () => widget.onOpen(anime),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Jelajahi cerita'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
          widget.items.length,
          (i) => AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : K.motion,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 22 : 5,
            height: 5,
            decoration: BoxDecoration(
              color: i == index ? K.accent : K.border,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    ],
  );
}
