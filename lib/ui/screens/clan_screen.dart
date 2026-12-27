import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../../data/clan.dart';
import '../../core/config.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import 'clan_beranda.dart';
import 'clan_cari.dart';
import 'clan_home.dart';
import 'clan_manage_screen.dart';
import 'clan_peringkat_screen.dart';
import 'clan_subscreens.dart';

String _error(Object e) =>
    e is AppFailure ? e.message : 'Belum bisa memuat clan. Coba lagi.';

const _roles = {
  'leader': 'Leader',
  'admiral': 'Admiral',
  'vice': 'Vice',
  'officer': 'Officer',
  'member': 'Member',
};

const _ranks = {
  'leader': 50,
  'vice': 40,
  'admiral': 30,
  'officer': 20,
  'member': 10,
};

/// Role yang boleh ditawarkan; server tetap penentu akhirnya.
List<String> assignableRoles(String mine, String target) => [
  for (final role in _ranks.keys)
    if (role != target && (mine == 'leader' || _ranks[role]! < _ranks[mine]!))
      role,
];

/// Leader bisa mencoba mengelola siapa pun (server menolak bila bukan Pemilik).
bool canManage(ClanView v, String target) =>
    (v.permissions.contains('change_role') ||
        v.permissions.contains('kick_member')) &&
    (v.role == 'leader' || (_ranks[v.role] ?? 0) > (_ranks[target] ?? 0));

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

/// Clan saya (bila ada) dan daftar clan.
class ClanScreen extends StatefulWidget {
  const ClanScreen({super.key});
  @override
  State<ClanScreen> createState() => _ClanScreenState();
}

