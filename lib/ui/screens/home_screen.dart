import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/warna_nama.dart';
import '../widgets/mode_sheet.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/banner_upcoming.dart';
import '../widgets/beranda_pilihan.dart';
import '../widgets/cahaya_soft.dart';
import '../widgets/common.dart';
import '../widgets/ikon_kyora.dart';
import '../widgets/lencana_vip.dart';
import 'browse_screen.dart';
import 'chat_manager_screen.dart';
import 'detail_screen.dart';
import '../widgets/chat_ticker.dart';
import 'global_chat_screen.dart';
import '../widgets/banner_pengumuman.dart';
import 'notifications_screen.dart';
import 'premium_screen.dart';
import 'search_screen.dart';
import '../kyora_icons.dart';

const int _heroSlides = 3;

const Duration _heroInterval = Duration(milliseconds: 5200);

/// Beranda Kyora — port `HomeScreen.kt`.
///
/// Header akun (avatar + nama + angka riwayat/bookmark), tombol cari, banner
/// pengumuman, hero populer bergiliran (`FeaturedBrowseCard`),
/// kartu genre warna-warni + lembar semua genre, banner upcoming tahun ini
/// (mode anime saja, data yang sama dengan rail Akan Rilis), seksi Update
/// Terbaru (`ongoing`), dan daftar Selesai Tayang (`completed`). Tanpa seksi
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
  List<Anime> _upcoming = [];

  /// Tahun data [_upcoming] yang sedang tampil; label banner/rail
  /// mengikuti tahun ini, bukan jam saat build.
  int _tahunUpcoming = DateTime.now().year;
  List<Anime> _completed = [];
  List<Genre> _genres = [];
  int _unread = 0;
  Timer? _timerPolling;
  Timer? _timerKatalog;
  Timer? _timerUlang;
  int _putaranPolling = 0;
  bool _sedangMuatKatalog = false;
  bool _loadingOngoing = true;
  bool _loadingUpcoming = true;
  bool _loadingCompleted = true;
  bool _loadingGenre = true;

  /// Muat awal belum lengkap dan percobaan ulang terjadwal: seksi kosong
  /// tetap skeleton, bukan "Belum ada data", sampai percobaan habis.
  bool _mencobaLagi = false;
  String? _errorOngoing;
  String? _errorUpcoming;
  String? _errorCompleted;

  @override
  void initState() {
    super.initState();
    unawaited(_muatAwal());
    unawaited(_loadUnread());
    final app = context.read<AppState>();
    unawaited(app.sinkronBalasanKomentar());
    unawaited(app.periksaPermintaanMasuk());
    // Polling persis Home Kotlin, hanya saat beranda di depan (RESUMED):
    // - 10 dtk: refreshInbox/badge + ticker chat global (di ChatTicker);
    //   tiap putaran ke-3 (30 dtk) permintaan afinitas/teman masuk +
    //   sinkron balasan komentar.
    // - 5 mnt: seksi katalog ongoing + completed disegarkan di tempat
    //   (genre tidak ikut, isi lama tidak dikosongkan). Refresh melewati
    //   cache aplikasi, jadi jangan terlalu sering membebani VelyDocs.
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
    _timerKatalog = Timer.periodic(const Duration(minutes: 5), (_) {
      if (!_diDepan || _sedangMuatKatalog) return;
      unawaited(_load(refresh: true, termasukGenre: false));
    });
  }

  /// Muat pertama (termasuk sesudah ganti akun). Bila ada seksi yang gagal
  /// atau kosong, minta ulang langsung ke server, tidak menunggu timer katalog.
  Future<void> _muatAwal([int percobaan = 0]) async {
    await _load(refresh: percobaan > 0);
    final lengkap =
        _ongoing.isNotEmpty && _completed.isNotEmpty && _genres.isNotEmpty;
    if (!mounted) return;
    if (lengkap || percobaan >= 3) {
      if (_mencobaLagi) setState(() => _mencobaLagi = false);
      return;
    }
    setState(() => _mencobaLagi = true);
    // Timer (bukan Future.delayed) supaya bisa dibatalkan saat layar ditutup.
    _timerUlang = Timer(
      Duration(seconds: 2 * (percobaan + 1)),
      () => unawaited(_muatAwal(percobaan + 1)),
    );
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
    _timerUlang?.cancel();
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
        if (_genres.isEmpty) _loadingGenre = true;
        if (_ongoing.isEmpty) _loadingOngoing = true;
        if (_upcoming.isEmpty) _loadingUpcoming = true;
        if (_completed.isEmpty) _loadingCompleted = true;
        _errorOngoing = null;
        _errorUpcoming = null;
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
        // Upcoming hanya mode anime; mode lain tidak memanggil endpoint
        // ini dan seksinya tidak tampil.
        if (mode == 'anime')
          () async {
            try {
              final tahun = DateTime.now().year;
              final res = await api.list(
                'upcoming',
                refresh: refresh,
                mode: mode,
                year: tahun,
                sort: 'popular',
              );
              if (!mounted) return;
              setState(() {
                _upcoming = res.items;
                _tahunUpcoming = tahun;
                _errorUpcoming = null;
                _loadingUpcoming = false;
              });
            } catch (e) {
              if (!mounted) return;
              setState(() {
                if (_upcoming.isEmpty) _errorUpcoming = friendlyError(e);
                _loadingUpcoming = false;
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
              final g = await api.genres(mode: mode, refresh: refresh);
              if (!mounted) return;
              setState(() {
                // Hasil kosong tidak menimpa genre yang sudah tampil.
                if (g.isNotEmpty) _genres = g;
                _loadingGenre = false;
              });
            } catch (_) {
              if (mounted) setState(() => _loadingGenre = false);
            }
          }(),
      ]);
    } finally {
      _sedangMuatKatalog = false;
    }
  }

  void _open(Anime anime) => openPage(
    context,
    DetailScreen(slug: anime.slug, animeAwal: anime),
  );

  Future<void> _openChat() async {
    await openPage(context, const GlobalChatScreen(), ringan: true);
    if (mounted) await _loadUnread();
  }

  Future<void> _openPengumuman(String roomId) =>
      openPage(context, GlobalChatScreen(roomId: roomId), ringan: true);

  Future<void> _openChatManager() async {
    await openPage(context, const ChatManagerScreen());
    if (mounted) await _loadUnread();
  }

  void _openGenre(Genre g) => openPage(
    context,
    GenreBrowseScreen(initialSlug: g.slug, daftar: _genres),
  );

  void _showAllGenres() {
    if (_genres.isEmpty) return;
    unawaited(
      tampilkanSemuaGenre(context, genres: _genres, onGenre: _openGenre),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final heroItems = _ongoing.take(_heroSlides).toList();
    // Banner upcoming memakai data rail Akan Rilis yang sama (tanpa
    // request tambahan): lima paling dinanti, tanpa duplikat slug.
    final bannerUpcoming = {for (final a in _upcoming) a.slug: a}.values
        .take(5)
        .toList();
    final memuatUpcoming =
        (_loadingUpcoming || _mencobaLagi) && _upcoming.isEmpty;
    final ongoingUnik = {for (final a in _ongoing) a.slug: a}.values.toList();
    final selesaiUnik = {for (final a in _completed) a.slug: a}.values
        .take(10)
        .toList();

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_load(refresh: true), _loadUnread()]);
      },
      // Column (bukan ListView) supaya banner, ticker chat, dan hero tidak
      // dibuang saat keluar layar lalu dimuat ulang waktu digulir balik.
      child: SingleChildScrollView(
        key: const PageStorageKey('home'),
        restorationId: 'home',
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MasukHalus(
              urutan: 0,
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, K.space12, pad, 0),
                child: _HomeHeader(
                  user: app.user,
                  onProfile: widget.onProfile,
                  onSearch: widget.onSearch,
                  unread: _unread,
                  onChat: _openChatManager,
                  notifUnread: app.notifUnread,
                  onNotifications: _openNotifications,
                ),
              ),
            ),
            const SizedBox(height: K.space16),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: BannerPengumuman(onOpen: _openPengumuman),
            ),
            if (heroItems.isNotEmpty) ...[
              MasukHalus(
                urutan: 2,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: _PopularHeroCarousel(items: heroItems, onOpen: _open),
                ),
              ),
            ] else if (_loadingOngoing || _mencobaLagi) ...[
              MasukHalus(
                urutan: 2,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: const _SkeletonHero(),
                ),
              ),
            ] else ...[
              // Kosong/gagal sesudah semua percobaan: ruang hero tetap
              // setinggi aslinya supaya isi di bawah tidak melompat.
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: SizedBox(
                  height: 212,
                  child: StatusPanel(
                    title: _errorOngoing ?? 'Belum ada data',
                    icon: KyoraIcons.movieCreation,
                    onRetry: () => _load(refresh: true),
                  ),
                ),
              ),
            ],
            const SizedBox(height: K.space12),
            MasukHalus(
              urutan: 3,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: ChatTicker(onOpen: _openChat),
              ),
            ),
            if (app.user != null) ...[
              const SizedBox(height: K.space12),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: _PremiumBanner(
                  user: app.user!,
                  onOpen: () => openPage(context, const PremiumScreen()),
                ),
              ),
            ] else if (app.booting) ...[
              // Sesi belum pulih: skeleton seukuran banner VIP supaya
              // banner tidak muncul tiba-tiba dan menggeser isi.
              const SizedBox(height: K.space12),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: const Skeleton(height: 76, radius: 24),
              ),
            ],
            const SizedBox(height: K.space24),
            GenrePilihan(
              genres: _genres,
              memuat: _loadingGenre || (_mencobaLagi && _genres.isEmpty),
              onCobaLagi: () => _load(refresh: true),
              jenis: app.appModeLabel.toLowerCase(),
              pad: pad,
              onGenre: _openGenre,
              onSemua: _genres.isEmpty ? null : _showAllGenres,
            ),
            // Banner upcoming hanya mode anime. Saat memuat tampil
            // skeleton seukuran aslinya; kosong/gagal sesudah semua
            // percobaan banner disembunyikan dan rail Akan Rilis di
            // bawah yang menampilkan statusnya, supaya tidak dobel.
            if (app.contentMode == 'anime' &&
                (bannerUpcoming.isNotEmpty || memuatUpcoming)) ...[
              const SizedBox(height: K.space24),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: bannerUpcoming.isNotEmpty
                    ? BannerUpcomingCarousel(
                        items: bannerUpcoming,
                        tahun: _tahunUpcoming,
                        onOpen: _open,
                      )
                    : const SkeletonBannerUpcoming(),
              ),
            ],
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
            if ((_loadingOngoing || _mencobaLagi) && ongoingUnik.isEmpty)
              _SkeletonRail(pad: pad)
            else if (_errorOngoing != null && ongoingUnik.isEmpty)
              StatusPanel(
                title: _errorOngoing!,
                onRetry: () => _load(refresh: true),
              )
            else if (ongoingUnik.isEmpty)
              StatusPanel(
                title: 'Belum ada data',
                icon: KyoraIcons.movieCreation,
                onRetry: () => _load(refresh: true),
              )
            else
              AnimeRail(
                ongoingUnik.take(18).toList(),
                onOpen: _open,
                berkartu: true,
              ),
            if (app.contentMode == 'anime') ...[
              const SizedBox(height: K.space24),
              _JudulSeksi(
                'Akan Rilis Tahun Ini',
                pad: pad,
                onTap: () => openPage(
                  context,
                  const CatalogScreen(
                    action: 'upcoming',
                    title: 'Akan Rilis Tahun Ini',
                  ),
                ),
              ),
              const SizedBox(height: K.space12),
              if ((_loadingUpcoming || _mencobaLagi) && _upcoming.isEmpty)
                _SkeletonRail(pad: pad)
              else if (_errorUpcoming != null && _upcoming.isEmpty)
                StatusPanel(
                  title: _errorUpcoming!,
                  onRetry: () => _load(refresh: true),
                )
              else if (_upcoming.isEmpty)
                StatusPanel(
                  title: 'Belum ada anime upcoming tahun ini',
                  icon: KyoraIcons.movieCreation,
                  onRetry: () => _load(refresh: true),
                )
              else
                AnimeRail(
                  _upcoming.take(18).toList(),
                  onOpen: _open,
                  berkartu: true,
                ),
            ],
            const SizedBox(height: K.space24),
            _JudulSeksi(
              'Selesai Tayang',
              pad: pad,
              onTap: () => openPage(
                context,
                const CatalogScreen(
                  action: 'completed',
                  title: 'Selesai Tayang',
                ),
              ),
            ),
            const SizedBox(height: K.space12),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: (_loadingCompleted || _mencobaLagi) && selesaiUnik.isEmpty
                  ? const AnimeListSkeleton(count: 4)
                  : _errorCompleted != null && selesaiUnik.isEmpty
                  ? StatusPanel(
                      title: _errorCompleted!,
                      onRetry: () => _load(refresh: true),
                    )
                  : selesaiUnik.isEmpty
                  ? StatusPanel(
                      title: 'Belum ada data',
                      icon: KyoraIcons.movieCreation,
                      onRetry: () => _load(refresh: true),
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
          child: Align(
            alignment: Alignment.centerLeft,
            // Cahaya aksen samar berkumpul di awal judul seksi.
            child: CahayaSoft(
              warna: K.accent,
              intensitas: .55,
              sebaran: 18,
              posisi: const Alignment(-.55, 0),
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

/// Skeleton rail Update Terbaru seukuran kartu asli: 130×232 radius 22.
class _SkeletonRail extends StatelessWidget {
  const _SkeletonRail({required this.pad});
  final double pad;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 232,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: pad),
      itemCount: 3,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, _) =>
          const Skeleton(width: 130, height: 232, radius: 22),
    ),
  );
}

