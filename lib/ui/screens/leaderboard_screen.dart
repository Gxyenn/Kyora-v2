import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'public_profile_screen.dart';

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
        nilai: '${e.totalDays} hari',
        sub: '${e.recipients} penerima',
      );
    }).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
        children: [
          _Podium(label: 'GIVEAWAY', aksen: K.gold, baris: podium),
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
                aksen: K.gold,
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
          _Podium(label: 'CLAN', aksen: const Color(0xFF38BDF8), baris: podium),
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
  });
  final int rank;
  final String name, avatar, nilai, sub, userId;
}

class _Podium extends StatelessWidget {
  const _Podium({
    required this.label,
    required this.aksen,
    required this.baris,
  });
  final String label;
  final Color aksen;
  final List<_BarisPapan> baris;

  @override
  Widget build(BuildContext context) {
    final byRank = {for (final b in baris) b.rank: b};
    final urutan = [2, 1, 3];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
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
              Text(
                label,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 8,
            children: [
              for (final rank in urutan)
                Expanded(
                  child: _KolomPodium(
                    rank: rank,
                    baris: byRank[rank],
                    aksen: aksen,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KolomPodium extends StatelessWidget {
  const _KolomPodium({
    required this.rank,
    required this.baris,
    required this.aksen,
  });
  final int rank;
  final _BarisPapan? baris;
  final Color aksen;

  @override
  Widget build(BuildContext context) {
    final b = baris;
    final warna = switch (rank) {
      1 => const Color(0xFFFFC53D),
      2 => const Color(0xFFCBD5E6),
      _ => const Color(0xFFE08A45),
    };
    final tinggi = switch (rank) {
      1 => 54.0,
      2 => 42.0,
      _ => 32.0,
    };
    final avatar = switch (rank) {
      1 => 58.0,
      2 => 46.0,
      _ => 46.0,
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: (b?.userId.isEmpty ?? true)
          ? null
          : () => openPage(context, PublicProfileScreen(userId: b!.userId)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: Poster(
              b?.avatar ?? '',
              width: avatar,
              height: avatar,
              label: b?.name ?? 'Peringkat $rank',
            ),
          ),
          const SizedBox(height: 6),
          Text(
            b?.name ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: K.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (b != null && b.sub.isNotEmpty)
            Text(
              b.sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: K.muted, fontSize: 10),
            ),
          const SizedBox(height: 6),
          Container(
            height: tinggi,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: warna.withValues(alpha: .22),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$rank',
                  style: TextStyle(
                    color: warna,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                if (b != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Text(
                      b.nilai,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: warna,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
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
