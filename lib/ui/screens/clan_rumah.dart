import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/lencana_pengguna.dart';
import '../../data/models.dart' show intOf;
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_aliran.dart';
import '../widgets/clan_gaya.dart';
import '../widgets/clan_ikon.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import 'clan_beranda.dart';
import 'clan_subscreens.dart';
import 'clan_tab_screen.dart';

const _redup = TextStyle(color: K.muted, fontSize: 11);
TextStyle _tebal([double ukuran = 14, Color warna = K.text]) =>
    TextStyle(color: warna, fontSize: ukuran, fontWeight: FontWeight.w800);

/// Halaman clan milik sendiri: hero, ringkasan, donasi, menu, pengumuman,
/// lalu tab Anggota / Donasi.
class ClanRumah extends StatefulWidget {
  const ClanRumah({super.key, required this.me, required this.onChanged});
  final ClanMe me;
  final VoidCallback onChanged;
  @override
  State<ClanRumah> createState() => _ClanRumahState();
}

class _ClanRumahState extends State<ClanRumah> {
  ClanProfile? _profil;
  Map<String, dynamic>? _harian;
  ClanDonationReport? _laporan;
  List<ClanMember> _anggota = const [];
  Map<String, ClanContribution> _kontribusi = const {};
  bool _memuat = true, _klaimJalan = false, _digulir = false;
  bool _tabDonasi = false;
  String _cari = '', _saring = '';
  int _urut = 0;

  late ClanMe _me = widget.me;

  Clan get _clan => _profil?.clan ?? _me.clan!;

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
      coba(() async {
        // Jabatan/izin bisa berubah selagi halaman ini terbuka.
        final me = await cloud.myClanMe();
        if (me.clan?.id == id) _me = me;
      }),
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

  static const _biruKyrstal = Color(0xFF5AB8FF);
  Widget _kyrstal([double ukuran = 16]) =>
      Icon(Icons.diamond_rounded, size: ukuran, color: _biruKyrstal);

