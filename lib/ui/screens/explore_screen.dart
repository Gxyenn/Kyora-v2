import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'afinitas_screen.dart';
import 'catur_screen.dart';
import 'clan_screen.dart';
import 'downloads_screen.dart';
import 'kyrstal_screen.dart';
import 'kyroom_screen.dart';
import 'leaderboard_screen.dart';
import 'premium_screen.dart';

/// Explore — port tampilan `ExploreScreen.kt`: banner Leaderboard dan menu fitur.
/// Banner Leaderboard sudah tersambung ke data asli; menu komunitas menyusul
/// di batch berikutnya (lihat docs/PORTING.md).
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
    'Kyrstal',
    'Gacha border & warna',
    Color(0xFF7052E8),
    Color(0xFF3B1FA8),
    Icons.diamond_rounded,
  ),
  _Menu(
    'Kyroom',
    'Ngobrol suara',
    Color(0xFFF59E0B),
    Color(0xFFE11D48),
    Icons.mic_rounded,
  ),
  _Menu(
    'Premium',
    'Langganan & manfaat',
    Color(0xFFFFB020),
    Color(0xFFB45309),
    Icons.workspace_premium_rounded,
  ),
  _Menu(
    'Game',
    'Duel catur',
    Color(0xFF10B981),
    Color(0xFF047857),
    KyoraIcons.caturKuda,
  ),
  _Menu(
    'Unduhan',
    'Tonton offline',
    Color(0xFF14B8A6),
    Color(0xFF0F766E),
    Icons.download_rounded,
  ),
];

class _Menu {
  const _Menu(this.judul, this.subjudul, this.warna, this.warna2, this.ikon);
  final String judul, subjudul;
  final Color warna, warna2;
  final IconData ikon;
}

void _segera(BuildContext context, String nama) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text('$nama belum tersedia di Kyora v2')));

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
          'Kyrstal' => const KyrstalScreen(),
          'Kyroom' => const KyroomScreen(),
          'Premium' => const PremiumScreen(),
          'Game' => const GameCaturScreen(),
          'Unduhan' => const DownloadsScreen(),
          _ => null,
        };
        if (page != null) {
          openPage(context, page);
        } else {
          _segera(context, menu.judul);
        }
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

class _BannerLeaderboard extends StatefulWidget {
  const _BannerLeaderboard({required this.fase, required this.onOpen});
  final Animation<double> fase;
  final ValueChanged<int> onOpen;

  @override
  State<_BannerLeaderboard> createState() => _BannerLeaderboardState();
}

class _BannerLeaderboardState extends State<_BannerLeaderboard> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final tab = [
      ('GIVEAWAY', K.gold),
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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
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
                Row(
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
                const SizedBox(height: 8),
                Row(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < tab.length; i++)
                      GestureDetector(
                        onTap: () {
                          setState(() => _tab = i);
                          widget.onOpen(i);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (i == _tab ? tab[i].$2 : K.muted).withValues(
                              alpha: i == _tab ? .18 : .10,
                            ),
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
                const SizedBox(height: 10),
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 8,
                  children: [
                    Expanded(child: _Podium(2, 46, 44, Color(0xFFCBD5E6))),
                    Expanded(child: _Podium(1, 58, 60, Color(0xFFFFC53D))),
                    Expanded(child: _Podium(3, 46, 34, Color(0xFFE08A45))),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kolom podium kosong: data peringkat belum disambungkan.
class _Podium extends StatelessWidget {
  const _Podium(this.posisi, this.avatar, this.tinggi, this.warna);
  final int posisi;
  final double avatar, tinggi;
  final Color warna;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: avatar,
        height: avatar,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x1AFFFFFF),
          border: Border.all(color: warna, width: posisi == 1 ? 3 : 2),
        ),
        child: const Icon(Icons.person_rounded, color: K.muted),
      ),
      const SizedBox(height: 8),
      Container(
        height: tinggi,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: warna.withValues(alpha: .22),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        ),
        child: Text(
          '$posisi',
          style: TextStyle(
            color: warna,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );
}
