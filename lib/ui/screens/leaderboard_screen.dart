import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/verified_badge.dart';
import 'public_profile_screen.dart';

const _warnaGiveaway = Color(0xFF10B981);

/// Leaderboard komunitas — port `LeaderboardScreen.kt`.
/// Tiga papan: Giveaway (hari Premium dibagikan), Level (XP tontonan), Clan (XP clan).
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key, this.initialTab = 0});

  /// 0 = Giveaway, 1 = Level, 2 = Clan.
  final int initialTab;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late int _tab = widget.initialTab.clamp(0, 2);
  List<GiveawayLeaderEntry> _giveaway = [];
  List<LeaderLevelEntry> _level = [];
  List<ClanLeaderEntry> _clan = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _sudahAda => switch (_tab) {
    0 => _giveaway.isNotEmpty,
    1 => _level.isNotEmpty,
    _ => _clan.isNotEmpty,
  };

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    final tab = _tab;
    setState(() {
      _loading = !_sudahAda;
      _error = null;
    });
    try {
      if (tab == 0) {
        final rows = await cloud.leaderboardGiveaway();
        if (!mounted || _tab != tab) return;
        setState(() => _giveaway = rows);
      } else if (tab == 1) {
        final rows = await cloud.leaderboardLevel();
        if (!mounted || _tab != tab) return;
        setState(() => _level = rows);
      } else {
        final rows = await cloud.leaderboardClan();
        if (!mounted || _tab != tab) return;
        setState(() => _clan = rows);
      }
      if (!mounted || _tab != tab) return;
      setState(() {
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || _tab != tab) return;
      setState(() {
        _loading = false;
        if (!_sudahAda) _error = friendlyError(e);
      });
    }
  }

  void _pilihTab(int value) {
    if (value == _tab) return;
    setState(() {
      _tab = value;
      _loading = true;
      _error = null;
    });
    _load();
  }

  String _subjudul() => switch (_tab) {
    0 => 'Peringkat pemberi giveaway Premium',
    1 => 'Peringkat XP dari waktu menonton',
    _ => 'Peringkat clan komunitas Kyora',
  };

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad - 8, 4, pad, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(KyoraIcons.arrowBack, color: K.accent),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Leaderboard',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subjudul(),
                          style: const TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Segarkan',
                    onPressed: _loading ? null : _load,
                    icon: Icon(KyoraIcons.refresh, color: K.accent),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Row(
                spacing: 8,
                children: [
                  _PilTab(
                    label: 'Giveaway',
                    aktif: _tab == 0,
                    onTap: () => _pilihTab(0),
                  ),
                  _PilTab(
                    label: 'Level',
                    aktif: _tab == 1,
                    onTap: () => _pilihTab(1),
                  ),
                  _PilTab(
                    label: 'Clan',
                    aktif: _tab == 2,
                    onTap: () => _pilihTab(2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _body(pad)),
          ],
        ),
      ),
    );
  }

  Widget _body(double pad) {
    if (_loading) {
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 32),
        children: const [
          Skeleton(height: 196),
          SizedBox(height: 16),
          AnimeListSkeleton(count: 5),
        ],
      );
    }
    if (_error != null) {
      return StatusPanel(title: _error!, onRetry: _load);
    }
    if (_tab == 0) {
      return _papanGiveaway(pad);
    }
    if (_tab == 1) {
      return _papanLevel(pad);
    }
    return _papanClan(pad);
  }

  Widget _papanGiveaway(double pad) {
    if (_giveaway.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada giveaway',
        subtitle:
            'Bagikan hari Premium lewat giveaway atau gift untuk masuk peringkat.',
        icon: KyoraIcons.gift,
      );
    }
    final podium = _giveaway.take(3).map((e) {
      return _BarisPapan(
        rank: e.rank,
        name: e.username,
        avatar: e.avatarUrl,
        userId: e.userId,
        frame: e.avatarFrame,
        centang: warnaCentang(
          admin: e.role == 'admin',
          tag: e.tag,
          devTagStyle: e.devTagStyle,
          adminTagStyle: e.adminTagStyle,
        ),
        nilai: '${e.totalDays} hari',
        sub: '${e.recipients} penerima',
      );
    }).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
        children: [
          _Podium(label: 'GIVEAWAY', aksen: _warnaGiveaway, baris: podium),
          const SizedBox(height: 14),
          for (final e in _giveaway.where((e) => e.rank > 3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _KartuPeringkat(
                rank: e.rank,
                name: e.username,
                avatar: e.avatarUrl,
                userId: e.userId,
                badge: e.tag,
                nilai: '${e.totalDays} hari',
                sub: '${e.recipients} penerima · ${e.giveawayCount} giveaway',
                aksen: _warnaGiveaway,
              ),
            ),
        ],
      ),
    );
  }

  Widget _papanLevel(double pad) {
    if (_level.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada penonton berlevel',
        subtitle: 'Tonton episode untuk mengumpulkan XP dan masuk peringkat.',
        icon: KyoraIcons.star,
      );
    }
    final podium = _level.take(3).map((e) {
      return _BarisPapan(
        rank: e.rank,
        name: e.username,
        avatar: e.avatarUrl,
        userId: e.userId,
        frame: e.avatarFrame,
        centang: warnaCentang(
          admin: e.role == 'admin',
          tag: e.tag,
          devTagStyle: e.devTagStyle,
          adminTagStyle: e.adminTagStyle,
        ),
        nilai: 'Lv.${e.level}',
        sub: e.tier,
      );
    }).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
        children: [
          _Podium(label: 'LEVEL', aksen: K.accent, baris: podium),
          const SizedBox(height: 14),
          for (final e in _level.where((e) => e.rank > 3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _KartuPeringkat(
                rank: e.rank,
                name: e.username,
                avatar: e.avatarUrl,
                userId: e.userId,
                badge: e.tag,
                nilai: 'Lv.${e.level} · ${e.tier}',
                sub: '${_angka(e.xp)} XP',
                aksen: K.accent,
              ),
            ),
        ],
      ),
    );
  }

  Widget _papanClan(double pad) {
    if (_clan.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada clan',
        subtitle: 'Clan yang aktif akan tampil di peringkat ini.',
        icon: KyoraIcons.groups,
      );
    }
    final podium = _clan.take(3).map((e) {
      return _BarisPapan(
        rank: e.rank,
        name: e.name,
        avatar: e.logoUrl,
        nilai: 'Lv.${e.level}',
        sub: e.tag.isEmpty ? '' : '[${e.tag}]',
      );
    }).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
        children: [
          _Podium(
            label: 'CLAN',
            aksen: const Color(0xFF38BDF8),
            baris: podium,
            hias: false,
          ),
          const SizedBox(height: 14),
          for (final e in _clan.where((e) => e.rank > 3))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _KartuPeringkat(
                rank: e.rank,
                name: e.name,
                avatar: e.logoUrl,
                badge: e.tag,
                nilai: 'Lv.${e.level}',
                sub: '${_angka(e.totalXp)} XP · ${e.memberCount} anggota',
                aksen: const Color(0xFF38BDF8),
              ),
            ),
        ],
      ),
    );
  }
}

