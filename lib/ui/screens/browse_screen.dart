import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

/// Jelajah genre — port `GenreBrowseScreen` Kotlin: pemilih genre di atas,
/// daftar judul per genre dengan paging dan state loading/empty/error.
class GenreBrowseScreen extends StatefulWidget {
  const GenreBrowseScreen({super.key, this.initialSlug = ''});
  final String initialSlug;
  @override
  State<GenreBrowseScreen> createState() => _GenreBrowseScreenState();
}

class _GenreBrowseScreenState extends State<GenreBrowseScreen> {
  List<Genre> _genres = [];
  String _pilih = '';
  List<Anime> _items = [];
  bool _loading = true, _loadingMore = false;
  String? _error;
  int _next = 0;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _pilih = widget.initialSlug;
    _muatGenre();
  }

  Future<void> _muatGenre() async {
    try {
      final g = await context.read<AppState>().catalog.genres();
      if (!mounted) return;
      final slug = _pilih.isNotEmpty && g.any((x) => x.slug == _pilih)
          ? _pilih
          : (g.isNotEmpty ? g.first.slug : '');
      setState(() {
        _genres = g;
        _pilih = slug;
      });
      if (slug.isNotEmpty) {
        await _load();
      } else {
        setState(() {
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _load({bool more = false}) async {
    if (_pilih.isEmpty) return;
    if (more && (_loadingMore || _next == 0)) return;
    final id = ++_request;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
        _items = [];
        _next = 0;
      }
    });
    try {
      final res = await context.read<AppState>().catalog.list(
        'genre/${Uri.encodeComponent(_pilih)}',
        page: more ? _next : 1,
      );
      if (!mounted || id != _request) return;
      setState(() {
        _items = more ? [..._items, ...res.items] : res.items;
        _next = res.hasNext ? res.nextPage : 0;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (_items.isEmpty) _error = friendlyError(e);
      });
    }
  }

  String get _judulGenre =>
      _genres.where((g) => g.slug == _pilih).firstOrNull?.name ?? 'Genre';

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(title: 'Genre', subtitle: _judulGenre),
            SizedBox(
              height: 42,
              child: _genres.isEmpty
                  ? const SizedBox.shrink()
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      itemCount: _genres.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final g = _genres[i];
                        return _Chip(
                          label: g.name,
                          aktif: g.slug == _pilih,
                          onTap: () {
                            if (g.slug == _pilih) return;
                            setState(() => _pilih = g.slug);
                            _load();
                          },
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _isi()),
          ],
        ),
      ),
    );
  }

  Widget _isi() {
    if (_loading) return const LoadingPage();
    if (_error != null) return StatusPanel(title: _error!, onRetry: _load);
    if (_items.isEmpty) {
      return StatusPanel(
        title: 'Belum ada judul untuk genre ini',
        icon: KyoraIcons.movieCreation,
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          KyoraDimensScope.of(context).paddingLayar,
          0,
          KyoraDimensScope.of(context).paddingLayar,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          for (final a in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AnimeListRow(
                anime: a,
                onTap: () => openPage(context, DetailScreen(slug: a.slug)),
              ),
            ),
          if (_next > 0)
            Center(
              child: _loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : TextButton(
                      onPressed: () => _load(more: true),
                      child: const Text('Muat lagi'),
                    ),
            ),
        ],
      ),
    );
  }
}

const _tipe = [
  ('tv', 'TV'),
  ('movie', 'Movie'),
  ('ova', 'OVA'),
  ('ona', 'ONA'),
  ('special', 'Special'),
];

/// Jelajah berdasarkan tipe — port `TypeBrowseScreen` Kotlin.
class TypeBrowseScreen extends StatefulWidget {
  const TypeBrowseScreen({super.key});
  @override
  State<TypeBrowseScreen> createState() => _TypeBrowseScreenState();
}

class _TypeBrowseScreenState extends State<TypeBrowseScreen> {
  String _pilih = 'tv';
  List<Anime> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _items = [];
    });
    try {
      final page = await context.read<AppState>().catalog.byType(_pilih);
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final label = _tipe.firstWhere((t) => t.$1 == _pilih).$2;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(title: 'Tipe', subtitle: label),
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: _tipe.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final t = _tipe[i];
                  return _Chip(
                    label: t.$2,
                    aktif: t.$1 == _pilih,
                    onTap: () {
                      if (t.$1 == _pilih) return;
                      setState(() => _pilih = t.$1);
                      _load();
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _isi('Belum ada judul untuk tipe ini')),
          ],
        ),
      ),
    );
  }

  Widget _isi(String kosong) {
    if (_loading) return const LoadingPage();
    if (_error != null) return StatusPanel(title: _error!, onRetry: _load);
    if (_items.isEmpty) {
      return StatusPanel(title: kosong, icon: KyoraIcons.movieCreation);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: AnimeRows(
        _items,
        onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
      ),
    );
  }
}

const _huruf = [
  'A',
  'B',
  'C',
  'D',
  'E',
  'F',
  'G',
  'H',
  'I',
  'J',
  'K',
  'L',
  'M',
  'N',
  'O',
  'P',
  'Q',
  'R',
  'S',
  'T',
  'U',
  'V',
  'W',
  'X',
  'Y',
  'Z',
  '#',
];

/// Jelajah A–Z — port `AzBrowseScreen` Kotlin (disaring dari hasil pencarian).
class AzBrowseScreen extends StatefulWidget {
  const AzBrowseScreen({super.key});
  @override
  State<AzBrowseScreen> createState() => _AzBrowseScreenState();
}

class _AzBrowseScreenState extends State<AzBrowseScreen> {
  String _pilih = 'A';
  List<Anime> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _items = [];
    });
    try {
      final page = await context.read<AppState>().catalog.byLetter(_pilih);
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(title: 'A — Z', subtitle: 'Awalan "$_pilih"'),
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: _huruf.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final h = _huruf[i];
                  return _Chip(
                    label: h,
                    aktif: h == _pilih,
                    onTap: () {
                      if (h == _pilih) return;
                      setState(() => _pilih = h);
                      _load();
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _isi()),
          ],
        ),
      ),
    );
  }

  Widget _isi() {
    if (_loading) return const LoadingPage();
    if (_error != null) return StatusPanel(title: _error!, onRetry: _load);
    if (_items.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada judul dengan awalan ini',
        icon: KyoraIcons.movieCreation,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: AnimeRows(
        _items,
        onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle});
  final String title, subtitle;
  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad - 8, 4, pad, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Kembali',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(KyoraIcons.arrowBack, color: K.accent),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chip genre/kategori — port `GenreChip` Kotlin: terpilih gradien aksen +
/// teks putih; tidak terpilih KyoraSecondary (K.elevated) + teks 92%.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.aktif, required this.onTap});
  final String label;
  final bool aktif;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: aktif ? K.primaryBrush : null,
        color: aktif ? null : K.elevated,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: aktif ? Colors.white : K.text.withValues(alpha: .92),
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
