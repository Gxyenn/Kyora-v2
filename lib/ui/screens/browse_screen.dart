import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/catalog_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mode_sheet.dart';
import 'detail_screen.dart';

/// Daftar katalog paging tak hingga — padanan `PagedAnimeList` Kotlin:
/// halaman berikut dimuat saat sisa gulir tinggal ±6 baris, footer penanda
/// muat 46dp, error halaman berikut tampil di footer dengan coba lagi
/// (daftar yang sudah tampil tidak hilang). Tanpa tombol muat manual.
class DaftarKatalogTakHingga extends StatefulWidget {
  const DaftarKatalogTakHingga({
    super.key,
    required this.pager,
    required this.kosong,
    this.kosongSubjudul,
    this.header,
    this.tepi = 0,
  });
  final PagerKatalog pager;
  final String kosong;
  final String? kosongSubjudul;
  final Widget? header;

  /// Padding kiri/kanan daftar; 0 bila layar induk sudah memberi padding.
  final double tepi;
  @override
  State<DaftarKatalogTakHingga> createState() => _DaftarKatalogState();
}

class _DaftarKatalogState extends State<DaftarKatalogTakHingga> {
  final ScrollController _scroll = ScrollController();

  /// Panjang daftar terakhir yang memicu muat otomatis tanpa gulir pengguna
  /// (daftar lebih pendek dari layar); mencegah putaran tanpa akhir saat
  /// halaman berikut tidak menambah judul baru.
  int _otomatisUntukPanjang = -1;

  // ±6 baris AnimeListRow (180 + jarak 10) — ambang muat halaman berikut.
  static const double _ambang = 6 * 190;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_cekGulir);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _cekGulir() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter <= _ambang) {
      unawaited(widget.pager.loadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final pager = widget.pager;
    if (pager.loading && pager.items.isEmpty) {
      return ListView(
        padding: EdgeInsets.symmetric(horizontal: widget.tepi),
        children: [
          if (widget.header != null) widget.header!,
          const AnimeListSkeleton(count: 6),
        ],
      );
    }
    if (pager.error != null && pager.items.isEmpty) {
      return StatusPanel(
        title: friendlyError(pager.error!),
        onRetry: () => unawaited(pager.refresh()),
      );
    }
    if (pager.items.isEmpty) {
      return StatusPanel(
        title: widget.kosong,
        subtitle: widget.kosongSubjudul,
        icon: KyoraIcons.movieCreation,
        // Halaman berikut masih ada tapi belum menambah judul (tersaring):
        // beri jalan lanjut, bukan jalan buntu.
        onRetry: pager.hasMore ? () => unawaited(pager.loadMore()) : null,
        action: 'Cari di halaman berikutnya',
      );
    }
    // Daftar belum memenuhi layar: muat lagi tanpa menunggu gulir, sekali
    // per panjang daftar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (_scroll.position.extentAfter <= _ambang &&
          pager.hasMore &&
          !pager.loadingMore &&
          pager.errorMore == null &&
          _otomatisUntukPanjang != pager.items.length) {
        _otomatisUntukPanjang = pager.items.length;
        unawaited(pager.loadMore());
      }
    });
    return RefreshIndicator(
      onRefresh: pager.refresh,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          widget.tepi,
          0,
          widget.tepi,
          K.ruangBawahAman + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: pager.items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) return widget.header ?? const SizedBox.shrink();
          if (index == pager.items.length + 1) return _footer(pager);
          final anime = pager.items[index - 1];
          return Padding(
            key: ValueKey(anime.slug),
            padding: const EdgeInsets.only(bottom: 10),
            child: AnimeListRow(
              anime: anime,
              onTap: () => openPage(context, DetailScreen(slug: anime.slug)),
            ),
          );
        },
      ),
    );
  }

  Widget _footer(PagerKatalog pager) {
    if (pager.errorMore != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(
              friendlyError(pager.errorMore!),
              textAlign: TextAlign.center,
              style: KyoraTeks.caption,
            ),
            const SizedBox(height: 8),
            KyoraTombol(
              label: 'Coba lagi',
              ikon: KyoraIcons.refresh,
              jenis: KyoraJenisTombol.sekunder,
              onTap: () => unawaited(pager.loadMore()),
            ),
          ],
        ),
      );
    }
    if (pager.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: KyoraFaceLoading(size: 46)),
      );
    }
    return const SizedBox(height: 1);
  }
}

/// Jelajah genre — port `GenreBrowseScreen` Kotlin: bar genre yang bisa
/// dibuka (bukan deretan chip), daftar judul paging tak hingga.
class GenreBrowseScreen extends StatefulWidget {
  const GenreBrowseScreen({super.key, this.initialSlug = ''});
  final String initialSlug;
  @override
  State<GenreBrowseScreen> createState() => _GenreBrowseScreenState();
}