String _angka(int value) {
  final raw = value.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) out.write('.');
    out.write(raw[i]);
  }
  return value < 0 ? '-$out' : out.toString();
}

class _PilTab extends StatelessWidget {
  const _PilTab({
    required this.label,
    required this.aktif,
    required this.onTap,
  });
  final String label;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: aktif ? K.pilihanBrush : K.surface,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: aktif ? K.accent : K.muted,
          fontSize: 12.5,
          fontWeight: aktif ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    ),
  );
}

class _BarisPapan {
  const _BarisPapan({
    required this.rank,
    required this.name,
    required this.avatar,
    required this.nilai,
    required this.sub,
    this.userId = '',
    this.frame = '',
    this.centang,
  });
  final int rank;
  final String name, avatar, nilai, sub, userId, frame;
  final Color? centang;
}

/// Banner podium tiga teratas, disamakan dengan `BannerTiga` Kyora Kotlin.
/// [hias] = kilau bintang dan cincin berputar (dimatikan untuk Clan).
class _Podium extends StatefulWidget {
  const _Podium({
    required this.label,
    required this.aksen,
    required this.baris,
    this.hias = true,
  });
  final String label;
  final Color aksen;
  final List<_BarisPapan> baris;
  final bool hias;

  @override
  State<_Podium> createState() => _PodiumState();
}

