import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/clan.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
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
  String _cursor = '';
  String? _failure;
  bool _loading = true;
  int _request = 0;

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
      );
      if (!mounted || request != _request) return;
      setState(() {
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

  Widget _tile(Clan c) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: ClipOval(
      child: Poster(c.logoUrl, width: 46, height: 46, label: c.name),
    ),
    title: Text(
      '[${c.tag}] ${c.name}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Text('Lv.${c.level}, ${c.memberCount}/${c.maxMembers} anggota'),
    onTap: () => _open(c),
  );

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    return Scaffold(
      backgroundColor: K.background,
      appBar: AppBar(title: const Text('Clan')),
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
                hintText: 'Cari nama atau tag clan',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const AnimeListSkeleton(count: 4)
            else if (_failure != null)
              StatusPanel(title: _failure!, onRetry: _load)
            else ...[
              if (mine != null) ...[
                const Text('Clan kamu', style: TextStyle(color: K.muted)),
                _tile(mine),
                const Divider(),
              ],
              for (final c in _clans)
                if (c.id != mine?.id) _tile(c),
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

  Widget _action(ClanView v) {
    final cloud = context.read<AppState>().cloud;
    final (String label, VoidCallback? tap) = v.isMember
        ? ('Keluar dari clan', _leave)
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
                  Center(
                    child: ClipOval(
                      child: Poster(
                        v.clan.logoUrl,
                        width: 88,
                        height: 88,
                        label: v.clan.name,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '[${v.clan.tag}] ${v.clan.name}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    'Lv.${v.clan.level}, ${v.clan.memberCount}/${v.clan.maxMembers} anggota, syarat Lv.${v.clan.minLevel}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: K.muted),
                  ),
                  if (v.clan.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        v.clan.description,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  const SizedBox(height: 14),
                  _action(v),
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
                      title: Text(
                        m.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_roles[m.role] ?? m.role}, Lv.${m.level}',
                      ),
                      onTap: () => openPage(
                        context,
                        PublicProfileScreen(userId: m.userId),
                      ),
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
