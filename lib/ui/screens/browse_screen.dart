import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/catalog_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/beranda_pilihan.dart';
import '../widgets/common.dart';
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
    this.tepiKartu = 0,
    this.maksGenre = 2,
    this.urutkan,
  });
  final PagerKatalog pager;
  final String kosong;
  final String? kosongSubjudul;
  final Widget? header;

  /// Padding kiri/kanan daftar; 0 bila layar induk sudah memberi padding.
  final double tepi;

  /// Padding tambahan kartu saja, supaya [header] bisa selebar layar.
  final double tepiKartu;
  final int maksGenre;

  /// Pengurutan tampilan atas judul yang sudah dimuat.
  final List<Anime> Function(List<Anime>)? urutkan;
  @override
  State<DaftarKatalogTakHingga> createState() => _DaftarKatalogState();
}

class _DaftarKatalogState extends State<DaftarKatalogTakHingga> {
  final ScrollController _scroll = ScrollController();

  /// Panjang daftar terakhir yang memicu muat otomatis tanpa gulir pengguna
  /// (daftar lebih pendek dari layar); mencegah putaran tanpa akhir saat
  /// halaman berikut tidak menambah judul baru.
  int _otomatisUntukPanjang = -1;

  // ±6 baris AnimeListRow (176 + jarak 10) — ambang `total - 6` Kotlin.
  static const double _ambang = 6 * 186;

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
          AnimeListSkeleton(count: 6, tepi: widget.tepiKartu, jarak: 12),
        ],
      );
    }
    if (pager.error != null && pager.items.isEmpty) {
      return _denganKepala(
        StatusPanel(
          title: friendlyError(pager.error!),
          onRetry: () => unawaited(pager.refresh()),
        ),
      );
    }
    if (pager.items.isEmpty) {
      return _denganKepala(StatusPanel(
        title: widget.kosong,
        subtitle: widget.kosongSubjudul,
        icon: KyoraIcons.movieCreation,
        // Halaman berikut masih ada tapi belum menambah judul (tersaring):
        // beri jalan lanjut, bukan jalan buntu.
        onRetry: pager.hasMore ? () => unawaited(pager.loadMore()) : null,
        action: 'Cari di halaman berikutnya',
      ));
    }
    final items = widget.urutkan?.call(pager.items) ?? pager.items;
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
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: pager.items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) return widget.header ?? const SizedBox.shrink();
          if (index == pager.items.length + 1) return _footer(pager);
          final anime = items[index - 1];
          return Padding(
            padding: EdgeInsets.fromLTRB(
              widget.tepiKartu,
              0,
              widget.tepiKartu,
              12,
            ),
            child: AnimeListRow(
              anime: anime,
              maksGenre: widget.maksGenre,
              onTap: () => openPage(
                context,
                DetailScreen(slug: anime.slug, animeAwal: anime),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _denganKepala(Widget isi) => widget.header == null
      ? isi
      : ListView(
          padding: EdgeInsets.zero,
          children: [widget.header!, isi],
        );

  Widget _footer(PagerKatalog pager) {
    if (pager.errorMore != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(
              friendlyError(pager.errorMore!),
              textAlign: TextAlign.center,
              style: const TextStyle(color: K.muted, fontSize: 12),
            ),
            TextButton(
              onPressed: () => unawaited(pager.loadMore()),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }
    if (pager.loadingMore) {
      // Sejajar dengan kartu asli: daftar sudah memberi padding [tepi].
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: KyoraListSkeleton(count: 2, tepi: widget.tepiKartu, jarak: 12),
      );
    }
    return const SizedBox(height: 1);
  }
}

const Map<String, String> _deskripsiGenre = {
  'action': 'Pertarungan seru dan adegan penuh adrenalin.',
  'adventure': 'Petualangan menjelajahi dunia dan tempat baru.',
  'comedy': 'Cerita ringan yang siap mengocok perut.',
  'drama': 'Kisah penuh konflik dan emosi yang mendalam.',
  'fantasy': 'Dunia ajaib dengan sihir dan makhluk mistis.',
  'romance': 'Kisah cinta yang bikin hati berdebar.',
  'sci': 'Teknologi, masa depan, dan sains tanpa batas.',
  'school': 'Keseharian dan cerita seru di bangku sekolah.',
  'sports': 'Semangat bertanding dan kerja keras menuju juara.',
  'music': 'Perjalanan mengejar mimpi lewat nada.',
  'mystery': 'Teka-teki yang menunggu untuk dipecahkan.',
  'horror': 'Cerita mencekam yang menguji nyali.',
  'psychological': 'Permainan pikiran yang penuh ketegangan.',
  'martial': 'Jurus, latihan, dan duel para petarung.',
};

enum _Urutan {
  terbaru('Terbaru diperbarui'),
  skor('Skor tertinggi'),
  judulAz('Judul A – Z');

  const _Urutan(this.label);
  final String label;
}

enum _Status {
  semua('Semua status'),
  ongoing('Ongoing'),
  selesai('Completed');

  const _Status(this.label);
  final String label;

  bool cocok(Anime a) {
    final s = a.status.toLowerCase();
    return switch (this) {
      semua => true,
      ongoing => s.contains('ongoing') || s.contains('airing'),
      selesai =>
        s.contains('complet') || s.contains('tamat') || s.contains('selesai'),
    };
  }
}

/// Halaman genre: kepala bergradien warna genre, pilihan urutan, saringan,
/// lalu daftar judul paging tak hingga.
class GenreBrowseScreen extends StatefulWidget {
  const GenreBrowseScreen({
    super.key,
    this.initialSlug = '',
    this.daftar = const [],
  });
  final String initialSlug;

  /// Daftar genre pemanggil (bila sudah ada) supaya warna kepala langsung pas.
  final List<Genre> daftar;
  @override
  State<GenreBrowseScreen> createState() => _GenreBrowseScreenState();
}

class _GenreBrowseScreenState extends State<GenreBrowseScreen> {
  late List<Genre> _genres = widget.daftar;
  String? _pilih;
  PagerKatalog? _pager;
  Object? _errorGenre;
  _Urutan _urutan = _Urutan.terbaru;
  _Status _status = _Status.semua;

  @override
  void initState() {
    super.initState();
    if (widget.initialSlug.isNotEmpty) {
      _pilih = widget.initialSlug;
      _buatPager();
    }
    unawaited(_muatGenre());
  }

  void _buatPager() {
    final api = context.read<AppState>().catalog;
    final mode = api.mode;
    final slug = _pilih!;
    final status = _status;
    late final PagerKatalog pager;
    pager = PagerKatalog(
      (page) async {
        final hasil = await api.list(
          'genre/${Uri.encodeComponent(slug)}',
          page: page,
          mode: mode,
          refresh: pager.memaksaSegar,
        );
        hasil.items.removeWhere((a) => !status.cocok(a));
        return hasil;
      },
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _pager = pager;
    unawaited(pager.refresh());
  }

  Future<void> _muatGenre() async {
    try {
      final g = await context.read<AppState>().catalog.genres();
      if (!mounted) return;
      setState(() {
        _genres = g;
        _errorGenre = null;
      });
      // Tanpa genre awal: genre pertama yang dipilih.
      if (_pilih == null && g.isNotEmpty) {
        setState(() => _pilih = g.first.slug);
        _buatPager();
      }
    } catch (e) {
      if (mounted) setState(() => _errorGenre = e);
    }
  }

  void _gantiGenre(Genre g) {
    if (g.slug == _pilih) return;
    setState(() => _pilih = g.slug);
    _buatPager();
  }

  List<Anime> _urutkan(List<Anime> items) {
    double skor(Anime a) => double.tryParse(a.score.trim()) ?? -1;
    return switch (_urutan) {
      _Urutan.terbaru => items,
      _Urutan.skor => [...items]..sort((a, b) => skor(b).compareTo(skor(a))),
      _Urutan.judulAz => [
        ...items,
      ]..sort((a, b) => judul(a).toLowerCase().compareTo(
        judul(b).toLowerCase(),
      )),
    };
  }

  Future<void> _pilihUrutan() => showKyoraSheet<void>(
    context,
    builder: (sheetCtx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final u in _Urutan.values)
          ListTile(
            title: Text(u.label, style: const TextStyle(color: K.text)),
            trailing: u == _urutan
                ? Icon(Icons.check_rounded, color: K.accent)
                : null,
            onTap: () {
              Navigator.pop(sheetCtx);
              setState(() => _urutan = u);
            },
          ),
      ],
    ),
  );

  Future<void> _saring() => showKyoraSheet<void>(
    context,
    builder: (sheetCtx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in _Status.values)
          ListTile(
            title: Text(s.label, style: const TextStyle(color: K.text)),
            trailing: s == _status
                ? Icon(Icons.check_rounded, color: K.accent)
                : null,
            onTap: () {
              Navigator.pop(sheetCtx);
              if (s == _status || _pilih == null) return;
              setState(() => _status = s);
              _buatPager();
            },
          ),
        if (_genres.isNotEmpty)
          ListTile(
            leading: Icon(KyoraIcons.apps, color: K.accent),
            title: const Text('Ganti genre', style: TextStyle(color: K.text)),
            onTap: () {
              Navigator.pop(sheetCtx);
              unawaited(
                tampilkanSemuaGenre(
                  context,
                  genres: _genres,
                  onGenre: _gantiGenre,
                ),
              );
            },
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final kata = context.read<AppState>().appModeLabel.toLowerCase();
    final i = _genres.indexWhere((g) => g.slug == _pilih);
    final genre = i >= 0
        ? _genres[i]
        : Genre((_pilih ?? 'genre').replaceAll('-', ' '), _pilih ?? '');
    final gaya = gayaGenre(genre, i < 0 ? 0 : i);
    final kepala = Column(
      children: [
        _KepalaGenre(
          nama: genre.name,
          deskripsi:
              _deskripsiGenre[genre.slug.split('-').first] ??
              'Kumpulan $kata bergenre ${genre.name}.',
          gaya: gaya,
          pad: pad,
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 14),
          child: Row(
            children: [
              Flexible(
                child: Material(
                  color: K.surface,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: _pilihUrutan,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          Icon(
                            Icons.swap_vert_rounded,
                            size: 18,
                            color: gaya.dari,
                          ),
                          Flexible(
                            child: Text(
                              _urutan.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Icon(
                            KyoraIcons.keyboardArrowDown,
                            size: 20,
                            color: K.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Saring',
                onPressed: _saring,
                style: IconButton.styleFrom(
                  backgroundColor: K.surface,
                  fixedSize: const Size(44, 44),
                ),
                icon: Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: _status == _Status.semua ? K.text : gaya.dari,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(
            child: _pager == null
                ? ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      kepala,
                      _errorGenre != null
                          ? StatusPanel(
                              title: friendlyError(_errorGenre!),
                              onRetry: () => unawaited(_muatGenre()),
                            )
                          : AnimeListSkeleton(count: 4, tepi: pad, jarak: 12),
                    ],
                  )
                : DaftarKatalogTakHingga(
                    // Pager baru per genre/status: posisi gulir ikut reset.
                    key: ValueKey('$_pilih-${_status.name}'),
                    pager: _pager!,
                    header: kepala,
                    tepiKartu: pad,
                    maksGenre: 3,
                    urutkan: _urutkan,
                    kosong: 'Belum ada $kata di genre ini',
                  ),
          ),
          Positioned(
            left: pad,
            top: MediaQuery.paddingOf(context).top + 8,
            child: IconButton(
              tooltip: 'Kembali',
              onPressed: () => Navigator.of(context).maybePop(),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha: .35),
                fixedSize: const Size(44, 44),
              ),
              icon: const Icon(
                KyoraIcons.arrowBack,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kepala halaman genre: gradien warna genre yang memudar ke latar.
class _KepalaGenre extends StatelessWidget {
  const _KepalaGenre({
    required this.nama,
    required this.deskripsi,
    required this.gaya,
    required this.pad,
  });
  final String nama, deskripsi;
  final GayaGenre gaya;
  final double pad;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            gaya.dari,
            gaya.ke.withValues(alpha: .75),
            gaya.ke.withValues(alpha: 0),
          ],
          stops: const [0, .55, 1],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            bottom: 0,
            child: Icon(
              gaya.ikon,
              size: 140,
              color: Colors.white.withValues(alpha: .10),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              pad,
              MediaQuery.paddingOf(context).top + 76,
              pad,
              28,
            ),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .28),
                    ),
                  ),
                  child: Icon(gaya.ikon, size: 30, color: Colors.white),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GENRE',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .85),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                        ),
                      ),
                      Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        deskripsi,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .85),
                          fontSize: 13,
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
  );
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
    late final PagerKatalog pager;
    pager = PagerKatalog(
      (page) => api.jelajahTipe(
        slug,
        page: page,
        mode: mode,
        refresh: pager.memaksaSegar,
      ),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _pager = pager;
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
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _opsi.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final t = _opsi[i];
                      return _Chip(
                        label: t.$2,
                        aktif: t.$1 == _pilih,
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
    late final PagerKatalog pager;
    pager = PagerKatalog(
      (page) => api.byLetter(
        huruf,
        page: page,
        mode: mode,
        refresh: pager.memaksaSegar,
      ),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _pager = pager;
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
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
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

/// Kepala ringkas — port `KyoraCompactHeader` + `KyoraCompactTitle` Kotlin:
/// tombol kembali 44dp radius 14, judul 20 ExtraBold, subjudul 11.5 redup,
/// padding atas/bawah 10.
class _Header extends StatelessWidget {
  const _Header({required this.title, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 10),
    child: Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).maybePop(),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: K.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(KyoraIcons.arrowBack, color: K.text, size: 18),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 11.5),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Chip pilihan jelajah — port `ChipJelajah` Kotlin: ringkas 36dp, terpilih
/// gradien aksen + putih Bold, tidak terpilih KyoraSecondary + redup Medium,
/// padding horizontal 16, font 13.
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
      constraints: BoxConstraints(minHeight: 36),
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: aktif ? K.primaryBrush : null,
        color: aktif ? null : K.elevated,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: aktif ? Colors.white : K.muted,
          fontSize: 13,
          fontWeight: aktif ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    ),
  );
}
