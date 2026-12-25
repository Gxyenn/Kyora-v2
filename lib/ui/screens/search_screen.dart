import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

const String _kunciRiwayatCari = 'kyora_search_recent';

/// Pencarian & jelajah genre — port `SearchScreen.kt`.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;
  late Future<List<Genre>> _genres;
  List<String> _recent = [];
  List<Anime> _items = [];
  String _query = '', _genre = '', _genreName = '';
  String? _error;
  bool _loading = false;
  int _next = 0, _request = 0;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _genres = app.catalog.genres();
    _recent = (app.preferences.getStringList(_kunciRiwayatCari) ?? [])
        .where((s) => s.trim().isNotEmpty)
        .toList();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) _fetch(more: true);
    });
  }

  Future<void> _simpanTerakhir(String kata) async {
    final bersih = kata.trim();
    if (bersih.length < 2 || !mounted) return;
    final baru = [
      bersih,
      ..._recent.where((s) => s.toLowerCase() != bersih.toLowerCase()),
    ].take(8).toList();
    setState(() => _recent = baru);
    await context.read<AppState>().preferences.setStringList(
      _kunciRiwayatCari,
      baru,
    );
  }

  Future<void> _hapusTerakhir() async {
    setState(() => _recent = []);
    await context.read<AppState>().preferences.remove(_kunciRiwayatCari);
  }

  void _changed(String value) {
    _debounce?.cancel();
    // Batalkan segera agar respons lama yang telat selesai tidak menimpa layar.
    _request++;
    final bersih = value.trim();
    setState(() {
      _query = bersih;
      _items = [];
      _error = null;
      _next = 0;
      _loading = bersih.length >= 2 || (bersih.isEmpty && _genre.isNotEmpty);
    });
    if (bersih.isEmpty && _genre.isEmpty) return;
    if (bersih.isNotEmpty && bersih.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 450), () => _fetch());
  }

  void _pilihTerakhir(String kata) {
    _debounce?.cancel();
    _text.value = TextEditingValue(
      text: kata,
      selection: TextSelection.collapsed(offset: kata.length),
    );
    setState(() {
      _query = kata;
      _genre = '';
      _genreName = '';
    });
    _fetch();
  }

  Future<void> _fetch({bool more = false}) async {
    if (more && (_loading || _next == 0)) return;
    if ((_query.isEmpty || _query.length < 2) && _genre.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final id = ++_request;
    final kataDicari = _query;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _items = [];
    });
    try {
      final pakaiKata = kataDicari.length >= 2;
      final result = await context.read<AppState>().catalog.list(
        pakaiKata ? 'search' : 'genre/${Uri.encodeComponent(_genre)}',
        page: more ? _next : 1,
        query: pakaiKata ? kataDicari : null,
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
      if (!more && pakaiKata && result.items.isNotEmpty) {
        unawaited(_simpanTerakhir(kataDicari));
      }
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
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final browsing = _query.isEmpty && _genre.isEmpty;
    final terlaluPendek = _query.isNotEmpty && _query.length < 2;
    final judulHasil = _query.length >= 2
        ? 'Hasil untuk “$_query”'
        : 'Genre $_genreName';

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          _SearchField(
            controller: _text,
            loading: _loading,
            hasText: _text.text.isNotEmpty,
            onChanged: _changed,
            onClear: () {
              _text.clear();
              _changed('');
            },
            onSubmitted: () {
              _debounce?.cancel();
              if (_query.length >= 2) {
                _simpanTerakhir(_query);
                _fetch();
              }
            },
          ),
          if (_genre.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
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
          const SizedBox(height: 12),
          Expanded(
            child: browsing
                ? ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      if (_recent.isNotEmpty) ...[
                        _RecentSearches(
                          items: _recent,
                          onPick: _pilihTerakhir,
                          onClear: _hapusTerakhir,
                        ),
                        const SizedBox(height: 22),
                      ],
                      const Text(
                        'Jelajah genre',
                        style: TextStyle(
                          color: K.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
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
                            return const Skeleton(height: 160);
                          }
                          if (snapshot.data!.isEmpty) {
                            return const StatusPanel(
                              title: 'Genre belum tersedia',
                              icon: Icons.explore_outlined,
                            );
                          }
                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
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
                          );
                        },
                      ),
                      if (_recent.isEmpty) ...[
                        const SizedBox(height: 28),
                        const StatusPanel(
                          title: 'Cari anime favoritmu',
                          icon: Icons.search_rounded,
                          subtitle:
                              'Ketik judul di atas atau pilih salah satu genre.',
                        ),
                      ],
                    ],
                  )
                : terlaluPendek
                ? const StatusPanel(
                    title: 'Mencari…',
                    subtitle: 'Ketik minimal 2 huruf.',
                    icon: Icons.search_rounded,
                  )
                : _loading && _items.isEmpty
                ? ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          judulHasil,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const AnimeListSkeleton(count: 6),
                    ],
                  )
                : _error != null && _items.isEmpty
                ? StatusPanel(title: _error!, onRetry: _fetch)
                : _items.isEmpty
                ? StatusPanel(
                    title: 'Anime tidak ditemukan',
                    icon: Icons.search_off_rounded,
                    subtitle: 'Coba kata kunci lain, misalnya “naruto”.',
                    onRetry: _next > 0 ? () => _fetch(more: true) : null,
                    action: 'Cari di halaman berikutnya',
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: _items.length + 2,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  judulHasil,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: K.text,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                '${_items.length} judul',
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      if (index == _items.length + 1) {
                        if (_error != null) {
                          return StatusPanel(
                            title: _error!,
                            onRetry: () => _fetch(more: true),
                          );
                        }
                        if (_loading) {
                          return const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: KyoraFaceLoading(size: 30)),
                          );
                        }
                        if (_next > 0) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Center(
                              child: OutlinedButton(
                                onPressed: () => _fetch(more: true),
                                child: const Text('Muat lebih banyak'),
                              ),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      }
                      final anime = _items[index - 1];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AnimeListRow(
                          anime: anime,
                          onTap: () =>
                              openPage(context, DetailScreen(slug: anime.slug)),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Kolom input 56 dp bersudut 16 dp — port `SearchField` di `SearchScreen.kt`.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.loading,
    required this.hasText,
    required this.onChanged,
    required this.onClear,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool loading;
  final bool hasText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) => Container(
    height: 56,
    padding: const EdgeInsets.only(left: 14, right: 8),
    decoration: BoxDecoration(
      color: const Color(0x14FFFFFF),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 22,
          height: 22,
          child: Center(
            child: loading
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: K.accent,
                    ),
                  )
                : Icon(Icons.search_rounded, color: K.accent, size: 21),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            onSubmitted: (_) => onSubmitted(),
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: K.text, fontSize: 15.5),
            decoration: const InputDecoration(
              hintText: 'Cari judul anime…',
              hintStyle: TextStyle(color: K.muted, fontSize: 15),
              filled: false,
              isCollapsed: true,
              contentPadding: EdgeInsets.symmetric(vertical: 14),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
        if (hasText)
          Semantics(
            button: true,
            label: 'Hapus pencarian',
            child: GestureDetector(
              onTap: onClear,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0x1AFFFFFF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.close_rounded, color: K.text, size: 16),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Riwayat pencarian terakhir — port `RecentSearches` di `SearchScreen.kt`.
class _RecentSearches extends StatelessWidget {
  const _RecentSearches({
    required this.items,
    required this.onPick,
    required this.onClear,
  });

  final List<String> items;
  final ValueChanged<String> onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Pencarian terakhir',
              style: TextStyle(
                color: K.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onClear,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                'Hapus',
                style: TextStyle(
                  color: K.accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final kata in items)
            Material(
              color: const Color(0x14FFFFFF),
              borderRadius: BorderRadius.circular(50),
              child: InkWell(
                borderRadius: BorderRadius.circular(50),
                onTap: () => onPick(kata),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        size: 13,
                        color: K.muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        kata,
                        maxLines: 1,
                        style: const TextStyle(color: K.text, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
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
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: KyoraFaceLoading(size: 30),
                    ),
                  )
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