class _GenreBrowseScreenState extends State<GenreBrowseScreen> {
  List<Genre> _genres = [];
  String? _pilih;
  PagerKatalog? _pager;
  Object? _errorGenre;

  @override
  void initState() {
    super.initState();
    if (widget.initialSlug.isNotEmpty) {
      _pilih = widget.initialSlug;
      _buatPager(widget.initialSlug);
    }
    unawaited(_muatGenre());
  }

  void _buatPager(String slug) {
    final api = context.read<AppState>().catalog;
    final mode = api.mode;
    _pager = PagerKatalog(
      (page) => api.list(
        'genre/${Uri.encodeComponent(slug)}',
        page: page,
        mode: mode,
      ),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    unawaited(_pager!.refresh());
  }

  Future<void> _muatGenre() async {
    try {
      final g = await context.read<AppState>().catalog.genres();
      if (!mounted) return;
      setState(() {
        _genres = g;
        _errorGenre = null;
      });
      // Tanpa genre awal: genre pertama yang dipilih (Kotlin).
      if (_pilih == null && g.isNotEmpty) {
        setState(() => _pilih = g.first.slug);
        _buatPager(g.first.slug);
      }
    } catch (e) {
      if (mounted) setState(() => _errorGenre = e);
    }
  }

  void _gantiGenre(String slug) {
    if (slug == _pilih) return;
    setState(() => _pilih = slug);
    _buatPager(slug);
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final kata = context.read<AppState>().appModeLabel.toLowerCase();
    final subtitle = _genres.where((g) => g.slug == _pilih).firstOrNull?.name;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(title: 'Genre', subtitle: subtitle),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _BarGenre(
                  genres: _genres,
                  selected: _pilih,
                  onPilih: _gantiGenre,
                ),
              ),
              Expanded(
                child: _pager == null
                    ? _errorGenre != null
                          ? StatusPanel(
                              title: friendlyError(_errorGenre!),
                              onRetry: () => unawaited(_muatGenre()),
                            )
                          : const AnimeListSkeleton(count: 6)
                    : DaftarKatalogTakHingga(
                        // Pager baru per genre: posisi gulir ikut reset.
                        key: ValueKey(_pilih),
                        pager: _pager!,
                        kosong: 'Belum ada $kata di genre ini',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Jelajah berdasarkan tipe — port `TypeBrowseScreen` Kotlin, pilihan tipe
/// mengikuti mode konten (komik: Ongoing/Completed/Popular).
class TypeBrowseScreen extends StatefulWidget {
  const TypeBrowseScreen({super.key});
  @override
  State<TypeBrowseScreen> createState() => _TypeBrowseScreenState();
}

class _TypeBrowseScreenState extends State<TypeBrowseScreen> {
  late final List<(String, String)> _opsi;
  late String _pilih;
  late PagerKatalog _pager;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _opsi = opsiTipeKatalog(app.contentMode);
    _pilih = _opsi.first.$1;
    _buatPager(_pilih);
  }

  void _buatPager(String slug) {
    final api = context.read<AppState>().catalog;
    final mode = api.mode;
    _pager = PagerKatalog(
      (page) => api.jelajahTipe(slug, page: page, mode: mode),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    unawaited(_pager.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final kata = context.read<AppState>().appModeLabel.toLowerCase();
    final label = _opsi.firstWhere((t) => t.$1 == _pilih).$2;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(title: 'Tipe', subtitle: label),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  height: 16 + MediaQuery.textScalerOf(context).scale(20),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _opsi.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final t = _opsi[i];
                      return KyoraChip(
                        label: t.$2,
                        terpilih: t.$1 == _pilih,
                        onTap: () {
                          if (t.$1 == _pilih) return;
                          setState(() => _pilih = t.$1);
                          _buatPager(t.$1);
                        },
                      );
                    },
                  ),
                ),
              ),
              Expanded(
                child: DaftarKatalogTakHingga(
                  key: ValueKey(_pilih),
                  pager: _pager,
                  kosong: 'Belum ada $kata untuk tipe ini',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _huruf = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
  'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', '0-9',
];

/// Jelajah A–Z — port `AzBrowseScreen` Kotlin (disaring dari hasil
/// pencarian, huruf terakhir "0-9").
class AzBrowseScreen extends StatefulWidget {
  const AzBrowseScreen({super.key});
  @override
  State<AzBrowseScreen> createState() => _AzBrowseScreenState();
}

class _AzBrowseScreenState extends State<AzBrowseScreen> {
  String _pilih = 'A';
  late PagerKatalog _pager;

  @override
  void initState() {
    super.initState();
    _buatPager(_pilih);
  }

  void _buatPager(String huruf) {
    final api = context.read<AppState>().catalog;
    final mode = api.mode;
    _pager = PagerKatalog(
      (page) => api.byLetter(huruf, page: page, mode: mode),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    unawaited(_pager.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final kata = context.read<AppState>().appModeLabel.toLowerCase();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(title: 'A — Z', subtitle: 'Awalan "$_pilih"'),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  height: 16 + MediaQuery.textScalerOf(context).scale(20),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _huruf.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final h = _huruf[i];
                      return KyoraChip(
                        label: h,
                        terpilih: h == _pilih,
                        onTap: () {
                          if (h == _pilih) return;
                          setState(() => _pilih = h);
                          _buatPager(h);
                        },
                      );
                    },
                  ),
                ),
              ),
              Expanded(
                child: DaftarKatalogTakHingga(
                  key: ValueKey(_pilih),
                  pager: _pager,
                  kosong: 'Belum ada $kata dengan awalan ini',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kepala jelajah: tombol kembali + ganti mode (layar mode, skill
/// §9.2), judul 20 ExtraBold, subjudul caption.
class _Header extends StatelessWidget {
  const _Header({required this.title, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 12),
    child: Row(
      children: [
        KyoraTombolIkon(
          ikon: KyoraIcons.arrowBack,
          label: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: K.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KyoraTeks.caption,
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        KyoraTombolIkon(
          ikon: KyoraIcons.tukar,
          label: 'Ganti mode',
          onTap: () async {
            final app = context.read<AppState>();
            final pilih = await pilihMode(context, app.contentMode);
            if (pilih != null) await app.setContentMode(pilih);
          },
        ),
      ],
    ),
  );
}

/// Bar genre — dropdown satu kartu (skill §7.2): tertutup chevron
/// menunjuk kanan, terbuka chevron berputar 180ms dan opsi mengembang
/// di kartu surface1 radius 18 yang sama; opsi terpilih accentTint +
/// centang. Memilih genre menutup daftar; tombol kembali menutup
/// daftar dulu sebelum keluar layar.
class _BarGenre extends StatefulWidget {
  const _BarGenre({
    required this.genres,
    required this.selected,
    required this.onPilih,
  });
  final List<Genre> genres;
  final String? selected;
  final ValueChanged<String> onPilih;
  @override
  State<_BarGenre> createState() => _BarGenreState();
}

class _BarGenreState extends State<_BarGenre> {
  bool _buka = false;
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _buka = !_buka);
    if (_buka) {
      // Daftar dibuka pada genre terpilih.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final i = widget.genres.indexWhere((g) => g.slug == widget.selected);
        if (i > 0) {
          _scroll.jumpTo((i * 50.0).clamp(0, _scroll.position.maxScrollExtent));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nama =
        widget.genres
            .where((g) => g.slug == widget.selected)
            .firstOrNull
            ?.name ??
        'Genre';
    return PopScope(
      canPop: !_buka,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _buka) setState(() => _buka = false);
      },
      child: KyoraSurface(
        level: KyoraSurfaceLevel.surface1,
        borderRadius: BorderRadius.circular(K.radiusBaris),
        child: Column(
          children: [
            Semantics(
              button: true,
              expanded: _buka,
              label: 'Genre $nama',
              child: KyoraClickable(
                onTap: _toggle,
                borderRadius: BorderRadius.circular(K.radiusBaris),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Icon(KyoraIcons.apps, size: 20, color: K.accentText),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KyoraTeks.judulBaris,
                          ),
                        ),
                        AnimatedRotation(
                          turns: _buka ? 0 : -0.25,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          child: Icon(
                            KyoraIcons.keyboardArrowDown,
                            color: K.textMuted,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_buka) ...[
              Divider(height: 1, thickness: 1, color: K.divider),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .55,
                ),
                child: ListView.builder(
                  controller: _scroll,
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(6),
                  itemExtent: 50,
                  itemCount: widget.genres.length,
                  itemBuilder: (context, i) {
                    final g = widget.genres[i];
                    final aktif = g.slug == widget.selected;
                    return Padding(
                      key: ValueKey(g.slug),
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Semantics(
                        button: true,
                        selected: aktif,
                        label: g.name,
                        child: KyoraClickable(
                          onTap: () {
                            widget.onPilih(g.slug);
                            setState(() => _buka = false);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: aktif ? K.accentTint : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  KyoraIcons.apps,
                                  size: 18,
                                  color: aktif ? K.accentText : K.textMuted,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    g.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: aktif
                                          ? K.textPrimary
                                          : K.textSecondary,
                                      fontSize: 13,
                                      fontWeight: aktif
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (aktif)
                                  Icon(
                                    KyoraIcons.checkCircle,
                                    size: 18,
                                    color: K.accentText,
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
            ],
          ],
        ),
      ),
    );
  }
}
