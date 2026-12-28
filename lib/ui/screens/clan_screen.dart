import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/clan_gaya.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import 'clan_beranda.dart';
import 'clan_cari.dart';
import 'clan_manage_screen.dart';
import 'clan_subscreens.dart';
import 'public_profile_screen.dart';

String _error(Object e) =>
    e is AppFailure ? e.message : 'Gagal memuat status clan.';

/// State tombol utama detail clan (urutan sama dengan `ClanDetailView`
/// Kotlin): anggota/pemilik, sudah di clan lain, undangan, clan penuh,
/// lalu kebijakan gabung.
enum AksiGabungClan {
  keluar,
  hapus,
  terimaUndangan,
  batalkanPermintaan,
  clanLain,
  penuh,
  hanyaUndangan,
  mintaGabung,
  gabung,
}

AksiGabungClan aksiGabungClan({
  required bool isMember,
  required bool isOwner,
  required bool diClanLain,
  required bool penuh,
  required String pendingInviteId,
  required String pendingRequestId,
  required String membershipType,
}) {
  if (isMember) return isOwner ? AksiGabungClan.hapus : AksiGabungClan.keluar;
  if (diClanLain) return AksiGabungClan.clanLain;
  if (pendingInviteId.isNotEmpty) return AksiGabungClan.terimaUndangan;
  if (penuh) return AksiGabungClan.penuh;
  return switch (membershipType) {
    'invite_only' => AksiGabungClan.hanyaUndangan,
    'approval' =>
      pendingRequestId.isNotEmpty
          ? AksiGabungClan.batalkanPermintaan
          : AksiGabungClan.mintaGabung,
    _ => AksiGabungClan.gabung,
  };
}

/// Clan penuh hanya bila batas anggota diketahui server (> 0).
bool clanPenuh(Clan clan) =>
    clan.maxMembers > 0 && clan.memberCount >= clan.maxMembers;

enum _TabAtas { beranda, clanku, gacha }

/// Hub Clan (`ClanHubScreen` Kotlin): judul Clan/Kelola Clan/Gacha Clan,
/// tombol + Buat Clan bila belum punya clan, tab Daftar Clan/Clan Saya/
/// Gacha bila sudah anggota. Kembali: Kelola → tutup, tab lain → Daftar.
class ClanScreen extends StatefulWidget {
  const ClanScreen({super.key});
  @override
  State<ClanScreen> createState() => _ClanScreenState();
}

class _ClanScreenState extends State<ClanScreen> {
  _TabAtas _tab = _TabAtas.beranda;
  bool _showKelola = false;
  ClanMe? _me;
  bool _meLoading = true;
  String? _meError;
  ClanConfigData _config = const ClanConfigData();
  int _refresh = 0;

  @override
  void initState() {
    super.initState();
    _muatConfig();
    _muatMe();
  }

  Future<void> _muatConfig() async {
    try {
      final c = await context.read<AppState>().cloud.clanConfig();
      if (mounted) setState(() => _config = c);
    } catch (_) {}
  }

  Future<void> _muatMe() async {
    if (_me == null) setState(() => _meLoading = true);
    try {
      final me = await context.read<AppState>().cloud.myClanMe();
      if (!mounted) return;
      setState(() {
        _me = me;
        _meError = null;
        _meLoading = false;
        if (me.clan == null) {
          _tab = _TabAtas.beranda;
          _showKelola = false;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_me == null) _meError = _error(e);
        _meLoading = false;
      });
    }
  }

  void _segarkan() {
    setState(() => _refresh++);
    _muatMe();
  }

  Future<void> _buatClan() async {
    final hasil =
        await showDialogHalus<
          ({String name, String tag, String desc, String type, int minLevel})
        >(
          context: context,
          builder: (_) => _CreateClanDialog(config: _config),
        );
    if (hasil == null || !mounted) return;
    final pesan = ScaffoldMessenger.of(context);
    try {
      final clan = await context.read<AppState>().cloud.createClan(
        name: hasil.name,
        tag: hasil.tag,
        description: hasil.desc,
        membershipType: hasil.type,
        minLevel: hasil.minLevel,
      );
      pesan.showSnackBar(
        SnackBar(content: Text('Clan ${clan.name} berhasil dibuat!')),
      );
      _segarkan();
    } catch (e) {
      pesan.showSnackBar(
        SnackBar(
          content: Text(e is AppFailure ? e.message : 'Gagal membuat clan'),
        ),
      );
    }
  }