/// Banner Premium di Beranda: lencana bermahkota, tiga baris keterangan,
/// dan tombol pil. Keadaannya: aktif, sudah habis, atau belum pernah.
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
        ? 'VIP aktif'
        : habis
        ? 'VIP sudah habis'
        : 'Kyora VIP';
    final baris = aktif
        ? (sisa.isEmpty ? 'Semua fitur terbuka' : 'Sisa $sisa')
        : habis
        ? 'Berakhir ${_tanggal(user.premiumUntil)}'
        : 'Mulai Rp5.000';
    final ajakan = aktif
        ? 'Perpanjang kapan saja'
        : habis
        ? 'Aktifkan lagi fitur VIP'
        : '3x XP, centang biru, dan lainnya';
    final tombol = aktif
        ? 'Tambah'
        : habis
        ? 'Aktifkan'
        : 'Beli';
    // Cahaya warna lencana VIP berkumpul di kiri, memudar ke kanan.
    return CahayaSoft(
      warna: K.action,
      intensitas: .75,
      sebaran: 22,
      posisi: const Alignment(-.72, 0),
      child: Material(
        color: K.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: [
                const LencanaVip(besar: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        judulBanner,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      for (final teks in [baris, ajakan])
                        Text(
                          teks,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    gradient: K.primaryBrush,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    tombol,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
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
}

final ButtonStyle _gayaTombolHeader = IconButton.styleFrom(
  backgroundColor: K.kartuTipis,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
);

/// Sapaan header beranda menurut jam perangkat.
String sapaanWaktu(DateTime waktu) => switch (waktu.hour) {
  >= 4 && < 11 => 'Selamat pagi',
  >= 11 && < 15 => 'Selamat siang',
  >= 15 && < 18 => 'Selamat sore',
  _ => 'Selamat malam',
};

/// Header beranda — port `HomeHeader` di `HomeScreen.kt`.
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.user,
    required this.onProfile,
    required this.onSearch,
    required this.unread,
    required this.onChat,
    required this.notifUnread,
    required this.onNotifications,
  });

  final UserProfile? user;
  final VoidCallback onProfile, onSearch;
  final int unread;
  final Future<void> Function() onChat;
  final int notifUnread;
  final Future<void> Function() onNotifications;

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
                      NamaWarna(
                        nama,
                        id: idWarnaNama(user?.avatarFrame ?? ''),
                        cadangan: K.text,
                        ukuran: 18,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sapaanWaktu(DateTime.now()),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        _TombolHeader(
          ikon: IkonKyora.cari,
          tooltip: 'Cari',
          onTap: () async => onSearch(),
        ),
        _TombolHeader(
          ikon: IkonKyora.tukar,
          ukuran: K.ikonAksi + 3,
          tooltip: 'Ganti mode',
          onTap: () async {
            final app = context.read<AppState>();
            final pilih = await pilihMode(context, app.contentMode);
            if (pilih != null) await app.setContentMode(pilih);
          },
        ),
        _TombolHeader(
          ikon: IkonKyora.lonceng,
          tooltip: 'Notifikasi',
          lencana: notifUnread,
          onTap: onNotifications,
        ),
        _TombolHeader(
          ikon: IkonKyora.obrolan,
          tooltip: 'Chat',
          lencana: unread,
          onTap: onChat,
        ),
      ],
    );
  }
}

