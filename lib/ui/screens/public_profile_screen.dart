import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import 'clan_screen.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/gift_card.dart';
import '../widgets/profile_backdrop.dart';
import 'episode_open.dart';
import 'global_chat_screen.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import '../widgets/warna_nama.dart';

/// Profil publik pengguna lain — port `UserProfileScreen.kt` + aktivitas publik.
class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({super.key, required this.userId});
  final String userId;
  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  PublicProfile? _profile;
  ProfileActivity? _activity;
  FriendState _friends = const FriendState();
  AffinityProfile? _affinity;
  bool _loading = true, _busy = false;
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
    final cloud = context.read<AppState>().cloud;
    try {
      final profile = await cloud.publicProfile(widget.userId);
      ProfileActivity? activity;
      try {
        activity = await cloud.profileActivity(profile.id);
      } catch (_) {
        activity = null;
      }
      FriendState friends = const FriendState();
      try {
        friends = await cloud.friends();
      } catch (_) {}
      AffinityProfile? affinity;
      try {
        affinity = await cloud.affinityProfile(widget.userId);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _activity = activity;
        _friends = friends;
        _affinity = affinity;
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

  Future<void> _act(Future<void> Function() action) async {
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

  Future<void> _openChat(PublicProfile p) async {
    await openPage(
      context,
      GlobalChatScreen(
        peer: ChatPerson(
          id: p.id,
          name: p.displayName,
          avatar: p.avatarUrl,
          publicId: p.publicId,
        ),
      ),
    );
  }

  bool _bisaModerasi(BuildContext context) {
    final me = context.watch<AppState>().user;
    final p = _profile;
    if (me == null || p == null || me.id == p.id || p.isOwner) return false;
    return me.isAdmin || me.isDeveloper || AppConfig.isOwner(me.email);
  }

  Future<void> _bukaModerasi() async {
    final p = _profile;
    if (p == null) return;
    final cloud = context.read<AppState>().cloud;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Moderasi ${p.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: K.text,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(KyoraIcons.close, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              ListTile(
                leading: const Icon(KyoraIcons.volumeOff, color: K.gold),
                title: const Text('Bisukan 1 jam'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await cloud.muteUser(
                    userId: p.id,
                    duration: 1,
                    unit: 'hour',
                    reason: 'Moderasi profil',
                  );
                  if (mounted) {
                    message(
                      context,
                      const AppFailure('Pengguna dibisukan 1 jam.'),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(KyoraIcons.volumeUp, color: K.success),
                title: const Text('Cabut bisu'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await cloud.unmuteUser(p.id);
                  if (mounted) {
                    message(context, const AppFailure('Bisu dicabut.'));
                  }
                },
              ),
              ListTile(
                leading: const Icon(KyoraIcons.lock, color: K.rose),
                title: const Text(
                  'Blokir akun',
                  style: TextStyle(color: K.rose),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await cloud.banUser(
                    userId: p.id,
                    reason: 'Pelanggaran aturan komunitas',
                  );
                  if (mounted) {
                    message(
                      context,
                      const AppFailure('Akun berhasil diblokir.'),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(KyoraIcons.lockOpen, color: K.success),
                title: const Text('Cabut blokir'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await cloud.unbanUser(p.id);
                  if (mounted) {
                    message(context, const AppFailure('Blokir dicabut.'));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kartuClanPublik(PublicProfile p) {
    final clanId = textOf(p.data['clan_id']);
    final clanName = textOf(p.data['clan_name']);
    final clanTag = textOf(p.data['clan_tag']);
    if (clanId.isEmpty || (clanName.isEmpty && clanTag.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: K.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openPage(context, ClanDetailScreen(clanId: clanId)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(KyoraIcons.groups, size: 18, color: K.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    clanName.isNotEmpty ? clanName : 'Clan [$clanTag]',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: K.text,
                    ),
                  ),
                ),
                if (clanTag.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: K.tagIsi,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      clanTag,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: K.tagTeks,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                const Icon(KyoraIcons.chevronRight, size: 16, color: K.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad - 8, 4, pad, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(KyoraIcons.arrowBack, color: K.accent),
                  ),
                  const Expanded(
                    child: Text(
                      'Profil Pengguna',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (_bisaModerasi(context))
                    IconButton(
                      tooltip: 'Moderasi pengguna',
                      onPressed: _bukaModerasi,
                      icon: Icon(KyoraIcons.moreVert, color: K.accent),
                    ),
                ],
              ),
            ),
            Expanded(child: _body(pad)),
          ],
        ),
      ),
    );
  }

  Widget _body(double pad) {
    if (_loading) return const LoadingPage();
    if (_error != null) return StatusPanel(title: _error!, onRetry: _load);
    final p = _profile;
    if (p == null) {
      return const StatusPanel(title: 'Profil tidak ditemukan');
    }
    final app = context.read<AppState>();
    final self = app.user?.id == p.id;
    final friend = _friends.friends.any((f) => f.id == p.id);
    final incoming = _friends.incoming.where((f) => f.id == p.id).firstOrNull;
    final outgoing = _friends.outgoing.where((f) => f.id == p.id).firstOrNull;
    final activity = _activity;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: K.surface,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 170,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ProfileBackdrop(
                        url: p.backgroundUrl,
                        blur: p.backgroundBlur,
                        type: p.backgroundType,
                        scale: p.backgroundScale,
                        shiftX: p.backgroundShiftX,
                        shiftY: p.backgroundShiftY,
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: FramedAvatar(
                            url: p.avatarUrl,
                            size: 92,
                            frameId: p.avatarFrame,
                            badgeColor: p.isAdmin || p.isDeveloper
                                ? K.gold
                                : null,
                          ),
                        ),
                      ),
                      if (p.online)
                        Positioned(
                          right: 12,
                          top: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .45),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.circle, color: K.success, size: 8),
                                SizedBox(width: 5),
                                Text(
                                  'Online',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      NamaWarna(
                        p.displayName,
                        id: idWarnaNama(p.avatarFrame),
                        cadangan: K.text,
                        ukuran: 21,
                        fontWeight: FontWeight.w800,
                        textAlign: TextAlign.center,
                      ),
                      if (warnaCentang(
                            developer: p.isDeveloper,
                            admin: p.isAdmin,
                            premium: p.isPremium,
                            tag: p.tag,
                            devTagStyle: p.devTagStyle,
                            adminTagStyle: p.adminTagStyle,
                          )
                          case final centang?)
                        CentangUser(
                          warna: centang,
                          ukuran: 18,
                          bingkai: bingkaiCentangUntuk(
                            developer: p.isDeveloper,
                            admin: p.isAdmin,
                            tag: p.tag,
                            devTagStyle: p.devTagStyle,
                            adminTagStyle: p.adminTagStyle,
                          ),
                        ),
                      LencanaPeranUser(
                        developer: p.isDeveloper,
                        admin: p.isAdmin,
                        tag: p.tag,
                        devTagStyle: p.devTagStyle,
                        adminTagStyle: p.adminTagStyle,
                        fontSize: 11,
                        tampilkanSemua: true,
                      ),
                    ],
                  ),
                ),
                if (p.handle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '@${p.handle}',
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ),
                if (p.publicId.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '#${p.publicId}',
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                  ),
                _kartuClanPublik(p),
                if (p.bio.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Text(
                      p.bio,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: K.elevated,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: _stat('${p.comments}', 'KOMENTAR')),
                        Expanded(
                          child: _stat(
                            p.friends < 0 ? '-' : '${p.friends}',
                            'TEMAN',
                          ),
                        ),
                        Expanded(
                          child: _stat(
                            p.createdAt > 0
                                ? '${DateTime.fromMillisecondsSinceEpoch(p.createdAt).year}'
                                : '-',
                            'BERGABUNG',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!self)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _aksi(
                      p,
                      friend: friend,
                      incoming: incoming,
                      outgoing: outgoing,
                    ),
                  ),
              ],
            ),
          ),
          if (!self) ...[const SizedBox(height: 14), _kartuAfinitas(p)],
          const SizedBox(height: 14),
          if (activity == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Aktivitas belum bisa dimuat.',
                style: TextStyle(color: K.muted, fontSize: 12),
              ),
            )
          else if (!activity.visible || (!activity.isPublic && !self))
            const StatusPanel(
              title: 'Aktivitas disembunyikan',
              subtitle:
                  'Pengguna ini memilih menyembunyikan komentar dan riwayat tontonnya.',
              icon: KyoraIcons.lock,
            )
          else ...[
            const _Judul('Komentar terbaru'),
            if (activity.comments.isEmpty)
              const _Kosong('Belum ada komentar publik.')
            else
              for (final c in activity.comments.take(10)) _kartuKomentar(c),
            const SizedBox(height: 10),
            const _Judul('Riwayat tonton'),
            if (activity.history.isEmpty)
              const _Kosong('Belum ada riwayat tonton publik.')
            else
              for (final h in activity.history.take(10)) _kartuRiwayat(h),
          ],
        ],
      ),
    );
  }

  Widget _kartuAfinitas(PublicProfile p) {
    final a = _affinity;
    if (a == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.favorite_rounded, color: K.rose, size: 17),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Afinitas',
                  style: TextStyle(
                    color: K.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Kirim gift Premium',
                onPressed: _busy
                    ? null
                    : () async {
                        final sent = await showDialog<bool>(
                          context: context,
                          builder: (_) => GiftDialog(
                            contextKind: 'profil',
                            fixedTarget: p.id,
                          ),
                        );
                        if (sent == true && mounted) {
                          message(context, 'Gift Premium terkirim.');
                        }
                      },
                icon: Icon(
                  Icons.card_giftcard_rounded,
                  color: K.accent,
                  size: 20,
                ),
              ),
            ],
          ),
          if (!a.visible)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Pengguna ini menyembunyikan daftar afinitasnya.',
                style: TextStyle(color: K.muted, fontSize: 11.5),
              ),
            )
          else if (a.relationships.isEmpty && a.pair == null)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Belum ada hubungan afinitas.',
                style: TextStyle(color: K.muted, fontSize: 11.5),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final r in [
                    if (a.pair != null) a.pair!,
                    ...a.relationships,
                  ])
                    GestureDetector(
                      onTap: () => openPage(
                        context,
                        PublicProfileScreen(userId: r.userId),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: K.elevated,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          '${r.kind.label} · ${r.name}',
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (a.canRequest && a.requestEnabled && !a.isFriend && a.pair == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _kirimAfinitas(p),
                icon: const Icon(Icons.favorite_border_rounded, size: 17),
                label: const Text('Ajukan afinitas'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _kirimAfinitas(PublicProfile p) async {
    final kind = await showModalBottomSheet<AffinityKind>(
      context: context,
      backgroundColor: K.sheetSurface,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Pilih jenis afinitas',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final k in AffinityKind.semua)
              ListTile(
                leading: const Icon(Icons.favorite_rounded, color: K.rose),
                title: Text(k.label),
                subtitle: Text('Maksimal ${k.limit} orang'),
                onTap: () => Navigator.pop(sheet, k),
              ),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    await _act(
      () => context.read<AppState>().cloud.requestAffinity(p.id, kind),
    );
  }

  Widget _stat(String nilai, String label) => Column(
    children: [
      Text(
        nilai,
        style: const TextStyle(
          color: K.text,
          fontSize: 15,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        label,
        style: const TextStyle(
          color: K.muted,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: .5,
        ),
      ),
    ],
  );

  Widget _aksi(
    PublicProfile p, {
    required bool friend,
    required ChatPerson? incoming,
    required ChatPerson? outgoing,
  }) {
    if (friend) {
      return _tombolPenuh(
        'Chat',
        KyoraIcons.chatBubble,
        _busy ? null : () => _openChat(p),
      );
    }
    if (incoming != null) {
      return Row(
        children: [
          Expanded(
            child: _tombolPenuh(
              'Terima',
              KyoraIcons.checkCircle,
              _busy
                  ? null
                  : () => _act(
                      () => context.read<AppState>().cloud.decideFriend(
                        incoming.requestId,
                        true,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _tombolPenuh(
              'Tolak',
              KyoraIcons.close,
              _busy
                  ? null
                  : () => _act(
                      () => context.read<AppState>().cloud.decideFriend(
                        incoming.requestId,
                        false,
                      ),
                    ),
              sekunder: true,
            ),
          ),
        ],
      );
    }
    if (outgoing != null) {
      return _tombolPenuh(
        'Batalkan permintaan',
        KyoraIcons.close,
        _busy
            ? null
            : () => _act(
                () => context.read<AppState>().cloud.cancelFriend(
                  outgoing.requestId,
                ),
              ),
        sekunder: true,
      );
    }
    return _tombolPenuh(
      'Tambah teman',
      KyoraIcons.person,
      _busy
          ? null
          : () =>
                _act(() => context.read<AppState>().cloud.requestFriend(p.id)),
    );
  }

  Widget _tombolPenuh(
    String label,
    IconData icon,
    VoidCallback? onTap, {
    bool sekunder = false,
  }) => SizedBox(
    width: double.infinity,
    height: 46,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: sekunder ? null : K.primaryBrush,
        color: sekunder ? K.elevated : null,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(50),
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: sekunder ? K.text : Colors.white),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: sekunder ? K.text : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _kartuKomentar(ProfileComment c) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openEpisodeSlug(
          context,
          c.episodeSlug,
          animeSlug: c.animeSlug,
          animeTitle: c.animeTitle,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (c.poster.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Poster(
                    c.poster,
                    width: 46,
                    height: 64,
                    label: c.animeTitle,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.animeTitle.isEmpty ? 'Komentar' : c.animeTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (c.isReply)
                      const Text(
                        'Balasan',
                        style: TextStyle(color: K.muted, fontSize: 10),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      c.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.secondaryText,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _kartuRiwayat(WatchEntry h) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openEpisodeSlug(
          context,
          h.episodeSlug,
          animeSlug: h.animeSlug,
          animeTitle: h.animeTitle,
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Poster(
                  h.poster,
                  width: 46,
                  height: 64,
                  label: h.animeTitle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.animeTitle.isEmpty ? 'Tanpa judul' : h.animeTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      h.episodeTitle.isEmpty ? 'Episode' : h.episodeTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(50),
                      child: LinearProgressIndicator(
                        value: h.progress,
                        minHeight: 4,
                        backgroundColor: K.elevated,
                        color: K.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Judul extends StatelessWidget {
  const _Judul(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Text(
      text,
      style: const TextStyle(
        color: K.text,
        fontSize: 16,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _Kosong extends StatelessWidget {
  const _Kosong(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
    child: Text(text, style: const TextStyle(color: K.muted, fontSize: 12)),
  );
}
