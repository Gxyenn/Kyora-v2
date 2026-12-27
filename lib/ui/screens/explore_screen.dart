import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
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
  const _Menu(this.judul, this.subjudul, this.warna, this.warna2);
  final String judul, subjudul;
  final Color warna, warna2;

  /// Fase awal tiap kartu supaya tidak bergerak serempak (Kotlin: jumlah
  /// kode huruf judul % 100 / 100).
  double get geser => (judul.codeUnits.fold(0, (a, b) => a + b) % 100) / 100;
}

const _menu = [
  _Menu('Afinitas', 'Peta hubungan', Color(0xFFFF6B9D), Color(0xFFB83280)),
  _Menu('Clan', 'Gabung squad', Color(0xFF38BDF8), Color(0xFF2563EB)),
  _Menu('Gacha', 'Summon border', Color(0xFF7052E8), Color(0xFF3B1FA8)),
  _Menu('Game', 'Duel catur', Color(0xFF14B8A6), Color(0xFF047857)),
  _Menu('Kyroom', 'Ngobrol suara', Color(0xFFF59E0B), Color(0xFFE11D48)),
];

class _ExploreUtama extends StatefulWidget {
  const _ExploreUtama({required this.onMenu});
  final ValueChanged<String> onMenu;
  @override
  State<_ExploreUtama> createState() => _ExploreUtamaState();
}

