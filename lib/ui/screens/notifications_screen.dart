import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/clan.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'afinitas_screen.dart';
import 'chat_manager_screen.dart';
import 'clan_screen.dart';
import 'episode_open.dart';
import 'global_chat_screen.dart';

/// Notifikasi — sumber kotak lokal perangkat (cermin NotificationSheet
/// Kotlin): balasan komentar, gift, permintaan/peristiwa teman &
/// afinitas, plus tab Clan dari API server. Tab bisa digeser.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _label = ['Semua', 'Komentar', 'Teman', 'Afinitas', 'Clan'];
  final _pager = PageController();
  int _tab = 0;
  List<InboxItem> _items = [];
  FriendState _friends = const FriendState();
  AffinityState _affinity = AffinityState.fromJson(const {});
  List<ClanNotification> _clan = [];
  int _clanUnread = 0;
  int _unreadChat = 0;
  bool _loading = true, _busy = false;

  int get _unread => _items.where((i) => !i.isRead).length;

  @override
  void initState() {
    super.initState();
    PushService.instance.revisi.addListener(_muatLokal);
    _load();
  }

  @override
  void dispose() {
    PushService.instance.revisi.removeListener(_muatLokal);
    _pager.dispose();
    super.dispose();
  }

  Future<void> _muatLokal() async {
    final app = context.read<AppState>();
    await app.preferences.reload();
    final items = app.kotakNotifikasi.muat();
    if (!mounted) return;
    setState(() => _items = items);
    unawaited(app.segarkanBadgeNotifikasi());
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final cloud = app.cloud;
    await app.imporLegacySekali();
    await Future.wait([
      app.sinkronBalasanKomentar(),
      app.periksaPermintaanMasuk(),
      () async {
        try {
          _friends = await cloud.friends();
        } catch (_) {}
      }(),
      () async {
        try {
          _affinity = await cloud.affinityState();
        } catch (_) {}
      }(),
      () async {
        try {
          _unreadChat = await cloud.chatUnread();
        } catch (_) {}
      }(),
      () async {
        try {
          final (items, belum) = await cloud.clanNotifications();
          _clan = items;
          _clanUnread = belum;
          app.clanNotifUnread = belum;
        } catch (_) {}
      }(),
    ]);
    await _muatLokal();
    if (!mounted) return;
    setState(() => _loading = false);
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

  Future<void> _buka(InboxItem item) async {
    final app = context.read<AppState>();
    await app.kotakNotifikasi.tandaiDibaca(item.id);
    await _muatLokal();
    if (!mounted) return;
    if (item.isReply && item.refSlug.isNotEmpty) {
      await openEpisodeSlug(context, item.refSlug, komentarId: item.refId);
    } else if (item.isReply && item.fromId.isNotEmpty) {
      // Gift dicatat sebagai kind reply tanpa slug: buka DM pengirim.
      await openPage(
        context,
        GlobalChatScreen(
          peer: ChatPerson(
            id: item.fromId,
            name: item.fromName,
            avatar: item.fromAvatar,
            role: item.fromRole,
            avatarFrame: item.fromAvatarFrame,
          ),
        ),
      );
    } else if (item.isFriend) {
      await openPage(context, const ChatManagerScreen());
    } else if (item.isAffinity) {
      await openPage(context, const AfinitasScreen());
    }
    if (mounted) await _muatLokal();
  }

  Future<void> _hapus(InboxItem item) async {
    final app = context.read<AppState>();
    await app.kotakNotifikasi.hapus(item.id);
    await _muatLokal();
  }

  String _waktu(int ms) {
    if (ms <= 0) return '';
    final diff = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(ms),
    );
    if (diff.inMinutes < 1) return 'baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    return '${diff.inDays} hr';
  }

  bool _titik(int tab) => switch (tab) {
    0 => _unread > 0 || _clanUnread > 0,
    1 => _items.any((i) => i.isReply && !i.isRead),
    2 => _items.any((i) => i.isFriend && !i.isRead),
    3 => _items.any((i) => i.isAffinity && !i.isRead),
    _ => _clanUnread > 0,
  };

  List<InboxItem> _untukTab(int tab) => switch (tab) {
    1 => _items.where((i) => i.isReply).toList(),
    2 => _items.where((i) => i.isFriend).toList(),
    3 => _items.where((i) => i.isAffinity).toList(),
    _ => _items,
  };

  @override
  Widget build(BuildContext context) {
    final pad = K.paddingLayar(MediaQuery.sizeOf(context).width);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
              child: Row(
                children: [
                  KyoraTombolIkon(
                    ikon: KyoraIcons.arrowBack,
                    label: 'Kembali',
                    ukuran: 40,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Notifikasi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KyoraTeks.headline,
                    ),
                  ),
                  if (_unread > 0)
                    KyoraTombolIkon(
                      ikon: KyoraIcons.checkCircle,
                      label: 'Baca semua',
                      ukuran: 40,
                      terisi: false,
                      warnaIkon: K.accentText,
                      onTap: _busy
                          ? null
                          : () => _act(() async {
                              final app = context.read<AppState>();
                              await app.kotakNotifikasi.tandaiSemuaDibaca();
                            }),
                    ),
                  KyoraTombolIkon(
                    ikon: KyoraIcons.refresh,
                    label: 'Segarkan',
                    ukuran: 40,
                    onTap: _loading ? null : _load,
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: KyoraTabDalam(
                label: _label,
                terpilih: _tab,
                titik: [for (var i = 0; i < _label.length; i++) _titik(i)],
                onPilih: (i) => _pager.animateToPage(
                  i,
                  duration: K.motionStandar,
                  curve: Curves.easeOutCubic,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? ListView(
                      padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
                      children: [
                        for (var i = 0; i < 5; i++) ...[
                          KyoraSkeleton(height: 56, radius: K.radiusBaris),
                          const SizedBox(height: 8),
                        ],
                      ],
                    )
                  : PageView.builder(
                      controller: _pager,
                      itemCount: _label.length,
                      onPageChanged: (i) => setState(() => _tab = i),
                      itemBuilder: (context, tab) => _halaman(pad, tab),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _halaman(double pad, int tab) {
    if (tab == 4) return _halamanClan(pad);
    final items = _untukTab(tab);
    if (items.isEmpty && !(tab == 0 && _unreadChat > 0)) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 80),
            StatusPanel(
              title: 'Belum ada notifikasi',
              subtitle:
                  'Kabar balasan komentar, permintaan teman, dan afinitas '
                  'akan tampil di sini.',
              icon: KyoraIcons.notif,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, K.ruangBawahAman),
        children: [
          if (tab == 0 && _unreadChat > 0) ...[
            KyoraBannerRingkas(
              ikon: KyoraIcons.chatBubble,
              judul: 'Pesan belum dibaca',
              pesan: '$_unreadChat pesan di Chat Manager',
              warna: K.info,
              onTap: () => openPage(context, const ChatManagerScreen()),
            ),
            const SizedBox(height: 12),
          ],
          KyoraListGroup(
            jarakBawah: 0,
            baris: [for (final item in items) _barisNotif(item)],
          ),
        ],
      ),
    );
  }

  String _judulNotif(InboxItem item) {
    if (item.isReply && item.refSlug.isNotEmpty) {
      return '${item.fromName} membalas komentarmu';
    }
    if (item.title.isNotEmpty) return item.title;
    return item.isAffinity ? 'Kabar Afinitas' : 'Kabar Kyora';
  }

  /// Satu notifikasi = baris §8: avatar 40, belum dibaca accentTint +
  /// titik, waktu tabular + hapus di trailing. Lencana pengirim,
  /// pratinjau balasan, dan aksi permintaan tampil di anak baris.
  KyoraListRow _barisNotif(InboxItem item) {
    final aksi = _aksiPermintaan(item);
    final adaLencana =
        item.fromId.isNotEmpty &&
        (item.fromDeveloper ||
            item.fromRole == 'admin' ||
            item.fromTag.isNotEmpty ||
            item.fromPremium);
    return KyoraListRow(
      judul: _judulNotif(item),
      subjudul: item.body,
      leading: FramedAvatar(
        url: item.fromAvatar,
        size: 40,
        frameId: item.fromAvatarFrame,
        userId: item.fromId,
      ),
      leadingLebar: 40,
      jenis: KyoraJenisBaris.aksi,
      terpilih: !item.isRead,
      onTap: () => _buka(item),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 92),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!item.isRead) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: K.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    _waktu(item.createdAt),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KyoraTeks.caption.copyWith(
                      fontSize: 11,
                      fontFeatures: KyoraTeks.fiturAngkaTabular,
                    ),
                  ),
                ),
              ],
            ),
          ),
          KyoraTombolIkon(
            ikon: KyoraIcons.deleteSweep,
            label: 'Hapus notifikasi',
            ukuran: 40,
            ukuranIkon: 18,
            terisi: false,
            warnaIkon: K.dangerText,
            onTap: () => _hapus(item),
          ),
        ],
      ),
      anak: (adaLencana || item.replyPreview.isNotEmpty || aksi.isNotEmpty)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (adaLencana)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      NamaBercentangUser(
                        nama: item.fromName,
                        centang: warnaCentang(
                          developer: item.fromDeveloper,
                          admin: item.fromRole == 'admin',
                          premium: item.fromPremium,
                          tag: item.fromTag,
                          devTagStyle: item.fromDevTagStyle,
                          adminTagStyle: item.fromAdminTagStyle,
                        ),
                        bingkai: bingkaiCentangUntuk(
                          developer: item.fromDeveloper,
                          admin: item.fromRole == 'admin',
                          tag: item.fromTag,
                          devTagStyle: item.fromDevTagStyle,
                          adminTagStyle: item.fromAdminTagStyle,
                        ),
                        avatarFrame: item.fromAvatarFrame,
                        warna: K.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                      LencanaPeranUser(
                        developer: item.fromDeveloper,
                        admin: item.fromRole == 'admin',
                        tag: item.fromTag,
                        devTagStyle: item.fromDevTagStyle,
                        adminTagStyle: item.fromAdminTagStyle,
                        fontSize: 8.5,
                      ),
                      LencanaClanUser(item.fromId, tinggi: 22),
                    ],
                  ),
                if (item.replyPreview.isNotEmpty) ...[
                  if (adaLencana) const SizedBox(height: 8),
                  KyoraSurface(
                    level: KyoraSurfaceLevel.surface2,
                    borderRadius: BorderRadius.circular(K.radiusInput),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(KyoraIcons.reply, size: 14, color: K.accentText),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.replyPreview,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: KyoraTeks.caption,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (aksi.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (var i = 0; i < aksi.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: aksi[i]),
                      ],
                    ],
                  ),
                ],
              ],
            )
          : null,
    );
  }

  /// Terima/Tolak hanya bila permintaan itu masih masuk di server.
  List<Widget> _aksiPermintaan(InboxItem item) {
    Widget tombol(String label, VoidCallback? onTap) => KyoraTombol(
      label: label,
      ikon: label == 'Terima' ? KyoraIcons.checkCircle : KyoraIcons.close,
      jenis: label == 'Terima'
          ? KyoraJenisTombol.utama
          : KyoraJenisTombol.sekunder,
      lebarPenuh: true,
      onTap: onTap,
    );
    if (item.isFriend) {
      final masih = _friends.incoming.any((f) => f.requestId == item.refId);
      if (!masih) return const [];
      return [
        tombol(
          'Terima',
          _busy
              ? null
              : () => _act(
                  () => context.read<AppState>().cloud.decideFriend(
                    item.refId,
                    true,
                  ),
                ),
        ),
        tombol(
          'Tolak',
          _busy
              ? null
              : () => _act(
                  () => context.read<AppState>().cloud.decideFriend(
                    item.refId,
                    false,
                  ),
                ),
        ),
      ];
    }
    if (item.isAffinity) {
      final masuk = _affinity.incoming
          .where((a) => a.id == item.refId)
          .firstOrNull;
      if (masuk == null) return const [];
      return [
        tombol(
          'Terima',
          _busy
              ? null
              : () => _act(
                  () => context.read<AppState>().cloud.decideAffinity(
                    masuk.id,
                    masuk.kind,
                    true,
                  ),
                ),
        ),
        tombol(
          'Tolak',
          _busy
              ? null
              : () => _act(
                  () => context.read<AppState>().cloud.decideAffinity(
                    masuk.id,
                    masuk.kind,
                    false,
                  ),
                ),
        ),
      ];
    }
    return const [];
  }

  Widget _halamanClan(double pad) {
    if (_clan.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 80),
            StatusPanel(
              title: 'Belum ada kabar clan',
              subtitle: 'Pengumuman dan peristiwa clan tampil di sini.',
              icon: KyoraIcons.groups,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, K.ruangBawahAman),
        children: [
          if (_clanUnread > 0)
            Align(
              alignment: Alignment.centerRight,
              child: KyoraTombol(
                label: 'Tandai semua dibaca',
                jenis: KyoraJenisTombol.teks,
                onTap: _busy
                    ? null
                    : () => _act(
                        () => context
                            .read<AppState>()
                            .cloud
                            .markClanNotificationsRead(),
                      ),
              ),
            ),
          KyoraListGroup(
            jarakBawah: 0,
            baris: [
              for (final n in _clan)
                KyoraListRow(
                  judul: n.title.isEmpty ? 'Kabar Clan' : n.title,
                  subjudul: n.body,
                  ikon: KyoraIcons.groups,
                  warnaIkon: K.accentText,
                  jenis: KyoraJenisBaris.aksi,
                  terpilih: !n.isRead,
                  onTap: () async {
                    if (!n.isRead) {
                      await _act(
                        () => context
                            .read<AppState>()
                            .cloud
                            .markClanNotificationsRead(),
                      );
                    }
                    if (mounted) await openPage(context, const ClanScreen());
                  },
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 92),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!n.isRead) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: K.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            _waktu(
                              DateTime.tryParse(
                                    n.createdAt,
                                  )?.millisecondsSinceEpoch ??
                                  0,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KyoraTeks.caption.copyWith(
                              fontSize: 11,
                              fontFeatures: KyoraTeks.fiturAngkaTabular,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
