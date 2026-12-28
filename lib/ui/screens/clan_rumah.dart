import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/models.dart' show intOf;
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_gaya.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import 'clan_beranda.dart';
import 'clan_manage_screen.dart';
import 'clan_subscreens.dart';

const _redup = TextStyle(color: K.muted, fontSize: 11);
TextStyle _tebal([double ukuran = 14, Color warna = K.text]) =>
    TextStyle(color: warna, fontSize: ukuran, fontWeight: FontWeight.w800);

/// Halaman clan milik sendiri: hero, ringkasan, donasi, menu, pengumuman,
/// lalu tab Anggota / Donasi.
class ClanRumah extends StatefulWidget {
  const ClanRumah({
    super.key,
    required this.me,
    required this.onChanged,
    required this.onPeringkat,
  });
  final ClanMe me;
  final VoidCallback onChanged, onPeringkat;
  @override
  State<ClanRumah> createState() => _ClanRumahState();
}

class _ClanRumahState extends State<ClanRumah> {
  ClanProfile? _profil;
  Map<String, dynamic>? _harian;
  ClanDonationReport? _laporan;
  List<ClanMember> _anggota = const [];
  Map<String, ClanContribution> _kontribusi = const {};
  bool _memuat = true, _klaimJalan = false;
  bool _tabDonasi = false;
  String _cari = '', _saring = '';
  int _urut = 0;

  Clan get _clan => _profil?.clan ?? widget.me.clan!;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    final cloud = context.read<AppState>().cloud;
    final id = widget.me.clan!.id;
    Future<void> coba(Future<void> Function() kerja) async {
      try {
        await kerja();
      } catch (_) {
        // Bagian yang gagal tetap kosong; tarik untuk memuat ulang.
      }
    }

