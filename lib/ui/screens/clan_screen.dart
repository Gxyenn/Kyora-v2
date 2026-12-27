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
    final clan = await showKyoraSheet<Clan>(
      context,
      tinggiMaks: 0.88,
      builder: (_) => const _CreateSheet(),
    );
    if (clan != null && mounted) await _open(clan);
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Cari Clan')),
      floatingActionButton: !_loading && _failure == null && mine == null
          ? FloatingActionButton.extended(
              onPressed: _create,
              backgroundColor: K.accent,
              foregroundColor: K.onAccent,
              label: const Text('Buat clan'),
              icon: const Icon(KyoraIcons.plus),
            )
          : null,
      body: LatarClan(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              K.paddingLayar(MediaQuery.sizeOf(context).width),
              8,
              K.paddingLayar(MediaQuery.sizeOf(context).width),
              96,
            ),
            children: [
              KyoraKolom(
                controller: _search,
                hint: 'Nama clan atau ID',
                ikonAwal: KyoraIcons.search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in filterClan)
                    KyoraChip(
                      label: f.$2,
                      terpilih: _filter == f.$1,
                      onTap: () {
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
                if (_invites.isNotEmpty)
                  KyoraListGroup(
                    label: 'Undangan',
                    baris: [
                      for (final invite in _invites)
                        KyoraListRow(
                          judul: 'Undangan dari ${invite.name}',
                          subjudul: 'Ketuk untuk melihat',
                          ikon: KyoraIcons.notif,
                          warnaIkon: K.accentText,
                          onTap: () async {
                            await openPage(
                              context,
                              ClanDetailScreen(clanId: invite.note),
                            );
                            if (mounted) await _load();
                          },
                        ),
                    ],
                  ),
                if (mine != null) ...[
                  Text('Clan kamu', style: KyoraTeks.judulSeksi),
                  const SizedBox(height: 8),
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
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(KyoraIcons.groups, color: K.accentText, size: 32),
                        const SizedBox(height: 8),
                        Text(
                          'Clan tidak ditemukan.',
                          textAlign: TextAlign.center,
                          style: KyoraTeks.caption,
                        ),
                      ],
                    ),
                  ),
                if (_cursor.isNotEmpty)
                  KyoraTombol(
                    label: 'Muat lagi',
                    jenis: KyoraJenisTombol.sekunder,
                    lebarPenuh: true,
                    onTap: () => _load(more: true),
                  ),
              ],
            ],
          ),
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
      var kontribusi = <String, ClanContribution>{};
      try {
        kontribusi = await cloud.clanKontribusiAnggota(widget.clanId);
      } catch (_) {
        // Kontribusi gagal dimuat: urutan jatuh ke jabatan + tanggal gabung.
      }
      if (!mounted) return;
      final terlihat = <String>{};
      setState(() {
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

  Future<void> _manage(ClanView v, ClanMember m) async {
    final cloud = context.read<AppState>().cloud;
    final choice = await showKyoraSheet<String>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KyoraSheetHeader(judul: m.name, subjudul: _roles[m.role]),
          if (v.permissions.contains('change_role'))
            KyoraListGroup(
              baris: [
                for (final role in assignableRoles(v.role, m.role))
                  KyoraListRow(
                    judul: 'Jadikan ${_roles[role]}',
                    ikon: KyoraIcons.verified,
                    warnaIkon: K.accentText,
                    onTap: () => Navigator.pop(sheet, role),
                  ),
              ],
            ),
          if (v.permissions.contains('kick_member'))
            KyoraListGroup(
              jarakBawah: 0,
              baris: [
                KyoraListRow(
                  judul: 'Keluarkan dari clan',
                  ikon: KyoraIcons.logout,
                  jenis: KyoraJenisBaris.merusak,
                  onTap: () => Navigator.pop(sheet, 'kick'),
                ),
              ],
            ),
        ],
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
      KyoraIcons.gift,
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
      KyoraIcons.shop,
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
        message(
          context,
          AppFailure(
            kyr > 0
                ? 'Hadiah harian +$kyr Kyrstal diklaim!'
                : 'Hadiah harian diklaim.',
          ),
        );
      }),
    ),
  ];

  Widget _action(ClanView v) {
    final cloud = context.read<AppState>().cloud;
    final (String label, VoidCallback? tap) = v.isMember
        ? ('Keluar dari clan', _leave)
        : v.pendingInviteId.isNotEmpty
        ? (
            'Terima undangan',
            () => _act(() => cloud.respondClanInvite(v.pendingInviteId, true)),
          )
        : v.pendingRequestId.isNotEmpty
        ? (
            'Batalkan permintaan',
            () => _act(() => cloud.cancelClanRequest(v.pendingRequestId)),
          )
        : switch (v.clan.membershipType) {
            'invite_only' => ('Hanya lewat undangan', null),
            'approval' => (
              'Minta gabung',
              () => _act(() => cloud.requestClan(widget.clanId)),
            ),
            _ => ('Gabung', () => _act(() => cloud.joinClan(widget.clanId))),
          };
    // Keluar = destruktif; gabung/terima = utama; batalkan = sekunder.
    final jenis = label.startsWith('Keluar')
        ? KyoraJenisTombol.bahaya
        : label.startsWith('Batalkan')
        ? KyoraJenisTombol.sekunder
        : KyoraJenisTombol.utama;
    return KyoraTombol(
      label: label,
      jenis: jenis,
      lebarPenuh: true,
      memuat: _busy,
      onTap: _busy ? null : tap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(v?.clan.name ?? 'Clan')),
      body: LatarClan(
        child: v == null
            ? _failure == null
                  ? const LoadingPage()
                  : StatusPanel(title: _failure!, onRetry: _load)
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    K.paddingLayar(MediaQuery.sizeOf(context).width),
                    16,
                    K.paddingLayar(MediaQuery.sizeOf(context).width),
                    K.ruangBawahAman,
                  ),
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
                        child: Text(
                          v.clan.description,
                          style: KyoraTeks.bodyKecil,
                        ),
                      ),
                    _action(v),
                    if (!v.isMember && v.pendingInviteId.isNotEmpty)
                      KyoraTombol(
                        label: 'Tolak undangan',
                        jenis: KyoraJenisTombol.teks,
                        lebarPenuh: true,
                        onTap: _busy
                            ? null
                            : () => _act(
                                () => context
                                    .read<AppState>()
                                    .cloud
                                    .respondClanInvite(
                                      v.pendingInviteId,
                                      false,
                                    ),
                              ),
                      ),
                    if (v.isMember) ...[
                      const SizedBox(height: 8),
                      KyoraTombol(
                        label: 'Kelola clan',
                        ikon: KyoraIcons.settings,
                        jenis: KyoraJenisTombol.sekunder,
                        lebarPenuh: true,
                        onTap: () async {
                          await openPage(
                            context,
                            ClanManageScreen(clanId: widget.clanId, view: v),
                          );
                          if (mounted) await _load();
                        },
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Anggota Clan',
                            style: KyoraTeks.judulSeksi,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            '${_members.length}/${v.clan.maxMembers}'
                            '${_members.any((m) => m.online) ? ' · ${_members.where((m) => m.online).length} online' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: K.textMuted,
                              fontSize: 11,
                              fontFeatures: KyoraTeks.fiturAngkaTabular,
                            ),
                          ),
                        ),
                        KyoraTombolIkon(
                          ikon: KyoraIcons.info,
                          label: 'Info Role',
                          ukuran: 40,
                          onTap: () => tampilInfoRoleClan(context, v.role),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_members.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            Icon(
                              KyoraIcons.groups,
                              color: K.accentText,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Belum ada anggota.',
                              style: KyoraTeks.caption,
                            ),
                          ],
                        ),
                      )
                    else
                      for (final m in urutAnggotaClan(_members, _kontribusi))
                        BarisAnggotaClan(
                          member: m,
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
                              ? KyoraTombolIkon(
                                  ikon: KyoraIcons.moreVert,
                                  label: 'Kelola ${m.name}',
                                  ukuran: 40,
                                  onTap: _busy ? null : () => _manage(v, m),
                                )
                              : null,
                        ),
                  ],
                ),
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

  @override
  Widget build(BuildContext context) {
    final rule = _rule;
    return SingleChildScrollView(
      // showKyoraSheet sudah memberi padding horizontal; cukup bawah
      // untuk keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          KyoraSheetHeader(judul: 'Buat Clan Baru'),
          KyoraKolom(
            controller: _name,
            label: 'Nama Clan (3–24)',
            onChanged: (v) {
              if (v.length > 24) {
                _name.value = TextEditingValue(
                  text: v.substring(0, 24),
                  selection: const TextSelection.collapsed(offset: 24),
                );
              }
            },
          ),
          KyoraKolom(
            controller: _tag,
            label: 'Tag (2–5 huruf/angka)',
            onChanged: (v) {
              final bersih = saringTagClan(v);
              if (bersih != v) {
                _tag.value = TextEditingValue(
                  text: bersih,
                  selection: TextSelection.collapsed(offset: bersih.length),
                );
              }
            },
          ),
          TextField(
            controller: _description,
            maxLength: 300,
            maxLines: 3,
            style: KyoraTeks.body,
            decoration: InputDecoration(
              labelText: 'Deskripsi',
              counterText: '',
              filled: true,
              fillColor: K.surface2,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(K.radiusInput),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(K.radiusInput),
                borderSide: BorderSide(color: K.accent, width: 1.5),
              ),
            ),
          ),
          if (rule != null)
            Text(
              'Syarat membuat clan: Level ${rule.$2} dan ${ribuan(rule.$1)} Kyrstal (dipotong saat clan dibuat). Setelah keluar atau di-kick, ada jeda 24 jam sebelum bisa bergabung lagi.',
              style: KyoraTeks.caption,
            ),
          KyoraKolom(
            controller: _minLevel,
            label: 'Syarat Level minimal (wajib, 1 = bebas)',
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
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (kode, label) in const [
                ('public', 'Terbuka'),
                ('approval', 'Persetujuan'),
                ('invite_only', 'Undangan'),
              ])
                KyoraChip(
                  label: label,
                  terpilih: _type == kode,
                  onTap: () => setState(() => _type = kode),
                ),
            ],
          ),
          if (_failure != null)
            Row(
              children: [
                Icon(KyoraIcons.info, size: 16, color: K.dangerText),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _failure!,
                    style: TextStyle(color: K.dangerText, fontSize: 12),
                  ),
                ),
              ],
            ),
          Row(
            children: [
              KyoraTombol(
                label: 'Batal',
                jenis: KyoraJenisTombol.sekunder,
                onTap: _busy ? null : () => Navigator.pop(context),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KyoraTombol(
                  label: _busy ? 'Membuat...' : 'Buat',
                  lebarPenuh: true,
                  memuat: _busy,
                  onTap: _busy || rule == null || _validasi != null
                      ? null
                      : _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
