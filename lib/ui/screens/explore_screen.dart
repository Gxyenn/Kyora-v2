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
import '../widgets/verified_badge.dart';
import 'afinitas_screen.dart';
import 'catur_screen.dart';
import 'clan_screen.dart';
import 'kyroom_screen.dart';
import 'kyrstal_screen.dart';
import 'leaderboard_screen.dart';

/// Explore — port tampilan `ExploreScreen.kt`: banner Leaderboard berisi
/// podium Giveaway/Level/Clan yang berganti otomatis, lalu lima kartu menu
/// komunitas (Afinitas, Clan, Gacha, Game, Kyroom).
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

const _menu = [
  _Menu(
    'Afinitas',
    'Peta hubungan',
    Color(0xFFFF6B9D),
    Color(0xFFB83280),
    Icons.favorite_rounded,
  ),
  _Menu(
    'Clan',
    'Gabung squad',
    Color(0xFF38BDF8),
    Color(0xFF2563EB),
    Icons.shield_rounded,
  ),
  _Menu(
    'Gacha',
    'Summon border',
    Color(0xFF7052E8),
    Color(0xFF3B1FA8),
    Icons.diamond_rounded,
  ),
  _Menu(
    'Game',
    'Duel catur',
    Color(0xFF14B8A6),
    Color(0xFF047857),
    KyoraIcons.caturKuda,
  ),
  _Menu(
    'Kyroom',
    'Ngobrol suara',
    Color(0xFFF59E0B),
    Color(0xFFE11D48),
    Icons.mic_rounded,
  ),
];

class _Menu {
  const _Menu(this.judul, this.subjudul, this.warna, this.warna2, this.ikon);
  final String judul, subjudul;
  final Color warna, warna2;
  final IconData ikon;
}