  /// Hero tanpa kartu: warna clan mengalir dari badge sampai tepi atas layar.
  Widget _hero() {
    final c = _clan;
    final p = _profil;
    final level = p?.level ?? c.level;
    final tampil = c.unlockAll ? c.levelBadge : level;
    final indeks = indeksStyleClanDariLevel(tampil);
    final warna = warnaHexClan(c.warnaHex, warnaTierClan(indeks));
    final tingkat = indeks < 19
        ? 'Badge ${namaTierClan[indeks]} · '
              '${namaTierClan[indeks + 1]} di Lv ${levelAwalStyleClan(indeks + 1)}'
        : 'Badge ${namaTierClan[indeks]}';
    return AliranWarnaClan(
      warna: warna,
      asal: const Alignment(-.65, .25),
      pudar: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + kToolbarHeight + 4,
          16,
          16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(c.name, style: _tebal(28)),
            Row(
              spacing: 14,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: PlatClan(
                      tag: c.tag,
                      emblem: c.emblem,
                      warna: warna,
                      warnaHex: c.warnaHex,
                      level: tampil,
                      tinggi: 66,
                      hidup: true,
                    ),
                  ),
                ),
                Material(
                  color: Colors.white.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(50),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _bukaTab('badge', 'Badge'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Row(
                        spacing: 8,
                        children: [
                          Text('Level $level', style: _tebal(13)),
                          const Icon(
                            Icons.help_outline_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    tingkat,
                    style: const TextStyle(
                      color: K.secondaryText,
                      fontSize: 12,
                    ),
                  ),
                ),
                if (p != null)
                  Text(
                    level >= 1000
                        ? 'Level maksimum'
                        : '${ringkasAngkaClan(p.xp)} / '
                              '${ringkasAngkaClan(p.nextLevelXp)} XP',
                    style: _tebal(12),
                  ),
              ],
            ),
            LinearProgressIndicator(
              value: p?.progress ?? 0,
              minHeight: 8,
              borderRadius: BorderRadius.circular(50),
              color: warna,
              backgroundColor: Colors.white.withValues(alpha: .12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ringkasan() {
    Widget kolom(String nilai, String label, {bool kyrstal = false}) =>
        Expanded(
          child: Column(
            spacing: 2,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  spacing: 4,
                  children: [
                    if (kyrstal) _kyrstal(),
                    Text(nilai, style: _tebal(17)),
                  ],
                ),
              ),
              Text(label, style: _redup),
            ],
          ),
        );
    final c = _clan;
    final rank = _profil?.weeklyRank;
    return _kartu(
      Row(
        spacing: 8,
        children: [
          kolom(
            '${ribuan(_profil?.memberCount ?? c.memberCount)}/${ribuan(c.maxMembers)}',
            'Anggota',
          ),
          kolom(rank == null ? '—' : '#$rank', 'Peringkat'),
          kolom(ribuan(_profil?.walletBalance ?? 0), 'Treasury', kyrstal: true),
        ],
      ),
    );
  }

  /// Progres grade donasi sendiri; ketuk untuk berdonasi.
  Widget _barisGrade() {
    final total = _kontribusi[_me.userId]?.totalDonated ?? 0;
    final grade = gradeClanDariDonasi(total);
    final lantai = 50 * grade * grade;
    final target = 50 * (grade + 1) * (grade + 1);
    final penuh = grade >= 30;
    return InkWell(
      onTap: _donasi,
      borderRadius: BorderRadius.circular(50),
      child: Row(
        spacing: 12,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text('Grade ${romawiGradeClan(grade)}', style: _tebal(12)),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: penuh
                  ? 1
                  : ((total - lantai) / (target - lantai)).clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(50),
              color: K.accent,
              backgroundColor: Colors.white.withValues(alpha: .1),
            ),
          ),
          Text(
            penuh ? 'Maksimum' : '${ribuan(target - total)} lagi →',
            style: _redup,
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
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    const Text('Donasi kamu hari ini', style: _redup),
                    Row(
                      spacing: 6,
                      children: [
                        _kyrstal(20),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              text: ribuan(hari),
                              style: _tebal(24),
                              children: [
                                if (batas > 0)
                                  TextSpan(
                                    text: ' / ${ribuan(batas)}',
                                    style: _tebal(14, K.muted),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _donasi,
                icon: const Icon(Icons.diamond_rounded, size: 18),
                label: const Text('Donasi'),
              ),
            ],
          ),
          if (target > 0) ...[
            LinearProgressIndicator(
              value: (hari / target).clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(50),
              color: K.accent,
              backgroundColor: Colors.white.withValues(alpha: .1),
            ),
            Text(
              hari >= target
                  ? 'Target ${ribuan(target)} tercapai'
                  : 'Target ${ribuan(target)} · kurang ${ribuan(target - hari)} lagi',
              style: _tebal(12, hari >= target ? K.success : K.gold),
            ),
          ],
          _barisGrade(),
          if (_harian != null)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .05),
                borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              ),
              child: Row(
                spacing: 10,
                children: [
                  const Icon(
                    Icons.card_giftcard_rounded,
                    size: 22,
                    color: Colors.white,
                  ),
                  Expanded(
                    child: Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text('Klaim harian', style: _tebal(13)),
                        ),
                        _kyrstal(14),
                        Text(
                          ribuan(intOf(h['reward_kyrstal'])),
                          style: _tebal(14),
                        ),
                      ],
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
            ),
        ],
      ),
    );
  }

  /// Pengumuman tersemat (dengan nama penyemat) dan deskripsi clan.
  Widget _pengumuman() {
    final c = _clan;
    final sematan = c.bulletinPinned ? c.bulletinText : '';
    final isi = c.bulletinPinned
        ? c.description
        : (c.bulletinText.isNotEmpty ? c.bulletinText : c.description);
    if (sematan.isEmpty && isi.isEmpty) return const SizedBox.shrink();
    final penyemat = [
      for (final m in _anggota)
        if (m.userId == c.bulletinUpdatedBy) m.name,
    ].firstOrNull;
    return _kartu(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          if (sematan.isNotEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                const Icon(Icons.push_pin_rounded, size: 20, color: K.gold),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(sematan, style: const TextStyle(color: K.text)),
                      if (penyemat != null)
                        Text('Disematkan oleh $penyemat', style: _redup),
                    ],
                  ),
                ),
              ],
            ),
          if (isi.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text('Pengumuman', style: _tebal(13, K.gold)),
                Text(isi, style: const TextStyle(color: K.text)),
              ],
            ),
        ],
      ),
    );
  }

  void _keluarHalaman() {
    // Tutup halaman menu yang terbuka beserta halaman clan ini.
    final rute = ModalRoute.of(context);
    final nav = Navigator.of(context);
    if (rute != null) {
      nav.popUntil((r) => r == rute);
      nav.pop();
    }
    widget.onChanged();
  }

  void _bukaGacha() => openPage(
    context,
    ClanGachaScreen(
      clanId: _clan.id,
      canManage: _me.role == 'leader' || _me.role == 'vice',
    ),
  );

  Future<void> _bukaTab(String kode, String label) async {
    await openPage(
      context,
      ClanTabScreen(
        clanId: _clan.id,
        me: _me,
        tab: kode,
        judul: label,
        onChanged: widget.onChanged,
        onLeftOrDisbanded: _keluarHalaman,
      ),
    );
    if (mounted) await _muat();
  }

  List<(String, String)> get _tabs =>
      tabKelolaClan(permissions: _me.permissions, role: _me.role);

  /// Empat menu terpenting yang boleh dibuka, tampil sebagai ikon.
  List<(String, String, IkonMenu)> get _utama {
    final boleh = {for (final (kode, label) in _tabs) kode: label};
    return [
      for (final (kode, ikon) in const [
        ('persetujuan', IkonMenu.persetujuan),
        ('undang', IkonMenu.undang),
        ('role', IkonMenu.role),
        ('gacha', IkonMenu.gacha),
        ('badge', IkonMenu.badge),
        ('aktivitas', IkonMenu.aktivitas),
      ])
        if (kode == 'gacha')
          (kode, 'Gacha', ikon)
        else if (boleh[kode] != null)
          (kode, boleh[kode]!, ikon),
    ].take(4).toList();
  }

  Widget _menu() => _kartu(
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (kode, label, ikon) in _utama)
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              onTap: () =>
                  kode == 'gacha' ? _bukaGacha() : _bukaTab(kode, label),
              child: Column(
                spacing: 8,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: IkonKyoraClan(ikon),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: _tebal(12)),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  /// Titik tiga pojok kanan atas: menu yang belum ada di baris ikon.
  Widget _menuLain() {
    final diIkon = {for (final (kode, _, _) in _utama) kode};
    return PopupMenuButton<(String, String)>(
      tooltip: 'Menu clan',
      icon: const Icon(Icons.more_vert_rounded),
      position: PopupMenuPosition.under,
      color: K.sheetSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
      ),
      onSelected: (t) => _bukaTab(t.$1, t.$2),
      itemBuilder: (_) => [
        for (final t in _tabs)
          if (!diIkon.contains(t.$1))
            PopupMenuItem(
              value: t,
              child: Row(
                spacing: 12,
                children: [
                  Icon(ikonTabClan[t.$1], size: 20, color: Colors.white),
                  Text(t.$2, style: _tebal(14)),
                ],
              ),
            ),
      ],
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
            roleSaya: _me.role,
            permissions: _me.permissions,
            isOwner: _me.isOwner,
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
    Widget sisi(Widget anak) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: anak,
    );
    return ScaffoldClan(
      backgroundColor: Colors.transparent,
      dibelakangBar: true,
      appBar: AppBar(
        backgroundColor: _digulir ? K.latarTengah : Colors.transparent,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .18),
              borderRadius: BorderRadius.circular(50),
            ),
            child: _menuLain(),
          ),
        ],
      ),
      body: _memuat
          ? const SafeArea(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: ClanSkeletonList(rows: 5),
              ),
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                final digulir = n.metrics.pixels > 24;
                if (n.depth == 0 && digulir != _digulir) {
                  setState(() => _digulir = digulir);
                }
                return false;
              },
              child: RefreshIndicator(
                onRefresh: _muat,
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 120),
                  children: [
                    _hero(),
                    sisi(_ringkasan()),
                    sisi(_kartuDonasi()),
                    sisi(_menu()),
                    sisi(_pengumuman()),
                    sisi(
                      SegmentedTabClan(
                        items: const [
                          ('anggota', 'Anggota'),
                          ('donasi', 'Donasi'),
                        ],
                        selected: _tabDonasi ? 'donasi' : 'anggota',
                        onSelect: (k) =>
                            setState(() => _tabDonasi = k == 'donasi'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    sisi(
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Cari member',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        onChanged: (v) =>
                            setState(() => _cari = v.trim().toLowerCase()),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final w in _tabDonasi ? _isiDonasi() : _isiAnggota())
                      sisi(w),
                  ],
                ),
              ),
            ),
    );
  }
}