class _ClanScreenState extends State<ClanScreen> {
  final _search = TextEditingController();
  Clan? _mine;
  List<Clan> _clans = [];
  List<ClanEntry> _invites = [];
  String _cursor = '';
  String? _failure;
  bool _loading = true;
  int _request = 0;
  String _filter = 'level';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final cloud = context.read<AppState>().cloud;
    final request = ++_request;
    if (!more) {
      setState(() {
        _loading = true;
        _failure = null;
      });
    }
    try {
      final mine = more ? _mine : await cloud.myClan();
      final page = await cloud.clans(
        search: _search.text.trim(),
        cursor: more ? _cursor : '',
        filter: _filter,
      );
      // Undangan gagal dimuat tidak boleh menutup daftar clan.
      final invites = mine != null
          ? <ClanEntry>[]
          : await cloud.myClanInvites().catchError((Object _) => <ClanEntry>[]);
      if (!mounted || request != _request) return;
      setState(() {
        _invites = invites;
        _mine = mine;
        _clans = [if (more) ..._clans, ...page.items];
        _cursor = page.nextCursor;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _failure = _error(e);
        _loading = false;
      });
    }
  }

  Future<void> _open(Clan clan) async {
    await openPage(context, ClanDetailScreen(clanId: clan.id));
    if (mounted) await _load();
  }

  Future<void> _create() async {
    final clan = await showModalBottomSheet<Clan>(
      context: context,
      isScrollControlled: true,
      backgroundColor: K.background,
      builder: (_) => const _CreateSheet(),
    );
    if (clan != null && mounted) await _open(clan);
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    return Scaffold(
      backgroundColor: K.background,
      appBar: AppBar(title: const Text('Cari Clan')),
      floatingActionButton: !_loading && _failure == null && mine == null
          ? FloatingActionButton.extended(
              onPressed: _create,
              label: const Text('Buat clan'),
              icon: const Icon(KyoraIcons.plus),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: const InputDecoration(
                hintText: 'Nama clan atau ID',
                prefixIcon: Icon(KyoraIcons.search),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final f in filterClan)
                  ChoiceChip(
                    label: Text(f.$2),
                    selected: _filter == f.$1,
                    onSelected: (_) {
                      _filter = f.$1;
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const AnimeListSkeleton(count: 4)
            else if (_failure != null)
              StatusPanel(title: _failure!, onRetry: _load)
            else ...[
              for (final invite in _invites)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.mail_rounded),
                  title: Text('Undangan dari ${invite.name}'),
                  subtitle: const Text('Ketuk untuk melihat'),
                  onTap: () async {
                    await openPage(
                      context,
                      ClanDetailScreen(clanId: invite.note),
                    );
                    if (mounted) await _load();
                  },
                ),
              if (mine != null) ...[
                const Text('Clan kamu', style: TextStyle(color: K.muted)),
                const SizedBox(height: 6),
                BarisClan(mine, onTap: () => _open(mine)),
              ],
              // Podium hanya untuk daftar tanpa pencarian.
              if (_search.text.trim().isEmpty && _clans.isNotEmpty) ...[
                PodiumClan(_clans.take(3).toList(), onTap: _open),
                const SizedBox(height: 16),
              ],
              for (
                var i = _search.text.trim().isEmpty ? 3 : 0;
                i < _clans.length;
                i++
              )
                BarisClan(
                  _clans[i],
                  nomor: i + 1,
                  onTap: () => _open(_clans[i]),
                ),
              if (_clans.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Clan tidak ditemukan.',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (_cursor.isNotEmpty)
                TextButton(
                  onPressed: () => _load(more: true),
                  child: const Text('Muat lagi'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class ClanDetailScreen extends StatefulWidget {
  const ClanDetailScreen({super.key, required this.clanId});
  final String clanId;
  @override
  State<ClanDetailScreen> createState() => _ClanDetailScreenState();
}

class _ClanDetailScreenState extends State<ClanDetailScreen> {
  ClanView? _view;
  String _mineClanId = '';
  bool _isOwnerClan = false;
  List<ClanMember> _members = [];
  Map<String, ClanContribution> _kontribusi = const {};
  String? _failure;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    try {
      final view = await cloud.clanDetail(widget.clanId);
      // Semua halaman anggota (Kotlin memuat sampai kursor habis), lalu
      // diurutkan jabatan → kontribusi di tampilan.
      final semua = <ClanMember>[];
      var cursor = '';
      do {
        final page = await cloud.clanMembers(widget.clanId, cursor: cursor);
        semua.addAll(page.items);
        cursor = page.nextCursor;
      } while (cursor.isNotEmpty);
      // Clan saya + status pemilik (`/clan/me`, sama seperti Kelola) untuk
      // state "sudah di clan lain" dan tombol Hapus Clan pemilik.
      var mineClanId = '';
      var isOwnerClan = false;
      try {
        final me = objectOf((await cloud.call('GET', '/clan/me'))['data']);
        mineClanId = textOf(objectOf(me['clan'])['id']);
        isOwnerClan =
            mineClanId == widget.clanId &&
            objectOf(me['membership'])['is_owner'] == true;
      } catch (_) {
        // Gagal: state gabung jatuh ke data detail saja.
      }
      var kontribusi = <String, ClanContribution>{};
      try {
        kontribusi = await cloud.clanKontribusiAnggota(widget.clanId);
      } catch (_) {
        // Kontribusi gagal dimuat: urutan jatuh ke jabatan + tanggal gabung.
      }
      if (!mounted) return;
      final terlihat = <String>{};
      setState(() {
        _mineClanId = mineClanId;
        _isOwnerClan = isOwnerClan;
        _view = view;
        _members = [
          for (final m in semua)
            if (terlihat.add(m.userId)) m,
        ];
        _kontribusi = kontribusi;
        _failure = null;
      });
    } catch (e) {
      if (mounted) setState(() => _failure = _error(e));
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) _say(_error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final cloud = context.read<AppState>().cloud;
    final yes = await showKyoraDialog<bool>(
      context,
      judul: 'Keluar dari clan?',
      labelKonfirmasi: 'Keluar',
      bahaya: true,
    );
    if (yes == true && mounted) {
      await _act(() => cloud.leaveClan(widget.clanId));
    }
  }

  /// Pemilik menghapus clan dari detail (Kotlin `disbandClan`); alur yang
  /// sama dengan Kelola > Lainnya (`POST /clan/:id/disband`).
  Future<void> _disband() async {
    final yes = await showKyoraDialog<bool>(
      context,
      judul: 'Hapus clan ini secara permanen?',
      isi: 'Tindakan ini tidak bisa dibatalkan.',
      labelKonfirmasi: 'Hapus Clan',
      bahaya: true,
    );
    if (yes != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().cloud.call(
        'POST',
        '/clan/${widget.clanId}/disband',
      );
      if (mounted) Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) _say(_error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manage(ClanView v, ClanMember m) async {
    final cloud = context.read<AppState>().cloud;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: K.background,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(m.name)),
            if (v.permissions.contains('change_role'))
              for (final role in assignableRoles(v.role, m.role))
                ListTile(
                  leading: const Icon(Icons.badge_rounded),
                  title: Text('Jadikan ${_roles[role]}'),
                  onTap: () => Navigator.pop(sheet, role),
                ),
            if (v.permissions.contains('kick_member'))
              ListTile(
                leading: const Icon(Icons.person_remove_rounded),
                title: const Text('Keluarkan dari clan'),
                onTap: () => Navigator.pop(sheet, 'kick'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final yes = await showKyoraDialog<bool>(
      context,
      judul: choice == 'kick'
          ? 'Keluarkan ${m.name}?'
          : 'Jadikan ${m.name} ${_roles[choice]}?',
      labelKonfirmasi: 'Ya',
      bahaya: choice == 'kick',
    );
    if (yes != true || !mounted) return;
    await _act(() async {
      if (choice != 'kick') {
        await cloud.setClanRole(widget.clanId, m.userId, choice);
      } else if (await cloud.kickClanMember(widget.clanId, m.userId) &&
          mounted) {
        _say('Menunggu persetujuan Leader.');
      }
    });
  }

  Future<void> _aktivitas() => tampilAktivitasClan(context, widget.clanId);

  List<(IconData, String, VoidCallback)> _menu(ClanView v) => [
    (
      KyoraIcons.forum,
      'Chat',
      () => openPage(
        context,
        ClanChatScreen(
          clanId: widget.clanId,
          clanName: v.clan.name,
          canModerate: v.permissions.contains('moderate_chat'),
        ),
      ),
    ),
    (
      KyoraIcons.liveTv,
      'Hall',
      () => openPage(
        context,
        ClanHallScreen(
          clanId: widget.clanId,
          clanName: v.clan.name,
          canHost: const [
            'leader',
            'vice',
            'admiral',
            'officer',
          ].contains(v.role),
        ),
      ),
    ),
    (
      Icons.style_rounded,
      'Gacha',
      () => openPage(
        context,
        ClanGachaScreen(
          clanId: widget.clanId,
          canManage: v.role == 'leader' || v.role == 'vice',
        ),
      ),
    ),
    (
      Icons.account_balance_wallet_rounded,
      'Kas',
      () => openPage(
        context,
        ClanWalletScreen(
          clanId: widget.clanId,
          canSpend: bolehBelanjaKasClan(v.permissions),
        ),
      ),
    ),
    (KyoraIcons.history, 'Aktivitas', _aktivitas),
    (KyoraIcons.info, 'Info Role', () => tampilInfoRoleClan(context, v.role)),
    (
      KyoraIcons.star,
      'Peringkat',
      () => openPage(context, const ClanPeringkatScreen()),
    ),
    (
      KyoraIcons.gift,
      'Harian',
      () => _act(() async {
        final res = await context.read<AppState>().cloud.clanClaimDailyReward(
          widget.clanId,
        );
        if (!mounted) return;
        final kyr = intOf(res['reward_kyrstal']);
        final xp = intOf(res['reward_xp']);
        message(
          context,
          AppFailure(
            kyr > 0
                ? 'Hadiah harian +$kyr Kyrstal${xp > 0 ? ' · +$xp XP' : ''} diklaim!'
                : 'Hadiah harian diklaim.',
          ),
        );
      }),
    ),
  ];

  Widget _action(ClanView v) {
    final cloud = context.read<AppState>().cloud;
    final aksi = aksiGabungClan(
      isMember: v.isMember,
      isOwner: _isOwnerClan,
      diClanLain: _mineClanId.isNotEmpty && _mineClanId != widget.clanId,
      penuh: clanPenuh(v.clan),
      pendingInviteId: v.pendingInviteId,
      pendingRequestId: v.pendingRequestId,
      membershipType: v.clan.membershipType,
    );
    final (String label, VoidCallback? tap) = switch (aksi) {
      AksiGabungClan.hapus => ('Hapus Clan', _disband),
      AksiGabungClan.keluar => ('Keluar dari clan', _leave),
      AksiGabungClan.clanLain => ('Kamu sudah tergabung di clan lain', null),
      AksiGabungClan.terimaUndangan => (
        'Terima undangan',
        () => _act(() => cloud.respondClanInvite(v.pendingInviteId, true)),
      ),
      AksiGabungClan.penuh => ('Clan penuh', null),
      AksiGabungClan.batalkanPermintaan => (
        'Batalkan permintaan',
        () => _act(() => cloud.cancelClanRequest(v.pendingRequestId)),
      ),
      AksiGabungClan.hanyaUndangan => ('Hanya lewat undangan', null),
      AksiGabungClan.mintaGabung => (
        'Minta gabung',
        () => _act(() => cloud.requestClan(widget.clanId)),
      ),
      AksiGabungClan.gabung => (
        'Gabung',
        () => _act(() => cloud.joinClan(widget.clanId)),
      ),
    };
    return FilledButton(
      style: aksi == AksiGabungClan.hapus
          ? FilledButton.styleFrom(
              backgroundColor: K.destructive,
              foregroundColor: Colors.white,
            )
          : null,
      onPressed: _busy ? null : tap,
      child: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    return Scaffold(
      backgroundColor: K.background,
      appBar: AppBar(title: Text(v?.clan.name ?? 'Clan')),
      body: v == null
          ? _failure == null
                ? const LoadingPage()
                : StatusPanel(title: _failure!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  ClanHome(
                    key: ValueKey((v.clan.id, v.clan.level, v.isMember)),
                    clanId: widget.clanId,
                    member: v.isMember,
                    menu: v.isMember ? _menu(v) : const [],
                    onChanged: _load,
                  ),
                  if (v.clan.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(v.clan.description),
                    ),
                  _action(v),
                  if (!v.isMember && _mineClanId.isEmpty && clanPenuh(v.clan))
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Clan ini sudah penuh.',
                        style: TextStyle(color: K.muted, fontSize: 12),
                      ),
                    ),
                  if (!v.isMember && v.pendingInviteId.isNotEmpty)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _act(
                              () => context
                                  .read<AppState>()
                                  .cloud
                                  .respondClanInvite(v.pendingInviteId, false),
                            ),
                      child: const Text('Tolak undangan'),
                    ),
                  if (v.isMember)
                    FilledButton.icon(
                      style: tombolLembut,
                      icon: const Icon(Icons.manage_accounts_rounded),
                      label: const Text('Kelola clan'),
                      onPressed: () async {
                        await openPage(
                          context,
                          ClanManageScreen(clanId: widget.clanId, view: v),
                        );
                        if (mounted) await _load();
                      },
                    ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Anggota Clan',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        '${_members.length}/${v.clan.maxMembers}'
                        '${_members.any((m) => m.online) ? ' · ${_members.where((m) => m.online).length} online' : ''}',
                        style: const TextStyle(color: K.muted, fontSize: 11),
                      ),
                      IconButton(
                        tooltip: 'Info Role',
                        icon: const Icon(KyoraIcons.info, size: 18),
                        onPressed: () => tampilInfoRoleClan(context, v.role),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_members.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Belum ada anggota.',
                        style: TextStyle(color: K.muted, fontSize: 12),
                      ),
                    )
                  else
                    for (final m in urutAnggotaClan(_members, _kontribusi))
                      BarisAnggotaClan(
                        member: m,
                        clan: v.clan,
                        weeklyXp: _kontribusi[m.userId]?.weeklyXp ?? 0,
                        totalXp: _kontribusi[m.userId]?.totalXp ?? 0,
                        onTap: () => tampilSheetAnggotaClan(
                          context,
                          clanId: widget.clanId,
                          member: m,
                          kontribusi: _kontribusi[m.userId],
                          roleSaya: v.role,
                        ),
                        trailing:
                            canManage(v, m.role) &&
                                m.userId != context.read<AppState>().user?.id
                            ? IconButton(
                                tooltip: 'Kelola ${m.name}',
                                icon: const Icon(KyoraIcons.moreVert),
                                onPressed: _busy ? null : () => _manage(v, m),
                              )
                            : null,
                      ),
                ],
              ),
            ),
    );
  }
}

class _CreateSheet extends StatefulWidget {
  const _CreateSheet();
  @override
  State<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends State<_CreateSheet> {
  final _name = TextEditingController();
  final _tag = TextEditingController();
  final _description = TextEditingController();
  final _minLevel = TextEditingController(text: '1');
  String _type = 'public';
  String? _failure;
  (int, int)? _rule;
  bool _busy = false;

  int get _minLevelNilai => int.tryParse(_minLevel.text) ?? 1;
  String? get _validasi => validasiBuatClan(
    name: _name.text,
    tag: _tag.text,
    description: _description.text,
    minLevel: _minLevelNilai,
  );

  @override
  void initState() {
    super.initState();
    _loadRule();
    for (final c in [_name, _tag, _description, _minLevel]) {
      c.addListener(_segar);
    }
  }

  void _segar() {
    if (mounted) setState(() {});
  }

  Future<void> _loadRule() async {
    try {
      final rule = await context.read<AppState>().cloud.clanCreateRule();
      if (mounted) setState(() => _rule = rule);
    } catch (e) {
      if (mounted) setState(() => _failure = _error(e));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _tag, _description, _minLevel]) {
      c.removeListener(_segar);
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final galat = _validasi;
    if (galat != null) {
      setState(() => _failure = galat);
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final clan = await context.read<AppState>().cloud.createClan(
        name: _name.text.trim(),
        tag: _tag.text.trim(),
        description: _description.text.trim(),
        membershipType: _type,
        minLevel: _minLevelNilai.clamp(1, 99999),
      );
      if (mounted) Navigator.pop(context, clan);
    } catch (e) {
      if (mounted) {
        setState(() {
          _failure = _error(e);
          _busy = false;
        });
      }
    }
  }

  InputDecoration _kolom(String label) => InputDecoration(
    labelText: label,
    counterText: '',
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
  );

  @override
  Widget build(BuildContext context) {
    final rule = _rule;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        20,
        16,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const Text(
            'Buat Clan Baru',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          TextField(
            controller: _name,
            maxLength: 24,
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
            },
            decoration: _kolom('Tag (2–5 huruf/angka)'),
          ),
          TextField(
            controller: _description,
            maxLength: 300,
            maxLines: 3,
            decoration: _kolom('Deskripsi'),
          ),
          if (rule != null)
            Text(
              'Syarat membuat clan: Level ${rule.$2} dan ${ribuan(rule.$1)} Kyrstal (dipotong saat clan dibuat). Setelah keluar atau di-kick, ada jeda 24 jam sebelum bisa bergabung lagi.',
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
            children: [
              for (final (kode, label) in const [
                ('public', 'Terbuka'),
                ('approval', 'Persetujuan'),
                ('invite_only', 'Undangan'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _type == kode,
                  onSelected: (_) => setState(() => _type = kode),
                ),
            ],
          ),
          if (_failure != null)
            Text(_failure!, style: const TextStyle(color: K.destructive)),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Batal'),
              ),
              TextButton(
                onPressed: _busy || rule == null || _validasi != null
                    ? null
                    : _submit,
                child: Text(_busy ? 'Membuat...' : 'Buat'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
