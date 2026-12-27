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
    return KyoraListGroup(
      label: 'Clan',
      baris: [
        KyoraListRow(
          judul: clanName.isNotEmpty ? clanName : 'Clan [$clanTag]',
          subjudul: clanTag.isNotEmpty ? '[$clanTag]' : null,
          ikon: KyoraIcons.groups,
          onTap: () => openPage(context, ClanDetailScreen(clanId: clanId)),
        ),
      ],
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
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 4),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: K.lebarMaksPengaturan,
                  ),
                  child: Row(
                    children: [
                      KyoraTombolIkon(
                        ikon: KyoraIcons.arrowBack,
                        label: 'Kembali',
                        ukuran: 44,
                        ukuranIkon: 20,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Profil Pengguna',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KyoraTeks.headline,
                        ),
                      ),
                      if (_busy)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const SizedBox(width: 18),
                    ],
                  ),
                ),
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
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: K.lebarMaksPengaturan,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Kepala profil: banner blok warna + scrim 60% di
                  // zona bawah (§2.3), avatar menumpang tanpa ter-clip.
                  KyoraSurface(
                    level: KyoraSurfaceLevel.surface1,
                    borderRadius: BorderRadius.circular(K.radiusKartu),
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 176 + 48,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                height: 176,
                                child: ClipRRect(
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(K.radiusKartu),
                                  ),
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
                                      ),
                                      const DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            stops: [0.45, 1],
                                            colors: [
                                              Colors.transparent,
                                              K.mediaScrim,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: FramedAvatar(
                                  url: p.avatarUrl,
                                  size: 96,
                                  frameId: p.avatarFrame,
                                  userId: p.id,
                                  badgeColor: p.isAdmin || p.isDeveloper
                                      ? K.premium
                                      : null,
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
                                      color: K.mediaScrim,
                                      borderRadius: BorderRadius.circular(
                                        K.radiusPil,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        // Titik online custom (bukan ikon font).
                                        DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: K.success,
                                            shape: BoxShape.circle,
                                          ),
                                          child: SizedBox(width: 8, height: 8),
                                        ),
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
                                  cadangan: K.textPrimary,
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
                              style: TextStyle(
                                color: K.textMuted,
                                fontSize: 12.5,
                              ),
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
                        if (p.bio.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                            child: Text(
                              p.bio,
                              textAlign: TextAlign.center,
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                              style: KyoraTeks.bodyKecil.copyWith(
                                color: K.textPrimary,
                                height: 18 / 13,
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: IntrinsicHeight(
                            child: Row(
                              children: [
                                Expanded(
                                  child: _stat('${p.comments}', 'Komentar'),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: K.divider,
                                ),
                                Expanded(
                                  child: _stat(
                                    p.friends < 0 ? '-' : '${p.friends}',
                                    'Teman',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!self)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                  const SizedBox(height: 16),
                  _kartuClanPublik(p),
                  // Moderasi mute persis Kotlin: bukan sheet. Ban tidak
                  // ada UI in-app di Kotlin — lewat panel VPS. Di sini
                  // grup destruktif §8 sendiri di bawah kartu.
                  if (!self &&
                      bolehMutePengguna(
                        akuAdmin: app.user?.isAdmin ?? false,
                        akuDeveloper: app.user?.isDeveloper ?? false,
                        akuPemilik: AppConfig.isOwner(app.user?.email ?? ''),
                        targetAdmin: p.isAdmin,
                        targetDeveloper: p.isDeveloper,
                        targetPemilik: p.isOwner || AppConfig.isOwner(p.email),
                      ))
                    KyoraListGroup(
                      label: 'Moderasi',
                      baris: [_BarisMute(profile: p)],
                    ),
                  if (!self) _kartuAfinitas(p),
                  if (activity == null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Aktivitas belum bisa dimuat.',
                        style: KyoraTeks.caption,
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
                      for (final c in activity.comments.take(10))
                        _kartuKomentar(c),
                    const SizedBox(height: 10),
                    const _Judul('Riwayat tonton'),
                    if (activity.history.isEmpty)
                      const _Kosong('Belum ada riwayat tonton publik.')
                    else
                      for (final h in activity.history.take(10))
                        _kartuRiwayat(h),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuAfinitas(PublicProfile p) {
    final a = _affinity;
    if (a == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: KyoraSurface(
        level: KyoraSurfaceLevel.surface1,
        borderRadius: BorderRadius.circular(K.radiusKartu),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(KyoraIcons.favorite, color: K.dangerText, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('Afinitas', style: KyoraTeks.judulSeksi)),
                if (context.read<AppState>().user?.isPremium ?? false)
                  KyoraTombolIkon(
                    ikon: KyoraIcons.gift,
                    label: 'Kirim gift Premium',
                    ukuran: 44,
                    ukuranIkon: 20,
                    warnaIkon: K.premiumText,
                    onTap: _busy
                        ? null
                        : () async {
                            final sent = await showDialog<bool>(
                              context: context,
                              barrierColor: K.modalScrim,
                              builder: (_) => GiftDialog(
                                contextKind: 'profil',
                                fixedTarget: p.id,
                              ),
                            );
                            if (sent == true && mounted) {
                              message(context, 'Gift Premium terkirim.');
                            }
                          },
                  ),
              ],
            ),
            if (!a.visible)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Pengguna ini menyembunyikan daftar afinitasnya.',
                  style: KyoraTeks.caption,
                ),
              )
            else if (a.relationships.isEmpty && a.pair == null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Belum ada hubungan afinitas.',
                  style: KyoraTeks.caption,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in [
                      if (a.pair != null) a.pair!,
                      ...a.relationships,
                    ])
                      KyoraChip(
                        label: '${r.kind.label} · ${r.name}',
                        terpilih: false,
                        ikon: KyoraIcons.favorite,
                        onTap: () => openPage(
                          context,
                          PublicProfileScreen(userId: r.userId),
                        ),
                      ),
                  ],
                ),
              ),
            if (a.canRequest &&
                a.requestEnabled &&
                !a.isFriend &&
                a.pair == null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: KyoraTombol(
                  label: 'Ajukan afinitas',
                  ikon: KyoraIcons.favoriteBorder,
                  jenis: KyoraJenisTombol.sekunder,
                  lebarPenuh: true,
                  onTap: _busy ? null : () => _kirimAfinitas(p),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _kirimAfinitas(PublicProfile p) async {
    final kind = await showKyoraSheet<AffinityKind>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KyoraSheetHeader(
            judul: 'Pilih jenis afinitas',
            ikon: KyoraIcons.favorite,
            onClose: () => Navigator.pop(sheet),
          ),
          KyoraListGroup(
            jarakBawah: 0,
            baris: [
              for (final k in AffinityKind.semua)
                KyoraListRow(
                  judul: k.label,
                  subjudul: 'Maksimal ${k.limit} orang',
                  ikon: KyoraIcons.favorite,
                  warnaIkon: K.dangerText,
                  jenis: KyoraJenisBaris.aksi,
                  onTap: () => Navigator.pop(sheet, k),
                ),
            ],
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
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    child: Column(
      children: [
        Text(
          nilai,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: K.textPrimary,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            fontFeatures: KyoraTeks.fiturAngkaTabular,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: K.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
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

  /// Satu tombol utama per area (§7.1): Chat/Tambah teman/Terima =
  /// utama accent/onAccent; Tolak/Batalkan = sekunder surface2.
  Widget _tombolPenuh(
    String label,
    IconData icon,
    VoidCallback? onTap, {
    bool sekunder = false,
  }) => KyoraTombol(
    label: label,
    ikon: icon,
    jenis: sekunder ? KyoraJenisTombol.sekunder : KyoraJenisTombol.utama,
    lebarPenuh: true,
    onTap: onTap,
  );

  Widget _kartuKomentar(ProfileComment c) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: KyoraClickable(
      borderRadius: BorderRadius.circular(K.radiusBaris),
      onTap: () => openEpisodeSlug(
        context,
        c.episodeSlug,
        animeSlug: c.animeSlug,
        animeTitle: c.animeTitle,
      ),
      child: KyoraSurface(
        level: KyoraSurfaceLevel.surface1,
        borderRadius: BorderRadius.circular(K.radiusBaris),
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (c.poster.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(K.radiusMedia),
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
                    style: TextStyle(
                      color: K.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (c.isReply) Text('Balasan', style: KyoraTeks.caption),
                  const SizedBox(height: 4),
                  Text(
                    c.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: KyoraTeks.bodyKecil.copyWith(height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _kartuRiwayat(WatchEntry h) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: KyoraClickable(
      borderRadius: BorderRadius.circular(K.radiusBaris),
      onTap: () => openEpisodeSlug(
        context,
        h.episodeSlug,
        animeSlug: h.animeSlug,
        animeTitle: h.animeTitle,
      ),
      child: KyoraSurface(
        level: KyoraSurfaceLevel.surface1,
        borderRadius: BorderRadius.circular(K.radiusBaris),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(K.radiusMedia),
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
                    style: TextStyle(
                      color: K.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    h.episodeTitle.isEmpty ? 'Episode' : h.episodeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KyoraTeks.caption,
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(K.radiusPil),
                    child: LinearProgressIndicator(
                      value: h.progress,
                      minHeight: 4,
                      backgroundColor: K.surface3,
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
  );
}

class _Judul extends StatelessWidget {
  const _Judul(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Semantics(
      header: true,
      child: Text(text, style: KyoraTeks.judulSeksi),
    ),
  );
}

class _Kosong extends StatelessWidget {
  const _Kosong(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
    child: Row(
      children: [
        Icon(KyoraIcons.info, size: 20, color: K.textMuted),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: KyoraTeks.caption)),
      ],
    ),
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

  void _toast(String teks) => tampilkanToastKyora(context, teks);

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
    final hasil = await showDialog<Object?>(
      context: context,
      barrierColor: K.modalScrim,
      builder: (_) => _DialogMute(nama: widget.profile.displayName),
    );
    if (hasil is! (int, String, String) || !mounted) return;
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
    // Baris grup Moderasi §8: mute = destruktif, buka mute = aksi.
    return KyoraListRow(
      judul: terkunci ? 'Buka Mute Akun' : 'Mute Akun',
      subjudul: terkunci
          ? 'Terkunci · sisa ${_status!.formatSisa()}'
                '${_status!.reason.isNotEmpty ? ' · ${_status!.reason}' : ''}'
          : 'Kunci komentar, chat pribadi, chat global & lainnya',
      ikon: KyoraIcons.lock,
      jenis: terkunci ? KyoraJenisBaris.aksi : KyoraJenisBaris.merusak,
      trailing: _proses
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: _proses ? null : (terkunci ? _cabut : _bukaDialog),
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

  @override
  Widget build(BuildContext context) {
    // Popup keputusan bahaya lewat komponen bersama; Batal = false.
    return KyoraAlertDialog(
      judul: 'Mute ${widget.nama}',
      labelKonfirmasi: 'Kunci (Mute)',
      bahaya: true,
      onKonfirmasi: () {
        if (_valid) Navigator.pop(context, (_jumlah, _satuan, _alasan.text));
      },
      anak: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Kunci komentar, chat pribadi, chat global & lainnya',
            style: KyoraTeks.caption,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, nilai, satuan) in const [
                ('10m', '10', 'menit'),
                ('1 Jam', '1', 'jam'),
                ('1 Hari', '1', 'hari'),
                ('7 Hari', '7', 'hari'),
              ])
                KyoraChip(
                  label: label,
                  terpilih: _durasi.text == nilai && _satuan == satuan,
                  onTap: () => setState(() {
                    _durasi.text = nilai;
                    _satuan = satuan;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          KyoraKolom(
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
            label: 'Durasi ($_satuan)',
            galat: _valid ? null : 'Durasi harus lebih dari 0.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (kode, label) in const [
                ('menit', 'Menit'),
                ('jam', 'Jam'),
                ('hari', 'Hari'),
              ])
                KyoraChip(
                  label: label,
                  terpilih: _satuan == kode,
                  onTap: () => setState(() => _satuan = kode),
                ),
            ],
          ),
          const SizedBox(height: 12),
          KyoraKolom(
            controller: _alasan,
            label: 'Alasan (opsional)',
            maxLength: 200,
          ),
        ],
      ),
    );
  }
}
