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

const _browseTabs = [
  ('ongoing', 'Sedang tayang'),
  ('popular', 'Populer'),
  ('completed', 'Selesai'),
];

/// Jelajahi — port `BrowseScreen.kt`: tab katalog, genre, dan pencarian.
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});
  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  final ScrollController _scroll = ScrollController();
  late Future<List<Genre>> _genres;
  String _action = 'ongoing';
  String _genre = '';
  String _genreName = '';
  List<Anime> _items = [];
  String? _error;
  bool _loading = true;
  int _next = 0;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _genres = context.read<AppState>().catalog.genres();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) _load(more: true);
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loading || _next == 0)) return;
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _items = [];
    });
    try {
      final action = _genre.isNotEmpty
          ? 'genre/${Uri.encodeComponent(_genre)}'
          : _action;
      final result = await context.read<AppState>().catalog.list(
        action,
        page: more ? _next : 1,
        refresh: !more,
      );
      if (!mounted || id != _request) return;
      setState(() {
        final unique = {
          for (final a in [..._items, ...result.items]) a.slug: a,
        };
        _items = unique.values.toList();
        _next = result.hasNext ? result.nextPage : 0;
        _loading = false;
      });
    } catch (e) {
      if (mounted && id == _request) {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
        });
      }
    }
  }

  void _pilihTab(String action) {
    if (_action == action && _genre.isEmpty) return;
    setState(() {
      _action = action;
      _genre = '';
      _genreName = '';
      _next = 0;
    });
    _load();
  }

  void _pilihGenre(Genre? genre) {
    setState(() {
      _genre = genre?.slug ?? '';
      _genreName = genre?.name ?? '';
      _next = 0;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Jelajahi',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              const Text(
                'Temukan cerita baru dari katalog Kyora.',
                style: TextStyle(color: K.muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openPage(
                  context,
                  const Scaffold(body: SafeArea(child: SearchScreen())),
                ),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: K.input,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 20, color: K.accent),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Cari anime, genre, atau judul…',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: K.muted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 36,
                child: FutureBuilder<List<Genre>>(
                  future: _genres,
                  builder: (context, snapshot) {
                    final list = snapshot.data ?? const <Genre>[];
                    return ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _BrowseChip(
                          label: 'Semua',
                          selected: _genre.isEmpty,
                          onTap: () => _pilihGenre(null),
                        ),
                        for (final genre in list)
                          _BrowseChip(
                            label: genre.name,
                            selected: _genre == genre.slug,
                            onTap: () => _pilihGenre(genre),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final tab in _browseTabs) ...[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _BrowseChip(
                          label: tab.$2,
                          selected: _genre.isEmpty && _action == tab.$1,
                          onTap: () => _pilihTab(tab.$1),
                          expand: true,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (_genre.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Genre $_genreName',
                  style: const TextStyle(
                    color: K.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ],
          ),
        ),
        Expanded(child: _buildBody(pad)),
      ],
    );
  }

  Widget _buildBody(double pad) {
    if (_loading && _items.isEmpty) {
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
        children: const [AnimeListSkeleton(count: 6)],
      );
    }
    if (_error != null && _items.isEmpty) {
      return StatusPanel(
        title: _error!,
        onRetry: () => _load(),
      );
    }
    if (_items.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada judul di sini',
        subtitle: 'Coba tab atau genre lain, atau tarik untuk memperbarui.',
        icon: Icons.movie_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.separated(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
        itemCount: _items.length + (_loading ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i >= _items.length) {
            return const Skeleton(height: 112);
          }
          final anime = _items[i];
          return AnimeListRow(
            anime: anime,
            onTap: () => openPage(context, DetailScreen(slug: anime.slug)),
          );
        },
      ),
    );
  }
}

class _BrowseChip extends StatelessWidget {
  const _BrowseChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.expand = false,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final chip = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? K.pilihanBrush : K.elevated,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? K.text : K.secondaryText,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
    if (!expand) {
      return Padding(padding: const EdgeInsets.only(right: 8), child: chip);
    }
    return chip;
  }
}
