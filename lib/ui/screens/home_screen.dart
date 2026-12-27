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

/// Pasangan gradien pil genre, dipakai bergiliran.
const List<List<Color>> _warnaGenre = [
  [Color(0xFF7B3FB5), Color(0xFFC0498F)],
  [Color(0xFF2876B5), Color(0xFF2F9E9A)],
  [Color(0xFF5B4BD6), Color(0xFF8B5CF6)],
  [Color(0xFFB4532A), Color(0xFFC98A1E)],
];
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
                  '${_genres.length} genres',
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

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final heroItems = _ongoing.take(_heroSlides).toList();
    final ongoingUnik = {for (final a in _ongoing) a.slug: a}.values.toList();
    final selesaiUnik = {for (final a in _completed) a.slug: a}.values
        .take(10)
        .toList();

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
              notifUnread: app.notifUnread + app.clanNotifUnread,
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
          if (heroItems.isNotEmpty) ...[
            const SizedBox(height: K.space12),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: _PopularHeroCarousel(items: heroItems, onOpen: _open),
            ),
          ] else if (_loadingOngoing) ...[
            const SizedBox(height: K.space12),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: const _SkeletonHero(),
            ),
          ],
          if (app.user != null) ...[
            const SizedBox(height: K.space12),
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
            'Genre',
            pad: pad,
            onTap: _genres.isEmpty ? null : _showAllGenres,
          ),
          const SizedBox(height: K.space12),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Wrap(
              spacing: K.space8,
              runSpacing: K.space8,
              children: [
                _GenrePill(
                  label: 'All Genres',
                  unggulan: true,
                  onTap: _showAllGenres,
                ),
                for (final (i, g) in _genres.take(8).indexed)
                  _GenrePill(
                    label: g.name,
                    warna: _warnaGenre[i % _warnaGenre.length],
                    onTap: () => _openGenre(g),
                  ),
              ],
            ),
          ),
          const SizedBox(height: K.space24),
          _JudulSeksi(
            'Update Terbaru',
            pad: pad,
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
                          padding: const EdgeInsets.only(bottom: 10),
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

/// Judul seksi Beranda: 16 ExtraBold + aksi "Lihat Semua" aksen.
/// Jarak antar seksi (24) dan judul→isi (12) diatur daftar induk,
/// bukan widget ini, supaya ritmenya konsisten.
class _JudulSeksi extends StatelessWidget {
  const _JudulSeksi(this.judul, {required this.pad, this.onTap});
  final String judul;
  final double pad;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: pad),
    child: Row(
      children: [
        Expanded(
          child: Text(
            judul,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
        if (onTap != null)
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(50),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Lihat Semua',
                    style: TextStyle(
                      color: K.secondaryText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Icon(
                    KyoraIcons.chevronRight,
                    size: 18,
                    color: K.secondaryText,
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// Skeleton hero seukuran kartu asli: 212 radius [K.radiusKartu] +
/// baris titik indikator (10 + 7) di bawahnya.
class _SkeletonHero extends StatelessWidget {
  const _SkeletonHero();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Skeleton(height: 212, radius: K.radiusKartu),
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

/// Skeleton rail Update Terbaru seukuran `AnimeRail` asli: tinggi 259,
/// ubin lebar 130 (poster 2:3 radius 14 + judul 2 baris + sub),
/// jarak antar ubin 12, mulai dari padding layar.
class _SkeletonRail extends StatelessWidget {
  const _SkeletonRail({required this.pad});
  final double pad;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 259,
    child: ListView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.only(left: pad),
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          const SizedBox(
            width: 130,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(aspectRatio: 2 / 3, child: Skeleton(radius: 14)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 32,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Skeleton(height: 12, radius: 4),
                            SizedBox(height: 8),
                            FractionallySizedBox(
                              widthFactor: 0.65,
                              child: Skeleton(height: 12, radius: 4),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 2),
                      FractionallySizedBox(
                        widthFactor: 0.4,
                        child: Skeleton(height: 12, radius: 4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

/// Banner "Kyora Premium" di Beranda — port `BannerPremium` Kotlin.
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

  @override
  Widget build(BuildContext context) {
    final aktif = user.isPremium;
    final sisa = user.premiumUntil > 0 ? _sisa(user.premiumUntil) : '';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(K.latarAtas, K.action, .55)!,
              Color.lerp(K.latarAtas, K.action, .18)!,
            ],
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: K.action.withValues(alpha: .24),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        K.gold.withValues(alpha: .42),
                        K.gold.withValues(alpha: .08),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    color: K.gold,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        aktif ? 'Premium aktif' : 'Kyora Premium',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        aktif
                            ? (sisa.isEmpty
                                  ? 'Semua fitur terbuka'
                                  : 'Sisa $sisa')
                            : 'Mulai Rp5.000 · semua fitur terbuka',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 10),
                Container(
                  padding: EdgeInsets.fromLTRB(14, 8, 9, 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFC93C),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: const [
                      BoxShadow(color: Color(0xFFB7860B), offset: Offset(0, 3)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        aktif ? 'Tambah' : 'Beli',
                        style: const TextStyle(
                          color: Color(0xFF211A08),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Icon(
                        KyoraIcons.chevronRight,
                        color: Color(0xFF211A08),
                        size: 15,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!aktif) ...[
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (ikon, label) in const [
                      (KyoraIcons.speed, '3x XP'),
                      (KyoraIcons.verified, 'Centang biru'),
                      (KyoraIcons.image, 'Background & GIF'),
                      (KyoraIcons.chatBubble, 'Popup chat'),
                      (KyoraIcons.comment, '15 komentar'),
                      (KyoraIcons.gift, 'Bonus Kyrstal'),
                    ])
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x14FFFFFF),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Row(
                          children: [
                            Icon(ikon, color: K.gold, size: 13),
                            const SizedBox(width: 5),
                            Text(
                              label,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final ButtonStyle _gayaTombolHeader = IconButton.styleFrom(
  backgroundColor: K.kartuTipis,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
                        size: 40,
                        frameId: user!.avatarFrame,
                        userId: user!.id,
                      )
                    : const KyoraFaceAvatar(size: 40),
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
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          _MiniStat(
                            icon: KyoraIcons.history,
                            label: '$historyCount',
                          ),
                          const SizedBox(width: 10),
                          _MiniStat(
                            icon: KyoraIcons.bookmark,
                            label: '$bookmarkCount',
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
        const SizedBox(width: 6),
        IconButton(
          constraints: const BoxConstraints.tightFor(
            width: K.sentuhMin,
            height: K.sentuhMin,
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
          constraints: const BoxConstraints.tightFor(
            width: K.sentuhMin,
            height: K.sentuhMin,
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
          constraints: const BoxConstraints.tightFor(
            width: K.sentuhMin,
            height: K.sentuhMin,
          ),
          padding: EdgeInsets.zero,
          style: _gayaTombolHeader,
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
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 12, color: K.muted),
      const SizedBox(width: 3),
      Text(
        label,
        style: const TextStyle(
          color: K.muted,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

/// Kolom pencarian beranda — port `KyoraSearchBar` di `HomeScreen.kt`.
class _KyoraSearchBar extends StatelessWidget {
  const _KyoraSearchBar({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Cari anime, genre, atau judul',
    child: Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: EdgeInsets.only(left: 18, right: 6, top: 6, bottom: 6),
          child: Row(
            children: [
              const Icon(KyoraIcons.search, color: K.muted, size: 20),
              const SizedBox(width: 11),
              const Expanded(
                child: Text(
                  'Cari anime, genre, atau judul…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: K.muted, fontSize: 13),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: K.primaryBrush,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Cari',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Satu pil genre bergradien. Pil "All Genres" memakai gradien aksen.
class _GenrePill extends StatelessWidget {
  const _GenrePill({
    required this.label,
    required this.onTap,
    this.warna,
    this.unggulan = false,
  });

  final String label;
  final VoidCallback onTap;
  final List<Color>? warna;
  final bool unggulan;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: warna == null ? K.primaryBrush : K.kilapBrush(warna!),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (unggulan) ...[
                  const Icon(KyoraIcons.apps, size: 13, color: Colors.white),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
        height: 212,
        child: PageView.builder(
          controller: _controller,
          itemCount: widget.items.length,
          onPageChanged: (v) => setState(() => _index = v),
          itemBuilder: (context, i) {
            final anime = widget.items[i];
            return _FeaturedBrowseCard(
              anime: anime,
              label: 'BARU #${i + 1}',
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

class _FeaturedBrowseCard extends StatelessWidget {
  const _FeaturedBrowseCard({
    required this.anime,
    required this.label,
    required this.onTap,
  });

  final Anime anime;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final info = [
      label,
      if (anime.episode.isNotEmpty)
        anime.episode.toLowerCase().contains('ep') ||
                anime.episode.startsWith('Ch')
            ? anime.episode
            : 'Ep ${anime.episode}',
      if (anime.score.isNotEmpty) '★ ${anime.score}',
    ].join('  ·  ');
    return ClipRRect(
      borderRadius: BorderRadius.circular(K.radiusKartu),
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Poster(anime.poster, label: judul(anime)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [.35, 1],
                  colors: [Colors.transparent, Color(0xF2111017)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          judul(anime),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          info,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.secondaryText,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: K.action,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      KyoraIcons.playArrow,
                      color: Colors.white,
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