  void _kembali() {
    if (_showKelola) {
      setState(() => _showKelola = false);
    } else if (_me?.clan != null && _tab != _TabAtas.beranda) {
      setState(() => _tab = _TabAtas.beranda);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = _me;
    final punyaClan = me?.clan != null;
    final judul = _showKelola && punyaClan
        ? 'Kelola Clan'
        : punyaClan && _tab == _TabAtas.gacha
        ? 'Gacha Clan'
        : 'Clan';
    return PopScope(
      canPop: !_showKelola && !(punyaClan && _tab != _TabAtas.beranda),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _kembali();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(judul),
          leading: IconButton(
            tooltip: 'Kembali',
            icon: const Icon(KyoraIcons.arrowBack),
            onPressed: _kembali,
          ),
          actions: [
            if (me?.clan == null && !_meLoading)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: TombolKecilClan('+ Buat Clan', onTap: _buatClan),
                ),
              ),
          ],
        ),
        body: _showKelola && punyaClan
            ? ClanManageScreen(
                key: ValueKey('kelola-$_refresh'),
                clanId: me!.clan!.id,
                me: me,
                tertanam: true,
                onChanged: _segarkan,
                onLeftOrDisbanded: () {
                  setState(() {
                    _showKelola = false;
                    _tab = _TabAtas.beranda;
                  });
                  _segarkan();
                },
                onOpenGacha: () => setState(() {
                  _showKelola = false;
                  _tab = _TabAtas.gacha;
                }),
              )
            : Column(
                children: [
                  if (punyaClan)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: SegmentedTabClan(
                        items: const [
                          ('beranda', 'Daftar Clan'),
                          ('clanku', 'Clan Saya'),
                          ('gacha', 'Gacha'),
                        ],
                        selected: _tab.name,
                        onSelect: (kode) => setState(
                          () => _tab = _TabAtas.values.firstWhere(
                            (t) => t.name == kode,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: punyaClan
                        ? AnimatedSwitcher(
                            duration: const Duration(milliseconds: 320),
                            switchInCurve: Curves.easeOut,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: anim.drive(
                                  Tween(
                                    begin: const Offset(0, 1 / 24),
                                    end: Offset.zero,
                                  ),
                                ),
                                child: child,
                              ),
                            ),
                            child: switch (_tab) {
                              _TabAtas.beranda => _DaftarClan(
                                key: ValueKey('daftar-$_refresh'),
                                me: me,
                                meLoading: false,
                                meError: null,
                                config: _config,
                                onRetryMe: _segarkan,
                                onOpenCreate: _buatClan,
                                onOpenClanKu: () =>
                                    setState(() => _tab = _TabAtas.clanku),
                                onChanged: _segarkan,
                              ),
                              _TabAtas.clanku => ClanSayaBeranda(
                                key: ValueKey('saya-$_refresh'),
                                me: me!,
                                onOpenDetail: () => openPage(
                                  context,
                                  ClanDetailScreen(clanId: me.clan!.id),
                                ).then((_) => _segarkan()),
                                onOpenKelola: () =>
                                    setState(() => _showKelola = true),
                                onChanged: _segarkan,
                              ),
                              _TabAtas.gacha => ClanGachaScreen(
                                key: ValueKey('gacha-$_refresh'),
                                clanId: me!.clan!.id,
                                canManage:
                                    me.role == 'leader' || me.role == 'vice',
                                tertanam: true,
                              ),
                            },
                          )
                        : _DaftarClan(
                            key: ValueKey('daftar-$_refresh'),
                            me: me,
                            meLoading: _meLoading,
                            meError: _meError,
                            config: _config,
                            onRetryMe: _segarkan,
                            onOpenCreate: _buatClan,
                            onOpenClanKu: () {},
                            onChanged: _segarkan,
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Tab Daftar Clan (`ClanBerandaTab` Kotlin).
class _DaftarClan extends StatefulWidget {
  const _DaftarClan({
    super.key,
    required this.me,
    required this.meLoading,
    required this.meError,
    required this.config,
    required this.onRetryMe,
    required this.onOpenCreate,
    required this.onOpenClanKu,
    required this.onChanged,
  });
  final ClanMe? me;
  final bool meLoading;
  final String? meError;
  final ClanConfigData config;
  final VoidCallback onRetryMe, onOpenCreate, onOpenClanKu, onChanged;
  @override
  State<_DaftarClan> createState() => _DaftarClanState();
}

class _DaftarClanState extends State<_DaftarClan> {
  final _query = TextEditingController();
  String _filter = 'level';
  bool _loading = true;
  String? _error;
  List<Clan> _clans = const [];
  List<ClanEntry> _invites = const [];
  ClanConfigData _config = const ClanConfigData();
  int _permintaan = 0;
  Timer? _tunda;

  bool get _punyaClan => widget.me?.clan != null;

  @override
  void initState() {
    super.initState();
    _config = widget.config;
    _muatConfig();
    _muat();
  }

  @override
  void dispose() {
    _tunda?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _muatConfig() async {
    try {
      final c = await context.read<AppState>().cloud.clanConfig();
      if (mounted) setState(() => _config = c);
    } catch (_) {}
  }

  Future<void> _muat() async {
    final n = ++_permintaan;
    setState(() {
      _loading = true;
      _error = null;
    });
    final cloud = context.read<AppState>().cloud;
    final fInv = cloud.myClanInvites().catchError((Object _) => <ClanEntry>[]);
    try {
      final page = await cloud.clans(
        search: _query.text.trim(),
        filter: _filter,
      );
      final invites = await fInv;
      if (!mounted || n != _permintaan) return;
      setState(() {
        _invites = invites;
        _clans = urutDaftarClan(page.items, _filter);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || n != _permintaan) return;
      setState(() {
        _error = e is AppFailure ? e.message : 'Gagal memuat daftar clan.';
        _loading = false;
      });
    }
  }

  void _cari(String _) {
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 350), _muat);
  }

  Future<void> _jawabUndangan(ClanEntry inv, bool terima) async {
    final pesan = ScaffoldMessenger.of(context);
    try {
      await context.read<AppState>().cloud.respondClanInvite(inv.id, terima);
      if (terima) {
        pesan.showSnackBar(
          SnackBar(content: Text('Berhasil bergabung ke ${inv.name}')),
        );
        widget.onChanged();
      }
      await _muat();
    } catch (e) {
      pesan.showSnackBar(
        SnackBar(content: Text(e is AppFailure ? e.message : 'Gagal')),
      );
    }
  }

  Widget _onboarding() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: .07),
          Colors.white.withValues(alpha: .03),
        ],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Bikin clan sendiri',
                style: TextStyle(
                  color: K.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: K.accent.withValues(alpha: .26),
                borderRadius: BorderRadius.circular(50),
              ),
              child: const Text(
                'TAG',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                ),
              ),
            ),
          ],
        ),
        Text(
          'Pilih nama & tag (maks 5 huruf). Tag tampil di samping nama semua anggota clan. Makin aktif anggota, makin tinggi level clan dan makin keren efek tagnya.',
          style: TextStyle(
            color: K.text.withValues(alpha: .78),
            fontSize: 12,
            height: 1.4,
          ),
        ),
        Text(
          'Syarat buat clan: Level ${_config.createMinLevel} dan ${ribuan(_config.createCostKyrstal)} Kyrstal. Keluar/dikeluarkan dari clan punya jeda 24 jam.',
          style: const TextStyle(color: K.muted, fontSize: 11),
        ),
        TombolPilLebarClan(
          '+ Buat clan · ${ribuan(_config.createCostKyrstal)} Kyrstal',
          ikon: Icons.shield_rounded,
          onTap: widget.onOpenCreate,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        if (_punyaClan)
          BannerClanProfil(clan: me!.clan!, onTap: widget.onOpenClanKu)
        else if (widget.meLoading)
          const ClanSkeletonList(rows: 1)
        else if (widget.meError != null)
          ClanStateCard(
            ikon: Icons.shield_rounded,
            judul: 'Gagal Memuat Clan Saya',
            subjudul: widget.meError!,
            aksiLabel: 'Coba Lagi',
            onAksi: widget.onRetryMe,
          )
        else
          _onboarding(),
        if (!_punyaClan && _invites.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'UNDANGAN MASUK (${_invites.length})',
            style: const TextStyle(
              color: K.muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: .8,
            ),
          ),
          for (final inv in _invites) ...[
            const SizedBox(height: 12),
            KartuKelola(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${inv.name} [${inv.clanTag}]',
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Diundang oleh ${inv.inviterName} · ${waktuRelatifClan(inv.createdAt)}',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Material(
                    color: K.success.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(50),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: () => _jawabUndangan(inv, true),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          'Terima',
                          style: TextStyle(
                            color: K.success,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Material(
                    color: K.destructive.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(50),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: () => _jawabUndangan(inv, false),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Text(
                          'Tolak',
                          style: TextStyle(
                            color: K.destructive,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _query,
          onChanged: _cari,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: 'Nama clan atau tag',
            hintStyle: const TextStyle(color: K.muted, fontSize: 13),
            filled: true,
            fillColor: Colors.white.withValues(alpha: .05),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          spacing: 8,
          children: [
            for (final f in filterClan)
              ChipPilihClan(
                f.$2,
                aktif: _filter == f.$1,
                onTap: () {
                  setState(() => _filter = f.$1);
                  _muat();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loading)
          const ClanSkeletonList(rows: 4)
        else if (_error != null)
          ClanStateCard(
            ikon: Icons.shield_rounded,
            judul: 'Gagal Memuat Daftar Clan',
            subjudul: _error!,
            aksiLabel: 'Coba Lagi',
            onAksi: _muat,
          )
        else if (_clans.isEmpty)
          const ClanStateCard(
            ikon: Icons.shield_rounded,
            judul: 'Clan Tidak Ditemukan',
            subjudul: 'Belum ada clan yang cocok dengan pencarianmu.',
          )
        else
          for (var i = 0; i < _clans.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            BarisClan(
              _clans[i],
              nomor: i + 1,
              milikku: me?.clan?.id == _clans[i].id,
              onTap: () =>
                  openPage(
                    context,
                    ClanDetailScreen(clanId: _clans[i].id),
                  ).then((_) {
                    widget.onChanged();
                    _muat();
                  }),
            ),
          ],
      ],
    );
  }
}

/// Detail clan (`ClanDetailView` Kotlin): hero, tombol status/gabung,
/// daftar anggota, Hapus/Keluar di bawah untuk anggota.
class ClanDetailScreen extends StatefulWidget {
  const ClanDetailScreen({super.key, required this.clanId});
  final String clanId;
  @override
  State<ClanDetailScreen> createState() => _ClanDetailScreenState();
}

class _ClanDetailScreenState extends State<ClanDetailScreen> {
  ClanProfile? _profil;
  ClanView? _detail;
  ClanMe? _me;
  List<ClanMember> _members = const [];
  Map<String, ClanContribution> _kontribusi = const {};
  Map<String, int> _donasi = const {};
  bool _loading = true;
  String? _error;

  bool get _isMyClan => _me?.clan?.id == widget.clanId;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    final cloud = context.read<AppState>().cloud;
    if (_profil?.clan.id != widget.clanId) {
      setState(() => _loading = true);
    }
    ClanMe? me;
    try {
      me = await cloud.myClanMe();
    } catch (_) {}
    final isMy = me?.clan?.id == widget.clanId;
    ClanProfile? profil;
    String? error;
    ClanView? detail;
    var members = <ClanMember>[];
    var kontribusi = <String, ClanContribution>{};
    var donasi = <String, int>{};
    await Future.wait([
      () async {
        try {
          profil = await cloud.clanProfile(widget.clanId);
        } catch (e) {
          error = e is AppFailure ? e.message : 'Gagal memuat profil clan.';
        }
      }(),
      () async {
        try {
          detail = await cloud.clanDetail(widget.clanId);
        } catch (_) {}
      }(),
      () async {
        try {
          final semua = <ClanMember>[];
          var kursor = '';
          do {
            final hal = await cloud.clanMembers(widget.clanId, cursor: kursor);
            semua.addAll(hal.items);
            kursor = hal.nextCursor;
          } while (kursor.isNotEmpty);
          final terlihat = <String>{};
          members = [
            for (final m in semua)
              if (terlihat.add(m.userId)) m,
          ];
        } catch (_) {}
      }(),
      () async {
        try {
          kontribusi = await cloud.clanKontribusiAnggota(widget.clanId);
        } catch (_) {}
      }(),
      if (isMy)
        () async {
          try {
            final r = await cloud.clanDonations(widget.clanId);
            donasi = {for (final i in r.items) i.userId: i.totalDonated};
          } catch (_) {}
        }(),
    ]);
    // Profil gagal/kosong tapi detail ada: hero tetap tampil dari detail.
    final detailAda = detail;
    if ((profil == null || profil!.clan.id.isEmpty) && detailAda != null) {
      profil = ClanProfile(
        clan: detailAda.clan,
        memberCount: detailAda.clan.memberCount,
        level: detailAda.clan.level,
      );
      error = null;
    }
    if (!mounted) return;
    if (profil != null) {
      seedLencanaAnggotaClan(
        profil!.clan,
        members.map((m) => m.userId),
        level: profil!.level,
      );
    }
    setState(() {
      _me = me;
      _profil = profil ?? _profil;
      _detail = detail;
      _members = members;
      _kontribusi = kontribusi;
      _donasi = donasi;
      _error = profil == null ? error : null;
      _loading = false;
    });
  }

  Future<void> _aksi(String sukses, Future<void> Function() kerja) async {
    final pesan = ScaffoldMessenger.of(context);
    try {
      await kerja();
      pesan.showSnackBar(SnackBar(content: Text(sukses)));
      await _muat();
    } catch (e) {
      pesan.showSnackBar(
        SnackBar(content: Text(e is AppFailure ? e.message : 'Gagal')),
      );
    }
  }

  Future<void> _konfirmasi(
    String judul,
    String sukses,
    Future<void> Function() kerja,
  ) async {
    final ya = await showKyoraDialog<bool>(
      context,
      judul: judul,
      labelKonfirmasi: 'Ya',
      bahaya: true,
    );
    if (ya == true && mounted) await _aksi(sukses, kerja);
  }

  Widget _tombolStatus() {
    final cloud = context.read<AppState>().cloud;
    final p = _profil!;
    final me = _me;
    final penuh = p.clan.memberCount >= p.clan.maxMembers;
    if (_isMyClan) {
      return TombolPilLebarClan(
        me?.isOwner == true
            ? 'Kamu Pemilik clan ini'
            : me?.role == 'leader'
            ? 'Kamu Leader clan ini'
            : 'Kamu anggota clan ini',
        ikon: Icons.shield_rounded,
        aktif: false,
        onTap: () {},
      );
    }
    if (me == null) return const SizedBox.shrink();
    if (me.clan != null) {
      return TombolPilLebarClan(
        'Kamu sudah tergabung di clan lain',
        ikon: KyoraIcons.lock,
        aktif: false,
        onTap: () {},
      );
    }
    final d = _detail;
    if (d == null) return const SizedBox.shrink();
    final Widget tombol;
    if (d.isMember) {
      tombol = TombolPilLebarClan(
        'Kamu anggota clan ini',
        ikon: Icons.shield_rounded,
        aktif: false,
        onTap: () {},
      );
    } else if (d.pendingInviteId.isNotEmpty) {
      tombol = Row(
        spacing: 8,
        children: [
          Expanded(
            child: TombolPilLebarClan(
              'Terima undangan',
              ikon: Icons.login_rounded,
              onTap: () => _aksi(
                'Berhasil bergabung',
                () => cloud.respondClanInvite(d.pendingInviteId, true),
              ),
            ),
          ),
          Expanded(
            child: Material(
              color: K.destructive.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(50),
              child: InkWell(
                borderRadius: BorderRadius.circular(50),
                onTap: () => _aksi(
                  'Undangan ditolak',
                  () => cloud.respondClanInvite(d.pendingInviteId, false),
                ),
                child: const SizedBox(
                  height: 50,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(KyoraIcons.lock, size: 18, color: K.destructive),
                      SizedBox(width: 8),
                      Text(
                        'Tolak',
                        style: TextStyle(
                          color: K.destructive,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    } else if (penuh) {
      tombol = TombolPilLebarClan(
        'Clan penuh',
        ikon: Icons.login_rounded,
        aktif: false,
        onTap: () {},
      );
    } else if (p.clan.joinPolicy == 'open') {
      tombol = TombolPilLebarClan(
        'Gabung Clan',
        ikon: Icons.login_rounded,
        onTap: () =>
            _aksi('Berhasil bergabung', () => cloud.joinClan(widget.clanId)),
      );
    } else if (p.clan.joinPolicy == 'approval' &&
        d.pendingRequestId.isNotEmpty) {
      tombol = TombolPilLebarClan(
        'Batalkan permintaan',
        ikon: KyoraIcons.lock,
        onTap: () => _aksi(
          'Permintaan dibatalkan',
          () => cloud.cancelClanRequest(d.pendingRequestId),
        ),
      );
    } else if (p.clan.joinPolicy == 'approval') {
      tombol = TombolPilLebarClan(
        'Ajukan Bergabung',
        ikon: Icons.login_rounded,
        onTap: () => _aksi(
          'Permintaan terkirim',
          () => cloud.requestClan(widget.clanId),
        ),
      );
    } else {
      tombol = TombolPilLebarClan(
        'Clan undangan — tunggu diundang',
        ikon: KyoraIcons.lock,
        aktif: false,
        onTap: () {},
      );
    }
    return Column(
      spacing: 10,
      children: [
        tombol,
        if (penuh) const BannerInfoClan('Clan ini sudah penuh.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _profil;
    final cloud = context.read<AppState>().cloud;
    final online = _members.where((m) => m.online).length;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Clan')),
      body: _loading && p == null
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: ClanSkeletonList(rows: 5),
            )
          : p == null
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClanStateCard(
                ikon: Icons.shield_rounded,
                judul: 'Profil Clan Gagal Dimuat',
                subjudul: _error ?? 'Terjadi kesalahan.',
                aksiLabel: 'Coba Lagi',
                onAksi: _muat,
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              children: [
                HeroClan(profil: p),
                const SizedBox(height: 10),
                _tombolStatus(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(child: JudulKelola('ANGGOTA CLAN')),
                    Text(
                      '${_members.length}/${p.clan.maxMembers}'
                      '${online > 0 ? ' · $online online' : ''}',
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_members.isEmpty)
                  const KosongKelola('Belum ada anggota.')
                else
                  for (final m in urutAnggotaClan(_members, _kontribusi))
                    BarisAnggotaClan(
                      member: m,
                      weeklyXp: _kontribusi[m.userId]?.weeklyXp ?? 0,
                      totalXp: _kontribusi[m.userId]?.totalXp ?? 0,
                      totalDonated:
                          _donasi[m.userId] ??
                          _kontribusi[m.userId]?.totalDonated ??
                          0,
                      clan: p.clan,
                      levelClan: p.clan.unlockAll
                          ? p.clan.levelBadge
                          : p.level,
                      onTap: () {
                        if (_isMyClan && _me != null) {
                          tampilSheetAnggotaClan(
                            context,
                            clanId: widget.clanId,
                            member: m,
                            kontribusi: ClanContribution(
                              totalXp: _kontribusi[m.userId]?.totalXp ?? 0,
                              weeklyXp: _kontribusi[m.userId]?.weeklyXp ?? 0,
                              dailyXp: _kontribusi[m.userId]?.dailyXp ?? 0,
                              totalDonated:
                                  _donasi[m.userId] ??
                                  _kontribusi[m.userId]?.totalDonated ??
                                  0,
                            ),
                            roleSaya: _me!.role,
                            permissions: _me!.permissions,
                            isOwner: _me!.isOwner,
                            onChanged: _muat,
                          );
                        } else {
                          openPage(
                            context,
                            PublicProfileScreen(userId: m.userId),
                          );
                        }
                      },
                    ),
                if (_isMyClan) ...[
                  const SizedBox(height: 10),
                  Material(
                    color: K.destructive.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(50),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: () {
                        final pemilik = _me?.isOwner == true;
                        _konfirmasi(
                          pemilik
                              ? 'Hapus clan ini secara permanen? Tindakan ini tidak bisa dibatalkan.'
                              : 'Keluar dari clan ini?',
                          pemilik
                              ? 'Clan berhasil dihapus'
                              : 'Berhasil keluar dari clan',
                          () => pemilik
                              ? cloud
                                    .call(
                                      'POST',
                                      '/clan/${widget.clanId}/disband',
                                    )
                                    .then((_) {})
                              : cloud.leaveClan(widget.clanId),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          _me?.isOwner == true ? 'Hapus Clan' : 'Keluar Clan',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: K.destructive,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

/// Dialog buat clan (`CreateClanDialog` Kotlin).
class _CreateClanDialog extends StatefulWidget {
  const _CreateClanDialog({required this.config});
  final ClanConfigData config;
  @override
  State<_CreateClanDialog> createState() => _CreateClanDialogState();
}

class _CreateClanDialogState extends State<_CreateClanDialog> {
  final _name = TextEditingController();
  final _tag = TextEditingController();
  final _desc = TextEditingController();
  final _minLevel = TextEditingController(text: '1');
  String _type = 'public';

  bool get _valid =>
      _name.text.trim().length >= 3 &&
      _name.text.trim().length <= 24 &&
      _tag.text.trim().length >= 2 &&
      _tag.text.trim().length <= 5;

  @override
  void dispose() {
    _name.dispose();
    _tag.dispose();
    _desc.dispose();
    _minLevel.dispose();
    super.dispose();
  }

  InputDecoration _kolom(String label) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: K.muted, fontSize: 13),
    counterText: '',
    filled: true,
    fillColor: Colors.white.withValues(alpha: .05),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    return AlertDialog(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(28)),
      ),
      title: const Text('Buat Clan Baru'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            TextField(
              controller: _name,
              maxLength: 24,
              inputFormatters: [LengthLimitingTextInputFormatter(24)],
              onChanged: (_) => setState(() {}),
              decoration: _kolom('Nama Clan (3–24)'),
            ),
            TextField(
              controller: _tag,
              onChanged: (v) {
                final bersih = saringTagClan(v);
                if (bersih != v) {
                  _tag.value = TextEditingValue(
                    text: bersih,
                    selection: TextSelection.collapsed(offset: bersih.length),
                  );
                }
                setState(() {});
              },
              decoration: _kolom('Tag (2–5 huruf/angka)'),
            ),
            TextField(
              controller: _desc,
              maxLength: 300,
              inputFormatters: [LengthLimitingTextInputFormatter(300)],
              decoration: _kolom('Deskripsi'),
            ),
            Text(
              'Syarat membuat clan: Level ${config.createMinLevel} dan ${ribuan(config.createCostKyrstal)} Kyrstal (dipotong saat clan dibuat). Setelah keluar atau di-kick, ada jeda 24 jam sebelum bisa bergabung lagi.',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
            TextField(
              controller: _minLevel,
              keyboardType: TextInputType.number,
              onChanged: (v) {
                final bersih = v.replaceAll(RegExp(r'\D'), '');
                final potong = bersih.length > 5
                    ? bersih.substring(0, 5)
                    : bersih;
                if (potong != v) {
                  _minLevel.value = TextEditingValue(
                    text: potong,
                    selection: TextSelection.collapsed(offset: potong.length),
                  );
                }
              },
              decoration: _kolom('Syarat Level minimal (wajib, 1 = bebas)'),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (kode, label) in const [
                  ('public', 'Terbuka'),
                  ('approval', 'Persetujuan'),
                  ('invite_only', 'Undangan'),
                ])
                  ChipPilihClan(
                    label,
                    aktif: _type == kode,
                    onTap: () => setState(() => _type = kode),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: !_valid
              ? null
              : () => Navigator.pop(context, (
                  name: _name.text.trim(),
                  tag: _tag.text.trim(),
                  desc: _desc.text.trim(),
                  type: _type,
                  minLevel: (int.tryParse(_minLevel.text) ?? 1).clamp(1, 99999),
                )),
          child: const Text('Buat'),
        ),
      ],
    );
  }
}