    await Future.wait([
      coba(() async => _profil = await cloud.clanProfile(id)),
      coba(() async => _harian = await cloud.clanDailyReward(id)),
      coba(() async => _laporan = await cloud.clanDonations(id)),
      coba(() async => _kontribusi = await cloud.clanKontribusiAnggota(id)),
      coba(() async {
        final semua = <String, ClanMember>{};
        var kursor = '';
        do {
          final hal = await cloud.clanMembers(id, cursor: kursor);
          for (final m in hal.items) {
            semua[m.userId] = m;
          }
          kursor = hal.nextCursor;
        } while (kursor.isNotEmpty);
        _anggota = semua.values.toList();
      }),
    ]);
    if (!mounted) return;
    seedLencanaAnggotaClan(
      _clan,
      _anggota.map((m) => m.userId),
      level: _clan.unlockAll ? _clan.levelBadge : _clan.level,
    );
    setState(() => _memuat = false);
  }

  Future<void> _donasi() async {
    final ok = await tampilDialogDonasiClan(
      context,
      clanId: _clan.id,
      statusHarian: _harian,
    );
    if (ok && mounted) await _muat();
  }

  Future<void> _klaim() async {
    setState(() => _klaimJalan = true);
    try {
      await context.read<AppState>().cloud.clanClaimDailyReward(_clan.id);
      await _muat();
    } catch (e) {
      if (mounted) {
        message(context, e is AppFailure ? e : const AppFailure('Gagal klaim'));
      }
    }
    if (mounted) setState(() => _klaimJalan = false);
  }

  Widget _kartu(Widget anak) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: GayaClan.kartu(),
    child: anak,
  );

  Widget _angka(List<(String, String)> isi) => Row(
    children: [
      for (final (nilai, label) in isi)
        Expanded(
          child: Column(
            children: [
              FittedBox(child: Text(nilai, style: _tebal(17))),
              Text(label, style: _redup),
            ],
          ),
        ),
    ],
  );

  Widget _hero() {
    final c = _clan;
    final p = _profil;
    final level = p?.level ?? c.level;
    final tampil = c.unlockAll ? c.levelBadge : level;
    final warna = warnaHexClan(
      c.warnaHex,
      warnaTierClan(indeksStyleClanDariLevel(tampil)),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [warna.withValues(alpha: .42), K.kartuTipis],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(c.name, style: _tebal(24)),
          Row(
            spacing: 12,
            children: [
              PlatClan(
                tag: c.tag,
                emblem: c.emblem,
                warna: warna,
                warnaHex: c.warnaHex,
                level: tampil,
                tinggi: 52,
              ),
              Chip(label: Text('Level $level', style: _tebal(12))),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(namaTingkatClanDariLevel(level), style: _redup),
              ),
              if (p != null)
                Text(
                  level >= 1000
                      ? 'Level maksimum'
                      : '${ribuan(p.xp)} / ${ribuan(p.nextLevelXp)} XP',
                  style: _tebal(12),
                ),
            ],
          ),
          LinearProgressIndicator(
            value: p?.progress ?? 0,
            minHeight: 7,
            borderRadius: BorderRadius.circular(50),
            color: K.accent,
          ),
        ],
      ),
    );
  }

  Widget _kartuDonasi() {
    final h = _harian ?? const <String, dynamic>{};
    final hari = intOf(h['today_donated']);
    final batas = intOf(h['daily_limit']);
    final target = intOf(h['target_kyrstal']);
    final diklaim = h['claimed'] == true;
    final tunggu = intOf(h['claim_wait_seconds']);
    return _kartu(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Donasi kamu hari ini', style: _redup),
                    Text(
                      batas > 0
                          ? '${ribuan(hari)} / ${ribuan(batas)}'
                          : ribuan(hari),
                      style: _tebal(22),
                    ),
                  ],
                ),
              ),
              FilledButton(onPressed: _donasi, child: const Text('Donasi')),
            ],
          ),
          if (target > 0) ...[
            LinearProgressIndicator(
              value: (hari / target).clamp(0, 1),
              minHeight: 6,
              borderRadius: BorderRadius.circular(50),
              color: K.accent,
            ),
            Text(
              hari >= target
                  ? 'Target ${ribuan(target)} tercapai'
                  : 'Target ${ribuan(target)}, kurang ${ribuan(target - hari)} lagi',
              style: _tebal(12, hari >= target ? K.success : K.gold),
            ),
          ],
          if (_harian != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Klaim harian: ${ribuan(intOf(h['reward_kyrstal']))} Kyrstal',
                    style: _tebal(13),
                  ),
                ),
                OutlinedButton(
                  onPressed: diklaim || tunggu > 0 || _klaimJalan
                      ? null
                      : _klaim,
                  child: Text(
                    diklaim
                        ? 'Terklaim'
                        : tunggu > 0
                        ? teksSisaWaktuKlaimClan(tunggu)
                        : 'Klaim',
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _menu() {
    final c = _clan;
    final staf =
        peringkatJabatanClan(widget.me.role) >= peringkatJabatanClan('officer');
    final daftar = <(String, IconData, VoidCallback)>[
      (
        'Chat',
        Icons.chat_rounded,
        () => openPage(
          context,
          ClanChatScreen(clanId: c.id, clanName: c.name, canModerate: staf),
        ),
      ),
      (
        'Hall',
        Icons.smart_display_rounded,
        () => openPage(
          context,
          ClanHallScreen(clanId: c.id, clanName: c.name, canHost: staf),
        ),
      ),
      (
        'Gacha',
        Icons.style_rounded,
        () => openPage(
          context,
          ClanGachaScreen(
            clanId: c.id,
            canManage: widget.me.role == 'leader' || widget.me.role == 'vice',
          ),
        ),
      ),
      ('Peringkat', Icons.emoji_events_rounded, widget.onPeringkat),
    ];
    return _kartu(
      Row(
        children: [
          for (final (label, ikon, buka) in daftar)
            Expanded(
              child: InkWell(
                onTap: buka,
                child: Column(
                  spacing: 6,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .22),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(ikon, color: K.accent),
                    ),
                    Text(label, style: _tebal(12)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _isiAnggota() => [
    for (final m in urutAnggotaClan(_anggota, _kontribusi))
      if (m.name.toLowerCase().contains(_cari))
        BarisAnggotaClan(
          member: m,
          weeklyXp: _kontribusi[m.userId]?.weeklyXp ?? 0,
          totalXp: _kontribusi[m.userId]?.totalXp ?? 0,
          totalDonated: _kontribusi[m.userId]?.totalDonated ?? 0,
          clan: _clan,
          levelClan: _clan.unlockAll ? _clan.levelBadge : _clan.level,
          onTap: () => tampilSheetAnggotaClan(
            context,
            clanId: _clan.id,
            member: m,
            kontribusi: _kontribusi[m.userId],
            roleSaya: widget.me.role,
            permissions: widget.me.permissions,
            isOwner: widget.me.isOwner,
            onChanged: _muat,
          ),
        ),
  ];

  List<Widget> _isiDonasi() {
    final semua = _laporan?.items ?? const <ClanDonationRow>[];
    int nilai(ClanDonationRow r) =>
        [r.todayDonated, r.weekDonated, r.totalDonated][_urut];
    final baris = [
      for (final r in semua)
        if (r.name.toLowerCase().contains(_cari) &&
            (_saring != 'donasi' || r.todayDonated == 0) &&
            (_saring != 'target' || !r.targetMet))
          r,
    ]..sort((a, b) => nilai(b).compareTo(nilai(a)));
    Widget sel(Widget anak) => SizedBox(
      width: 62,
      child: Align(alignment: Alignment.centerRight, child: anak),
    );
    return [
      _kartu(
        Column(
          spacing: 10,
          children: [
            _angka([
              (
                '${semua.where((r) => r.todayDonated > 0).length}/${semua.length}',
                'Donatur hari ini',
              ),
              (
                ribuan(semua.fold(0, (n, r) => n + r.todayDonated)),
                'Kyrstal hari ini',
              ),
              (ribuan(intOf(_harian?['today_donated'])), 'Donasi kamu'),
            ]),
            Text(
              'Target ${_laporan?.dailyTargetPct ?? 0}%, '
              '${semua.where((r) => r.targetMet).length} memenuhi',
              style: _redup,
            ),
          ],
        ),
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final (kode, label) in const [
            ('', 'Semua'),
            ('donasi', 'Belum donasi'),
            ('target', 'Belum target'),
          ])
            ChoiceChip(
              label: Text(label),
              selected: _saring == kode,
              onSelected: (_) => setState(() => _saring = kode),
            ),
        ],
      ),
      Row(
        children: [
          const Expanded(child: Text('#  Anggota', style: _redup)),
          for (final (i, label) in const [
            'Hari ini',
            'Mingguan',
            'Total',
          ].indexed)
            sel(
              InkWell(
                onTap: () => setState(() => _urut = i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _urut == i ? '$label ↓' : label,
                    style: _urut == i ? _tebal(11, K.accent) : _redup,
                  ),
                ),
              ),
            ),
        ],
      ),
      for (final (i, r) in baris.indexed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              SizedBox(width: 24, child: Text('${i + 1}', style: _redup)),
              FramedAvatar(url: r.avatarUrl, size: 32, userId: r.userId),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _tebal(13),
                    ),
                    ChipRoleClan(r.role),
                  ],
                ),
              ),
              sel(
                Text(
                  '${r.targetMet ? '✓ ' : ''}${ribuan(r.todayDonated)}',
                  style: _tebal(12, r.targetMet ? K.success : K.text),
                ),
              ),
              sel(Text(ribuan(r.weekDonated), style: _tebal(12))),
              sel(Text(ribuan(r.totalDonated), style: _tebal(12))),
            ],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = _clan;
    final pengumuman = c.bulletinText.isNotEmpty
        ? c.bulletinText
        : c.description;
    return ScaffoldClan(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Clan'),
        actions: [
          IconButton(
            tooltip: 'Kelola clan',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () {
              // Disimpan dulu: halaman ini bisa dibangun ulang saat Kelola.
              final nav = Navigator.of(context);
              openPage(
                context,
                ClanManageScreen(
                  clanId: c.id,
                  me: widget.me,
                  onChanged: widget.onChanged,
                  onLeftOrDisbanded: () {
                    nav.maybePop();
                    widget.onChanged();
                  },
                ),
              );
            },
          ),
        ],
      ),
      body: _memuat
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: ClanSkeletonList(rows: 5),
            )
          : RefreshIndicator(
              onRefresh: _muat,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                children: [
                  _hero(),
                  _kartu(
                    _angka([
                      (
                        '${_profil?.memberCount ?? c.memberCount}/${c.maxMembers}',
                        'Anggota',
                      ),
                      (
                        _profil?.weeklyRank == null
                            ? '—'
                            : '#${_profil!.weeklyRank}',
                        'Peringkat',
                      ),
                      (ribuan(_profil?.walletBalance ?? 0), 'Treasury'),
                    ]),
                  ),
                  _kartuDonasi(),
                  _menu(),
                  if (pengumuman.isNotEmpty)
                    _kartu(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Text('Pengumuman', style: _tebal(13, K.gold)),
                          Text(
                            pengumuman,
                            style: const TextStyle(color: K.text),
                          ),
                        ],
                      ),
                    ),
                  SegmentedTabClan(
                    items: const [('anggota', 'Anggota'), ('donasi', 'Donasi')],
                    selected: _tabDonasi ? 'donasi' : 'anggota',
                    onSelect: (k) => setState(() => _tabDonasi = k == 'donasi'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Cari member',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) =>
                        setState(() => _cari = v.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 12),
                  ...(_tabDonasi ? _isiDonasi() : _isiAnggota()),
                ],
              ),
            ),
    );
  }
}
