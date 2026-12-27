import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/catalog_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mode_sheet.dart';
import '../kyora_icons.dart';
import 'browse_screen.dart';

/// Jumlah layar Pencarian yang sedang terbuka. Gerbang di `main.dart`
/// memakainya supaya ganti mode konten tidak menutup rute Pencarian
/// (popUntil + splash ulang terasa seperti crash dan menghilangkan
/// kueri); layar ini menyesuaikan mode sendiri lewat [_SearchScreenState].
final ValueNotifier<int> jumlahPencarianTerbuka = ValueNotifier<int>(0);

/// Pencarian — port `SearchScreen.kt`: autofocus, jeda 450ms, satu pager
/// per kata kunci (paging tak hingga), riwayat per mode konten.
///
/// Tidak ada tab tipe (Anime/Pengguna/sejenisnya): pencarian selalu
/// mengikuti mode konten aktif (anime/donghua/manga/manhwa/manhua) —
/// placeholder, riwayat, dan endpoint hasil semuanya per mode itu.
/// Shortcut Genre/Tipe/A–Z tetap ada sebagai jalan jelajah mode aktif.
/// Ganti mode selagi layar terbuka: kueri dipertahankan, riwayat dan
/// hasil berganti ke mode baru, pencarian diulang untuk mode baru.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with RestorationMixin {
  // Query + kata terkirim direstorasi (rememberSaveable Kotlin).
  final RestorableTextEditingController _textR =
      RestorableTextEditingController();
  TextEditingController get _text => _textR.value;
  final RestorableString _submittedR = RestorableString('');
  String get _submitted => _submittedR.value;
  set _submitted(String v) => _submittedR.value = v;
  Timer? _debounce;
  Timer? _timerSimpan;
  List<String> _recent = [];
  String _query = '';

  /// Mode konten yang sedang dilayani layar ini. Disinkronkan dari
  /// [AppState.contentMode] lewat listener, bukan dibaca bebas saat
  /// build/simpan, supaya riwayat dan hasil tidak pernah tercampur
  /// antar mode selagi pergantian mode berlangsung.
  String _modeKonten = 'anime';
  AppState? _app;
  PagerKatalog? _pager;
  String _jadwalSimpanUntuk = '';

  String get _labelMode => switch (_modeKonten) {
    'donghua' => 'Donghua',
    'manga' => 'Manga',
    'manhwa' => 'Manhwa',
    'manhua' => 'Manhua',
    _ => 'Anime',
  };

  String get _kunciRiwayat => kunciRiwayatCari(_modeKonten);

  List<String> _muatRiwayat(AppState app, String mode) =>
      (app.preferences.getStringList(kunciRiwayatCari(mode)) ?? [])
          .where((s) => s.trim().isNotEmpty)
          .toList();

  @override
  String? get restorationId => 'search';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_textR, 'query');
    registerForRestoration(_submittedR, 'submitted');
    if (initialRestore && _text.text.trim().isNotEmpty) {
      // Hasil dicari ulang untuk query yang direstorasi, di mode aktif.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _changed(_text.text);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    jumlahPencarianTerbuka.value++;
    final app = context.read<AppState>();
    _app = app;
    _modeKonten = app.contentMode;
    // Riwayat terpisah per mode konten (anime/donghua/manga/manhwa/manhua).
    _recent = _muatRiwayat(app, _modeKonten);
    app.addListener(_dengarMode);
  }

  /// Ganti mode konten selagi Pencarian terbuka: buang hasil dan jadwal
  /// mode lama, muat riwayat mode baru, pertahankan kueri, lalu cari
  /// ulang untuk mode baru. Hasil mode lama yang telat selesai jatuh ke
  /// pager yang sudah dibuang (penjaga identitas di [_fetch]), jadi
  /// tidak ada sisa hasil mode lama yang tampil.
  void _dengarMode() {
    final app = _app;
    if (!mounted || app == null || app.contentMode == _modeKonten) return;
    _debounce?.cancel();
    _timerSimpan?.cancel();
    _jadwalSimpanUntuk = '';
    setState(() {
      _modeKonten = app.contentMode;
      _recent = _muatRiwayat(app, _modeKonten);
      _pager = null;
      _submitted = '';
    });
    if (_query.length >= 2) _fetch();
  }

  Future<void> _simpanTerakhir(String kata, String mode) async {
    // Kata dari mode lama tidak boleh masuk riwayat mode baru.
    if (!mounted || mode != _modeKonten) return;
    final baru = tambahRiwayatCari(_recent, kata);
    if (baru == _recent) return;
    setState(() => _recent = baru);
    await context.read<AppState>().preferences.setStringList(
      kunciRiwayatCari(mode),
      baru,
    );
  }

  Future<void> _hapusTerakhir() async {
    final kunci = _kunciRiwayat;
    setState(() => _recent = []);
    await context.read<AppState>().preferences.remove(kunci);
  }

  void _changed(String value) {
    _debounce?.cancel();
    _timerSimpan?.cancel();
    _jadwalSimpanUntuk = '';
    final bersih = value.trim();
    setState(() {
      _query = bersih;
      if (bersih.isEmpty) {
        _submitted = '';
        _pager = null;
      }
    });
    if (bersih.length < 2) return;
    // Cari otomatis saat mengetik dengan jeda 450ms (Kotlin).
    _debounce = Timer(const Duration(milliseconds: 450), _fetch);
  }

  /// Satu pager per kata kunci + mode: hasil kata/mode lama yang telat
  /// selesai jatuh ke pager yang sudah dibuang, tidak menimpa hasil baru
  /// (Kotlin).
  void _fetch() {
    final kata = _query;
    if (kata.length < 2) return;
    if (kata == _submitted && _pager != null) {
      unawaited(_pager!.refresh());
      return;
    }
    final mode = _modeKonten;
    final api = context.read<AppState>().catalog;
    late final PagerKatalog pager;
    pager = PagerKatalog(
      (page) => api.list('search', page: page, query: kata, mode: mode),
      onChanged: () {
        if (!mounted || _pager != pager) return;
        setState(() {});
        // Simpan riwayat hanya bila hasil sempat tampil (Kotlin: jeda
        // 1200ms setelah item pertama muncul), sekali per kata kunci.
        if (pager.items.isNotEmpty && _jadwalSimpanUntuk != kata) {
          _jadwalSimpanUntuk = kata;
          _timerSimpan?.cancel();
          _timerSimpan = Timer(
            const Duration(milliseconds: 1200),
            () => unawaited(_simpanTerakhir(kata, mode)),
          );
        }
      },
    );
    setState(() {
      _submitted = kata;
      _pager = pager;
    });
    unawaited(pager.refresh());
  }

  /// Lembar genre — sama dengan `GenreBottomSheet` Kotlin (lihat Beranda).
  Future<void> _pilihGenre() async {
    final app = context.read<AppState>();
    final mode = _modeKonten;
    List<Genre> genres;
    try {
      genres = await app.catalog.genres();
    } catch (e) {
      if (mounted && mode == _modeKonten) message(context, e);
      return;
    }
    // Mode berganti selagi genre dimuat: daftar genre mode lama dibuang.
    if (!mounted || mode != _modeKonten) return;
    await showKyoraSheet<void>(
      context,
      builder: (sheetCtx) => SizedBox(
        height: MediaQuery.sizeOf(sheetCtx).height * .64,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KyoraSheetHeader(
              judul: 'Semua genre',
              subjudul: '${genres.length} genre',
              ikon: KyoraIcons.apps,
              onClose: () => Navigator.pop(sheetCtx),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: K.space8,
                  runSpacing: K.space8,
                  children: [
                    for (final g in genres)
                      KyoraChip(
                        label: g.name,
                        terpilih: false,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          openPage(
                            context,
                            GenreBrowseScreen(initialSlug: g.slug),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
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

  @override
  void dispose() {
    _app?.removeListener(_dengarMode);
    jumlahPencarianTerbuka.value--;
    _debounce?.cancel();
    _timerSimpan?.cancel();
    _textR.dispose();
    _submittedR.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final kata = _labelMode.toLowerCase();
    final browsing = _query.isEmpty;
    final terlaluPendek = _query.isNotEmpty && _query.length < 2;
    final pager = _pager;
    final menunggu =
        _query.length >= 2 && (_query != _submitted || pager == null);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          _SearchField(
            controller: _text,
            loading: menunggu || (pager?.loading ?? false),
            hasText: _text.text.isNotEmpty,
            hint: 'Cari judul $kata…',
            onChanged: _changed,
            onClear: () {
              _text.clear();
              _changed('');
            },
            onSubmitted: () {
              _debounce?.cancel();
              if (_query.length < 2) return;
              // Enter: simpan riwayat langsung.
              unawaited(_simpanTerakhir(_query, _modeKonten));
              _fetch();
            },
          ),
          const SizedBox(height: 10),
          SizedBox(
            // Chip 36 di font normal; tumbuh mengikuti skala font.
            height: 16 + MediaQuery.textScalerOf(context).scale(20),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                KyoraChip(
                  label: _labelMode,
                  ikon: KyoraIcons.tukar,
                  terpilih: false,
                  onTap: () async {
                    final app = context.read<AppState>();
                    final pilih = await pilihMode(context, app.contentMode);
                    if (pilih != null) await app.setContentMode(pilih);
                  },
                ),
                const SizedBox(width: 8),
                KyoraChip(
                  label: 'Genre',
                  ikon: KyoraIcons.apps,
                  terpilih: false,
                  onTap: () => unawaited(_pilihGenre()),
                ),
                const SizedBox(width: 8),
                KyoraChip(
                  label: 'Tipe',
                  ikon: KyoraIcons.liveTv,
                  terpilih: false,
                  onTap: () => openPage(context, const TypeBrowseScreen()),
                ),
                const SizedBox(width: 8),
                KyoraChip(
                  label: 'A–Z',
                  ikon: KyoraIcons.sort,
                  terpilih: false,
                  onTap: () => openPage(context, const AzBrowseScreen()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: browsing
                ? _recent.isEmpty
                      ? StatusPanel(
                          title: 'Cari $kata favoritmu',
                          icon: KyoraIcons.search,
                          subtitle: 'Ketik judul di atas.',
                        )
                      : ListView(
                          padding: const EdgeInsets.only(
                            bottom: K.ruangBawahAman,
                          ),
                          children: [
                            _RecentSearches(
                              items: _recent,
                              onPick: _pilihTerakhir,
                              onClear: () => unawaited(_hapusTerakhir()),
                            ),
                          ],
                        )
                : terlaluPendek
                ? const StatusPanel(
                    title: 'Mencari…',
                    subtitle: 'Ketik minimal 2 huruf.',
                    icon: KyoraIcons.search,
                  )
                : menunggu || pager == null
                ? ListView(
                    children: [
                      _KepalaHasil(query: _query, jumlah: null),
                      const AnimeListSkeleton(count: 6),
                    ],
                  )
                : DaftarKatalogTakHingga(
                    key: ValueKey('$_modeKonten:$_submitted'),
                    pager: pager,
                    kosong: '$_labelMode tidak ditemukan',
                    kosongSubjudul: 'Coba kata kunci lain, misalnya “naruto”.',
                    header: _KepalaHasil(
                      query: _submitted,
                      jumlah: pager.items.length,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Kepala hasil: "Hasil untuk …" 13 Bold + "N judul" caption tabular;
/// saat memuat jumlah diganti kerangka 44x11.
class _KepalaHasil extends StatelessWidget {
  const _KepalaHasil({required this.query, required this.jumlah});
  final String query;
  final int? jumlah;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'Hasil untuk “$query”',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: K.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (jumlah == null)
          const Skeleton(width: 44, height: 11, radius: 5)
        else
          Text(
            '$jumlah judul',
            style: KyoraTeks.caption.copyWith(
              fontFeatures: KyoraTeks.fiturAngkaTabular,
            ),
          ),
      ],
    ),
  );
}

/// Kolom pencarian (skill §7.2): KyoraKolom surface2 radius 14
/// tinggi min 48, ring fokus aksen, autofocus; ikon awal berganti
/// spinner saat memuat, tombol hapus 40 di akhir.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.loading,
    required this.hasText,
    required this.hint,
    required this.onChanged,
    required this.onClear,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool loading;
  final bool hasText;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) => KyoraKolom(
    controller: controller,
    hint: hint,
    autofocus: true,
    ikonAwal: loading ? null : KyoraIcons.search,
    ikonAkhir: loading
        ? const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        : hasText
        ? KyoraTombolIkon(
            ikon: KyoraIcons.close,
            label: 'Hapus pencarian',
            terisi: false,
            ukuran: 40,
            ukuranIkon: 16,
            onTap: onClear,
          )
        : null,
    onChanged: onChanged,
    onSubmitted: (_) => onSubmitted(),
    textInputAction: TextInputAction.search,
  );
}

/// Pencarian terakhir: judul seksi 16 ExtraBold + "Hapus" aksen,
/// chip riwayat §7.2 membungkus jarak 8.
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Pencarian terakhir',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KyoraTeks.judulSeksi,
              ),
            ),
            Semantics(
              button: true,
              label: 'Hapus riwayat pencarian',
              child: KyoraClickable(
                onTap: onClear,
                borderRadius: BorderRadius.circular(K.radiusPil),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Hapus',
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
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kata in items)
              KyoraChip(
                label: kata,
                ikon: KyoraIcons.search,
                terpilih: false,
                onTap: () => onPick(kata),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Daftar satu aksi katalog (Lihat Semua Beranda) — paging tak hingga.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.action, required this.title});
  final String action, title;
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  late final PagerKatalog _pager;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().catalog;
    final mode = api.mode;
    _pager = PagerKatalog(
      (page) => api.list(widget.action, page: page, mode: mode),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    unawaited(_pager.refresh());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        KyoraTombolIkon(
          ikon: KyoraIcons.tukar,
          label: 'Ganti mode',
          terisi: false,
          onTap: () async {
            final app = context.read<AppState>();
            final pilih = await pilihMode(context, app.contentMode);
            if (pilih != null) await app.setContentMode(pilih);
          },
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: DaftarKatalogTakHingga(
      pager: _pager,
      kosong: 'Belum ada judul di halaman ini',
      tepi: KyoraDimensScope.of(context).paddingLayar,
    ),
  );
}
