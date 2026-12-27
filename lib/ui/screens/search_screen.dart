import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/catalog_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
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
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: K.accent.withValues(alpha: .16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(KyoraIcons.apps, color: K.accent, size: 20),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Semua Genre',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.4,
                    ),
                  ),
                ),
                Text(
                  '${genres.length} genre',
                  style: const TextStyle(
                    color: K.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final g in genres)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          openPage(
                            context,
                            GenreBrowseScreen(initialSlug: g.slug),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: K.surface,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            g.name,
                            maxLines: 1,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: double.infinity, height: 20),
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
          const SizedBox(height: 10),
          Text(
            'CARI JUDUL',
            style: TextStyle(
              color: K.accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Container(
                width: 5,
                height: 34,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [K.accent, const Color(0xFFF97316)],
                  ),
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Pencarian',
                  maxLines: 1,
                  style: TextStyle(
                    color: K.text,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.7,
                    height: 1.05,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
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
              // Enter: simpan riwayat langsung (Kotlin onSubmit).
              unawaited(_simpanTerakhir(_query, _modeKonten));
              _fetch();
            },
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _ShortcutChip(
                  label: 'Genre',
                  icon: KyoraIcons.apps,
                  onTap: () => unawaited(_pilihGenre()),
                ),
                const SizedBox(width: 8),
                _ShortcutChip(
                  label: 'Tipe',
                  icon: KyoraIcons.liveTv,
                  onTap: () => openPage(context, const TypeBrowseScreen()),
                ),
                const SizedBox(width: 8),
                _ShortcutChip(
                  label: 'A–Z',
                  icon: KyoraIcons.sort,
                  onTap: () => openPage(context, const AzBrowseScreen()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: browsing
                ? _recent.isEmpty
                      ? StatusPanel(
                          title: 'Cari $kata favoritmu',
                          icon: KyoraIcons.search,
                          subtitle: 'Ketik judul di atas.',
                        )
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 24),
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

/// Kepala hasil — persis Kotlin: "Hasil untuk …" 12.5 Bold + "N judul"
/// 10.5 redup; saat memuat jumlah diganti kerangka 44x11.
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
            style: const TextStyle(
              color: K.text,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -.3,
            ),
          ),
        ),
        if (jumlah == null)
          const Skeleton(width: 44, height: 11, radius: 5)
        else
          Text(
            '$jumlah judul',
            style: const TextStyle(
              color: K.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    ),
  );
}

/// Kolom input 56dp radius 16 — port `SearchField` Kotlin, autofocus:
/// layar cari dibuka = langsung siap mengetik.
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
  Widget build(BuildContext context) => Container(
    height: 62,
    padding: const EdgeInsets.only(left: 20, right: 10),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 20,
          height: 20,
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
            autofocus: true,
            onChanged: onChanged,
            onSubmitted: (_) => onSubmitted(),
            textInputAction: TextInputAction.search,
            cursorColor: K.accent,
            style: const TextStyle(color: K.text, fontSize: 15.5),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: K.muted, fontSize: 15.5),
              filled: false,
              isCollapsed: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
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
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: K.surface,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Icon(KyoraIcons.close, color: K.text, size: 17),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Pencarian terakhir — port `RecentSearches` Kotlin: chip membungkus
/// jarak 8 padding 14/9 ikon cari 13, kepala 13 Bold + "Clear" 11.5.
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
            const Expanded(
              child: Text(
                'Pencarian terakhir',
                style: TextStyle(
                  color: K.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.3,
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClear,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Hapus semua',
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
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(kata),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: K.surface,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(KyoraIcons.history, size: 16, color: K.accent),
                      const SizedBox(width: 6),
                      Text(
                        kata,
                        maxLines: 1,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Chip shortcut jelajah dengan gaya `ChipJelajah`/`PillTab` Kotlin:
/// 36dp, padding horizontal 16, font 13, KyoraSecondary + redup Medium,
/// ikon 16. Semua chip setara (bukan tab tipe), jadi tidak ada keadaan
/// terpilih.
class _ShortcutChip extends StatelessWidget {
  const _ShortcutChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      alignment: Alignment.center,
      constraints: BoxConstraints(minHeight: 46),
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: K.elevated,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: K.accent),
          const SizedBox(width: 7),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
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
      title: Text(
        widget.title,
        style: const TextStyle(
          color: K.text,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -.4,
        ),
      ),
    ),
    body: DaftarKatalogTakHingga(
      pager: _pager,
      kosong: 'Belum ada judul di halaman ini',
      tepi: KyoraDimensScope.of(context).paddingLayar,
    ),
  );
}
