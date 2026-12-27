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

  // Baris orang surface1 di dalam kartu grup: min56, padding 16/12.
  Widget _tile(ClanEntry e, Widget trailing) => Container(
    constraints: const BoxConstraints(minHeight: 56),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        ClipOval(
          child: Poster(e.avatarUrl, width: 40, height: 40, label: e.name),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                e.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KyoraTeks.judulBaris,
              ),
              if (e.note.isNotEmpty)
                Text(
                  e.note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KyoraTeks.caption,
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        trailing,
      ],
    ),
  );

  Widget _decision(void Function(bool) decide) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      KyoraTombolIkon(
        ikon: KyoraIcons.close,
        label: 'Tolak',
        ukuran: 40,
        warnaIkon: K.dangerText,
        onTap: _busy ? null : () => decide(false),
      ),
      KyoraTombolIkon(
        ikon: KyoraIcons.checkCircle,
        label: 'Terima',
        ukuran: 40,
        warnaIkon: K.successText,
        onTap: _busy ? null : () => decide(true),
      ),
    ],
  );

  // Grup §8: label grup + kartu surface1 radius18 berisi baris min56.
  Widget _kartu(String judul, IconData ikon, List<Widget> isi) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Icon(ikon, size: 16, color: K.accentText),
              const SizedBox(width: 6),
              Text(judul, style: KyoraTeks.labelGrup),
            ],
          ),
        ),
        Material(
          color: K.surface1,
          borderRadius: BorderRadius.circular(K.radiusBaris),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: isi,
          ),
        ),
      ],
    ),
  );

  Widget _kosong(String teks) => Container(
    constraints: const BoxConstraints(minHeight: 56),
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Text(teks, style: KyoraTeks.caption),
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

  /// Inner tab KyoraTabDalam; indeks tab aktif dipetakan ke posisi label
  /// karena tab yang tampil mengikuti izin.
  Widget _tabBar() {
    final tabs = _tabs;
    final posisi = tabs.indexWhere((e) => e.$1 == _tab);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        K.paddingLayar(MediaQuery.sizeOf(context).width),
        4,
        K.paddingLayar(MediaQuery.sizeOf(context).width),
        8,
      ),
      child: KyoraTabDalam(
        label: [for (final e in tabs) e.$2],
        terpilih: posisi < 0 ? 0 : posisi,
        onPilih: (i) => setState(() => _tab = tabs[i].$1),
      ),
    );
  }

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
                        padding: EdgeInsets.fromLTRB(
                          K.paddingLayar(MediaQuery.sizeOf(context).width),
                          8,
                          K.paddingLayar(MediaQuery.sizeOf(context).width),
                          K.ruangBawahAman,
                        ),
                        children: [
                          ClanKelola(clanId: id, view: widget.view, tab: _tab),
                          if (_tab == 1 && _reviews)
                            _kartu('Permintaan gabung', KyoraIcons.groups, [
                              if (_requests.isEmpty)
                                _kosong('Belum ada permintaan gabung.'),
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
                                _kosong('Tidak ada permintaan kick.'),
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
                                _kosong('Tidak ada teman yang bisa diundang.'),
                              for (final c in _candidates)
                                _tile(
                                  c,
                                  KyoraTombol(
                                    label: _invited.contains(c.id)
                                        ? 'Terkirim'
                                        : 'Undang',
                                    jenis: KyoraJenisTombol.sekunder,
                                    onTap: _busy || _invited.contains(c.id)
                                        ? null
                                        : () => _act(() async {
                                            await cloud.inviteToClan(id, c.id);
                                            _invited.add(c.id);
                                          }),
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
