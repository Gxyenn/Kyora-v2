import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  late Future<List<Genre>> _genres;
  List<Anime> _items = [];
  String _query = '', _genre = '', _genreName = '';
  String? _error;
  bool _loading = false;
  int _next = 0, _request = 0;
  @override
  void initState() {
    super.initState();
    _genres = context.read<AppState>().catalog.genres();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) _fetch(more: true);
    });
  }

  void _changed(String value) {
    _debounce?.cancel();
    // Invalidate immediately, not after debounce: an old response must not win.
    _request++;
    setState(() {
      _query = value.trim();
      _items = [];
      _error = null;
      _next = 0;
      _loading = _query.isNotEmpty || _genre.isNotEmpty;
    });
    _debounce = Timer(const Duration(milliseconds: 450), () => _fetch());
  }

  Future<void> _fetch({bool more = false}) async {
    if (more && (_loading || _next == 0)) return;
    if (_query.isEmpty && _genre.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _items = [];
    });
    try {
      final result = await context.read<AppState>().catalog.list(
        _query.isNotEmpty ? 'search' : 'genre/${Uri.encodeComponent(_genre)}',
        page: more ? _next : 1,
        query: _query.isEmpty ? null : _query,
      );
      if (!mounted || id != _request) return;
      setState(() {
        final unique = {
          for (final a in [..._items, ...result.items]) a.slug: a,
        };
        _items = unique.values.toList();
        _next = result.nextPage;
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

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final browsing = _query.isEmpty && _genre.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Temukan duniamu.',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Dari satu judul, ke cerita favorit berikutnya.',
                style: TextStyle(color: K.muted, fontSize: 13),
              ),
              const SizedBox(height: 22),
              TextField(
                controller: _text,
                onChanged: _changed,
                onSubmitted: (_) {
                  _debounce?.cancel();
                  _fetch();
                },
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'Cari anime',
                  hintText: 'Judul anime yang kamu cari',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _text.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Hapus pencarian',
                          onPressed: () {
                            _text.clear();
                            _changed('');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              if (_genre.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: InputChip(
                    label: Text(_genreName),
                    onDeleted: () {
                      setState(() {
                        _genre = '';
                        _genreName = '';
                      });
                      _fetch();
                    },
                  ),
                ),
              if (!browsing)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    _loading && _items.isEmpty
                        ? 'Mencari cerita…'
                        : '${_items.length} judul ditemukan',
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: browsing
              ? ListView(
                  children: [
                    const SectionTitle(
                      'Jelajah genre',
                      subtitle: 'Pilih suasana ceritamu',
                    ),
                    FutureBuilder<List<Genre>>(
                      future: _genres,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return StatusPanel(
                            title: friendlyError(snapshot.error!),
                            onRetry: () => setState(() {
                              _genres = context
                                  .read<AppState>()
                                  .catalog
                                  .genres();
                            }),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(24),
                            child: Skeleton(height: 250),
                          );
                        }
                        if (snapshot.data!.isEmpty) {
                          return const StatusPanel(
                            title: 'Genre belum tersedia',
                            icon: Icons.explore_outlined,
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: snapshot.data!
                                .map(
                                  (genre) => ActionChip(
                                    label: Text(genre.name),
                                    onPressed: () {
                                      setState(() {
                                        _genre = genre.slug;
                                        _genreName = genre.name;
                                      });
                                      _fetch();
                                    },
                                  ),
                                )
                                .toList(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 32),
                    const StatusPanel(
                      title: 'Ada cerita untuk setiap suasana.',
                      icon: Icons.travel_explore_rounded,
                      subtitle:
                          'Cari judul atau pilih genre untuk mulai menjelajah.',
                    ),
                  ],
                )
              : _items.isEmpty
              ? _loading
                    ? const LoadingPage()
                    : _error != null
                    ? StatusPanel(title: _error!, onRetry: _fetch)
                    : StatusPanel(
                        title: 'Belum ketemu ceritanya',
                        icon: Icons.search_off_rounded,
                        subtitle:
                            'Coba kata kunci yang lebih singkat atau pilih genre lain.',
                        onRetry: _next > 0 ? () => _fetch(more: true) : null,
                        action: 'Cari di halaman berikutnya',
                      )
              : AnimeGrid(
                  _items,
                  controller: _scroll,
                  onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
                  footer: _error != null
                      ? StatusPanel(
                          title: _error!,
                          onRetry: () => _fetch(more: true),
                        )
                      : _loading
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: CircularProgressIndicator(),
                          ),
                        )
                      : _next > 0
                      ? Center(
                          child: OutlinedButton(
                            onPressed: () => _fetch(more: true),
                            child: const Text('Muat lebih banyak'),
                          ),
                        )
                      : null,
                ),
        ),
      ],
    );
  }
}

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.action, required this.title});
  final String action, title;
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  List<Anime> items = [];
  bool loading = false;
  String? error;
  int next = 1;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (loading || next == 0) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final page = await context.read<AppState>().catalog.list(
        widget.action,
        page: next,
      );
      if (!mounted) return;
      setState(() {
        items = {
          for (final a in [...items, ...page.items]) a.slug: a,
        }.values.toList();
        next = page.nextPage;
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = friendlyError(e);
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: items.isEmpty && loading
        ? const LoadingPage()
        : items.isEmpty && error != null
        ? StatusPanel(title: error!, onRetry: _load)
        : items.isEmpty
        ? StatusPanel(
            title: 'Belum ada judul di halaman ini',
            icon: Icons.movie_outlined,
            onRetry: next > 0 ? _load : null,
            action: 'Halaman berikutnya',
          )
        : AnimeGrid(
            items,
            onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
            footer: error != null
                ? StatusPanel(title: error!, onRetry: _load)
                : loading
                ? const Center(child: CircularProgressIndicator())
                : next > 0
                ? Center(
                    child: OutlinedButton(
                      onPressed: _load,
                      child: const Text('Muat lebih banyak'),
                    ),
                  )
                : null,
          ),
  );
}
