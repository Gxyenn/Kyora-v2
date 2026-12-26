import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../kyora_icons.dart';
import 'detail_screen.dart';

const String _kunciRiwayatCari = 'kyora_search_recent';

/// Pencarian anime — port `SearchScreen.kt`.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;
  List<String> _recent = [];
  List<Anime> _items = [];
  String _query = '';
  String? _error;
  bool _loading = false;
  int _next = 0, _request = 0;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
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

  Future<void> _hapusTerakhir([String? kata]) async {
    final baru = kata == null
        ? <String>[]
        : _recent.where((s) => s != kata).toList();
    setState(() => _recent = baru);
    await context.read<AppState>().preferences.setStringList(
      _kunciRiwayatCari,
      baru,
    );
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
      _loading = bersih.length >= 2;
    });
    if (bersih.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 450), () => _fetch());
  }

  void _pilihTerakhir(String kata) {
    _debounce?.cancel();
    _text.value = TextEditingValue(
      text: kata,
      selection: TextSelection.collapsed(offset: kata.length),
    );
    setState(() => _query = kata);
    _fetch();
  }

  Future<void> _fetch({bool more = false}) async {
    if (more && (_loading || _next == 0)) return;
    if (_query.length < 2) {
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
      final result = await context.read<AppState>().catalog.list(
        'search',
        page: more ? _next : 1,
        query: kataDicari,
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
      if (!more && result.items.isNotEmpty) {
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
    final browsing = _query.isEmpty;
    final terlaluPendek = _query.isNotEmpty && _query.length < 2;
    final judulHasil = 'Hasil untuk “$_query”';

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
          const SizedBox(height: 12),
          Expanded(
            child: browsing
                ? _recent.isEmpty
                      ? const StatusPanel(
                          title: 'Cari anime favoritmu',
                          icon: KyoraIcons.search,
                          subtitle: 'Ketik judul di atas.',
                        )
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            _RecentSearches(
                              items: _recent,
                              onPick: _pilihTerakhir,
                              onRemove: _hapusTerakhir,
                              onClear: _hapusTerakhir,
                            ),
                          ],
                        )
                : terlaluPendek
                ? const StatusPanel(
                    title: 'Mencari…',
                    subtitle: 'Ketik minimal 2 huruf.',
                    icon: KyoraIcons.search,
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
                    icon: KyoraIcons.searchOff,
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
                : Icon(KyoraIcons.search, color: K.accent, size: 21),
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
                child: const Icon(KyoraIcons.close, color: K.text, size: 16),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Riwayat pencarian terakhir; tiap baris bisa ditutup sendiri.
class _RecentSearches extends StatelessWidget {
  const _RecentSearches({
    required this.items,
    required this.onPick,
    required this.onRemove,
    required this.onClear,
  });

  final List<String> items;
  final ValueChanged<String> onPick, onRemove;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Column(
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
          TextButton(onPressed: onClear, child: const Text('Hapus semua')),
        ],
      ),
      for (final kata in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: K.surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onPick(kata),
              child: Padding(
                padding: const EdgeInsets.only(left: 14, right: 4),
                child: Row(
                  children: [
                    const Icon(KyoraIcons.history, size: 18, color: K.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        kata,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.text, fontSize: 13.5),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Hapus $kata',
                      onPressed: () => onRemove(kata),
                      icon: const Icon(
                        KyoraIcons.close,
                        size: 16,
                        color: K.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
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
            icon: KyoraIcons.movieCreation,
            onRetry: next > 0 ? _load : null,
            action: 'Halaman berikutnya',
          )
        : AnimeRows(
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