class _ExploreScreenState extends State<ExploreScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fase.stop();
    } else if (!_fase.isAnimating) {
      _fase.repeat();
    }
  }

  @override
  void dispose() {
    _fase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        pad,
        16,
        pad,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Text('Explore', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 14),
        _BannerLeaderboard(
          fase: _fase,
          onOpen: (tab) =>
              openPage(context, LeaderboardScreen(initialTab: tab)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 16, 4, 12),
          child: Text(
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
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              spacing: 12,
              children: [
                Expanded(child: _KartuMenu(_menu[i], _fase, i * .19)),
                Expanded(
                  child: i + 1 < _menu.length
                      ? _KartuMenu(_menu[i + 1], _fase, (i + 1) * .19)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Pita cahaya diagonal tipis yang menyapu sesekali.
class _Kilau extends CustomPainter {
  _Kilau(this.fase) : super(repaint: fase);
  final Animation<double> fase;

  @override
  void paint(Canvas canvas, Size size) {
    final s = fase.value / .6;
    if (s <= 0 || s >= 1) return;
    final lebar = size.width * .35;
    final x = -lebar + s * (size.width + lebar * 2);
    final kotak = Rect.fromLTWH(x - lebar / 2, 0, lebar, size.height);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      kotak,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x00FFFFFF), Color(0x17FFFFFF), Color(0x00FFFFFF)],
        ).createShader(kotak),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Kilau oldDelegate) => false;
}

class _KartuMenu extends StatelessWidget {
  const _KartuMenu(this.menu, this.fase, this.geser);
  final _Menu menu;
  final Animation<double> fase;
  final double geser;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: menu.judul,
    child: GestureDetector(
      onTap: () {
        final page = switch (menu.judul) {
          'Afinitas' => const AfinitasScreen(),
          'Clan' => const ClanScreen(),
          'Gacha' => const KyrstalScreen(),
          'Game' => const GameCaturScreen(),
          'Kyroom' => const KyroomScreen(),
          _ => null,
        };
        if (page != null) openPage(context, page);
      },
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
                final ayun = math.sin((fase.value + geser) * 2 * math.pi);
                return CustomPaint(
                  foregroundPainter: _Kilau(fase),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -55,
                        top: -62 + ayun * 10,
                        child: _bola(146, const Color(0x2EFFFFFF)),
                      ),
                      Positioned(
                        right: 14 + ayun * 10,
                        bottom: -50,
                        child: _bola(96, const Color(0x1AFFFFFF)),
                      ),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x00000000), Color(0x61000000)],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 14,
                        top: 14 + ayun * 4,
                        child: Transform.rotate(
                          angle: ayun * .1,
                          child: CircleAvatar(
                            radius: 29,
                            backgroundColor: const Color(0x38FFFFFF),
                            child: Icon(
                              menu.ikon,
                              color: Colors.white,
                              size: 34,
                            ),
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
                              style: const TextStyle(
                                color: Color(0xD9FFFFFF),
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

  Widget _bola(double d, Color warna) => Container(
    width: d,
    height: d,
    decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
  );
}

/// Banner Leaderboard dengan data asli Giveaway, Level, dan Clan.
/// Tab bisa diketuk atau digeser; banner berganti otomatis tiap 5 detik.
class _BannerLeaderboard extends StatefulWidget {
  const _BannerLeaderboard({required this.fase, required this.onOpen});
  final Animation<double> fase;
  final ValueChanged<int> onOpen;

  @override
  State<_BannerLeaderboard> createState() => _BannerLeaderboardState();
}

class _BannerLeaderboardState extends State<_BannerLeaderboard> {
  int _tab = 0;
  bool _loading = true;
  String? _error;
  List<GiveawayLeaderEntry> _giveaway = const [];
  List<LeaderLevelEntry> _level = const [];
  List<ClanLeaderEntry> _clan = const [];
  Timer? _auto;
  final _page = PageController();

  @override
  void initState() {
    super.initState();
    _load();
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _loading) return;
      final next = (_tab + 1) % 3;
      _pilihTab(next, auto: true);
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    setState(() {
      _loading = true;
      _error = null;
    });
    await Future.wait([
      () async {
        try {
          final rows = await cloud.leaderboardGiveaway();
          if (mounted) setState(() => _giveaway = rows);
        } catch (_) {}
      }(),
      () async {
        try {
          final rows = await cloud.leaderboardLevel();
          if (mounted) setState(() => _level = rows);
        } catch (_) {}
      }(),
      () async {
        try {
          final rows = await cloud.leaderboardClan(limit: 3);
          if (mounted) setState(() => _clan = rows);
        } catch (_) {}
      }(),
    ]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (_giveaway.isEmpty && _level.isEmpty && _clan.isEmpty) {
        _error = 'Peringkat belum bisa dimuat. Coba lagi nanti.';
      }
    });
  }

  void _pilihTab(int tab, {bool auto = false}) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    if (!auto && _page.hasClients) {
      _page.animateToPage(
        tab,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
    if (!auto) {
      _auto?.cancel();
      _auto = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || _loading) return;
        final next = (_tab + 1) % 3;
        _pilihTab(next, auto: true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = [
      ('GIVEAWAY', const Color(0xFF10B981)),
      ('LEVEL', K.accent),
      ('CLAN', const Color(0xFF38BDF8)),
    ];
    final aksen = tab[_tab].$2;
    return GestureDetector(
      onTap: () => widget.onOpen(_tab),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: CustomPaint(
          foregroundPainter: _Kilau(widget.fase),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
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
                      Icon(Icons.star_rounded, color: aksen, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'LEADERBOARD',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .8,
                          ),
                        ),
                      ),
                      const Text(
                        'Lihat semua ›',
                        style: TextStyle(
                          color: K.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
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
                      for (var i = 0; i < tab.length; i++)
                        GestureDetector(
                          onTap: () => _pilihTab(i),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: (i == _tab ? tab[i].$2 : K.muted)
                                  .withValues(alpha: i == _tab ? .18 : .10),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              tab[i].$1,
                              style: TextStyle(
                                color: i == _tab ? tab[i].$2 : K.muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 176,
                  child: _loading
                      ? const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        )
                      : PageView(
                          controller: _page,
                          onPageChanged: (i) => _pilihTab(i, auto: true),
                          children: [
                            _halaman(_barisGiveaway, 'Belum ada giveaway'),
                            _halaman(_barisLevel, 'Belum ada peringkat level'),
                            _halaman(_barisClan, 'Belum ada peringkat clan'),
                          ],
                        ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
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
            ),
          ),
        ),
      ),
    );
  }

  Widget _halaman(List<_PapanBaris> Function() ambil, String kosong) {
    final baris = ambil();
    if (baris.isEmpty) {
      return Center(
        child: Text(
          kosong,
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
      );
    }
    final top = baris.take(3).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _kolom(top.length > 1 ? top[1] : null, 2),
          _kolom(top.isNotEmpty ? top[0] : null, 1),
          _kolom(top.length > 2 ? top[2] : null, 3),
        ],
      ),
    );
  }

  List<_PapanBaris> _barisGiveaway() => [
    for (final e in _giveaway)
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
        nilai: '${e.totalDays} hari',
        keterangan: '${e.recipients} penerima',
      ),
  ];

  List<_PapanBaris> _barisLevel() => [
    for (final e in _level)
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
        nilai: 'Lv.${e.level}',
        keterangan: '${e.xp} XP',
      ),
  ];

  List<_PapanBaris> _barisClan() => [
    for (final e in _clan)
      _PapanBaris(
        rank: e.rank,
        nama: e.name,
        avatar: e.logoUrl,
        clan: true,
        emblem: e.equippedEmblemIcon,
        warnaClan: e.equippedColorHex,
        nilai: 'Lv.${e.level}',
        keterangan: '${e.memberCount} anggota',
      ),
  ];

  Color _medali(int rank) => switch (rank) {
    1 => K.gold,
    2 => const Color(0xFFCBD5E1),
    3 => const Color(0xFFFB923C),
    _ => K.muted,
  };

  Widget _kolom(_PapanBaris? b, int rank) {
    final medali = _medali(rank);
    final juara = rank == 1;
    final ukuran = juara ? 52.0 : 42.0;
    final tinggi = rank == 1 ? 50.0 : (rank == 2 ? 40.0 : 32.0);
    return Expanded(
      flex: juara ? 112 : 92,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (juara) Icon(Icons.star_rounded, color: medali, size: 16),
          Container(
            width: ukuran + 10,
            height: ukuran + 10,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: medali, width: juara ? 3 : 2),
              color: const Color(0x14FFFFFF),
            ),
            child: b == null
                ? Icon(Icons.person_rounded, color: K.muted, size: ukuran * .6)
                : b.clan
                ? (b.avatar.isNotEmpty
                      ? ClipOval(
                          child: Poster(
                            b.avatar,
                            width: ukuran,
                            height: ukuran,
                            label: b.nama,
                          ),
                        )
                      : MedaliEmblem(
                          emblem: b.emblem,
                          warna: warnaHexClan(b.warnaClan),
                          ukuran: ukuran * .82,
                        ))
                : FramedAvatar(url: b.avatar, size: ukuran, frameId: b.frame),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  b?.nama ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: K.text,
                    fontSize: juara ? 12 : 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (b?.centang != null) ...[
                const SizedBox(width: 2),
                Icon(KyoraIcons.verified, color: b!.centang, size: 11),
              ],
            ],
          ),
          Text(
            b?.nilai ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: medali,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: tinggi,
            width: double.infinity,
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 3),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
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
              '$rank',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PapanBaris {
  const _PapanBaris({
    required this.rank,
    required this.nama,
    required this.avatar,
    required this.nilai,
    required this.keterangan,
    this.frame = '',
    this.centang,
    this.clan = false,
    this.emblem = '',
    this.warnaClan = '',
  });
  final int rank;
  final String nama, avatar, nilai, keterangan, frame;
  final Color? centang;
  final bool clan;
  final String emblem, warnaClan;
}
