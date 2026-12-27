import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/warna_nama.dart';
import '../widgets/verified_badge.dart';
import 'afinitas_screen.dart';
import 'catur_screen.dart';
import 'clan_screen.dart';
import 'kyroom_screen.dart';
import 'kyrstal_screen.dart';
import 'leaderboard_screen.dart';

/// Explore — port `ExploreScreen.kt`: banner Leaderboard berisi podium
/// Giveaway/Level/Clan yang bergeser sungguhan dan berganti otomatis,
/// lalu lima kartu menu komunitas. Afinitas/Clan/Game/Kyroom tampil
/// **dalam tab** (navigator bersarang) dan navbar **disembunyikan** selama
/// sub-layar itu terbuka (Kotlin `gameLayarPenuh`), Gacha membuka toko.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, this.onSubLayar});

  /// Dipanggil saat sub-layar dalam tab terbuka/tertutup; shell memakai
  /// ini untuk menyembunyikan navbar + ruang bawahnya.
  final ValueChanged<bool>? onSubLayar;
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _nav = GlobalKey<NavigatorState>();
  int _kedalaman = 1;

  void _bukaDalamTab(Widget halaman) {
    _nav.currentState?.push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => halaman,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Tombol kembali sistem menutup sub-layar dalam tab dulu.
    canPop: _kedalaman <= 1,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _nav.currentState?.maybePop();
    },
    child: Navigator(
      key: _nav,
      observers: [
        _PengamatKedalaman((d) {
          if (mounted && d != _kedalaman) {
            setState(() => _kedalaman = d);
            final sub = d > 1;
            // Di luar fase build navigasi supaya shell aman setState.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) widget.onSubLayar?.call(sub);
            });
          }
        }),
      ],
      onGenerateRoute: (_) => PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        pageBuilder: (context, _, _) => _ExploreUtama(
          onMenu: (judul) {
            switch (judul) {
              case 'Afinitas':
                _bukaDalamTab(const AfinitasScreen());
              case 'Clan':
                _bukaDalamTab(const ClanScreen());
              case 'Game':
                _bukaDalamTab(const GameCaturScreen());
              case 'Kyroom':
                _bukaDalamTab(const KyroomScreen());
              case 'Gacha':
                openPage(
                  Navigator.of(context, rootNavigator: true).context,
                  const KyrstalScreen(),
                );
            }
          },
        ),
      ),
    ),
  );
}

class _PengamatKedalaman extends NavigatorObserver {
  _PengamatKedalaman(this.onUbah);
  final ValueChanged<int> onUbah;
  int _d = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onUbah(++_d);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onUbah(--_d);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onUbah(--_d);
}

class _Menu {
  const _Menu(this.judul, this.subjudul);
  final String judul, subjudul;

  /// Fase awal tiap kartu supaya tidak bergerak serempak (Kotlin: jumlah
  /// kode huruf judul % 100 / 100).
  double get geser => (judul.codeUnits.fold(0, (a, b) => a + b) % 100) / 100;
}

const _menu = [
  _Menu('Afinitas', 'Relationship map'),
  _Menu('Clan', 'Join a squad'),
  _Menu('Gacha', 'Summon borders'),
  _Menu('Game', 'Chess duels'),
  _Menu('Kyroom', 'Voice chat'),
];

class _ExploreUtama extends StatefulWidget {
  const _ExploreUtama({required this.onMenu});
  final ValueChanged<String> onMenu;
  @override
  State<_ExploreUtama> createState() => _ExploreUtamaState();
}

