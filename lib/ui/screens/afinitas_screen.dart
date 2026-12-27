import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/afinitas_orbit.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'public_profile_screen.dart';

/// Afinitas — peta hubungan Partner/Best Friend/Sibling/Trusted.
class AfinitasScreen extends StatefulWidget {
  const AfinitasScreen({super.key});
  @override
  State<AfinitasScreen> createState() => _AfinitasScreenState();
}

class _AfinitasScreenState extends State<AfinitasScreen> {
  AffinityState? _state;
  bool _loading = true, _busy = false;
  int _tab = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final state = await context.read<AppState>().cloud.affinityState();
      if (!mounted) return;
      setState(() {
        _state = state;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _tambah([AffinityKind? awal]) async {
    final cloud = context.read<AppState>().cloud;
    final cari = TextEditingController();
    var kind = awal ?? AffinityKind.friend;
    List<ChatPerson> hasil = [];
    final pilihan =
        await showKyoraSheet<({ChatPerson user, AffinityKind kind})>(
          context,
          tinggiMaks: 0.8,
          builder: (sheet) => StatefulBuilder(
            builder: (context, atur) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KyoraSheetHeader(
                  judul: 'Tambah afinitas',
                  ikon: KyoraIcons.favorite,
                  onClose: () => Navigator.pop(sheet),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final k in AffinityKind.semua)
                      ChoiceChip(
                        label: Text(k.label),
                        selected: kind == k,
                        onSelected: (_) => atur(() => kind = k),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: cari,
                  onChanged: (v) async {
                    if (v.trim().length < 2) return;
                    try {
                      final list = await cloud.searchPeople(v.trim());
                      if (sheet.mounted) {
                        atur(() => hasil = list.take(8).toList());
                      }
                    } catch (_) {}
                  },
                  decoration: InputDecoration(
                    hintText: 'Cari nama atau username',
                    prefixIcon: Icon(
                      KyoraIcons.search,
                      size: 18,
                      color: K.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                for (final p in hasil)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: FramedAvatar(
                      url: p.avatar,
                      size: 36,
                      userId: p.id,
                    ),
                    title: Text(p.name),
                    subtitle: p.publicId.isEmpty ? null : Text(p.publicId),
                    trailing: Icon(
                      KyoraIcons.chevronRight,
                      size: 16,
                      color: K.muted,
                    ),
                    onTap: () => Navigator.pop(sheet, (user: p, kind: kind)),
                  ),
              ],
            ),
          ),
        );
    cari.dispose();
    if (pilihan == null || !mounted) return;
    await _run(() => cloud.requestAffinity(pilihan.user.id, pilihan.kind));
  }

  Widget _entry(AffinityEntry e, String mode) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        GestureDetector(
          onTap: e.userId.isEmpty
              ? null
              : () => openPage(context, PublicProfileScreen(userId: e.userId)),
          child: FramedAvatar(
            url: e.avatarUrl,
            size: 42,
            frameId: e.avatarFrame,
            userId: e.userId,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: NamaBercentangUser(
                      nama: e.name,
                      centang: warnaCentang(
                        developer: e.isDeveloper,
                        admin: e.role == 'admin',
                        premium: e.premium,
                        tag: e.tag,
                        devTagStyle: e.devTagStyle,
                        adminTagStyle: e.adminTagStyle,
                      ),
                      bingkai: bingkaiCentangUntuk(
                        developer: e.isDeveloper,
                        admin: e.role == 'admin',
                        tag: e.tag,
                        devTagStyle: e.devTagStyle,
                        adminTagStyle: e.adminTagStyle,
                      ),
                      avatarFrame: e.avatarFrame,
                      warna: K.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  LencanaPeranUser(
                    developer: e.isDeveloper,
                    admin: e.role == 'admin',
                    tag: e.tag,
                    devTagStyle: e.devTagStyle,
                    adminTagStyle: e.adminTagStyle,
                    fontSize: 9.5,
                  ),
                  // Badge clan (bila diketahui): diketuk masuk clan-nya.
                  LencanaClanUser(e.userId, tinggi: 22),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${e.kind.label} · ${e.active ? 'aktif' : (e.fromMe ? 'menunggu jawaban' : 'mengirim permintaan')}',
                style: const TextStyle(color: K.muted, fontSize: 11),
              ),
            ],
          ),
        ),
        if (mode == 'incoming') ...[
          IconButton(
            tooltip: 'Tolak',
            onPressed: _busy
                ? null
                : () => _run(
                    () => context.read<AppState>().cloud.decideAffinity(
                      e.id,
                      e.kind,
                      false,
                    ),
                  ),
            icon: const Icon(KyoraIcons.close, size: 19, color: K.rose),
          ),
          IconButton(
            tooltip: 'Terima',
            onPressed: _busy
                ? null
                : () => _run(
                    () => context.read<AppState>().cloud.decideAffinity(
                      e.id,
                      e.kind,
                      true,
                    ),
                  ),
            icon: Icon(KyoraIcons.checkCircle, size: 21, color: K.success),
          ),
        ] else
          IconButton(
            tooltip: mode == 'outgoing' ? 'Batalkan' : 'Akhiri afinitas',
            onPressed: _busy
                ? null
                : () => _run(
                    () => mode == 'outgoing'
                        ? context.read<AppState>().cloud.cancelAffinity(e.id)
                        : context.read<AppState>().cloud.endAffinity(e.id),
                  ),
            icon: Icon(KyoraIcons.close, size: 19, color: K.muted),
          ),
      ],
    ),
  );

  List<Widget> _peta(AffinityState state) {
    final user = context.read<AppState>().user;
    void tambah(AffinityKind kind) {
      final jumlah = state.active.where((e) => e.kind.wire == kind.wire).length;
      if (!_busy && jumlah < kind.limit) _tambah(kind);
    }

    return [
      AfinitasOrbit(
        avatarUrl: user?.avatar ?? '',
        avatarFrame: user?.avatarFrame ?? '',
        userId: user?.id ?? '',
        aktif: state.active,
        onBuka: (e) {
          if (e.userId.isNotEmpty) {
            openPage(context, PublicProfileScreen(userId: e.userId));
          }
        },
        onTambah: tambah,
      ),
      const SizedBox(height: 16),
      for (final k in AffinityKind.semua)
        KartuJenisAfinitas(
          kind: k,
          jumlah: state.active.where((e) => e.kind.wire == k.wire).length,
          onTap: () => tambah(k),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final list = state == null
        ? const <AffinityEntry>[]
        : _tab == 0
        ? state.active
        : _tab == 1
        ? state.incoming
        : state.outgoing;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Afinitas'),
        actions: [
          IconButton(
            tooltip: 'Tambah afinitas',
            onPressed: _loading || _busy ? null : () => _tambah(),
            icon: Icon(KyoraIcons.plus, color: K.accent),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            KyoraDimensScope.of(context).paddingLayar,
            4,
            KyoraDimensScope.of(context).paddingLayar,
            K.ruangBawahAman + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: K.kacaTipis,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _tab = i),
                        child: Container(
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _tab == i ? K.kacaKuat : null,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            ['Aktif', 'Masuk', 'Keluar'][i],
                            style: TextStyle(
                              color: _tab == i ? K.text : K.muted,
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
            const SizedBox(height: 14),
            if (_tab == 0 && state != null && !_loading) ..._peta(state),
            if (_loading)
              const AnimeListSkeleton(count: 4)
            else if (_error != null)
              StatusPanel(title: _error!, onRetry: _load)
            else if (list.isEmpty && _tab != 0)
              StatusPanel(
                title: _tab == 0
                    ? 'Belum ada afinitas aktif'
                    : _tab == 1
                    ? 'Tidak ada permintaan masuk'
                    : 'Tidak ada permintaan keluar',
                subtitle: 'Tekan tombol + untuk mengundang teman.',
                icon: KyoraIcons.favoriteBorder,
              )
            else
              for (final e in list)
                _entry(
                  e,
                  _tab == 0 ? 'active' : (_tab == 1 ? 'incoming' : 'outgoing'),
                ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(
                      KyoraIcons.favorite,
                      color: K.rose,
                      size: 20,
                    ),
                    title: const Text(
                      'Tampilkan afinitas di profil',
                      style: TextStyle(fontSize: 13.5),
                    ),
                    value: state?.publicEnabled ?? true,
                    onChanged: state == null || _busy
                        ? null
                        : (v) => _run(
                            () => context
                                .read<AppState>()
                                .cloud
                                .setAffinityPreferences(
                                  publicEnabled: v,
                                  requestsEnabled: state.requestsEnabled,
                                ),
                          ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(
                      KyoraIcons.groups,
                      color: K.accent,
                      size: 20,
                    ),
                    title: const Text(
                      'Terima permintaan afinitas',
                      style: TextStyle(fontSize: 13.5),
                    ),
                    value: state?.requestsEnabled ?? true,
                    onChanged: state == null || _busy
                        ? null
                        : (v) => _run(
                            () => context
                                .read<AppState>()
                                .cloud
                                .setAffinityPreferences(
                                  publicEnabled: state.publicEnabled,
                                  requestsEnabled: v,
                                ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
