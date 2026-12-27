import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/catalog_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../kyora_icons.dart';
import 'browse_screen.dart';
import 'public_profile_screen.dart';

/// Pencarian — port `SearchScreen.kt`: autofocus, jeda 450ms, satu pager
/// per kata kunci (paging tak hingga), riwayat per mode konten. Tab
/// Pengguna + shortcut Genre/Tipe/A–Z adalah tambahan Flutter yang
/// dipertahankan dengan gaya chip persis Kotlin.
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

  @override
  String? get restorationId => 'search';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_textR, 'query');
    registerForRestoration(_submittedR, 'submitted');
    if (initialRestore && _text.text.trim().isNotEmpty) {
      // Hasil dicari ulang untuk query yang direstorasi.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _changed(_text.text);
      });
    }
  }

  PagerKatalog? _pager;
  String _jadwalSimpanUntuk = '';
  int _mode = 0; // 0 = katalog, 1 = pengguna
  List<ChatPerson> _users = [];
  String? _userError;
  bool _userLoading = false;
  int _userRequest = 0;

  String get _kunciRiwayat =>
      kunciRiwayatCari(context.read<AppState>().contentMode);

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    // Riwayat terpisah per mode konten (anime/donghua/manga/manhwa/manhua);
    // layar dibuat ulang tiap ganti mode (ValueKey di shell).
    _recent = (app.preferences.getStringList(_kunciRiwayat) ?? [])
        .where((s) => s.trim().isNotEmpty)
        .toList();
  }

  Future<void> _simpanTerakhir(String kata) async {
    final baru = tambahRiwayatCari(_recent, kata);
    if (!mounted || baru == _recent) return;
    setState(() => _recent = baru);
    await context.read<AppState>().preferences.setStringList(
      _kunciRiwayat,
      baru,
    );
  }

  Future<void> _hapusTerakhir() async {
    setState(() => _recent = []);
    await context.read<AppState>().preferences.remove(_kunciRiwayat);
  }

  void _changed(String value) {
    _debounce?.cancel();
    _timerSimpan?.cancel();
    _userRequest++;
    final bersih = value.trim();
    setState(() {
      _query = bersih;
      if (bersih.isEmpty) {
        _submitted = '';
        _pager = null;
      }
      _users = [];
      _userError = null;
      _userLoading = bersih.length >= 2 && _mode == 1;
    });
    if (bersih.length < 2) return;
    // Cari otomatis saat mengetik dengan jeda 450ms (Kotlin).
    _debounce = Timer(
      const Duration(milliseconds: 450),
      () => _mode == 0 ? _fetch() : _fetchUsers(),
    );
  }

  /// Satu pager per kata kunci: hasil kata lama yang telat selesai jatuh ke
  /// pager yang sudah dibuang, tidak menimpa hasil kata baru (Kotlin).
  void _fetch() {
    final kata = _query;
    if (kata.length < 2) return;
    if (kata == _submitted && _pager != null) {
      unawaited(_pager!.refresh());
      return;
    }
    final api = context.read<AppState>().catalog;
    late final PagerKatalog pager;
    pager = PagerKatalog(
      (page) => api.list('search', page: page, query: kata),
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
            () => unawaited(_simpanTerakhir(kata)),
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

  Future<void> _fetchUsers() async {
    final kata = _query;
    if (kata.length < 2) {
      if (mounted) setState(() => _userLoading = false);
      return;
    }
    final id = ++_userRequest;
    setState(() {
      _userLoading = true;
      _userError = null;
    });
    try {
      final found = await context.read<AppState>().cloud.searchPeople(kata);
      if (!mounted || id != _userRequest) return;
      setState(() {
        _users = found;
        _userLoading = false;
      });
    } catch (e) {
      if (!mounted || id != _userRequest) return;
      setState(() {
        _userError = friendlyError(e);
        _userLoading = false;
      });
    }
  }

  void _setMode(int mode) {
    if (_mode == mode) return;
    _debounce?.cancel();
    _userRequest++;
    setState(() {
      _mode = mode;
      _users = [];
      _userError = null;
      _userLoading = false;
    });
    if (_query.length >= 2) {
      if (mode == 0) {
        _fetch();
      } else {
        unawaited(_fetchUsers());
      }
    }
  }

  /// Lembar genre — sama dengan `GenreBottomSheet` Kotlin (lihat Beranda).
  Future<void> _pilihGenre() async {
    final app = context.read<AppState>();
    List<Genre> genres;
    try {
      genres = await app.catalog.genres();
    } catch (e) {
      if (mounted) message(context, e);
      return;
    }
    if (!mounted) return;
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
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: K.accent.withValues(alpha: .16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(KyoraIcons.apps, color: K.accent, size: 15),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'All Genres',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${genres.length} genres',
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
                            horizontal: 12,
                            vertical: 8,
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
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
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
    if (_mode == 0) {
      _fetch();
    } else {
      unawaited(_fetchUsers());
    }
  }

  Widget _buildUsers() {
    if (_query.isEmpty) {
      return const StatusPanel(
        title: 'Cari pengguna Kyora',
        subtitle: 'Ketik nama, username, atau ID publik minimal 2 huruf.',
        icon: KyoraIcons.person,
      );
    }
    if (_query.length < 2) {
      return const StatusPanel(
        title: 'Mencari…',
        subtitle: 'Ketik minimal 2 huruf.',
        icon: KyoraIcons.search,
      );
    }
    if (_userLoading && _users.isEmpty) {
      return ListView(children: const [AnimeListSkeleton(count: 5)]);
    }
    if (_userError != null && _users.isEmpty) {
      return StatusPanel(
        title: _userError!,
        onRetry: () => unawaited(_fetchUsers()),
      );
    }
    if (_users.isEmpty) {
      return const StatusPanel(
        title: 'Pengguna tidak ditemukan',
        icon: KyoraIcons.searchOff,
        subtitle: 'Coba nama, username, atau ID publik lain.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _users.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final p = _users[i];
        return Material(
          color: K.surface,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: ClipOval(
              child: Poster(p.avatar, width: 42, height: 42, label: p.name),
            ),
            title: Text(
              p.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: p.publicId.isEmpty
                ? null
                : Text(
                    'ID ${p.publicId}',
                    style: const TextStyle(color: K.muted, fontSize: 11.5),
                  ),
            trailing: const Icon(
              KyoraIcons.chevronRight,
              color: K.muted,
              size: 20,
            ),
            onTap: () => openPage(context, PublicProfileScreen(userId: p.id)),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _timerSimpan?.cancel();
    _textR.dispose();
    _submittedR.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final kata = app.appModeLabel.toLowerCase();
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
            loading: _mode == 0
                ? (menunggu || (pager?.loading ?? false))
                : _userLoading,
            hasText: _text.text.isNotEmpty,
            hint: _mode == 0 ? 'Cari judul $kata…' : 'Cari pengguna…',
            onChanged: _changed,
            onClear: () {
              _text.clear();
              _changed('');
            },
            onSubmitted: () {
              _debounce?.cancel();
              if (_query.length < 2) return;
              if (_mode == 0) {
                // Enter: simpan riwayat langsung (Kotlin onSubmit).
                unawaited(_simpanTerakhir(_query));
                _fetch();
              } else {
                unawaited(_fetchUsers());
              }
            },
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _ShortcutChip(
                  label: app.appModeLabel,
                  icon: KyoraIcons.movieCreation,
                  aktif: _mode == 0,
                  onTap: () => _setMode(0),
                ),
                const SizedBox(width: 8),
                _ShortcutChip(
                  label: 'Pengguna',
                  icon: KyoraIcons.person,
                  aktif: _mode == 1,
                  onTap: () => _setMode(1),
                ),
                const SizedBox(width: 8),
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
          const SizedBox(height: 12),
          Expanded(
            child: _mode == 1
                ? _buildUsers()
                : browsing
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
                    key: ValueKey(_submitted),
                    pager: pager,
                    kosong: '${app.appModeLabel} tidak ditemukan',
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
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (jumlah == null)
          const Skeleton(width: 44, height: 11, radius: 5)
        else
          Text(
            '$jumlah judul',
            style: const TextStyle(color: K.muted, fontSize: 10.5),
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
    height: 56,
    padding: const EdgeInsets.only(left: 14, right: 8),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(16),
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
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: K.elevated,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(KyoraIcons.close, color: K.text, size: 15),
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
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClear,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Clear',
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
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: K.surface,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(KyoraIcons.search, size: 13, color: K.muted),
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
          ],
        ),
      ],
    ),
  );
}

/// Chip tab/shortcut tambahan Flutter dengan gaya `ChipJelajah`/`PillTab`
/// Kotlin: 36dp, padding horizontal 16, font 13, terpilih gradien aksen +
/// putih Bold, tidak terpilih KyoraSecondary + redup Medium, ikon 16.
class _ShortcutChip extends StatelessWidget {
  const _ShortcutChip({
    required this.label,
    required this.icon,
    this.aktif = false,
    required this.onTap,
  });
  final String label;
  final IconData icon;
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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: aktif ? Colors.white : K.muted),
          const SizedBox(width: 7),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: aktif ? Colors.white : K.muted,
              fontSize: 13,
              fontWeight: aktif ? FontWeight.w700 : FontWeight.w500,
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
    _pager = PagerKatalog(
      (page) => api.list(widget.action, page: page),
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    unawaited(_pager.refresh());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: DaftarKatalogTakHingga(
      pager: _pager,
      kosong: 'Belum ada judul di halaman ini',
      tepi: KyoraDimensScope.of(context).paddingLayar,
    ),
  );
}
