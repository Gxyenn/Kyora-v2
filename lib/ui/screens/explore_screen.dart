import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/papan_intip.dart';
import '../widgets/podium_papan.dart';
import '../widgets/clan_badge.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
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

  /// Satu pengamat selama layar hidup: bila dibuat ulang tiap build, hitungan
  /// rutenya kembali nol dan navbar tidak ikut tersembunyi.
  late final _pengamat = _PengamatKedalaman(_kedalamanBerubah);

  @override
  void initState() {
    super.initState();
    // Layar yang dibuat ulang (ganti mode) selalu mulai dari halaman utama.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onSubLayar?.call(_kedalaman > 1);
    });
  }

  void _kedalamanBerubah(int d) {
    if (!mounted || d == _kedalaman) return;
    setState(() => _kedalaman = d);
    // Di luar fase build navigasi supaya shell aman setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onSubLayar?.call(_kedalaman > 1);
    });
  }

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
      observers: [_pengamat],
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
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'KOMUNITAS & PERMAINAN',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
                      'Jelajahi',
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
            ],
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
          padding: EdgeInsets.fromLTRB(pad + 4, 24, pad + 4, 2),
          child: const Text(
            'MENU UTAMA',
            style: TextStyle(
              color: K.muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.8,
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
      scale: _ditekan && !MediaQuery.disableAnimationsOf(context) ? .97 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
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
        borderRadius: BorderRadius.circular(30),
        child: SizedBox(
          height: 148,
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
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.3,
                              ),
                            ),
                            Text(
                              menu.subjudul,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .85),
                                fontSize: 12.5,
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

  static const _label = ['GIVEAWAY', 'LEVEL', 'CLAN'];
  static const _ikon = [KyoraIcons.gift, KyoraIcons.star, KyoraIcons.groups];
  static const _tinggiPodium = tinggiPodiumKartu;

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
        child: KartuBannerPapan(
          aksen: aksen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text(
                    'PAPAN PERINGKAT',
                    maxLines: 1,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Lihat semua ›',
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
                  color: Colors.black.withValues(alpha: .22),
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
                const SizedBox(
                  height: _tinggiPodium,
                  child: Center(
                    child: Text(
                      'Memuat…',
                      style: TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ),
                )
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
                        _halaman(0, _barisGiveaway, 'Belum ada giveaway'),
                        _halaman(1, _barisLevel, 'Belum ada peringkat level'),
                        _halaman(2, _barisClan, 'Belum ada peringkat clan'),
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
        color: warna.withValues(alpha: aktif ? .20 : 0),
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
                letterSpacing: .6,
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
    List<BarisPapan> Function() ambil,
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
    child: Builder(
      builder: (context) {
        final baris = ambil();
        return baris.isEmpty
            ? Center(
                child: Text(
                  kosong,
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
              )
            : PodiumKartu(baris: baris);
      },
    ),
  );

  BarisPapan _barisPemain({
    required String papan,
    required int rank,
    required String userId,
    required String nama,
    required String avatar,
    required String bingkai,
    required String role,
    required String tag,
    required String devTagStyle,
    required String adminTagStyle,
    required String nilai,
    required String keterangan,
  }) {
    final centang = warnaCentang(
      admin: role == 'admin',
      tag: tag,
      devTagStyle: devTagStyle,
      adminTagStyle: adminTagStyle,
    );
    final bingkaiCentang = bingkaiCentangUntuk(
      admin: role == 'admin',
      tag: tag,
      devTagStyle: devTagStyle,
      adminTagStyle: adminTagStyle,
    );
    return BarisPapan(
      rank: rank,
      nama: nama,
      avatar: avatar,
      userId: userId,
      bingkai: bingkai,
      centang: centang,
      bingkaiCentang: bingkaiCentang,
      nilai: nilai,
      keterangan: keterangan,
      // Ketuk pemain = intip; area lain tetap membuka leaderboard.
      onTap: userId.isEmpty
          ? null
          : () => intipPeringkat(
              context,
              userId: userId,
              nama: nama,
              avatar: avatar,
              rank: rank,
              papan: papan,
              nilai: nilai,
              keterangan: keterangan,
              bingkai: bingkai,
              centang: centang,
              bingkaiCentang: bingkaiCentang,
            ),
    );
  }

  List<BarisPapan> _barisGiveaway() => [
    for (final e in _giveaway ?? const <GiveawayLeaderEntry>[])
      _barisPemain(
        papan: 'giveaway',
        rank: e.rank,
        userId: e.userId,
        nama: e.username,
        avatar: e.avatarUrl,
        bingkai: e.avatarFrame,
        role: e.role,
        tag: e.tag,
        devTagStyle: e.devTagStyle,
        adminTagStyle: e.adminTagStyle,
        nilai: '${formatRupiah(e.totalDays)} hari',
        keterangan: '${formatRupiah(e.recipients)} penerima',
      ),
  ];

  List<BarisPapan> _barisLevel() => [
    for (final e in _level ?? const <LeaderLevelEntry>[])
      _barisPemain(
        papan: 'level',
        rank: e.rank,
        userId: e.userId,
        nama: e.username,
        avatar: e.avatarUrl,
        bingkai: e.avatarFrame,
        role: e.role,
        tag: e.tag,
        devTagStyle: e.devTagStyle,
        adminTagStyle: e.adminTagStyle,
        nilai: 'Lv.${e.level}',
        keterangan: '${formatRupiah(e.xp)} XP',
      ),
  ];

  List<BarisPapan> _barisClan() => [
    for (final e in _clan)
      BarisPapan(
        rank: e.rank,
        nama: e.name,
        avatar: e.logoUrl,
        nilai: 'Lv.${e.level}',
        keterangan: '${e.memberCount} anggota',
        lencanaClan: PlatClanKetuk(
          tag: e.tag,
          emblem: e.equippedEmblemIcon,
          warna: warnaHexClan(e.equippedColorHex),
          level: e.level,
          tinggi: e.rank == 1 ? 42 : 34,
          clanId: e.clanId,
        ),
      ),
  ];
}