/// Tombol header: ikon bergaris saat diam, terisi selama ditekan dan selama
/// halaman/lembar yang dibukanya masih tampil.
class _TombolHeader extends StatefulWidget {
  const _TombolHeader({
    required this.ikon,
    required this.tooltip,
    required this.onTap,
    this.ukuran = K.ikonAksi + 4,
    this.lencana = 0,
  });

  final IkonKyora ikon;
  final String tooltip;
  final Future<void> Function() onTap;
  final double ukuran;
  final int lencana;

  @override
  State<_TombolHeader> createState() => _TombolHeaderState();
}

class _TombolHeaderState extends State<_TombolHeader> {
  bool _ditekan = false;
  bool _terbuka = false;

  void _tekan(bool nilai) {
    if (mounted) setState(() => _ditekan = nilai);
  }

  Future<void> _buka() async {
    setState(() => _terbuka = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _terbuka = false);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _tekan(true),
    onPointerUp: (_) => _tekan(false),
    onPointerCancel: (_) => _tekan(false),
    child: IconButton(
      constraints: const BoxConstraints.tightFor(
        width: K.sentuhMin,
        height: K.sentuhMin,
      ),
      padding: EdgeInsets.zero,
      style: _gayaTombolHeader,
      tooltip: widget.tooltip,
      onPressed: _buka,
      icon: Badge(
        isLabelVisible: widget.lencana > 0,
        backgroundColor: K.rose,
        label: Text(widget.lencana > 99 ? '99+' : '${widget.lencana}'),
        child: GambarIkonKyora(
          widget.ikon,
          size: widget.ukuran,
          aktif: _ditekan || _terbuka,
        ),
      ),
    ),
  );
}

/// Hero bergiliran — port `PopularHeroCarousel` dan
/// `FeaturedBrowseCard` Kotlin.
class _PopularHeroCarousel extends StatefulWidget {
  const _PopularHeroCarousel({required this.items, required this.onOpen});
  final List<Anime> items;
  final ValueChanged<Anime> onOpen;

  @override
  State<_PopularHeroCarousel> createState() => _PopularHeroCarouselState();
}

class _PopularHeroCarouselState extends State<_PopularHeroCarousel> {
  // < 1 supaya kartu berikutnya mengintip.
  final PageController _controller = PageController(viewportFraction: .92);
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
          padEnds: false,
          clipBehavior: Clip.none,
          itemCount: widget.items.length,
          onPageChanged: (v) => setState(() => _index = v),
          itemBuilder: (context, i) {
            final anime = widget.items[i];
            return Padding(
              padding: const EdgeInsets.only(right: 10),
              child: KartuSorotan(
                anime: anime,
                nomor: i + 1,
                onTap: () => widget.onOpen(anime),
              ),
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
