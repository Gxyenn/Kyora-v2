import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/clan.dart';
import '../../core/config.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import 'clan_kelola.dart';
import '../kyora_icons.dart';

/// ACC permintaan gabung, persetujuan kick, dan undang teman.
class ClanManageScreen extends StatefulWidget {
  const ClanManageScreen({super.key, required this.clanId, required this.view});
  final String clanId;
  final ClanView view;
  @override
  State<ClanManageScreen> createState() => _ClanManageScreenState();
}

class _ClanManageScreenState extends State<ClanManageScreen> {
  List<ClanEntry> _requests = [], _kicks = [], _candidates = [];
  final Set<String> _invited = {};
  String? _failure;
  int _tab = 0;
  bool _loading = true, _busy = false;

  bool get _reviews => widget.view.permissions.contains('review_requests');
  bool get _invites => widget.view.permissions.contains('invite_member');
  bool get _leader => widget.view.role == 'leader';

  String _error(Object e) =>
      e is AppFailure ? e.message : 'Belum bisa memproses. Coba lagi.';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    try {
      final requests = _reviews
          ? await cloud.clanJoinRequests(widget.clanId)
          : <ClanEntry>[];
      final kicks = _leader
          ? await cloud.clanKickRequests(widget.clanId)
          : <ClanEntry>[];
      final candidates = _invites
          ? await cloud.clanCandidates()
          : <ClanEntry>[];
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _kicks = kicks;
        _candidates = candidates;
        _failure = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _failure = _error(e);
        _loading = false;
      });
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_error(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tile(ClanEntry e, Widget trailing) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: ClipOval(
      child: Poster(e.avatarUrl, width: 42, height: 42, label: e.name),
    ),
    title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: e.note.isEmpty ? null : Text(e.note),
    trailing: trailing,
  );

  Widget _decision(void Function(bool) decide) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Tolak',
        icon: const Icon(KyoraIcons.close, color: K.rose),
        onPressed: _busy ? null : () => decide(false),
      ),
      IconButton(
        tooltip: 'Terima',
        icon: const Icon(KyoraIcons.checkCircle, color: K.success),
        onPressed: _busy ? null : () => decide(true),
      ),
    ],
  );

  Widget _kartu(String judul, IconData ikon, List<Widget> isi) => KartuClan(
    padding: 12,
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IkonClan(ikon),
              const SizedBox(width: 10),
              Text(judul, style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 8),
          ...isi,
        ],
      ),
    ),
  );

  /// Tab mengikuti izin seperti KelolaClanTab Kotlin: Profil (Badge &
  /// Aktivitas) dan Lainnya (Info Role/keluar) untuk semua anggota;
  /// Anggota/Upgrade hanya bila ada izin terkait.
  List<(int, String)> get _tabs {
    final p = widget.view.permissions;
    return [
      (0, 'Profil'),
      if (_reviews ||
          _invites ||
          _leader ||
          p.contains('change_role') ||
          p.contains('kick_member'))
        (1, 'Anggota'),
      if (p.contains('manage_wallet') || p.contains('edit_settings'))
        (2, 'Upgrade'),
      (3, 'Lainnya'),
    ];
  }

  /// Inner tab §7: track KacaTipis, terpilih KacaKuat, pil 50%, label saja.
  Widget _tabBar() => Container(
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: K.kacaTipis,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      children: [
        for (final (i, label) in _tabs)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _tab = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _tab == i ? K.kacaKuat : Colors.transparent,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _tab == i ? K.text : K.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cloud = context.read<AppState>().cloud;
    final id = widget.clanId;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Kelola clan')),
      body: LatarClan(
        child: _loading
            ? const LoadingPage()
            : _failure != null
            ? StatusPanel(title: _failure!, onRetry: _load)
            : Column(
                children: [
                  _tabBar(),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          16,
                          8,
                          16,
                          K.ruangBawahAman,
                        ),
                        children: [
                          ClanKelola(clanId: id, view: widget.view, tab: _tab),
                          if (_tab == 1 && _reviews)
                            _kartu('Permintaan gabung', KyoraIcons.groups, [
                              if (_requests.isEmpty)
                                const Text(
                                  'Belum ada permintaan gabung.',
                                  style: TextStyle(
                                    color: K.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              for (final r in _requests)
                                _tile(
                                  r,
                                  _decision(
                                    (yes) => _act(
                                      () => cloud.decideClanRequest(
                                        id,
                                        r.id,
                                        yes,
                                      ),
                                    ),
                                  ),
                                ),
                            ]),
                          if (_tab == 1 && _leader)
                            _kartu('Permintaan kick', KyoraIcons.logout, [
                              if (_kicks.isEmpty)
                                const Text(
                                  'Tidak ada permintaan kick.',
                                  style: TextStyle(
                                    color: K.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              for (final k in _kicks)
                                _tile(
                                  k,
                                  _decision(
                                    (yes) => _act(
                                      () => cloud.reviewClanKick(id, k.id, yes),
                                    ),
                                  ),
                                ),
                            ]),
                          if (_tab == 1 && _invites)
                            _kartu('Undang teman', KyoraIcons.groups, [
                              if (_candidates.isEmpty)
                                const Text(
                                  'Tidak ada teman yang bisa diundang.',
                                  style: TextStyle(
                                    color: K.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              for (final c in _candidates)
                                _tile(
                                  c,
                                  TextButton(
                                    onPressed: _busy || _invited.contains(c.id)
                                        ? null
                                        : () => _act(() async {
                                            await cloud.inviteToClan(id, c.id);
                                            _invited.add(c.id);
                                          }),
                                    child: Text(
                                      _invited.contains(c.id)
                                          ? 'Terkirim'
                                          : 'Undang',
                                    ),
                                  ),
                                ),
                            ]),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