class _ExploreUtamaState extends State<_ExploreUtama> {
  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    // Jarak antar item 12 seperti LazyColumn Kotlin; judul ringkas
    // (26sp w800 ls -0.6, atas 6 bawah 10).
    return ListView(
      restorationId: 'explore',
      padding: EdgeInsets.only(
        bottom: K.ruangBawahNavbar + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
          child: const Text(
            'Explore',
            maxLines: 1,
            style: TextStyle(
              color: K.text,
              fontSize: 23,
              fontWeight: FontWeight.w800,
              letterSpacing: -.6,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: _BannerLeaderboard(
            onOpen: (tab) => openPage(
              // Navigator akar: leaderboard layar penuh di atas shell.
              Navigator.of(context, rootNavigator: true).context,
              LeaderboardScreen(initialTab: tab),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad + 4, 16, pad + 4, 0),
          child: const Text(
            'Menu',
            style: TextStyle(
              color: K.muted,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (var i = 0; i < _menu.length; i += 2)
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: _KartuMenu(
                    _menu[i],
                    () => widget.onMenu(_menu[i].judul),
                  ),
                ),
                Expanded(
                  child: i + 1 < _menu.length
                      ? _KartuMenu(
                          _menu[i + 1],
                          () => widget.onMenu(_menu[i + 1].judul),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Tekan mengecil 0.96 (port `kyoraClickable`).
class _Tekan extends StatefulWidget {
  const _Tekan({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;
  @override
  State<_Tekan> createState() => _TekanState();
}

class _TekanState extends State<_Tekan> {
  bool _ditekan = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: widget.onTap,
    onTapDown: (_) => setState(() => _ditekan = true),
    onTapUp: (_) => setState(() => _ditekan = false),
    onTapCancel: () => setState(() => _ditekan = false),
    child: AnimatedScale(
      scale: _ditekan ? .96 : 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutBack,
      child: widget.child,
    ),
  );
}

class _KartuMenu extends StatelessWidget {
  const _KartuMenu(this.menu, this.onTap);
  final _Menu menu;
  final VoidCallback onTap;

  Widget _ikon() => switch (menu.judul) {
    'Afinitas' => Icon(KyoraIcons.favorite, color: K.accent, size: 30),
    'Gacha' => const _IkonKyrstal(30),
    'Game' => Icon(KyoraIcons.caturKuda, color: K.accent, size: 30),
    'Kyroom' => Icon(KyoraIcons.forum, color: K.accent, size: 30),
    _ => Icon(KyoraIcons.adminPanelSettings, color: K.accent, size: 30),
  };

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: menu.judul,
    child: _Tekan(
      onTap: onTap,
      child: Container(
        height: 132,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: K.kacaTipis,
          borderRadius: BorderRadius.circular(K.radiusKartu),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: K.accent.withValues(alpha: .14),
                shape: BoxShape.circle,
              ),
              child: _ikon(),
            ),
            const Spacer(),
            Text(
              menu.judul,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              menu.subjudul,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Ikon Kyrstal — port canvas `IkonKyrstal.kt`.
class _IkonKyrstal extends StatelessWidget {
  const _IkonKyrstal(this.ukuran);
  final double ukuran;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(ukuran), painter: _KyrstalPainter());
}

class _KyrstalPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Offset p(double x, double y) => Offset(x * w, y * h);
    Path jalur(List<double> xy) {
      final path = Path()..moveTo(xy[0] * w, xy[1] * h);
      for (var i = 2; i < xy.length; i += 2) {
        path.lineTo(xy[i] * w, xy[i + 1] * h);
      }
      return path..close();
    }

    void isi(List<double> xy, Color atas, Color bawah) {
      canvas.drawPath(
        jalur(xy),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [atas, bawah],
          ).createShader(Offset.zero & size),
      );
    }

    canvas.drawCircle(
      p(.5, .55),
      w * .62,
      Paint()
        ..shader = RadialGradient(
          colors: [K.accent.withValues(alpha: .6), Colors.transparent],
        ).createShader(Rect.fromCircle(center: p(.5, .55), radius: w * .62)),
    );
    isi(
      [.14, .40, .34, .58, .34, .88, .10, .68],
      Color.lerp(K.accent, Colors.white, .45)!,
      Color.lerp(K.action, Colors.black, .35)!,
    );
    isi(
      [.88, .46, .68, .60, .66, .88, .92, .70],
      K.accent,
      Color.lerp(K.action, Colors.black, .35)!,
    );
    isi(
      [.50, .02, .27, .30, .37, .38],
      Colors.white,
      Color.lerp(K.accent, Colors.white, .7)!,
    );
    isi(
      [.50, .02, .37, .38, .63, .38],
      Color.lerp(K.accent, Colors.white, .85)!,
      Color.lerp(K.accent, Colors.white, .45)!,
    );
    isi(
      [.50, .02, .73, .30, .63, .38],
      Color.lerp(K.accent, Colors.white, .7)!,
      Color.lerp(K.accent, Colors.white, .2)!,
    );
    isi(
      [.27, .30, .37, .38, .37, .80, .27, .70],
      Color.lerp(K.accent, Colors.white, .3)!,
      Color.lerp(K.action, Colors.black, .25)!,
    );
    isi(
      [.37, .38, .63, .38, .63, .80, .50, .98, .37, .80],
      K.accent,
      Color.lerp(K.action, Colors.black, .4)!,
    );
    isi(
      [.63, .38, .73, .30, .73, .70, .63, .80],
      K.action,
      Color.lerp(K.action, Colors.black, .55)!,
    );
    canvas.drawPath(
      jalur([.50, .02, .73, .30, .73, .70, .50, .98, .27, .70, .27, .30]),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(.8, w * .028)
        ..color = Colors.white.withValues(alpha: .7),
    );
    canvas.drawLine(
      p(.43, .45),
      p(.43, .70),
      Paint()
        ..strokeWidth = w * .045
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: .8),
    );
    final c = p(.82, .18);
    final j = w * .17;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - j)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + j, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + j)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - j, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - j)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_KyrstalPainter old) => false;
}

/// Satu set waktu banner (Kotlin): pindah halaman 420ms, warna/label
/// 280ms, auto-putar tiap 3800ms sejak halaman menetap.
const _jedaOtomatis = Duration(milliseconds: 3800);
const _durasiPindah = Duration(milliseconds: 260);
const _durasiCepat = Duration(milliseconds: 240);

class _BannerLeaderboard extends StatefulWidget {
  const _BannerLeaderboard({required this.onOpen});
  final ValueChanged<int> onOpen;
  @override
  State<_BannerLeaderboard> createState() => _BannerLeaderboardState();
}

class _BannerLeaderboardState extends State<_BannerLeaderboard> {
  int _tab = 0;
  List<GiveawayLeaderEntry>? _giveaway;
  List<LeaderLevelEntry>? _level;
  List<ClanLeaderEntry> _clan = const [];
  final _page = PageController();
  Timer? _auto;
  bool _disentuh = false;
  bool _menggulir = false;

  static const _label = ['Giveaway', 'Level', 'Clan'];
  static const _ikon = [KyoraIcons.gift, KyoraIcons.star, KyoraIcons.groups];
  static const _tinggiPodium = 200.0;

  Color _aksen(int tab) => switch (tab) {
    0 => K.success,
    2 => K.info,
    _ => K.accent,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    // Gagal = daftar kosong (Kotlin), bukan panel error.
    unawaited(
      cloud
          .leaderboardGiveaway()
          .then((r) {
            if (mounted) {
              setState(() => _giveaway = r);
              _jadwalkan();
            }
          })
          .catchError((_) {
            if (mounted && _giveaway == null) {
              setState(() => _giveaway = const []);
              _jadwalkan();
            }
          }),
    );
    unawaited(
      cloud
          .leaderboardLevel(limit: 10)
          .then((r) {
            if (mounted) {
              setState(() => _level = r);
              _jadwalkan();
            }
          })
          .catchError((_) {
            if (mounted && _level == null) {
              setState(() => _level = const []);
              _jadwalkan();
            }
          }),
    );
    unawaited(
      cloud
          .leaderboardClan(metric: 'xp', period: 'all')
          .then((r) {
            if (mounted) setState(() => _clan = r);
          })
          .catchError((_) {}),
    );
  }

  bool get _siap => _giveaway != null && _level != null;

  /// Jadwalkan auto-putar dari halaman yang sudah menetap. Dipanggil
  /// ulang tiap halaman menetap / sentuhan lepas, jadi jeda selalu penuh
  /// 3800ms (port `LaunchedEffect(settledPage, disentuh)`).
  void _jadwalkan() {
    _auto?.cancel();
    if (!_siap || _disentuh) return;
    _auto = Timer(_jedaOtomatis, () {
      if (!mounted || _disentuh || _menggulir || !_page.hasClients) return;
      if (!TickerMode.of(context)) {
        _jadwalkan();
        return;
      }
      final kini = (_page.page ?? _tab).round();
      _page.animateToPage(
        (kini + 1) % 3,
        duration: _durasiPindah,
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _pilihTab(int tab) {
    if (tab == _tab || !_page.hasClients) return;
    _page.animateToPage(
      tab,
      duration: _durasiPindah,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final aksen = _aksen(_siap ? _tab : 0);
    return Listener(
      onPointerDown: (_) {
        _disentuh = true;
        _auto?.cancel();
      },
      onPointerUp: (_) {
        _disentuh = false;
        _jadwalkan();
      },
      onPointerCancel: (_) {
        _disentuh = false;
        _jadwalkan();
      },
      child: _Tekan(
        onTap: () => widget.onOpen(_tab),
        child: AnimatedContainer(
          duration: _durasiPindah,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(
            K.space16,
            K.space16,
            K.space16,
            K.space12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(K.radiusKartu),
            gradient: LinearGradient(
              colors: [
                aksen.withValues(alpha: .18),
                aksen.withValues(alpha: .04),
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text(
                    'Leaderboard',
                    maxLines: 1,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'See all',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: K.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: K.space12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: K.kacaTipis,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(child: _chipTab(i, aktif: _siap && i == _tab)),
                  ],
                ),
              ),
              const SizedBox(height: K.space8),
              if (!_siap)
                const Skeleton(height: _tinggiPodium, radius: K.radiusKartu)
              else ...[
                SizedBox(
                  height: _tinggiPodium,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n is ScrollStartNotification) {
                        _menggulir = true;
                        _auto?.cancel();
                      } else if (n is ScrollEndNotification) {
                        _menggulir = false;
                        _jadwalkan();
                      }
                      return false;
                    },
                    child: PageView(
                      controller: _page,
                      onPageChanged: (i) {
                        if (i != _tab) setState(() => _tab = i);
                      },
                      children: [
                        _halaman(0, _barisGiveaway, 'No giveaways yet'),
                        _halaman(1, _barisLevel, 'No level ranking yet'),
                        _halaman(2, _barisClan, 'No clan ranking yet'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: _durasiCepat,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        height: 6,
                        width: i == _tab ? 18 : 6,
                        decoration: BoxDecoration(
                          color: i == _tab
                              ? aksen
                              : K.muted.withValues(alpha: .35),
                          borderRadius: BorderRadius.circular(50),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipTab(int i, {required bool aktif}) {
    final warna = _aksen(i);
    final isi = aktif ? warna : K.muted;
    final chip = AnimatedContainer(
      duration: _durasiCepat,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: BoxDecoration(
        color: aktif ? K.kacaKuat : Colors.transparent,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(_ikon[i], size: 13, color: isi),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              _label[i],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isi,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    if (!_siap) return chip;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _pilihTab(i),
      child: chip,
    );
  }

  /// Satu halaman podium; memudar + mengecil mengikuti jarak geser
  /// (alpha 1−0.9·jarak, skala 1−0.05·jarak).
  Widget _halaman(
    int indeks,
    List<_PapanBaris> Function() ambil,
    String kosong,
  ) => AnimatedBuilder(
    animation: _page,
    builder: (context, child) {
      final posisi = _page.hasClients ? (_page.page ?? _tab.toDouble()) : 0.0;
      final jarak = (posisi - indeks).abs().clamp(0.0, 1.0);
      return Opacity(
        opacity: 1 - jarak * .9,
        child: Transform.scale(scale: 1 - .05 * jarak, child: child),
      );
    },
    child: _PodiumHalaman(ambil(), kosong),
  );

  List<_PapanBaris> _barisGiveaway() => [
    for (final e in _giveaway ?? const <GiveawayLeaderEntry>[])
      _PapanBaris(
        rank: e.rank,
        nama: e.username,
        avatar: e.avatarUrl,
        userId: e.userId,
        frame: e.avatarFrame,
        centang: warnaCentang(
          admin: e.role == 'admin',
          tag: e.tag,
          devTagStyle: e.devTagStyle,
          adminTagStyle: e.adminTagStyle,
        ),
        bingkaiCentang: bingkaiCentangUntuk(
          admin: e.role == 'admin',
          tag: e.tag,
          devTagStyle: e.devTagStyle,
          adminTagStyle: e.adminTagStyle,
        ),
        nilai: '${ribuan(e.totalDays)} days',
      ),
  ];

  List<_PapanBaris> _barisLevel() => [
    for (final e in _level ?? const <LeaderLevelEntry>[])
      _PapanBaris(
        rank: e.rank,
        nama: e.username,
        avatar: e.avatarUrl,
        userId: e.userId,
        frame: e.avatarFrame,
        centang: warnaCentang(
          admin: e.role == 'admin',
          tag: e.tag,
          devTagStyle: e.devTagStyle,
          adminTagStyle: e.adminTagStyle,
        ),
        bingkaiCentang: bingkaiCentangUntuk(
          admin: e.role == 'admin',
          tag: e.tag,
          devTagStyle: e.devTagStyle,
          adminTagStyle: e.adminTagStyle,
        ),
        nilai: 'Lv.${e.level}',
      ),
  ];

  List<_PapanBaris> _barisClan() => [
    for (final e in _clan)
      _PapanBaris(
        rank: e.rank,
        nama: e.name,
        avatar: e.logoUrl,
        clanId: e.clanId,
        clanTag: e.tag,
        clanEmblem: e.equippedEmblemIcon,
        clanWarna: e.equippedColorHex,
        clanLevel: e.level,
        nilai: 'Lv.${e.level}',
      ),
  ];
}

class _PapanBaris {
  const _PapanBaris({
    required this.rank,
    required this.nama,
    required this.avatar,
    required this.nilai,
    this.frame = '',
    this.centang,
    this.bingkaiCentang,
    this.clanTag,
    this.clanEmblem = '',
    this.clanWarna = '',
    this.clanLevel = 0,
    this.userId = '',
    this.clanId = '',
  });
  final int rank;
  final String nama, avatar, nilai, frame;
  final Color? centang;
  final BingkaiTagUser? bingkaiCentang;
  final String? clanTag;
  final String clanEmblem, clanWarna;
  final int clanLevel;

  /// Pemilik avatar (gating GIF) / clan podium (badge diketuk).
  final String userId, clanId;
}

/// Isi satu halaman: podium 2·1·3 setinggi 176 atau teks kosong.
/// Juara 1 bermahkota, ring bercahaya lembut, balok bergradasi.
class _PodiumHalaman extends StatefulWidget {
  const _PodiumHalaman(this.baris, this.kosong);
  final List<_PapanBaris> baris;
  final String kosong;
  @override
  State<_PodiumHalaman> createState() => _PodiumHalamanState();
}

class _PodiumHalamanState extends State<_PodiumHalaman>
    with SingleTickerProviderStateMixin {
  /// Balok naik 540ms easeOutCubic saat pertama muncul.
  late final AnimationController _naik = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _naik.value = 1;
    } else if (_naik.value == 0) {
      _naik.forward();
    }
  }

  @override
  void dispose() {
    _naik.dispose();
    super.dispose();
  }

  double _kemajuan(double jeda) =>
      ((_naik.value - jeda) / (1 - jeda)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    if (widget.baris.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(KyoraIcons.groups, color: K.muted, size: 32),
            const SizedBox(height: 8),
            Text(
              widget.kosong,
              style: const TextStyle(color: K.muted, fontSize: 12.5),
            ),
          ],
        ),
      );
    }
    final top = [...widget.baris]..sort((a, b) => a.rank.compareTo(b.rank));
    final tiga = top.take(3).toList();
    return AnimatedBuilder(
      animation: _naik,
      builder: (context, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: K.space8,
        children: [
          _KolomPodium(
            tiga.length > 1 ? tiga[1] : null,
            2,
            _kemajuan(.15),
            flex: 92,
          ),
          _KolomPodium(
            tiga.isNotEmpty ? tiga[0] : null,
            1,
            _kemajuan(0),
            flex: 112,
          ),
          _KolomPodium(
            tiga.length > 2 ? tiga[2] : null,
            3,
            _kemajuan(.30),
            flex: 92,
          ),
        ],
      ),
    );
  }
}

class _KolomPodium extends StatelessWidget {
  const _KolomPodium(this.b, this.posisi, this.kemajuan, {required this.flex});
  final _PapanBaris? b;
  final int posisi;
  final double kemajuan;
  final int flex;

  /// Warna medali: 1 aksen, 2 biru, 3 perak (sama `warnaPeringkat`).
  Color get _medali => switch (posisi) {
    1 => K.accent,
    2 => K.info,
    _ => K.member,
  };

  @override
  Widget build(BuildContext context) {
    final juara = posisi == 1;
    final ukuranAvatar = juara ? 60.0 : 48.0;
    final tinggiBalok = switch (posisi) {
      1 => 56.0,
      2 => 42.0,
      _ => 32.0,
    };
    final medali = _medali;
    return Expanded(
      flex: flex,
      child: Opacity(
        opacity: kemajuan,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (juara && b != null)
              const Padding(
                padding: EdgeInsets.only(bottom: 2),
                child: CustomPaint(size: Size(24, 14), painter: _Mahkota()),
              ),
            if (b?.clanTag != null)
              SizedBox(
                height: ukuranAvatar + 8,
                width: double.infinity,
                child: Center(
                  child: OverflowBox(
                    maxWidth: double.infinity,
                    child: PlatClanKetuk(
                      tag: b!.clanTag!,
                      emblem: b!.clanEmblem,
                      warna: warnaHexClan(b!.clanWarna),
                      level: b!.clanLevel,
                      tinggi: juara ? 42 : 34,
                      clanId: b!.clanId,
                    ),
                  ),
                ),
              )
            else
              Container(
                width: ukuranAvatar + 8,
                height: ukuranAvatar + 8,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: juara ? medali : medali.withValues(alpha: .55),
                    width: juara ? 2.5 : 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: medali.withValues(alpha: juara ? .45 : .20),
                      blurRadius: juara ? 22 : 12,
                      // Cahaya hanya di luar ring, tidak menutupi avatar.
                      blurStyle: BlurStyle.outer,
                    ),
                  ],
                ),
                child: b != null
                    ? FramedAvatar(
                        url: b!.avatar,
                        size: ukuranAvatar,
                        frameId: b!.frame,
                        userId: b!.userId,
                      )
                    : Container(
                        width: ukuranAvatar,
                        height: ukuranAvatar,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: K.muted.withValues(alpha: .14),
                        ),
                      ),
              ),
            const SizedBox(height: K.space8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: NamaWarna(
                    b?.nama ?? '—',
                    id: idWarnaNama(b?.frame ?? ''),
                    cadangan: K.text,
                    ukuran: juara ? 13.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    textAlign: TextAlign.center,
                  ),
                ),
                if (b?.centang != null) ...[
                  const SizedBox(width: 3),
                  CentangUser(
                    warna: b!.centang!,
                    ukuran: (juara ? 13.5 : 12.5) + 2.5,
                    bingkai: b!.bingkaiCentang,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              b?.nilai ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: juara ? K.text : K.secondaryText,
                fontSize: juara ? 12.5 : 11.5,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: K.space8),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              child: Container(
                height: tinggiBalok * kemajuan,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      medali.withValues(
                        alpha: switch (posisi) {
                          1 => .42,
                          2 => .28,
                          _ => .22,
                        },
                      ),
                      medali.withValues(alpha: .03),
                    ],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 2,
                      child: ColoredBox(
                        color: medali.withValues(alpha: juara ? .9 : .55),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Text(
                          '$posisi',
                          style: TextStyle(
                            color: medali,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                      ),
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
}

/// Mahkota emas kecil di atas juara 1.
class _Mahkota extends CustomPainter {
  const _Mahkota();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final bentuk = Path()
      ..moveTo(w * .08, h)
      ..lineTo(0, h * .2)
      ..lineTo(w * .3, h * .55)
      ..lineTo(w * .5, 0)
      ..lineTo(w * .7, h * .55)
      ..lineTo(w, h * .2)
      ..lineTo(w * .92, h)
      ..close();
    canvas.drawPath(
      bentuk,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(K.gold, Colors.white, .45)!, K.gold],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_Mahkota oldDelegate) => false;
}