class _PodiumState extends State<_Podium> with TickerProviderStateMixin {
  late final AnimationController _putar = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );
  late final AnimationController _naik = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _putar.stop();
      _naik.value = 1;
    } else {
      if (!_putar.isAnimating) _putar.repeat();
      if (_naik.value == 0) _naik.forward();
    }
  }

  @override
  void dispose() {
    _putar.dispose();
    _naik.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final byRank = {for (final b in widget.baris) b.rank: b};
    final aksen = widget.aksen;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: CustomPaint(
        foregroundPainter: _Kilau(_putar, bintang: widget.hias),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                aksen.withValues(alpha: .24),
                aksen.withValues(alpha: .06),
                Colors.white.withValues(alpha: .05),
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
                  const Text(
                    'TOP 3',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: aksen.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        color: aksen,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 8,
                children: [
                  for (final rank in const [2, 1, 3])
                    Expanded(
                      flex: rank == 1 ? 112 : 92,
                      child: _KolomPodium(
                        rank: rank,
                        baris: byRank[rank],
                        putar: _putar,
                        naik: _naik,
                        hias: widget.hias,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sapuan kilau tipis (0-60% siklus) dan bintang kecil yang berkedip.
class _Kilau extends CustomPainter {
  _Kilau(this.waktu, {required this.bintang}) : super(repaint: waktu);
  final Animation<double> waktu;
  final bool bintang;

  static const _titik = [
    Offset(.10, .14),
    Offset(.29, .42),
    Offset(.50, .06),
    Offset(.71, .34),
    Offset(.91, .12),
    Offset(.19, .66),
    Offset(.84, .62),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = waktu.value;
    final s = t / .6;
    if (s > 0 && s < 1) {
      final lebar = size.width * .35;
      final x = -lebar + s * (size.width + lebar * 2);
      final rect = Rect.fromLTWH(x - lebar / 2, 0, lebar, size.height);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: .08),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }
    if (!bintang) return;
    for (var i = 0; i < _titik.length; i++) {
      final denyut = .5 + .5 * math.sin(t * 2 * math.pi + i * 1.7);
      final p = Offset(size.width * _titik[i].dx, size.height * _titik[i].dy);
      final r = 2.5 + 3 * denyut;
      final garis = Paint()
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: .12 + .4 * denyut);
      canvas.drawLine(p - Offset(r, 0), p + Offset(r, 0), garis);
      canvas.drawLine(p - Offset(0, r), p + Offset(0, r), garis);
    }
  }

  @override
  bool shouldRepaint(_Kilau old) => old.bintang != bintang;
}

class _KolomPodium extends StatelessWidget {
  const _KolomPodium({
    required this.rank,
    required this.baris,
    required this.putar,
    required this.naik,
    required this.hias,
  });
  final int rank;
  final _BarisPapan? baris;
  final Animation<double> putar, naik;
  final bool hias;

  @override
  Widget build(BuildContext context) {
    final b = baris;
    final juara = rank == 1;
    final medali = switch (rank) {
      1 => K.accent,
      2 => const Color(0xFF3B82F6),
      _ => const Color(0xFFC0C7D4),
    };
    final tinggi = switch (rank) {
      1 => 60.0,
      2 => 44.0,
      _ => 34.0,
    };
    final ukuran = juara ? 58.0 : 46.0;
    // Tengah masuk lebih dulu, lalu kiri, lalu kanan.
    final masuk = naik.drive(
      CurveTween(
        curve: Interval((rank - 1) * .15, 1, curve: Curves.easeOutCubic),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: (b?.userId.isEmpty ?? true)
          ? null
          : () => openPage(context, PublicProfileScreen(userId: b!.userId)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (juara && hias) Icon(Icons.star_rounded, color: medali, size: 18),
          SizedBox(
            width: ukuran + 10,
            height: ukuran + 10,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (hias)
                  Positioned.fill(
                    child: RotationTransition(
                      turns: juara ? putar : const AlwaysStoppedAnimation(0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(
                            colors: [
                              medali,
                              medali.withValues(alpha: .18),
                              Colors.white,
                              medali.withValues(alpha: .18),
                              medali,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (hias)
                  Container(
                    width: ukuran + 4,
                    height: ukuran + 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: K.elevated,
                    ),
                  ),
                FramedAvatar(
                  url: b?.avatar ?? '',
                  size: ukuran,
                  frameId: b?.frame ?? '',
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  b?.name ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: K.text,
                    fontSize: juara ? 13 : 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (b?.centang case final warna?) ...[
                const SizedBox(width: 3),
                Icon(KyoraIcons.verified, size: 14, color: warna),
              ],
            ],
          ),
          Text(
            b?.nilai ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: medali,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          SizeTransition(
            sizeFactor: masuk,
            axisAlignment: -1,
            child: Container(
              height: tinggi,
              width: double.infinity,
              alignment: Alignment.center,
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
                '$rank',
                style: const TextStyle(
                  color: K.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuPeringkat extends StatelessWidget {
  const _KartuPeringkat({
    required this.rank,
    required this.name,
    required this.avatar,
    required this.badge,
    required this.nilai,
    required this.sub,
    required this.aksen,
    this.userId = '',
  });
  final int rank;
  final String name, avatar, badge, nilai, sub, userId;
  final Color aksen;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: userId.isEmpty
        ? null
        : () => openPage(context, PublicProfileScreen(userId: userId)),
    child: _isi(context),
  );

  Widget _isi(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(
            '$rank',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: aksen,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 6),
        ClipOval(child: Poster(avatar, width: 38, height: 38, label: name)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (badge.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: aksen.withValues(alpha: .16),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          color: aksen,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: K.muted, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          nilai,
          style: const TextStyle(
            color: K.text,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}
