import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/moderasi.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import 'clan_screen.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/gift_card.dart';
import '../widgets/profile_backdrop.dart';
import 'episode_open.dart';
import 'global_chat_screen.dart';
import 'profile_screen.dart' show ProfilSkeleton;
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

  Widget _kartuClanPublik(PublicProfile p) {
    final clanId = textOf(p.data['clan_id']);
    final clanName = textOf(p.data['clan_name']);
    final clanTag = textOf(p.data['clan_tag']);
    if (clanId.isEmpty || (clanName.isEmpty && clanTag.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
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
                  else
                    const SizedBox(width: 48),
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
    if (_loading) return const ProfilSkeleton();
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
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 176,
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
                        radius: 0,
                        pudarBawah: 110,
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: FramedAvatar(
                            url: p.avatarUrl,
                            size: 96,
                            frameId: p.avatarFrame,
                            userId: p.id,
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
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: NamaWarna(
                          p.displayName,
                          id: idWarnaNama(p.avatarFrame),
                          cadangan: K.text,
                          ukuran: 22,
                          fontWeight: FontWeight.w800,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (warnaCentang(
                            developer: p.isDeveloper,
                            admin: p.isAdmin,
                            premium: p.isPremium,
                            tag: p.tag,
                            devTagStyle: p.devTagStyle,
                            adminTagStyle: p.adminTagStyle,
                          )
                          case final centang?) ...[
                        const SizedBox(width: 6),
                        CentangUser(
                          warna: centang,
                          ukuran: 19,
                          bingkai: bingkaiCentangUntuk(
                            developer: p.isDeveloper,
                            admin: p.isAdmin,
                            tag: p.tag,
                            devTagStyle: p.devTagStyle,
                            adminTagStyle: p.adminTagStyle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (p.handle.isNotEmpty || p.publicId.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: Text(
                      [
                        if (p.handle.isNotEmpty) '@${p.handle}',
                        if (p.publicId.isNotEmpty) '#${p.publicId}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 12.5),
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    LencanaPeranUser(
                      developer: p.isDeveloper,
                      admin: p.isAdmin,
                      tag: p.tag,
                      devTagStyle: p.devTagStyle,
                      adminTagStyle: p.adminTagStyle,
                      fontSize: 11,
                      tampilkanSemua: true,
                    ),
                    // Badge clan: diketuk masuk clan-nya.
                    LencanaClanUser(p.id),
                  ],
                ),
                _kartuClanPublik(p),
                if (p.bio.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Text(
                      p.bio,
                      textAlign: TextAlign.center,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        height: 18 / 13,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0x0AFFFFFF),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: _stat('${p.comments}', 'KOMENTAR')),
                        Container(width: 1, height: 30, color: K.hairlineSoft),
                        Expanded(
                          child: _stat(
                            p.friends < 0 ? '-' : '${p.friends}',
                            'TEMAN',
                          ),
                        ),
                        Container(width: 1, height: 30, color: K.hairlineSoft),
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
                // Moderasi mute persis Kotlin (UserProfileScreen): baris
                // sebaris di kartu profil, bukan sheet. Ban tidak ada UI
                // in-app di Kotlin — lewat panel VPS.
                if (!self &&
                    bolehMutePengguna(
                      akuAdmin: app.user?.isAdmin ?? false,
                      akuDeveloper: app.user?.isDeveloper ?? false,
                      akuPemilik: AppConfig.isOwner(app.user?.email ?? ''),
                      targetAdmin: p.isAdmin,
                      targetDeveloper: p.isDeveloper,
                      targetPemilik: p.isOwner || AppConfig.isOwner(p.email),
                    ))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _BarisMute(profile: p),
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
              Icon(KyoraIcons.favorite, color: K.rose, size: 17),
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
              if (context.read<AppState>().user?.isPremium ?? false)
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
                icon: Icon(KyoraIcons.gift, color: K.accent, size: 20),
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
                icon: const Icon(KyoraIcons.favoriteBorder, size: 17),
                label: const Text('Ajukan afinitas'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _kirimAfinitas(PublicProfile p) async {
    final kind = await showKyoraSheet<AffinityKind>(
      context,
      builder: (sheet) => Column(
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
              leading: const Icon(KyoraIcons.favorite, color: K.rose),
              title: Text(k.label),
              subtitle: Text('Maksimal ${k.limit} orang'),
              onTap: () => Navigator.pop(sheet, k),
            ),
        ],
      ),
    );
    if (kind == null || !mounted) return;
    await _act(
      () => context.read<AppState>().cloud.requestAffinity(p.id, kind),
    );
  }

  Widget _stat(String nilai, String label) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      children: [
        Text(
          nilai,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: K.text,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: K.muted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ],
    ),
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

/// Baris moderasi mute di profil publik — port blok mute
/// `UserProfileScreen.kt` Kotlin: status dimuat saat tampil, ketuk saat
/// terkunci mencabut mute, ketuk saat bebas membuka dialog durasi.
class _BarisMute extends StatefulWidget {
  const _BarisMute({required this.profile});
  final PublicProfile profile;
  @override
  State<_BarisMute> createState() => _BarisMuteState();
}

class _BarisMuteState extends State<_BarisMute> {
  MuteInfo? _status;
  bool _proses = false;

  @override
  void initState() {
    super.initState();
    _muatStatus();
  }

  Future<void> _muatStatus() async {
    try {
      final info = await context.read<AppState>().cloud.muteStatus(
        userId: widget.profile.id,
      );
      if (mounted) setState(() => _status = info.aktif ? info : null);
    } catch (_) {
      // Persis Kotlin: gagal memuat status tidak menampilkan galat,
      // baris tetap menawarkan mute.
    }
  }

  void _toast(String teks) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));

  Future<void> _cabut() async {
    setState(() => _proses = true);
    try {
      await context.read<AppState>().cloud.unmuteUser(widget.profile.id);
      if (!mounted) return;
      setState(() => _status = null);
      _toast('Mute ${widget.profile.displayName} dicabut');
    } catch (e) {
      if (mounted) {
        _toast(e is AppFailure ? e.message : 'Gagal mencabut mute');
      }
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  Future<void> _bukaDialog() async {
    final hasil = await showDialog<(int, String, String)>(
      context: context,
      builder: (_) => _DialogMute(nama: widget.profile.displayName),
    );
    if (hasil == null || !mounted) return;
    final (durasi, satuan, alasan) = hasil;
    setState(() => _proses = true);
    try {
      final info = await context.read<AppState>().cloud.muteUser(
        userId: widget.profile.id,
        duration: durasi,
        unit: satuan,
        reason: alasan,
      );
      if (!mounted) return;
      setState(() => _status = info);
      _toast('${widget.profile.displayName} di-mute ($durasi $satuan)');
    } catch (e) {
      if (mounted) {
        _toast(e is AppFailure ? e.message : 'Gagal me-mute pengguna');
      }
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final terkunci = _status?.aktif ?? false;
    return Material(
      color: terkunci ? K.rose.withValues(alpha: .18) : K.kartuTipis,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _proses ? null : (terkunci ? _cabut : _bukaDialog),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Icon(KyoraIcons.lock, color: K.rose, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      terkunci ? 'Buka Mute Akun' : 'Mute Akun',
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      terkunci
                          ? 'Terkunci · sisa ${_status!.formatSisa()}'
                                '${_status!.reason.isNotEmpty ? ' · ${_status!.reason}' : ''}'
                          : 'Kunci komentar, chat pribadi, chat global & lainnya',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dialog durasi mute — port `DialogMutePengguna` Kotlin: pilihan cepat
/// 10m/1 Jam/1 Hari/7 Hari, durasi custom + satuan menit/jam/hari,
/// alasan opsional ≤200 karakter.
class _DialogMute extends StatefulWidget {
  const _DialogMute({required this.nama});
  final String nama;
  @override
  State<_DialogMute> createState() => _DialogMuteState();
}

class _DialogMuteState extends State<_DialogMute> {
  final _durasi = TextEditingController(text: '10');
  final _alasan = TextEditingController();
  String _satuan = 'menit';

  @override
  void dispose() {
    _durasi.dispose();
    _alasan.dispose();
    super.dispose();
  }

  int get _jumlah => int.tryParse(_durasi.text) ?? 0;
  bool get _valid => durasiMuteValid(_jumlah, _satuan);

  Widget _pil(String label, bool aktif, VoidCallback onTap, Color warna) =>
      Expanded(
        child: Material(
          color: aktif
              ? warna.withValues(alpha: .24)
              : Colors.white.withValues(alpha: .06),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: aktif
                      ? warna.withValues(alpha: .6)
                      : Colors.white.withValues(alpha: .10),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: TextStyle(
                  color: aktif ? K.text : K.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.sheetSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.rose.withValues(alpha: .16),
                  border: Border.all(color: K.rose.withValues(alpha: .35)),
                ),
                child: Icon(KyoraIcons.lock, color: K.rose, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mute ${widget.nama}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'Kunci komentar, chat pribadi, chat global & lainnya',
                      style: TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (label, nilai, satuan) in const [
                ('10m', '10', 'menit'),
                ('1 Jam', '1', 'jam'),
                ('1 Hari', '1', 'hari'),
                ('7 Hari', '7', 'hari'),
              ]) ...[
                _pil(
                  label,
                  _durasi.text == nilai && _satuan == satuan,
                  () => setState(() {
                    _durasi.text = nilai;
                    _satuan = satuan;
                  }),
                  K.rose,
                ),
                if (label != '7 Hari') const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _durasi,
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final bersih = v.replaceAll(RegExp(r'[^0-9]'), '');
              final potong = bersih.length > 5
                  ? bersih.substring(0, 5)
                  : bersih;
              if (potong != v) {
                _durasi.value = TextEditingValue(
                  text: potong,
                  selection: TextSelection.collapsed(offset: potong.length),
                );
              }
              setState(() {});
            },
            decoration: InputDecoration(labelText: 'Durasi ($_satuan)'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (kode, label) in const [
                ('menit', 'Menit'),
                ('jam', 'Jam'),
                ('hari', 'Hari'),
              ]) ...[
                _pil(
                  label,
                  _satuan == kode,
                  () => setState(() => _satuan = kode),
                  K.accent,
                ),
                if (kode != 'hari') const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _alasan,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Alasan (opsional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Batal', style: TextStyle(color: K.muted)),
              ),
              const SizedBox(width: 6),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: K.rose,
                  disabledBackgroundColor: K.rose.withValues(alpha: .35),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _valid
                    ? () => Navigator.pop(context, (
                        _jumlah,
                        _satuan,
                        _alasan.text,
                      ))
                    : null,
                child: const Text(
                  'Kunci (Mute)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
