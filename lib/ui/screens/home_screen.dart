import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/mode_sheet.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import 'browse_screen.dart';
import 'chat_manager_screen.dart';
import 'detail_screen.dart';
import '../widgets/chat_ticker.dart';
import 'global_chat_screen.dart';
import 'notifications_screen.dart';
import 'premium_screen.dart';
import 'search_screen.dart';
import '../kyora_icons.dart';

const int _heroSlides = 3;

const Duration _heroInterval = Duration(milliseconds: 5200);

/// Beranda Kyora — port `HomeScreen.kt`.
///
/// Header akun (avatar + nama + angka riwayat/bookmark), kolom pencarian pil
/// dengan tombol "Cari", hero populer bergiliran (`FeaturedBrowseCard`),
/// pil genre membungkus + lembar semua genre, seksi Update Terbaru
/// (`ongoing`), dan daftar Selesai Tayang (`completed`). Tanpa seksi
/// Lanjutkan Menonton — Kotlin tidak punya; riwayat tetap di Koleksi.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onSearch,
    required this.onProfile,
  });
  final VoidCallback onSearch, onProfile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Anime> _ongoing = [];
  List<Anime> _completed = [];
  List<Genre> _genres = [];
  int _unread = 0;
  Timer? _timerPolling;
  Timer? _timerKatalog;
  int _putaranPolling = 0;
  bool _sedangMuatKatalog = false;
  bool _loadingOngoing = true;
  bool _loadingCompleted = true;
  String? _errorOngoing;
  String? _errorCompleted;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadUnread());
    final app = context.read<AppState>();
    unawaited(app.sinkronBalasanKomentar());
    unawaited(app.periksaPermintaanMasuk());
    // Polling persis Home Kotlin, hanya saat beranda di depan (RESUMED):
    // - 10 dtk: refreshInbox/badge + ticker chat global (di ChatTicker);
    //   tiap putaran ke-3 (30 dtk) permintaan afinitas/teman masuk +
    //   sinkron balasan komentar.
    // - 90 dtk: seksi katalog ongoing + completed disegarkan di tempat
    //   (genre tidak ikut, isi lama tidak dikosongkan).
    _timerPolling = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_diDepan) return;
      _putaranPolling++;
      unawaited(_loadUnread());
      if (_putaranPolling % 3 == 0) {
        final app = context.read<AppState>();
        unawaited(app.periksaPermintaanMasuk());
        unawaited(app.sinkronBalasanKomentar());
      }
    });
    _timerKatalog = Timer.periodic(const Duration(seconds: 90), (_) {
      if (!_diDepan || _sedangMuatKatalog) return;
      unawaited(_load(refresh: true, termasukGenre: false));
    });
  }

  bool get _diDepan {
    if (!mounted || !TickerMode.of(context)) return false;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return false;
    return ModalRoute.of(context)?.isCurrent ?? true;
  }

  @override
  void dispose() {
    _timerPolling?.cancel();
    _timerKatalog?.cancel();
    super.dispose();
  }

  Future<void> _loadUnread() async {
    final app = context.read<AppState>();
    final cloud = app.cloud;
    try {
      final count = await cloud.chatUnread();
      if (mounted) setState(() => _unread = count);
    } catch (_) {
      // Lencana hanya pelengkap.
    }
    // Badge notifikasi dari kotak lokal (GET /inbox tidak boleh dipanggil
    // untuk badge: server menghapus baris legacy setelah dibaca).
    await app.segarkanBadgeNotifikasi();
  }

  Future<void> _openNotifications() async {
    await openPage(context, const NotificationsScreen());
    if (mounted) await _loadUnread();
  }

  Future<void> _load({bool refresh = false, bool termasukGenre = true}) async {
    final api = context.read<AppState>().catalog;
    final mode = api.mode;
    if (!refresh) {
      setState(() {
        if (_ongoing.isEmpty) _loadingOngoing = true;
        if (_completed.isEmpty) _loadingCompleted = true;
        _errorOngoing = null;
        _errorCompleted = null;
      });
    }
    _sedangMuatKatalog = true;
    try {
      await Future.wait([
        () async {
          try {
            final res = await api.list('ongoing', refresh: refresh, mode: mode);
            if (!mounted) return;
            setState(() {
              _ongoing = res.items;
              _errorOngoing = null;
              _loadingOngoing = false;
            });
          } catch (e) {
            if (!mounted) return;
            setState(() {
              if (_ongoing.isEmpty) _errorOngoing = friendlyError(e);
              _loadingOngoing = false;
            });
          }
        }(),
        () async {
          try {
            final res = await api.list(
              'completed',
              refresh: refresh,
              mode: mode,
            );
            if (!mounted) return;
            setState(() {
              _completed = res.items;
              _errorCompleted = null;
              _loadingCompleted = false;
            });
          } catch (e) {
            if (!mounted) return;
            setState(() {
              if (_completed.isEmpty) _errorCompleted = friendlyError(e);
              _loadingCompleted = false;
            });
          }
        }(),
        if (termasukGenre)
          () async {
            try {
              final g = await api.genres(mode: mode);
              if (!mounted) return;
              setState(() => _genres = g);
            } catch (_) {}
          }(),
      ]);
    } finally {
      _sedangMuatKatalog = false;
    }
  }

  void _open(Anime anime) => openPage(context, DetailScreen(slug: anime.slug));

  Future<void> _openChat() async {
    await openPage(context, const GlobalChatScreen());
    if (mounted) await _loadUnread();
  }

  Future<void> _openChatManager() async {
    await openPage(context, const ChatManagerScreen());
    if (mounted) await _loadUnread();
  }

  void _openGenre(Genre g) =>
      openPage(context, GenreBrowseScreen(initialSlug: g.slug));

  /// Lembar Semua Genre — port `GenreBottomSheet` Kotlin: tinggi ±70%
  /// layar, kepala lencana Apps + "All Genres" + jumlah, chip membungkus
  /// jarak 7 padding 12/8 font 12 SemiBold.
  void _showAllGenres() {
    if (_genres.isEmpty) return;
    showKyoraSheet<void>(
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
                  '${_genres.length} genre',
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
                  spacing: K.space8,
                  runSpacing: K.space8,
                  children: [
                    for (final g in _genres)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _openGenre(g);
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

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final heroItems = _ongoing.take(_heroSlides).toList();
    final ongoingUnik = {for (final a in _ongoing) a.slug: a}.values.toList();
    final selesaiUnik = {
      for (final a in _completed) a.slug: a,
    }.values.take(10).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_load(refresh: true), _loadUnread()]);
      },
      child: ListView(
        key: const PageStorageKey('home'),
        restorationId: 'home',
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, K.space12, pad, 0),
            child: _HomeHeader(
              user: app.user,
              historyCount: app.historyMode
                  .map((e) => e.animeSlug)
                  .toSet()
                  .length,
              bookmarkCount: app.bookmarksMode.length,
              onProfile: widget.onProfile,
              unread: _unread,
              onChat: _openChatManager,
              notifUnread: app.notifUnread,
              onNotifications: _openNotifications,
            ),
          ),
          const SizedBox(height: K.space16),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: _KyoraSearchBar(onTap: widget.onSearch),
          ),
          const SizedBox(height: K.space12),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: ChatTicker(onOpen: _openChat),
          ),
          const SizedBox(height: K.space24),
          _JudulSeksi('Sedang Tren', pad: pad, eyebrow: 'Sorotan'),
          const SizedBox(height: K.space12),
          if (heroItems.isNotEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: _PopularHeroCarousel(items: heroItems, onOpen: _open),
            )
          else if (_loadingOngoing)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: const _SkeletonHero(),
            )
          else
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: StatusPanel(
                title: _errorOngoing ?? 'Belum ada sorotan',
                icon: KyoraIcons.whatshot,
                onRetry: _errorOngoing == null
                    ? null
                    : () => _load(refresh: true),
              ),
            ),
          if (app.user != null) ...[
            const SizedBox(height: K.space24),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: _PremiumBanner(
                user: app.user!,
                onOpen: () => openPage(context, const PremiumScreen()),
              ),
            ),
          ],
          const SizedBox(height: K.space24),
          _JudulSeksi(
            'Jelajahi Genre',
            pad: pad,
            eyebrow: 'Kategori',
            onTap: _genres.isEmpty ? null : _showAllGenres,
          ),
          const SizedBox(height: K.space12),
          // Petak 2 kolom: kartu genre besar berwarna jenuh terkendali.
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: _genres.isEmpty
                ? const _SkeletonGenre()
                : Column(
                    children: [
                      for (var i = 0; i < _genres.take(6).length; i += 2)
                        Padding(
                          padding: EdgeInsets.only(bottom: i == 4 ? 0 : 12),
                          child: Row(
                            spacing: 12,
                            children: [
                              Expanded(
                                child: _KartuGenre(
                                  label: _genres[i].name,
                                  indeks: i,
                                  onTap: () => _openGenre(_genres[i]),
                                ),
                              ),
                              Expanded(
                                child: i + 1 < _genres.take(6).length
                                    ? _KartuGenre(
                                        label: _genres[i + 1].name,
                                        indeks: i + 1,
                                        onTap: () => _openGenre(_genres[i + 1]),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: K.space24),
          _JudulSeksi(
            'Update Terbaru',
            pad: pad,
            eyebrow: 'Baru rilis',
            onTap: () => openPage(
              context,
              const CatalogScreen(action: 'ongoing', title: 'Update Terbaru'),
            ),
          ),
          const SizedBox(height: K.space12),
          if (_loadingOngoing && ongoingUnik.isEmpty)
            _SkeletonRail(pad: pad)
          else if (_errorOngoing != null && ongoingUnik.isEmpty)
            StatusPanel(
              title: _errorOngoing!,
              onRetry: () => _load(refresh: true),
            )
          else if (ongoingUnik.isEmpty)
            const StatusPanel(
              title: 'Belum ada data',
              icon: KyoraIcons.movieCreation,
            )
          else
            AnimeRail(
              ongoingUnik.take(18).toList(),
              onOpen: _open,
              berkartu: true,
            ),
          const SizedBox(height: K.space24),
          _JudulSeksi(
            'Selesai Tayang',
            pad: pad,
            eyebrow: 'Tamat',
            onTap: () => openPage(
              context,
              const CatalogScreen(action: 'completed', title: 'Selesai Tayang'),
            ),
          ),
          const SizedBox(height: K.space12),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: _loadingCompleted && selesaiUnik.isEmpty
                ? const AnimeListSkeleton(count: 4)
                : _errorCompleted != null && selesaiUnik.isEmpty
                ? StatusPanel(
                    title: _errorCompleted!,
                    onRetry: () => _load(refresh: true),
                  )
                : selesaiUnik.isEmpty
                ? const StatusPanel(
                    title: 'Belum ada data',
                    icon: KyoraIcons.movieCreation,
                  )
                : Column(
                    children: [
                      for (final anime in selesaiUnik)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: AnimeListRow(
                            anime: anime,
                            onTap: () => _open(anime),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Judul seksi Beranda gaya baru: label kapital letter-spaced, judul
/// 26 w800, aksen garis gradasi, dan pil "Lihat semua".
class _JudulSeksi extends StatelessWidget {
  const _JudulSeksi(this.judul, {required this.pad, this.onTap, this.eyebrow});
  final String judul;
  final double pad;
  final VoidCallback? onTap;
  final String? eyebrow;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: pad),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Text(
                  eyebrow!.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: K.accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.8,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Row(
                children: [
                  Container(
                    width: 5,
                    height: 28,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [K.accent, const Color(0xFFF97316)],
                      ),
                      borderRadius: BorderRadius.circular(50),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      judul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        height: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 10),
          Material(
            color: K.surface,
            borderRadius: BorderRadius.circular(50),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Lihat semua',
                        style: TextStyle(
                          color: K.accent,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Icon(KyoraIcons.chevronRight, size: 17, color: K.accent),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Tekan mengecil halus; diam bila gerak dikurangi.
class _Tekan extends StatefulWidget {
  const _Tekan({required this.onTap, required this.child, this.label});
  final VoidCallback onTap;
  final Widget child;
  final String? label;
  @override
  State<_Tekan> createState() => _TekanState();
}

class _TekanState extends State<_Tekan> {
  bool _ditekan = false;
  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _ditekan = true),
        onTapUp: (_) => setState(() => _ditekan = false),
        onTapCancel: () => setState(() => _ditekan = false),
        child: AnimatedScale(
          scale: _ditekan && !diam ? .97 : 1,
          duration: diam ? Duration.zero : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Skeleton hero seukuran kartu asli: 212 radius [K.radiusKartu] +
/// baris titik indikator (10 + 7) di bawahnya.
class _SkeletonHero extends StatelessWidget {
  const _SkeletonHero();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Skeleton(height: 252, radius: 30),
      SizedBox(height: 10),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Skeleton(width: 20, height: 7, radius: 4),
          SizedBox(width: 6),
          Skeleton(width: 7, height: 7, radius: 4),
          SizedBox(width: 6),
          Skeleton(width: 7, height: 7, radius: 4),
        ],
      ),
    ],
  );
}

/// Skeleton rail Update Terbaru seukuran kartu asli: 130×232 radius 22.
class _SkeletonRail extends StatelessWidget {
  const _SkeletonRail({required this.pad});
  final double pad;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 248,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: pad),
      itemCount: 3,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, _) =>
          const Skeleton(width: 140, height: 248, radius: 28),
    ),
  );
}

/// Banner Premium/VIP kartu besar radius 30, tombol pil emas.
class _PremiumBanner extends StatelessWidget {
  const _PremiumBanner({required this.user, required this.onOpen});
  final UserProfile user;
  final VoidCallback onOpen;

  String _sisa(int untilMs) {
    final sisa = untilMs - DateTime.now().millisecondsSinceEpoch;
    if (sisa <= 0) return '';
    final hari = sisa ~/ Duration.millisecondsPerDay;
    final jam =
        (sisa % Duration.millisecondsPerDay) ~/ Duration.millisecondsPerHour;
    if (hari >= 1) return '$hari hari';
    if (jam >= 1) return '$jam jam';
    return '${(sisa ~/ Duration.millisecondsPerMinute).clamp(1, 59)} menit';
  }

  String _tanggal(int ms) {
    const bulan = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${t.day} ${bulan[t.month - 1]} ${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final aktif = user.isPremium;
    final habis = !aktif && user.premiumUntil > 0;
    final sisa = user.premiumUntil > 0 ? _sisa(user.premiumUntil) : '';
    final judulBanner = aktif
        ? 'Premium aktif'
        : habis
        ? 'Premium sudah habis'
        : 'Kyora Premium';
    final baris = aktif
        ? (sisa.isEmpty ? 'Semua fitur terbuka' : 'Sisa $sisa')
        : habis
        ? 'Berakhir ${_tanggal(user.premiumUntil)}'
        : 'Mulai Rp5.000';
    final ajakan = aktif
        ? 'Perpanjang kapan saja'
        : habis
        ? 'Aktifkan lagi fitur Premium'
        : '3x XP, centang biru, dan lainnya';
    final tombol = aktif
        ? 'Tambah'
        : habis
        ? 'Aktifkan'
        : 'Beli Premium';
    return _Tekan(
      onTap: onOpen,
      label: judulBanner,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(K.action, Colors.black, .25)!,
              K.action,
              Color.lerp(K.accent, const Color(0xFFF97316), .35)!,
            ],
          ),
          borderRadius: BorderRadius.circular(30),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              right: -28,
              top: -36,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: .12),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const _LencanaPremium(),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'VIP · PREMIUM',
                          maxLines: 1,
                          style: TextStyle(
                            color: Color(0xFFFFE08A),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.8,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          judulBanner,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.4,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final teks in [baris, ajakan])
                          Text(
                            teks,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .85),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: K.gold,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            tombol,
                            style: const TextStyle(
                              color: Color(0xFF2A1A00),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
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
}

/// Kartu miring bertuliskan PRO dengan mahkota emas di atasnya.
class _LencanaPremium extends StatelessWidget {
  const _LencanaPremium();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 56,
    height: 52,
    child: Stack(
      children: [
        Positioned(
          left: 2,
          right: 2,
          bottom: 4,
          child: Transform.rotate(
            angle: -.18,
            child: Container(
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF6D4AE8), Color(0xFFB45AC8)],
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFFC93C), width: 1.5),
              ),
              child: const Text(
                'PRO',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: Color(0xFFFFE08A),
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
        ),
        const Positioned(
          left: 17,
          top: 0,
          child: CustomPaint(size: Size(22, 15), painter: _Mahkota()),
        ),
      ],
    ),
  );
}

class _Mahkota extends CustomPainter {
  const _Mahkota();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final jalur = Path()
      ..moveTo(0, h * .2)
      ..lineTo(w * .28, h * .55)
      ..lineTo(w * .5, 0)
      ..lineTo(w * .72, h * .55)
      ..lineTo(w, h * .2)
      ..lineTo(w * .86, h)
      ..lineTo(w * .14, h)
      ..close();
    canvas.drawPath(jalur, Paint()..color = const Color(0xFFFFC93C));
  }

  @override
  bool shouldRepaint(_Mahkota oldDelegate) => false;
}

final ButtonStyle _gayaTombolHeader = IconButton.styleFrom(
  backgroundColor: K.kartuTipis,
  shape: const CircleBorder(),
);

/// Header beranda — port `HomeHeader` di `HomeScreen.kt`.
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.user,
    required this.historyCount,
    required this.bookmarkCount,
    required this.onProfile,
    required this.unread,
    required this.onChat,
    required this.notifUnread,
    required this.onNotifications,
  });

  final UserProfile? user;
  final int historyCount;
  final int bookmarkCount;
  final VoidCallback onProfile;
  final int unread;
  final VoidCallback onChat;
  final int notifUnread;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final nama = (user?.name.trim().isNotEmpty ?? false)
        ? user!.name.trim()
        : 'Kyora';
    final punyaFoto = user?.avatar.isNotEmpty ?? false;
    // Layar sempit (320dp): avatar & tombol header mengecil supaya
    // nama + pil statistik tetap muat tanpa overflow.
    final sempit = MediaQuery.sizeOf(context).width < 360;
    final ukuranAvatar = sempit ? 44.0 : 50.0;
    final ukuranTombol = sempit ? 44.0 : K.sentuhMin;

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onProfile,
            child: Row(
              children: [
                punyaFoto
                    ? FramedAvatar(
                        url: user!.avatar,
                        size: ukuranAvatar,
                        frameId: user!.avatarFrame,
                        userId: user!.id,
                      )
                    : KyoraFaceAvatar(size: ukuranAvatar),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MiniStat(
                              icon: KyoraIcons.history,
                              label: '$historyCount',
                            ),
                            const SizedBox(width: 8),
                            _MiniStat(
                              icon: KyoraIcons.bookmark,
                              label: '$bookmarkCount',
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
        ),
        const SizedBox(width: 6),
        IconButton(
          constraints: BoxConstraints.tightFor(
            width: ukuranTombol,
            height: ukuranTombol,
          ),
          padding: EdgeInsets.zero,
          style: _gayaTombolHeader,
          tooltip: 'Ganti mode',
          onPressed: () async {
            final app = context.read<AppState>();
            final pilih = await pilihMode(context, app.contentMode);
            if (pilih != null) await app.setContentMode(pilih);
          },
          icon: const Icon(KyoraIcons.tukar, size: K.ikonAksi, color: K.text),
        ),
        const SizedBox(width: 6),
        IconButton(
          constraints: BoxConstraints.tightFor(
            width: ukuranTombol,
            height: ukuranTombol,
          ),
          padding: EdgeInsets.zero,
          style: _gayaTombolHeader,
          tooltip: 'Notifikasi',
          onPressed: onNotifications,
          icon: Badge(
            isLabelVisible: notifUnread > 0,
            backgroundColor: K.rose,
            label: Text(notifUnread > 99 ? '99+' : '$notifUnread'),
            child: const Icon(
              KyoraIcons.notif,
              size: K.ikonAksi,
              color: K.text,
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          constraints: BoxConstraints.tightFor(
            width: ukuranTombol,
            height: ukuranTombol,
          ),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            backgroundColor: K.action,
            shape: const CircleBorder(),
          ),
          tooltip: 'Chat',
          onPressed: onChat,
          icon: Badge(
            isLabelVisible: unread > 0,
            backgroundColor: K.rose,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: const Icon(
              KyoraIcons.chatBubble,
              size: K.ikonAksi,
              color: K.text,
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: K.accent),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: K.secondaryText,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

/// Kolom pencarian beranda: pil besar radius 50, CTA pil ungu.
class _KyoraSearchBar extends StatelessWidget {
  const _KyoraSearchBar({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Tekan(
    onTap: onTap,
    label: 'Cari anime, genre, atau judul',
    child: Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.only(left: 20, right: 7, top: 7, bottom: 7),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        children: [
          Icon(KyoraIcons.search, color: K.accent, size: 22),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Cari anime, genre, atau judul…',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: K.muted,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(50),
            ),
            child: const Text(
              'Cari',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Kartu genre besar 2 kolom: warna jenuh terkendali bergilir,
/// ikon watermark besar di kanan, label 16 w800.
class _KartuGenre extends StatelessWidget {
  const _KartuGenre({
    required this.label,
    required this.indeks,
    required this.onTap,
  });
  final String label;
  final int indeks;
  final VoidCallback onTap;

  static const _palet = [
    (Color(0xFF6D4AE8), Color(0xFF432CA8)),
    (Color(0xFF0E7490), Color(0xFF164E63)),
    (Color(0xFFBE185D), Color(0xFF831843)),
    (Color(0xFFEA580C), Color(0xFF9A3412)),
    (Color(0xFF2563EB), Color(0xFF1E3A8A)),
    (Color(0xFF059669), Color(0xFF065F46)),
  ];
  static const _ikon = [
    KyoraIcons.whatshot,
    KyoraIcons.favorite,
    KyoraIcons.star,
    KyoraIcons.movieCreation,
    KyoraIcons.liveTv,
    KyoraIcons.apps,
  ];

  @override
  Widget build(BuildContext context) {
    final (atas, bawah) = _palet[indeks % _palet.length];
    return _Tekan(
      onTap: onTap,
      label: 'Genre $label',
      child: Container(
        height: 76,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [atas, bawah],
          ),
          borderRadius: BorderRadius.circular(24),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              right: -12,
              bottom: -16,
              child: Transform.rotate(
                angle: -.3,
                child: Icon(
                  _ikon[indeks % _ikon.length],
                  size: 76,
                  color: Colors.white.withValues(alpha: .16),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton petak genre seukuran aslinya (3 baris × 76).
class _SkeletonGenre extends StatelessWidget {
  const _SkeletonGenre();
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < 3; i++)
        Padding(
          padding: EdgeInsets.only(bottom: i == 2 ? 0 : 12),
          child: const Row(
            spacing: 12,
            children: [
              Expanded(child: Skeleton(height: 76, radius: 24)),
              Expanded(child: Skeleton(height: 76, radius: 24)),
            ],
          ),
        ),
    ],
  );
}

/// Hero bergiliran — port `PopularHeroCarousel` & `FeaturedBrowseCard` Kotlin.
class _PopularHeroCarousel extends StatefulWidget {
  const _PopularHeroCarousel({required this.items, required this.onOpen});
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;

  @override
  State<_PopularHeroCarousel> createState() => _PopularHeroCarouselState();
}

class _PopularHeroCarouselState extends State<_PopularHeroCarousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;
  bool _tickerAktif = true;
  bool _ruteAktif = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerAktif = TickerMode.of(context);
    _ruteAktif = ModalRoute.of(context)?.isCurrent ?? false;
    _timer?.cancel();
    if (!MediaQuery.disableAnimationsOf(context) && widget.items.length > 1) {
      _timer = Timer.periodic(_heroInterval, (_) {
        if (_controller.hasClients && mounted && _tickerAktif && _ruteAktif) {
          _controller.animateToPage(
            (_index + 1) % widget.items.length,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeInOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 252,
        child: PageView.builder(
          controller: _controller,
          itemCount: widget.items.length,
          onPageChanged: (v) => setState(() => _index = v),
          itemBuilder: (context, i) {
            final anime = widget.items[i];
            return _FeaturedBrowseCard(
              anime: anime,
              label: '${i + 1}',
              onTap: () => widget.onOpen(anime),
            );
          },
        ),
      ),
      if (widget.items.length > 1) ...[
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.items.length, (i) {
            final active = i == _index;
            return GestureDetector(
              onTap: () => _controller.animateToPage(
                i,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
              ),
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 360),
                curve: Curves.easeOutCubic,
                margin: EdgeInsets.symmetric(horizontal: 3),
                width: active ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active ? K.accent : K.muted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            );
          }),
        ),
      ],
    ],
  );
}

/// Kartu tren besar: poster kiri, info kanan, peringkat lingkaran emas.
/// Stat hanya dari data asli (skor/episode/tipe/status/genre/sinopsis).
class _FeaturedBrowseCard extends StatelessWidget {
  const _FeaturedBrowseCard({
    required this.anime,
    required this.label,
    required this.onTap,
  });

  final Anime anime;

  /// Nomor peringkat (1..3) sebagai teks.
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final episodeMentah = anime.episode.trim();
    final episode = episodeMentah.isEmpty
        ? ''
        : episodeMentah
              .replaceFirst(
                RegExp(r'^episode\s+', caseSensitive: false),
                'Ep. ',
              )
              .replaceFirst(
                RegExp(r'^chapter\s+', caseSensitive: false),
                'Ch. ',
              );
    final episodeLabel =
        episode.toLowerCase().contains('ep') || episode.startsWith('Ch')
        ? episode
        : 'Ep. $episode';
    // Kolom info hero sempit: dua chip saja supaya label tidak terpotong
    // jadi singkatan yang tidak terbaca pada 360dp.
    final chips = [
      if (anime.status.isNotEmpty) anime.status,
      ...anime.genres.take(anime.status.isNotEmpty ? 1 : 2),
      if (anime.type.isNotEmpty && anime.genres.isEmpty) anime.type,
    ];
    final sinopsis = anime.synopsis.replaceAll(RegExp(r'<[^>]*>'), '').trim();
    return _Tekan(
      onTap: onTap,
      label: judul(anime),
      child: Container(
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(30),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 118,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Poster(anime.poster, label: judul(anime)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFFFFD34D), Color(0xFFF5B301)],
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            label,
                            style: const TextStyle(
                              color: Color(0xFF2A1A00),
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'SEDANG TREN',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFFF97316),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      judul(anime),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.4,
                        height: 1.15,
                      ),
                    ),
                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var ci = 0; ci < chips.length; ci++) ...[
                            if (ci > 0) const SizedBox(width: 6),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: K.accent.withValues(alpha: .16),
                                  borderRadius: BorderRadius.circular(50),
                                ),
                                child: Text(
                                  chips[ci],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: K.accent,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    if (sinopsis.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Expanded(
                        child: Text(
                          sinopsis,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (anime.score.isNotEmpty) ...[
                          const Icon(KyoraIcons.star, size: 16, color: K.gold),
                          const SizedBox(width: 4),
                          Text(
                            anime.score,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 14),
                        ],
                        if (episodeLabel.isNotEmpty) ...[
                          Icon(KyoraIcons.playCircle, size: 16, color: K.muted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              episodeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        if (episodeLabel.isEmpty) const Spacer(),
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: K.primaryBrush,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            KyoraIcons.playArrow,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ],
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