class _ExploreUtamaState extends State<_ExploreUtama>
    with TickerProviderStateMixin {
  /// Gerak kartu menu (4800ms) dan sapuan kilau banner/menu (5200ms).
  late final AnimationController _faseMenu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4800),
  );
  late final AnimationController _faseKilau = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final diam = MediaQuery.disableAnimationsOf(context);
    for (final c in [_faseMenu, _faseKilau]) {
      if (diam) {
        c.stop();
      } else if (!c.isAnimating) {
        c.repeat();
      }
    }
  }

  @override
  void dispose() {
    _faseMenu.dispose();
    _faseKilau.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    // Jarak antar item 12 seperti LazyColumn Kotlin; judul ringkas
    // (26sp w800 ls -0.6, atas 6 bawah 10).
    return ListView(
      restorationId: 'explore',
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
          child: const Text(
            'Explore',
            maxLines: 1,
            style: TextStyle(
              color: K.text,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -.6,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _BannerLeaderboard(
            faseKilau: _faseKilau,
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
                    _faseMenu,
                    _faseKilau,
                    () => widget.onMenu(_menu[i].judul),
                  ),
                ),
                Expanded(
                  child: i + 1 < _menu.length
                      ? _KartuMenu(
                          _menu[i + 1],
                          _faseMenu,
                          _faseKilau,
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

/// Sapuan kilau diagonal tipis (port `kilauBanner`): aktif 0–60% siklus
/// 5200ms, pita selebar 35% dengan alpha 0.03/0.09/0.03 dan kemiringan
/// 0.6×tinggi.
class _Kilau extends CustomPainter {
  _Kilau(this.fase) : super(repaint: fase);
  final Animation<double> fase;

  @override
  void paint(Canvas canvas, Size size) {
    final s = fase.value / .6;
    if (s <= 0 || s >= 1) return;
    final lebar = size.width * .35;
    final x = -lebar + s * (size.width + lebar * 2);
    final miring = size.height * .6;
    final kotak = Offset.zero & size;
    canvas.save();
    canvas.clipRect(kotak);
    canvas.drawRect(
      kotak,
      Paint()
        ..shader =
            LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: .03),
                Colors.white.withValues(alpha: .09),
                Colors.white.withValues(alpha: .03),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromPoints(
                Offset(x - lebar / 2, 0),
                Offset(x + lebar / 2 + miring, size.height),
              ),
            ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Kilau oldDelegate) => false;
}

class _KartuMenu extends StatelessWidget {
  const _KartuMenu(this.menu, this.fase, this.faseKilau, this.onTap);
  final _Menu menu;
  final Animation<double> fase, faseKilau;
  final VoidCallback onTap;

  Widget _ikon() => switch (menu.judul) {
    'Afinitas' => const Icon(
      KyoraIcons.favorite,
      color: Colors.white,
      size: 34,
    ),
    'Gacha' => const _IkonKyrstal(34),
    'Game' => const Icon(KyoraIcons.caturKuda, color: Colors.white, size: 34),
    'Kyroom' => const Icon(Icons.mic, color: Colors.white, size: 34),
    // ClanCrestActive belum ada di font ikon; perisai pendekatan terdekat.
    _ => const Icon(Icons.shield_rounded, color: Colors.white, size: 34),
  };

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: menu.judul,
    child: _Tekan(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 132,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [menu.warna, menu.warna2],
              ),
            ),
            child: AnimatedBuilder(
              animation: fase,
              builder: (context, _) {
                final sudut = (fase.value + menu.geser) * 2 * math.pi;
                final ayun = math.sin(sudut) * 10;
                return CustomPaint(
                  painter: _BolaMenu(ayun),
                  foregroundPainter: _Kilau(faseKilau),
                  child: Stack(
                    children: [
                      Positioned(
                        right: 14,
                        top: 14 + math.sin(sudut) * 4,
                        child: Transform.rotate(
                          angle: math.sin(sudut) * 6 * math.pi / 180,
                          child: Container(
                            width: 58,
                            height: 58,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: .22),
                            ),
                            child: _ikon(),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 14,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              menu.judul,
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              menu.subjudul,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .85),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

/// Dua bola cahaya bergerak + bayangan bawah kartu menu (port drawBehind
/// `KartuMenuExplore`).
class _BolaMenu extends CustomPainter {
  _BolaMenu(this.ayun);
  final double ayun;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width * .92, size.height * .08 + ayun),
      size.height * .55,
      Paint()..color = Colors.white.withValues(alpha: .18),
    );
    canvas.drawCircle(
      Offset(size.width * .66 - ayun, size.height * 1.02),
      size.height * .36,
      Paint()..color = Colors.white.withValues(alpha: .10),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: .38)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_BolaMenu old) => old.ayun != ayun;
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
          colors: [const Color(0x997052E8), Colors.transparent],
        ).createShader(Rect.fromCircle(center: p(.5, .55), radius: w * .62)),
    );
    isi(
      [.14, .40, .34, .58, .34, .88, .10, .68],
      const Color(0xFFB8A6FF),
      const Color(0xFF432CA8),
    );
    isi(
      [.88, .46, .68, .60, .66, .88, .92, .70],
      const Color(0xFF7052E8),
      const Color(0xFF432CA8),
    );
    isi([.50, .02, .27, .30, .37, .38], Colors.white, const Color(0xFFD9CFFF));
    isi(
      [.50, .02, .37, .38, .63, .38],
      const Color(0xFFF2EEFF),
      const Color(0xFFB8A6FF),
    );
    isi(
      [.50, .02, .73, .30, .63, .38],
      const Color(0xFFD9CFFF),
      const Color(0xFF8368F0),
    );
    isi(
      [.27, .30, .37, .38, .37, .80, .27, .70],
      const Color(0xFFA48EFF),
      const Color(0xFF4C33B8),
    );
    isi(
      [.37, .38, .63, .38, .63, .80, .50, .98, .37, .80],
      const Color(0xFF7052E8),
      const Color(0xFF3C2699),
    );
    isi(
      [.63, .38, .73, .30, .73, .70, .63, .80],
      const Color(0xFF6344DC),
      const Color(0xFF2B1A78),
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
const _durasiPindah = Duration(milliseconds: 420);
const _durasiCepat = Duration(milliseconds: 280);

class _BannerLeaderboard extends StatefulWidget {
  const _BannerLeaderboard({required this.faseKilau, required this.onOpen});
  final Animation<double> faseKilau;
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

  static const _label = ['GIVEAWAY', 'LEVEL', 'CLAN'];

  Color _aksen(int tab) => switch (tab) {
    0 => const Color(0xFF10B981),
    2 => const Color(0xFF38BDF8),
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: CustomPaint(
            foregroundPainter: _Kilau(widget.faseKilau),
            child: AnimatedContainer(
              duration: _durasiCepat,
              padding: const EdgeInsets.only(top: 14, bottom: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    aksen.withValues(alpha: .55),
                    aksen.withValues(alpha: .20),
                    aksen.withValues(alpha: .08),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Icon(KyoraIcons.star, color: aksen, size: 18),
                        const SizedBox(width: 8),
                        const Text(
                          'LEADERBOARD',
                          maxLines: 1,
                          style: TextStyle(
                            color: K.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .8,
                          ),
                        ),
                        const Expanded(
                          child: Text(
                            'See all ›',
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
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      spacing: 6,
                      children: [
                        for (var i = 0; i < 3; i++)
                          _chipTab(i, aktif: _siap && i == _tab),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (!_siap)
                    const SizedBox(
                      height: 188,
                      child: Center(
                        child: Text(
                          'Loading…',
                          style: TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ),
                    )
                  else ...[
                    SizedBox(
                      height: 188,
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
        ),
      ),
    );
  }

  Widget _chipTab(int i, {required bool aktif}) {
    final warna = _aksen(i);
    final chip = AnimatedContainer(
      duration: _durasiCepat,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: (aktif ? warna : K.muted).withValues(alpha: aktif ? .18 : .10),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        _label[i],
        maxLines: 1,
        style: TextStyle(
          color: aktif ? warna : K.muted,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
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
  });
  final int rank;
  final String nama, avatar, nilai, frame;
  final Color? centang;
  final BingkaiTagUser? bingkaiCentang;
  final String? clanTag;
  final String clanEmblem, clanWarna;
  final int clanLevel;
}

/// Isi satu halaman: podium 2·1·3 setinggi 188 atau teks kosong.
class _PodiumHalaman extends StatefulWidget {
  const _PodiumHalaman(this.baris, this.kosong);
  final List<_PapanBaris> baris;
  final String kosong;
  @override
  State<_PodiumHalaman> createState() => _PodiumHalamanState();
}

class _PodiumHalamanState extends State<_PodiumHalaman>
    with TickerProviderStateMixin {
  /// Satu jam 3600ms untuk cincin/halo/bintang/kilau balok.
  late final AnimationController _waktu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  /// Balok naik 540ms easeOutCubic saat pertama muncul.
  late final AnimationController _naik = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _waktu.stop();
      _naik.value = 1;
    } else {
      if (!_waktu.isAnimating) _waktu.repeat();
      if (_naik.value == 0) _naik.forward();
    }
  }

  @override
  void dispose() {
    _waktu.dispose();
    _naik.dispose();
    super.dispose();
  }

  double _kemajuan(double jeda) =>
      ((_naik.value - jeda) / (1 - jeda)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    if (widget.baris.isEmpty) {
      return Center(
        child: Text(
          widget.kosong,
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
      );
    }
    final top = [...widget.baris]..sort((a, b) => a.rank.compareTo(b.rank));
    final tiga = top.take(3).toList();
    final halamanClan = tiga.any((b) => b.clanTag != null);
    return AnimatedBuilder(
      animation: Listenable.merge([_waktu, _naik]),
      builder: (context, _) => Stack(
        children: [
          if (!halamanClan)
            Positioned.fill(
              child: CustomPaint(painter: _KilauBintang(_waktu.value)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 8,
              children: [
                _KolomPodium(
                  tiga.length > 1 ? tiga[1] : null,
                  2,
                  _kemajuan(.15),
                  _waktu.value,
                  flex: 92,
                ),
                _KolomPodium(
                  tiga.isNotEmpty ? tiga[0] : null,
                  1,
                  _kemajuan(0),
                  _waktu.value,
                  flex: 112,
                ),
                _KolomPodium(
                  tiga.length > 2 ? tiga[2] : null,
                  3,
                  _kemajuan(.30),
                  _waktu.value,
                  flex: 92,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bintang kilau kecil di atas podium (posisi + fase Kotlin).
class _KilauBintang extends CustomPainter {
  _KilauBintang(this.waktu);
  final double waktu;
  static const _titik = [
    (.10, .14, 0.0),
    (.29, .42, 1.7),
    (.50, .06, 3.1),
    (.71, .34, 4.2),
    (.91, .12, 5.5),
    (.19, .66, 2.4),
    (.84, .62, .9),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    for (final (fx, fy, fase) in _titik) {
      final denyut = math.sin(waktu * 2 * math.pi + fase) * .5 + .5;
      final pusat = Offset(size.width * fx, size.height * fy);
      final r = 2.5 + 3 * denyut;
      final a = .12 + .55 * denyut;
      final garis = Paint()
        ..color = Colors.white.withValues(alpha: a)
        ..strokeWidth = 1.2;
      canvas.drawLine(
        Offset(pusat.dx - r, pusat.dy),
        Offset(pusat.dx + r, pusat.dy),
        garis,
      );
      canvas.drawLine(
        Offset(pusat.dx, pusat.dy - r),
        Offset(pusat.dx, pusat.dy + r),
        garis,
      );
      canvas.drawCircle(
        pusat,
        1.3,
        Paint()..color = const Color(0xFFFFE9A8).withValues(alpha: a * .8),
      );
    }
  }

  @override
  bool shouldRepaint(_KilauBintang old) => old.waktu != waktu;
}

class _KolomPodium extends StatelessWidget {
  const _KolomPodium(
    this.b,
    this.posisi,
    this.kemajuan,
    this.waktu, {
    required this.flex,
  });
  final _PapanBaris? b;
  final int posisi;
  final double kemajuan, waktu;
  final int flex;

  /// Warna medali Kotlin `warnaPeringkat`: 1 aksen, 2 biru, 3 perak.
  Color get _medali => switch (posisi) {
    1 => K.accent,
    2 => const Color(0xFF3B82F6),
    _ => const Color(0xFFC0C7D4),
  };

  @override
  Widget build(BuildContext context) {
    final juara = posisi == 1;
    final ukuranAvatar = juara ? 58.0 : 46.0;
    final tinggiBalok = switch (posisi) {
      1 => 60.0,
      2 => 44.0,
      _ => 34.0,
    };
    final denyut = math.sin(waktu * 2 * math.pi) * .5 + .5;
    final medali = _medali;
    return Expanded(
      flex: flex,
      child: Opacity(
        opacity: kemajuan,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (juara && b?.clanTag == null)
              Transform.translate(
                offset: Offset(0, -1.5 * denyut),
                child: Transform.scale(
                  scale: 1 + .16 * denyut,
                  child: Icon(KyoraIcons.star, color: medali, size: 18),
                ),
              ),
            if (b?.clanTag != null)
              SizedBox(
                height: ukuranAvatar + 10,
                child: OverflowBox(
                  maxWidth: double.infinity,
                  child: PlatClan(
                    tag: b!.clanTag!,
                    emblem: b!.clanEmblem,
                    warna: warnaHexClan(b!.clanWarna),
                    level: b!.clanLevel,
                    tinggi: juara ? 42 : 34,
                  ),
                ),
              )
            else
              SizedBox(
                width: ukuranAvatar + 10,
                height: ukuranAvatar + 10,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _CincinPodium(
                          medali: medali,
                          juara: juara,
                          waktu: waktu,
                          denyut: denyut,
                        ),
                      ),
                    ),
                    if (b != null)
                      FramedAvatar(
                        url: b!.avatar,
                        size: ukuranAvatar,
                        frameId: b!.frame,
                      )
                    else
                      Container(
                        width: ukuranAvatar,
                        height: ukuranAvatar,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: K.muted.withValues(alpha: .14),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: NamaWarna(
                      b?.nama ?? '—',
                      id: idWarnaNama(b?.frame ?? ''),
                      cadangan: K.text,
                      ukuran: juara ? 13 : 12,
                      fontWeight: FontWeight.w700,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (b?.centang != null) ...[
                    const SizedBox(width: 3),
                    CentangUser(
                      warna: b!.centang!,
                      ukuran: (juara ? 13 : 12) + 2.5,
                      bingkai: b!.bingkaiCentang,
                    ),
                  ],
                ],
              ),
            ),
            Text(
              b?.nilai ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: medali,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: CustomPaint(
                foregroundPainter: _KilauBalok(
                  waktu: waktu,
                  posisi: posisi,
                  medali: medali,
                ),
                child: Container(
                  height: tinggiBalok * kemajuan,
                  width: double.infinity,
                  alignment: Alignment.topCenter,
                  padding: const EdgeInsets.only(top: 3),
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(14),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        medali.withValues(alpha: .55),
                        medali.withValues(alpha: .08),
                      ],
                    ),
                  ),
                  child: Text(
                    '$posisi',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .92),
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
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

/// Cincin sweep-gradient (juara berputar 360°/3600ms) + halo berdenyut.
class _CincinPodium extends CustomPainter {
  _CincinPodium({
    required this.medali,
    required this.juara,
    required this.waktu,
    required this.denyut,
  });
  final Color medali;
  final bool juara;
  final double waktu, denyut;

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = size.center(Offset.zero);
    final tebal = juara ? 3.0 : 2.0;
    if (juara) {
      final r = size.shortestSide * .78;
      canvas.drawCircle(
        pusat,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              medali.withValues(alpha: .20 + .25 * denyut),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: pusat, radius: r)),
      );
    }
    final kotak = Rect.fromCircle(
      center: pusat,
      radius: size.shortestSide / 2 - tebal / 2,
    );
    canvas.save();
    canvas.translate(pusat.dx, pusat.dy);
    if (juara) canvas.rotate(waktu * 2 * math.pi);
    canvas.translate(-pusat.dx, -pusat.dy);
    canvas.drawCircle(
      pusat,
      kotak.width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tebal
        ..shader = SweepGradient(
          colors: [
            medali,
            medali.withValues(alpha: .18),
            Colors.white.withValues(alpha: .95),
            medali.withValues(alpha: .18),
            medali,
          ],
        ).createShader(kotak),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CincinPodium old) =>
      old.waktu != waktu || old.medali != medali || old.denyut != denyut;
}

/// Kilau diagonal menyapu balok podium + garis tepi gradien medali.
class _KilauBalok extends CustomPainter {
  _KilauBalok({
    required this.waktu,
    required this.posisi,
    required this.medali,
  });
  final double waktu;
  final int posisi;
  final Color medali;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height <= 0) return;
    final bentuk = RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: const Radius.circular(14),
      topRight: const Radius.circular(14),
    );
    canvas.save();
    canvas.clipRRect(bentuk);
    final x = ((waktu + posisi * .23) % 1) * size.width * 2.2 - size.width * .6;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader =
            LinearGradient(
              colors: [
                Colors.transparent,
                Colors.white.withValues(alpha: .22),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromPoints(Offset(x - 40, 0), Offset(x + 40, size.height)),
            ),
    );
    canvas.restore();
    canvas.drawRRect(
      bentuk.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [medali.withValues(alpha: .85), Colors.transparent],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_KilauBalok old) =>
      old.waktu != waktu || old.medali != medali;
}
