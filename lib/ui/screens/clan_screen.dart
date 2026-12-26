import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../kyora_icons.dart';
import '../../data/clan.dart';
import '../../core/config.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'clan_cari.dart';
import 'clan_home.dart';
import 'clan_manage_screen.dart';
import 'clan_peringkat_screen.dart';
import 'clan_subscreens.dart';
import 'public_profile_screen.dart';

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
              icon: const Icon(Icons.add_rounded),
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
                prefixIcon: Icon(Icons.search_rounded),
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
  List<ClanMember> _members = [];
  String _cursor = '';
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
      final page = await cloud.clanMembers(widget.clanId);
      if (!mounted) return;
      setState(() {
        _view = view;
        _members = page.items;
        _cursor = page.nextCursor;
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

  Future<void> _more() async {
    try {
      final page = await context.read<AppState>().cloud.clanMembers(
        widget.clanId,
        cursor: _cursor,
      );
      if (!mounted) return;
      setState(() {
        _members = [..._members, ...page.items];
        _cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted) _say(_error(e));
    }
  }

  Future<void> _leave() async {
    final cloud = context.read<AppState>().cloud;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Keluar dari clan?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await _act(() => cloud.leaveClan(widget.clanId));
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
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          choice == 'kick'
              ? 'Keluarkan ${m.name}?'
              : 'Jadikan ${m.name} ${_roles[choice]}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Ya'),
          ),
        ],
      ),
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

  Future<void> _aktivitas() async {
    final cloud = context.read<AppState>().cloud;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      builder: (_) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .62,
          child: FutureBuilder<List<ClanActivity>>(
            future: cloud.clanActivity(widget.clanId),
            builder: (ctx, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const LoadingPage();
              }
              if (snap.hasError) {
                return StatusPanel(
                  title: _error(snap.error!),
                  onRetry: () => Navigator.pop(ctx),
                );
              }
              final items = snap.data ?? const [];
              if (items.isEmpty) {
                return const StatusPanel(
                  title: 'Belum ada aktivitas',
                  subtitle: 'Aktivitas clan akan tampil di sini.',
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                children: [
                  Text(
                    'Aktivitas clan',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  for (final a in items)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.bolt_rounded,
                        color: K.accent,
                        size: 18,
                      ),
                      title: Text(
                        a.summary,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      subtitle: Text(
                        '${a.actorName.isEmpty ? 'Sistem' : a.actorName} · ${a.actionType}',
                        style: const TextStyle(color: K.muted, fontSize: 10.5),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<(IconData, String, VoidCallback)> _menu(ClanView v) => [
    (
      Icons.forum_rounded,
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
      Icons.live_tv_rounded,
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
          canSpend: ['leader', 'vice', 'officer'].contains(v.role),
        ),
      ),
    ),
    (Icons.history_rounded, 'Aktivitas', _aktivitas),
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
    return FilledButton(onPressed: _busy ? null : tap, child: Text(label));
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
                  ),
                  if (v.clan.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(v.clan.description),
                    ),
                  _action(v),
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
                  if (v.isMember && v.permissions.isNotEmpty)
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
                  const Text('Anggota', style: TextStyle(color: K.muted)),
                  for (final m in _members)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: FramedAvatar(
                        url: m.avatarUrl,
                        size: 42,
                        frameId: m.avatarFrame,
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: NamaBercentangUser(
                              nama: m.name,
                              centang: warnaCentang(
                                developer: m.isDeveloper,
                                admin: m.userRole == 'admin',
                                premium: m.premium,
                                tag: m.tag,
                                devTagStyle: m.devTagStyle,
                                adminTagStyle: m.adminTagStyle,
                              ),
                              bingkai: bingkaiCentangUntuk(
                                developer: m.isDeveloper,
                                admin: m.userRole == 'admin',
                                tag: m.tag,
                                devTagStyle: m.devTagStyle,
                                adminTagStyle: m.adminTagStyle,
                              ),
                              avatarFrame: m.avatarFrame,
                              warna: K.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          LencanaPeranUser(
                            developer: m.isDeveloper,
                            admin: m.userRole == 'admin',
                            tag: m.tag,
                            devTagStyle: m.devTagStyle,
                            adminTagStyle: m.adminTagStyle,
                            fontSize: 9.5,
                          ),
                        ],
                      ),
                      subtitle: Text(
                        '${_roles[m.role] ?? m.role}, Lv.${m.level}',
                      ),
                      onTap: () => openPage(
                        context,
                        PublicProfileScreen(userId: m.userId),
                      ),
                      trailing:
                          canManage(v, m.role) &&
                              m.userId != context.read<AppState>().user?.id
                          ? IconButton(
                              tooltip: 'Kelola ${m.name}',
                              icon: const Icon(Icons.more_vert_rounded),
                              onPressed: _busy ? null : () => _manage(v, m),
                            )
                          : null,
                    ),
                  if (_cursor.isNotEmpty)
                    TextButton(
                      onPressed: _more,
                      child: const Text('Muat lagi'),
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
  String _type = 'public';
  String? _failure;
  (int, int)? _rule;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadRule();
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
    _name.dispose();
    _tag.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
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
      padding: EdgeInsets.fromLTRB(
        16,
        20,
        16,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nama clan'),
          ),
          TextField(
            controller: _tag,
            decoration: const InputDecoration(labelText: 'Tag'),
          ),
          TextField(
            controller: _description,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Deskripsi'),
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'public', label: Text('Terbuka')),
              ButtonSegment(value: 'approval', label: Text('Persetujuan')),
              ButtonSegment(value: 'invite_only', label: Text('Undangan')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          if (rule != null)
            Text('Biaya ${rule.$1} Kyrstal, minimal level ${rule.$2}.'),
          if (_failure != null)
            Text(_failure!, style: const TextStyle(color: Colors.redAccent)),
          FilledButton(
            onPressed: _busy || rule == null ? null : _submit,
            child: Text(_busy ? 'Membuat...' : 'Buat clan'),
          ),
        ],
      ),
    );
  }
}
