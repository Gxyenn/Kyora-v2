import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../screens/clan_screen.dart';
import '../theme.dart';
import 'clan_ui.dart';
import 'common.dart';

const _biruPapanClan = Color(0xFF38BDF8);

Color _warnaPeringkat(int rank) => switch (rank) {
  1 => K.gold,
  2 => const Color(0xFFCBD5E1),
  3 => const Color(0xFFFB923C),
  _ => K.muted,
};

/// Papan peringkat Clan — port `PapanClan` + `ClanPeringkat.kt`.
/// Menampilkan banner podium 3 teratas, daftar peringkat, dan bar "Clan kamu"
/// mengambang di bawah. Dipakai tab Clan Leaderboard dan layar Peringkat Clan.
class PapanClan extends StatefulWidget {
  const PapanClan({super.key});
  @override
  State<PapanClan> createState() => _PapanClanState();
}

class _PapanClanState extends State<PapanClan> {
  List<ClanLeaderEntry> _items = const [];
  Clan? _myClan;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    setState(() {
      _loading = _items.isEmpty;
      _error = null;
    });
    await Future.wait([
      () async {
        try {
          final rows = await cloud.leaderboardClan(limit: 50);
          if (!mounted) return;
          setState(() {
            _items = rows..sort((a, b) => a.rank.compareTo(b.rank));
            _loading = false;
            _error = null;
          });
        } catch (e) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            if (_items.isEmpty) _error = friendlyError(e);
          });
        }
      }(),
      () async {
        try {
          final mine = await cloud.myClan();
          if (mounted) setState(() => _myClan = mine);
        } catch (_) {
          // Bar clan sendiri opsional.
        }
      }(),
    ]);
  }

  Future<void> _open(String clanId) async {
    if (clanId.isEmpty) return;
    await openPage(context, ClanDetailScreen(clanId: clanId));
    if (mounted) await _load();
  }

  Widget _avatar(ClanLeaderEntry c, double size) {
    if (c.logoUrl.isNotEmpty) {
      return ClipOval(
        child: Poster(c.logoUrl, width: size, height: size, label: c.name),
      );
    }
    return MedaliEmblem(
      emblem: c.equippedEmblemIcon,
      warna: warnaHexClan(c.equippedColorHex),
      ukuran: size * .86,
    );
  }

  Widget _podiumKolom(ClanLeaderEntry? c, int rank) {
    final medali = _warnaPeringkat(rank);
    final juara = rank == 1;
    final ukuran = juara ? 54.0 : 44.0;
    final tinggi = rank == 1 ? 54.0 : (rank == 2 ? 42.0 : 34.0);
    return Expanded(
      flex: juara ? 112 : 92,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: c == null ? null : () => _open(c.clanId),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (juara) Icon(Icons.star_rounded, color: medali, size: 17),
            Container(
              width: ukuran + 10,
              height: ukuran + 10,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: medali, width: juara ? 3 : 2),
                boxShadow: juara
                    ? [
                        BoxShadow(
                          color: medali.withValues(alpha: .35),
                          blurRadius: 16,
                        ),
                      ]
                    : null,
              ),
              child: c == null
                  ? Icon(
                      Icons.shield_rounded,
                      color: K.muted,
                      size: ukuran * .6,
                    )
                  : _avatar(c, ukuran),
            ),
            const SizedBox(height: 5),
            Text(
              c?.name ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: K.text,
                fontSize: juara ? 12.5 : 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              c == null ? '' : 'Lv.${c.level} · ${c.memberCount} anggota',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: medali,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Container(
              height: tinggi,
              width: double.infinity,
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    medali.withValues(alpha: .55),
                    medali.withValues(alpha: .10),
                  ],
                ),
              ),
              child: Text(
                '$rank',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _baris(ClanLeaderEntry c) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _open(c.clanId),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '#${c.rank}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _warnaPeringkat(c.rank),
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 44,
              height: 44,
              child: Center(child: _avatar(c, 40)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (c.tag.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: warnaHexClan(
                              c.equippedColorHex,
                            ).withValues(alpha: .20),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            c.tag,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: warnaHexClan(c.equippedColorHex),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Lv.${c.level} · ${c.memberCount} anggota · ${ribuan(c.totalXp)} EXP',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const Icon(KyoraIcons.chevronRight, size: 17, color: K.muted),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading && _items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: const [
          Skeleton(height: 190),
          SizedBox(height: 14),
          AnimeListSkeleton(count: 5),
        ],
      );
    }
    if (_error != null && _items.isEmpty) {
      return StatusPanel(title: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada peringkat clan',
        subtitle: 'Belum ada clan yang masuk papan peringkat saat ini.',
        icon: KyoraIcons.groups,
      );
    }
    final top = _items.take(3).toList();
    final sisa = _items.where((c) => c.rank > 3).toList();
    final myClan = _myClan;
    final myRank = myClan == null
        ? null
        : _items.where((c) => c.clanId == myClan.id).firstOrNull?.rank;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, myClan != null ? 98 : 28),
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      _biruPapanClan.withValues(alpha: .55),
                      _biruPapanClan.withValues(alpha: .20),
                      _biruPapanClan.withValues(alpha: .08),
                    ],
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.star_rounded,
                          color: _biruPapanClan,
                          size: 17,
                        ),
                        const SizedBox(width: 7),
                        const Expanded(
                          child: Text(
                            'CLAN',
                            style: TextStyle(
                              color: K.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: .8,
                            ),
                          ),
                        ),
                        Text(
                          'Top ${top.length}',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 172,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _podiumKolom(top.length > 1 ? top[1] : null, 2),
                          _podiumKolom(top.isNotEmpty ? top[0] : null, 1),
                          _podiumKolom(top.length > 2 ? top[2] : null, 3),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              for (final c in sisa)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: _baris(c),
                ),
            ],
          ),
        ),
        if (myClan != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(
                      colors: [
                        K.accent.withValues(alpha: .45),
                        const Color(0xFF1E1A36),
                      ],
                    ),
                  ),
                  child: InkWell(
                    onTap: () => _open(myClan.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 34,
                            child: Text(
                              myRank != null ? '#$myRank' : '★',
                              style: const TextStyle(
                                color: K.text,
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          MedaliEmblem(
                            emblem: myClan.emblem,
                            warna: warnaHexClan(myClan.warnaHex),
                            ukuran: 30,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Clan kamu · ${myClan.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: K.text,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Lv ${myClan.level} · ${myClan.memberCount}/${myClan.maxMembers} anggota',
                                  style: const TextStyle(
                                    color: K.muted,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            KyoraIcons.chevronRight,
                            color: K.text,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
