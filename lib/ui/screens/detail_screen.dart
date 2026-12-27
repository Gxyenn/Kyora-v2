import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/catalog_api.dart';
import '../../data/download_service.dart';
import '../../data/models.dart';
import '../../data/unduh_komik.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mode_sheet.dart';
import 'browse_screen.dart';
import 'reader_screen.dart';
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
  bool _kisi = false, _semuaEpisode = false, _semuaGenre = false;
  bool _relatedBuka = true, _rekomendasiBuka = true;
  bool _dockTampil = true;

  /// 0 = hero utuh, 1 = bilah atas sudah solid.
  final ValueNotifier<double> _gulir = ValueNotifier(0);

  String _tandaTerunduh = '';

  @override
  void dispose() {
    DownloadManager.instance.removeListener(_segarkanPenandaUnduh);
    _gulir.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _tandaTerunduh = _hitungTandaTerunduh();
    DownloadManager.instance.addListener(_segarkanPenandaUnduh);
    _future = _load();
  }

  String _hitungTandaTerunduh() => DownloadManager.instance.tasks
      .where((t) => t.done)
      .map((t) => t.episodeSlug)
      .join(',');

  void _segarkanPenandaUnduh() {
    final tanda = _hitungTandaTerunduh();
    if (tanda != _tandaTerunduh && mounted) {
      setState(() => _tandaTerunduh = tanda);
    }
  }

  Set<String> get _sudahTerunduh => DownloadManager.instance.tasks
      .where((t) => t.done)
      .map((t) => t.episodeSlug)
      .toSet();

  Future<AnimeDetail> _load() async {
    final api = context.read<AppState>().catalog;
    final detail = await api.detail(widget.slug);
    // Relasi/rekomendasi lewat saringan payload yang sama dengan daftar
    // katalog (tanpa fetch detail per judul).
    _related = api.filter(detail.related);
    _recommendations = api.filter(detail.recommendations);
    return detail;
  }

  void _watch(AnimeDetail detail, Episode episode) {
    final slug = episode.slug.isNotEmpty ? episode.slug : detail.anime.slug;
    if (slug.startsWith('mg--') ||
        slug.startsWith('mw--') ||
        slug.startsWith('mh--')) {
      openPage(
        context,
        ReaderScreen(slug: slug, title: judul(detail.anime), detail: detail),
      );
      return;
    }
    openPage(context, WatchScreen(detail: detail, initialEpisode: episode));
  }

  @override
  Widget build(BuildContext context) => KyoraBackdrop(
    child: Scaffold(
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
          // Kerangka seukuran hero asli supaya tidak lompat saat data datang.
          if (!snapshot.hasData) return const KyoraDetailSkeleton();
          return _isi(context, snapshot.data!);
        },
      ),
    ),
  );

  Widget _isi(BuildContext context, AnimeDetail detail) {
    final anime = detail.anime;
    final app = context.watch<AppState>();
    // Unit mengikuti mode pemilik slug, bukan mode aktif (bookmark/
    // riwayat lintas mode tetap benar).
    final unit = CatalogApi.slugKomik(anime.slug) ? 'Chapter' : 'Episode';
    final resume = app.resumeFor(anime.slug);
    final resumeEpisodes = detail.episodes.where(
      (e) => e.slug == resume?.episodeSlug,
    );
    final lanjut = resumeEpisodes.firstOrNull;
    final start = lanjut ?? detail.episodes.firstOrNull;
    final sinopsis = detail.synopsis.replaceAll(RegExp(r'<[^>]*>'), '').trim();

    final kata = _episodeQuery.trim().toLowerCase();
    final semua = (_newest ? detail.episodes.reversed : detail.episodes)
        .where((e) => '${e.title} ${e.label}'.toLowerCase().contains(kata))
        .toList();
    final batas = _kisi ? 30 : 12;
    final tampil = kata.isNotEmpty || _semuaEpisode
        ? semua
        : semua.take(batas).toList();

    final pad = KyoraDimensScope.of(context).paddingLayar;
    Widget isian(Widget child) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      sliver: SliverToBoxAdapter(child: child),
    );

    return Stack(
      children: [
        NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.depth == 0) {
              _gulir.value = (n.metrics.pixels / 300).clamp(0.0, 1.0);
              final delta = n.scrollDelta ?? 0;
              final diUjung =
                  n.metrics.pixels <= 0 ||
                  n.metrics.pixels >= n.metrics.maxScrollExtent;
              if (diUjung || delta < -4) {
                if (!_dockTampil) setState(() => _dockTampil = true);
              } else if (delta > 4 && _dockTampil) {
                setState(() => _dockTampil = false);
              }
            }
            return false;
          },
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _hero(context, detail)),
              if (start != null)
                isian(
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: lanjut != null
                        ? _KartuLanjut(
                            poster: anime.poster,
                            episode: '$unit ${lanjut.label}',
                            progres: app.entryFor(lanjut.slug)?.progress,
                            onTap: () => _watch(detail, lanjut),
                          )
                        : KyoraTombol(
                            label: unit == 'Chapter'
                                ? 'Baca sekarang'
                                : 'Tonton sekarang',
                            ikon: KyoraIcons.playArrow,
                            lebarPenuh: true,
                            onTap: () => _watch(detail, start),
                          ),
                  ),
                ),
              if (sinopsis.isNotEmpty)
                isian(
                  Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: _kartuSinopsis(sinopsis),
                  ),
                ),
              if (_related.isNotEmpty)
                SliverToBoxAdapter(
                  child: _seksiRail(
                    'Anime terkait',
                    _related,
                    _relatedBuka,
                    () => setState(() => _relatedBuka = !_relatedBuka),
                  ),
                ),
              if (_recommendations.isNotEmpty)
                SliverToBoxAdapter(
                  child: _seksiRail(
                    'Rekomendasi',
                    _recommendations,
                    _rekomendasiBuka,
                    () => setState(() => _rekomendasiBuka = !_rekomendasiBuka),
                  ),
                ),
              isian(
                _kepalaEpisode(detail, semua.length, kata.isNotEmpty, lanjut),
              ),
              if (semua.isEmpty)
                SliverToBoxAdapter(
                  child: StatusPanel(
                    title: 'Belum ada $unit',
                    subtitle: 'Coba lagi nanti atau ubah pencarian $unit.',
                    icon: KyoraIcons.playlistPlay,
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                sliver: _kisi
                    ? SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          // 320dp: 4 kolom supaya label episode
                          // muat di font 200%.
                          crossAxisCount: MediaQuery.sizeOf(context).width < 360
                              ? 4
                              : 5,
                          mainAxisExtent: 48,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                        itemCount: tampil.length,
                        itemBuilder: (context, i) => _PetakEpisode(
                          key: ValueKey(tampil[i].slug),
                          episode: tampil[i],
                          entry: app.entryFor(tampil[i].slug),
                          terakhir: tampil[i].slug == lanjut?.slug,
                          onTap: () => _watch(detail, tampil[i]),
                        ),
                      )
                    : SliverList.builder(
                        itemCount: tampil.length,
                        itemBuilder: (context, i) => Padding(
                          key: ValueKey(tampil[i].slug),
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _BarisEpisode(
                            poster: anime.poster,
                            episode: tampil[i],
                            entry: app.entryFor(tampil[i].slug),
                            terakhir: tampil[i].slug == lanjut?.slug,
                            onTap: () => _watch(detail, tampil[i]),
                          ),
                        ),
                      ),
              ),
              if (kata.isEmpty && semua.length > batas)
                isian(
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: KyoraTombol(
                      label: _semuaEpisode
                          ? 'Tampilkan lebih sedikit'
                          : 'Lihat semua · ${semua.length - batas} lagi',
                      jenis: KyoraJenisTombol.sekunder,
                      lebarPenuh: true,
                      onTap: () =>
                          setState(() => _semuaEpisode = !_semuaEpisode),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(
                child: SizedBox(height: K.ruangBawahAman + 76),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: _bilahAtas(context, detail, app),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: MediaQuery.paddingOf(context).bottom + 12,
          child: Center(child: _dockAksi(context, detail, app, lanjut)),
        ),
      ],
    );
  }

  Widget _bilahAtas(BuildContext context, AnimeDetail detail, AppState app) {
    final anime = detail.anime;
    return ValueListenableBuilder<double>(
      valueListenable: _gulir,
      builder: (context, p, _) => ColoredBox(
        // Bilah menjadi latar halaman solid saat hero tergulir lewat.
        color: K.backgroundTop.withValues(alpha: p),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                KyoraTombolIkon(
                  ikon: KyoraIcons.arrowBack,
                  label: 'Kembali',
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    judul(anime),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.textPrimary.withValues(alpha: p),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                KyoraTombolIkon(
                  ikon: KyoraIcons.tukar,
                  label: 'Ganti mode',
                  onTap: () async {
                    final pilih = await pilihMode(context, app.contentMode);
                    if (pilih != null) await app.setContentMode(pilih);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Dock aksi detail (skill §9.1): KyoraDokAksi permukaan bar,
  /// sembunyi saat gulir turun, tampil saat gulir naik/di ujung.
  /// Slot aktif berlabel: Simpan bila tersimpan, Unduh bila ada yang
  /// terunduh dan belum tersimpan (satu label saja, muat 320dp
  /// font 200%).
  Widget _dockAksi(
    BuildContext context,
    AnimeDetail detail,
    AppState app,
    Episode? lanjut,
  ) {
    final anime = detail.anime;
    final tersimpan = app.isBookmarked(anime.slug);
    final adaUnduhan = detail.episodes.any(
      (e) => _sudahTerunduh.contains(e.slug),
    );
    Future<void> simpan() async {
      if (_bookmarkBusy) return;
      setState(() => _bookmarkBusy = true);
      try {
        await app.toggleBookmark(anime);
      } catch (e) {
        if (context.mounted) message(context, e);
      } finally {
        if (mounted) setState(() => _bookmarkBusy = false);
      }
    }

    return KyoraDokAksi(
      terlihat: _dockTampil,
      slot: [
        KyoraSlotDok(
          ikon: tersimpan ? KyoraIcons.bookmark : KyoraIcons.bookmarkBorder,
          label: tersimpan ? 'Tersimpan' : 'Simpan',
          aktif: tersimpan,
          onTap: () => unawaited(simpan()),
        ),
        if (detail.episodes.isNotEmpty)
          KyoraSlotDok(
            ikon: KyoraIcons.download,
            label: 'Unduh',
            aktif: adaUnduhan && !tersimpan,
            onTap: () => unawaited(_bukaUnduh(detail, lanjut)),
          ),
        KyoraSlotDok(
          ikon: KyoraIcons.info,
          label: 'Informasi',
          onTap: () => _showInfo(detail),
        ),
      ],
    );
  }

  /// Kepala detail: poster radius 16 (42% lebar, maks 180) tidak di
  /// belakang glass, badge skor mediaScrim tabular, judul headline,
  /// meta tenang, chip genre §7.2.
  Widget _hero(BuildContext context, AnimeDetail detail) {
    final anime = detail.anime;
    final jepang = detail.japaneseTitle;
    final studio = detail.studio.trim();
    // Rilis hero: dirapikan, hanya bila <= 28 karakter.
    final rilis = detail.aired.replaceAll(RegExp(r'\s+'), ' ').trim();
    final lain = [
      anime.type,
      anime.status,
      if (rilis.isNotEmpty && rilis.length <= 28) rilis,
    ].where((s) => s.isNotEmpty).join('  ·  ');
    final genre = _semuaGenre ? detail.genres : detail.genres.take(3).toList();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, 68, pad, 18),
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, c) => SizedBox(
                width: (c.maxWidth * .42).clamp(0, 180),
                child: AspectRatio(
                  aspectRatio: .66,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(K.radiusPoster),
                        child: Poster(anime.poster, label: judul(anime)),
                      ),
                      if (anime.score.trim().isNotEmpty)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Tag(
                            formatScore(anime.score),
                            icon: KyoraIcons.star,
                            iconColor: K.premium,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              judul(anime),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: KyoraTeks.headline.copyWith(height: 28 / 22),
            ),
            if (jepang.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                jepang,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KyoraTeks.caption,
              ),
            ],
            if (studio.isNotEmpty || lain.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    if (studio.isNotEmpty)
                      TextSpan(
                        text: studio,
                        style: TextStyle(
                          color: K.accentText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (studio.isNotEmpty && lain.isNotEmpty)
                      const TextSpan(text: '  ·  '),
                    TextSpan(text: lain),
                  ],
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: K.textSecondary, fontSize: 13),
              ),
            ],
            if (detail.genres.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in genre)
                    KyoraChip(
                      label: g.name,
                      terpilih: false,
                      onTap: () => openPage(
                        context,
                        GenreBrowseScreen(initialSlug: g.slug),
                      ),
                    ),
                  if (detail.genres.length > 3)
                    KyoraChip(
                      label: _semuaGenre
                          ? 'Sembunyikan'
                          : '+${detail.genres.length - 3}',
                      terpilih: _semuaGenre,
                      onTap: () => setState(() => _semuaGenre = !_semuaGenre),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Kartu sinopsis: surface1 radius 22 padding 16, judul seksi 16,
  /// isi 14; teks panjang memudar di kaki + aksi aksen.
  Widget _kartuSinopsis(String teks) {
    final panjang = teks.length > 160;
    Widget isi = Text(
      teks,
      maxLines: _expanded ? null : 4,
      overflow: TextOverflow.clip,
      style: TextStyle(color: K.textSecondary, fontSize: 14, height: 21 / 14),
    );
    if (panjang && !_expanded) {
      isi = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [.5, 1],
          colors: [Colors.black, Colors.transparent],
        ).createShader(r),
        child: isi,
      );
    }
    return KyoraClickable(
      onTap: panjang ? () => setState(() => _expanded = !_expanded) : null,
      borderRadius: BorderRadius.circular(K.radiusKartu),
      child: KyoraSurface(
        level: KyoraSurfaceLevel.surface1,
        borderRadius: BorderRadius.circular(K.radiusKartu),
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sinopsis', style: KyoraTeks.judulSeksi),
              const SizedBox(height: 8),
              isi,
              if (panjang) ...[
                const SizedBox(height: 8),
                Text(
                  _expanded ? 'Sembunyikan' : 'Lihat selengkapnya',
                  style: TextStyle(
                    color: K.accentText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _seksiRail(
    String judul,
    List<Anime> daftar,
    bool buka,
    VoidCallback onToggle,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      children: [
        Semantics(
          button: true,
          expanded: buka,
          label: judul,
          child: KyoraClickable(
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: KyoraDimensScope.of(context).paddingLayar,
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        judul,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KyoraTeks.judulSeksi,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${daftar.length}',
                      style: KyoraTeks.caption.copyWith(
                        fontFeatures: KyoraTeks.fiturAngkaTabular,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      buka
                          ? KyoraIcons.keyboardArrowDown
                          : KyoraIcons.chevronRight,
                      color: K.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (buka)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: AnimeRail(
              daftar,
              onOpen: (a) => openPage(context, DetailScreen(slug: a.slug)),
            ),
          ),
      ],
    ),
  );

  Widget _kepalaEpisode(
    AnimeDetail detail,
    int cocok,
    bool mencari,
    Episode? lanjut,
  ) {
    final total = detail.episodes.length;
    final unit = CatalogApi.slugKomik(detail.anime.slug)
        ? 'Chapter'
        : 'Episode';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mencari ? '$unit ($cocok/$total)' : '$unit ($total)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KyoraTeks.judulSeksi.copyWith(
                    fontFeatures: KyoraTeks.fiturAngkaTabular,
                  ),
                ),
              ),
              KyoraTombolIkon(
                ikon: KyoraIcons.apps,
                label: _kisi ? 'Tampilan daftar' : 'Tampilan kisi',
                ukuran: 40,
                warnaIkon: _kisi ? K.accentText : null,
                onTap: () => setState(() => _kisi = !_kisi),
              ),
              const SizedBox(width: 8),
              KyoraTombolIkon(
                ikon: KyoraIcons.sort,
                label: _newest ? 'Urutkan terlama' : 'Urutkan terbaru',
                ukuran: 40,
                warnaIkon: _newest ? K.accentText : null,
                onTap: () => setState(() => _newest = !_newest),
              ),
            ],
          ),
          if (total > 12) ...[
            const SizedBox(height: 12),
            KyoraKolom(
              hint: 'Cari ${unit.toLowerCase()}…',
              ikonAwal: KyoraIcons.search,
              onChanged: (v) => setState(() => _episodeQuery = v),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _bukaUnduh(AnimeDetail detail, Episode? lanjut) async {
    final pesan = await showKyoraSheet<String>(
      context,
      builder: (_) => _SheetUnduh(
        detail: detail,
        awal: lanjut ?? detail.episodes.firstOrNull,
        sudahTerunduh: _sudahTerunduh,
      ),
    );
    if (pesan != null && mounted) message(context, AppFailure(pesan));
  }

  /// Lembar info: daftar grup §8 — ringkasan (Tipe/Status/Skor/
  /// Kualitas) lalu Detail; nilai pendek di kanan tabular, nilai
  /// panjang jadi subjudul supaya tidak terpotong. Kosong disembunyi.
  void _showInfo(AnimeDetail detail) {
    final rows = barisInfoDetail(detail);
    const ringkasLabel = {'Tipe', 'Status', 'Skor', 'Kualitas'};
    final ringkas = rows.where((r) => ringkasLabel.contains(r.$1)).toList();
    const urutan = [
      'Studio',
      'Season',
      'Rilis',
      'Total Episode',
      'Durasi',
      'Negara',
      'Adaptasi',
      'Demographic',
      'Theme',
      'Rating Usia',
      'Fans',
      'Credit',
    ];
    final sisa = rows.where((r) => !ringkasLabel.contains(r.$1)).toList()
      ..sort((a, b) {
        int idx(String label) {
          final i = urutan.indexOf(label);
          return i < 0 ? 99 : i;
        }

        return idx(a.$1).compareTo(idx(b.$1));
      });

    KyoraListRow barisInfo((String, String) r) {
      final pendek = r.$2.length <= 18;
      return KyoraListRow(
        judul: r.$1,
        subjudul: pendek ? null : r.$2,
        ikon: KyoraIcons.info,
        jenis: KyoraJenisBaris.info,
        trailing: pendek
            ? Flexible(
                child: Text(
                  r.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: K.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: KyoraTeks.fiturAngkaTabular,
                  ),
                ),
              )
            : null,
      );
    }

    showKyoraSheet<void>(
      context,
      tinggiMaks: 0.92,
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KyoraSheetHeader(
            judul: 'Informasi',
            subjudul: judul(detail.anime),
            ikon: KyoraIcons.info,
            onClose: () => Navigator.pop(sheetCtx),
          ),
          if (rows.isEmpty)
            Text('Data informasi belum tersedia.', style: KyoraTeks.caption)
          else ...[
            if (ringkas.isNotEmpty)
              KyoraListGroup(
                label: 'Ringkasan',
                jarakBawah: sisa.isEmpty ? 0 : 16,
                baris: [for (final r in ringkas) barisInfo(r)],
              ),
            if (sisa.isNotEmpty)
              KyoraListGroup(
                label: 'Detail',
                jarakBawah: 0,
                baris: [for (final r in sisa) barisInfo(r)],
              ),
          ],
        ],
      ),
    );
  }
}

/// Gambar mini episode: radius 12 (bersarang di kartu), scrim 60%
/// di belakang tombol putar, garis progres aksen.
class _Mini extends StatelessWidget {
  const _Mini({
    required this.poster,
    required this.width,
    required this.height,
    required this.progres,
  });
  final String poster;
  final double width, height;
  final double? progres;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Poster(poster, width: width, height: height),
          const ColoredBox(color: K.mediaScrim),
          const Center(
            child: CircleAvatar(
              radius: 14,
              backgroundColor: K.mediaScrim,
              child: Icon(KyoraIcons.playArrow, color: Colors.white, size: 18),
            ),
          ),
          if (progres != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: LinearProgressIndicator(
                value: progres,
                minHeight: 3,
                color: K.accent,
                backgroundColor: const Color(0x40FFFFFF),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Kartu lanjutkan: surface1 radius 22 padding 14, tombol putar
/// accent/onAccent 44.
class _KartuLanjut extends StatelessWidget {
  const _KartuLanjut({
    required this.poster,
    required this.episode,
    required this.progres,
    required this.onTap,
  });
  final String poster, episode;
  final double? progres;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Lanjutkan menonton, $episode',
    child: KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusKartu),
      child: KyoraSurface(
        level: KyoraSurfaceLevel.surface1,
        borderRadius: BorderRadius.circular(K.radiusKartu),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            _Mini(poster: poster, width: 96, height: 60, progres: progres),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lanjutkan menonton',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    episode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KyoraTeks.caption.copyWith(
                      fontFeatures: KyoraTeks.fiturAngkaTabular,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: K.accent,
                shape: BoxShape.circle,
              ),
              child: Icon(KyoraIcons.playArrow, color: K.onAccent, size: 22),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Baris episode: surface1 radius 18, sudah/terakhir ditonton
/// accentTint; judul 14 SemiBold, keterangan caption/aksen.
class _BarisEpisode extends StatelessWidget {
  const _BarisEpisode({
    required this.poster,
    required this.episode,
    required this.entry,
    required this.terakhir,
    required this.onTap,
  });
  final String poster;
  final Episode episode;
  final WatchEntry? entry;
  final bool terakhir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final keterangan = e == null
        ? 'Belum ditonton'
        : e.completed
        ? 'Sudah ditonton'
        : terakhir
        ? 'Terakhir ditonton'
        : 'Lanjutkan tontonan';
    final ditandai = e != null || terakhir;
    return Semantics(
      button: true,
      label: '${episode.title}, $keterangan',
      child: KyoraClickable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.radiusBaris),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: ditandai ? K.accentTint : K.surface1,
            borderRadius: BorderRadius.circular(K.radiusBaris),
            border: !ditandai && K.edge != null
                ? Border.all(color: K.edge!)
                : null,
          ),
          child: Row(
            children: [
              _Mini(
                poster: poster,
                width: 124,
                height: 74,
                progres: e == null ? null : (e.completed ? 1 : e.progress),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: KyoraTeks.judulBaris.copyWith(height: 20 / 14),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      keterangan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: e == null ? K.textMuted : K.accentText,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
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
}

/// Petak episode kisi: surface1/accentTint radius 14, label tabular,
/// terakhir berbingkai aksen.
class _PetakEpisode extends StatelessWidget {
  const _PetakEpisode({
    super.key,
    required this.episode,
    required this.entry,
    required this.terakhir,
    required this.onTap,
  });
  final Episode episode;
  final WatchEntry? entry;
  final bool terakhir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Episode ${episode.label}',
    child: KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusInput),
      child: Container(
        decoration: BoxDecoration(
          color: entry != null ? K.accentTint : K.surface1,
          borderRadius: BorderRadius.circular(K.radiusInput),
          border: terakhir
              ? Border.all(color: K.accent, width: 1.5)
              : K.edge == null
              ? null
              : Border.all(color: K.edge!),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          episode.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: K.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            fontFeatures: KyoraTeks.fiturAngkaTabular,
          ),
        ),
      ),
    ),
  );
}

/// Pemilih unduhan — port `DownloadPickerSheet` Kotlin: resolusi dari
/// stream episode acuan (komik: Tajam/Sedang/Hemat), episode/chapter
/// dipilih ketuk atau tahan-geser rentang, yang sudah terunduh tidak
/// bisa dipilih lagi. Antrean lewat [DownloadManager] yang sama;
/// isi chapter komik diambil segar saat tugasnya benar-benar jalan.
class _SheetUnduh extends StatefulWidget {
  const _SheetUnduh({
    required this.detail,
    required this.awal,
    required this.sudahTerunduh,
  });
  final AnimeDetail detail;
  final Episode? awal;
  final Set<String> sudahTerunduh;
  @override
  State<_SheetUnduh> createState() => _SheetUnduhState();
}

class _SheetUnduhState extends State<_SheetUnduh> {
  late final List<Episode> _tersedia;
  late Set<String> _terpilih;
  List<String> _pilihan = const [];
  String _kualitas = '';
  bool _memuatKualitas = true;
  bool _mengantre = false;
  EpisodeVideo? _videoAcuan;
  final ScrollController _scroll = ScrollController();

  bool get _komik => slugKomikUnduh(widget.detail.anime.slug);
  String get _satuan => _komik ? 'chapter' : 'episode';

  // Seleksi rentang tahan-geser (ala galeri, seperti Kotlin).
  int _jangkar = -1;
  int _posisi = -1;
  Set<String> _awalRentang = const {};
  bool _modePilih = true;

  @override
  void initState() {
    super.initState();
    _tersedia = widget.detail.episodes
        .where((e) => !widget.sudahTerunduh.contains(e.slug))
        .toList();
    _terpilih = {
      if (widget.awal != null &&
          _tersedia.any((e) => e.slug == widget.awal!.slug))
        widget.awal!.slug,
    };
    unawaited(_muatKualitas());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _muatKualitas() async {
    if (_komik) {
      // Chapter komik tidak punya stream: kualitasnya Tajam/Sedang/Hemat.
      _pilihan = pilihanKualitasKomik;
      _kualitas = _pilihan.first;
      _memuatKualitas = false;
      return;
    }
    final slug = widget.awal?.slug ?? _tersedia.firstOrNull?.slug;
    if (slug == null || slug.isEmpty) {
      if (mounted) setState(() => _memuatKualitas = false);
      return;
    }
    final app = context.read<AppState>();
    try {
      final video = await app.catalog.episode(slug);
      _videoAcuan = video;
      final streams = semuaStreamUnduh(video, app.serverUtama);
      if (!mounted) return;
      setState(() {
        _pilihan = pilihanKualitasUnduh(streams);
        _kualitas = _pilihan.firstOrNull ?? '';
        _memuatKualitas = false;
      });
    } catch (_) {
      if (mounted) setState(() => _memuatKualitas = false);
    }
  }

  Future<void> _konfirmasi() async {
    if (_mengantre) return;
    setState(() => _mengantre = true);
    final app = context.read<AppState>();
    final anime = widget.detail.anime;
    final dipilih = _tersedia.where((e) => _terpilih.contains(e.slug)).toList();
    var masuk = 0;
    if (_komik) {
      // Isi chapter diambil segar oleh antrean saat tugas jalan;
      // di sini cukup catat chapter + kualitas pilihan.
      for (final e in dipilih) {
        final task = await DownloadManager.instance.enqueueKomik(
          episodeSlug: e.slug,
          animeSlug: anime.slug,
          animeTitle: judul(anime),
          episodeTitle: e.title.isEmpty ? 'Chapter ${e.label}' : e.title,
          episodeNumber: e.label == '—' ? '' : e.label,
          poster: anime.poster,
          quality: _kualitas,
        );
        if (task != null) masuk++;
      }
      if (!mounted) return;
      Navigator.pop(
        context,
        masuk > 0 ? 'Mengunduh $masuk chapter' : 'Sudah ada di perangkat ini',
      );
      return;
    }
    for (final e in dipilih) {
      try {
        final video =
            (e.slug == (widget.awal?.slug ?? _tersedia.firstOrNull?.slug) &&
                _videoAcuan != null)
            ? _videoAcuan!
            : await app.catalog.episode(e.slug);
        final streams = urutStreamUnduh(
          semuaStreamUnduh(video, app.serverUtama),
          _kualitas,
        );
        final task = await DownloadManager.instance.enqueue(
          episodeSlug: e.slug,
          animeSlug: anime.slug,
          animeTitle: judul(anime),
          episodeTitle: 'Episode ${e.label}',
          poster: anime.poster,
          episodeNumber: e.label == '—' ? '' : e.label,
          sources: [
            for (final st in streams)
              DownloadSource(
                quality: _kualitas.isEmpty ? st.quality : _kualitas,
                host: st.provider.isEmpty ? 'Stream utama' : st.provider,
                url: st.url,
                headers: video.headersFor(st),
              ),
          ],
        );
        if (task != null) masuk++;
      } catch (_) {
        // Episode lain tetap dicoba; ringkasan di pesan akhir.
      }
    }
    if (!mounted) return;
    Navigator.pop(
      context,
      masuk > 0 ? 'Mengunduh $masuk episode' : 'Sudah ada di perangkat ini',
    );
  }

  int _indeksDariY(double y) {
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    // Baris 66 + jarak 8.
    return ((y + offset) / 74).floor();
  }

  void _terapkanRentang() {
    if (_jangkar < 0 || _posisi < 0) return;
    final dari = _jangkar < _posisi ? _jangkar : _posisi;
    final sampai = _jangkar < _posisi ? _posisi : _jangkar;
    final rentang = {
      for (var i = dari; i <= sampai && i < _tersedia.length; i++)
        _tersedia[i].slug,
    };
    setState(() {
      _terpilih = _modePilih
          ? {..._awalRentang, ...rentang}
          : _awalRentang.difference(rentang);
    });
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final semua = _terpilih.length == _tersedia.length && _tersedia.isNotEmpty;
    final aktif =
        _terpilih.isNotEmpty &&
        !_memuatKualitas &&
        !_mengantre &&
        _pilihan.contains(_kualitas);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .74,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KyoraSheetHeader(
            judul: 'Unduh',
            subjudul: judul(detail.anime),
            ikon: KyoraIcons.download,
            onClose: () => Navigator.pop(context),
          ),
          if (_tersedia.isEmpty)
            Text(
              detail.episodes.isEmpty
                  ? 'Belum ada $_satuan.'
                  : 'Semua $_satuan sudah tersimpan di perangkat.',
              style: KyoraTeks.caption,
            )
          else ...[
            Row(
              children: [
                Icon(KyoraIcons.highQuality, color: K.accentText, size: 18),
                const SizedBox(width: 8),
                Text(
                  'Resolusi',
                  style: TextStyle(
                    color: K.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_memuatKualitas)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            else if (_pilihan.isEmpty)
              Text('—', style: KyoraTeks.caption)
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final q in _pilihan) ...[
                      KyoraChip(
                        label: q,
                        terpilih: q == _kualitas,
                        onTap: () => setState(() => _kualitas = q),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            if (_komik) ...[
              const SizedBox(height: 4),
              Text(
                keteranganKualitasKomik(_kualitas),
                style: KyoraTeks.caption,
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _komik ? 'Chapter' : 'Episode',
                    style: TextStyle(
                      color: K.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: semua ? 'Batal pilih semua' : 'Pilih semua',
                  child: KyoraClickable(
                    onTap: () => setState(() {
                      _terpilih = semua
                          ? {}
                          : _tersedia.map((e) => e.slug).toSet();
                    }),
                    borderRadius: BorderRadius.circular(K.radiusPil),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          semua ? 'Batal' : 'Pilih semua',
                          style: TextStyle(
                            color: K.accentText,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: GestureDetector(
                onLongPressStart: (d) {
                  final i = _indeksDariY(d.localPosition.dy);
                  if (i < 0 || i >= _tersedia.length) return;
                  _jangkar = i;
                  _posisi = i;
                  _awalRentang = {..._terpilih};
                  _modePilih = !_awalRentang.contains(_tersedia[i].slug);
                  HapticFeedback.heavyImpact();
                  _terapkanRentang();
                },
                onLongPressMoveUpdate: (d) {
                  if (_jangkar < 0) return;
                  // Ambang 35% baris berikutnya, seperti Kotlin.
                  final y =
                      d.localPosition.dy +
                      (_scroll.hasClients ? _scroll.offset : 0);
                  var baru = _posisi;
                  while (baru < _tersedia.length - 1 &&
                      y > (baru + 1) * 74 + 74 * .35) {
                    baru++;
                  }
                  while (baru > 0 && y < baru * 74 - 74 * .35) {
                    baru--;
                  }
                  if (baru != _posisi) {
                    _posisi = baru;
                    HapticFeedback.selectionClick();
                    _terapkanRentang();
                  }
                },
                onLongPressEnd: (_) => _jangkar = _posisi = -1,
                onLongPressCancel: () => _jangkar = _posisi = -1,
                child: ListView.builder(
                  controller: _scroll,
                  shrinkWrap: true,
                  itemExtent: 74,
                  itemCount: _tersedia.length,
                  itemBuilder: (context, i) => Padding(
                    key: ValueKey(_tersedia[i].slug),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _BarisPilihUnduh(
                      komik: _komik,
                      episode: _tersedia[i],
                      poster: detail.anime.poster,
                      aktif: _terpilih.contains(_tersedia[i].slug),
                      onTap: () => setState(() {
                        final slug = _tersedia[i].slug;
                        if (!_terpilih.remove(slug)) _terpilih.add(slug);
                      }),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            KyoraTombol(
              label: _terpilih.isNotEmpty
                  ? 'Unduh ${_terpilih.length} $_satuan'
                  : 'Unduh',
              ikon: KyoraIcons.download,
              lebarPenuh: true,
              memuat: _mengantre,
              onTap: aktif ? () => unawaited(_konfirmasi()) : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Baris episode pemilih unduh: tinggi 66 radius 18, terpilih
/// accentTint + lingkaran centang accent/onAccent, miniatur 16:10
/// radius 12 dengan label episode di atas scrim.
class _BarisPilihUnduh extends StatelessWidget {
  const _BarisPilihUnduh({
    required this.komik,
    required this.episode,
    required this.poster,
    required this.aktif,
    required this.onTap,
  });
  final bool komik;
  final Episode episode;
  final String poster;
  final bool aktif;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: aktif,
    label: episode.title.isEmpty
        ? '${komik ? 'Chapter' : 'Episode'} ${episode.label}'
        : episode.title,
    child: KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusBaris),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 140),
        height: 66,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: aktif ? K.accentTint : K.surface1,
          borderRadius: BorderRadius.circular(K.radiusBaris),
          border: !aktif && K.edge != null ? Border.all(color: K.edge!) : null,
        ),
        child: Row(
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Poster(poster),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [.45, 1],
                          colors: [Colors.transparent, Color(0x99000000)],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 7,
                      bottom: 5,
                      child: Text(
                        '${komik ? 'Ch' : 'Ep'} ${episode.label}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          fontFeatures: KyoraTeks.fiturAngkaTabular,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                episode.title.isEmpty
                    ? '${komik ? 'Chapter' : 'Episode'} ${episode.label}'
                    : episode.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: K.textPrimary,
                  fontSize: 13,
                  height: 17 / 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 24,
              height: 24,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: aktif ? K.accent : K.surface2,
                shape: BoxShape.circle,
              ),
              child: aktif
                  ? Icon(KyoraIcons.checkCircle, color: K.onAccent, size: 15)
                  : null,
            ),
          ],
        ),
      ),
    ),
  );
}
