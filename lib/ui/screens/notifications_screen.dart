import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/profile_backdrop.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'afinitas_screen.dart';
import 'chat_manager_screen.dart';
import 'detail_screen.dart';
import 'episode_open.dart';
import 'global_chat_screen.dart';

/// Notifikasi — sumber kotak lokal perangkat (cermin NotificationSheet
/// Kotlin): balasan komentar, gift, permintaan/peristiwa teman &
/// afinitas. Tab bisa digeser (tanpa tab Clan, persis Kotlin).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _label = ['Semua', 'Komentar', 'Teman', 'Afinitas'];
  final _pager = PageController();
  int _tab = 0;
  List<InboxItem> _items = [];
  FriendState _friends = const FriendState();
  AffinityState _affinity = AffinityState.fromJson(const {});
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
    if (item.isUpdate && item.refSlug.isNotEmpty) {
      await openPage(context, DetailScreen(slug: item.refSlug));
    } else if (item.isReply && item.refSlug.isNotEmpty) {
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
    0 => _unread > 0,
    1 => _items.any((i) => i.isReply && !i.isRead),
    2 => _items.any((i) => i.isFriend && !i.isRead),
    3 => _items.any((i) => i.isAffinity && !i.isRead),
    _ => false,
  };

  List<InboxItem> _untukTab(int tab) => switch (tab) {
    1 => _items.where((i) => i.isReply).toList(),
    2 => _items.where((i) => i.isFriend).toList(),
    3 => _items.where((i) => i.isAffinity).toList(),
    _ => _items,
  };

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HeaderFoto(
              judul: 'Notifikasi',
              subjudul: _unread > 0
                  ? '$_unread belum dibaca'
                  : 'Semua kabar sudah dibaca',
              onKembali: () => Navigator.of(context).maybePop(),
              aksi: [
                if (_unread > 0)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(() async {
                            final app = context.read<AppState>();
                            await app.kotakNotifikasi.tandaiSemuaDibaca();
                          }),
                    child: const Text(
                      'Baca semua',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                TombolIkonBulatFoto(
                  ikon: KyoraIcons.refresh,
                  tooltip: 'Segarkan',
                  ukuran: 46,
                  onTap: _loading ? null : _load,
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < _label.length; i++)
                      _Pil(
                        label: _label[i],
                        aktif: _tab == i,
                        titik: _titik(i),
                        onTap: () => _pager.animateToPage(
                          i,
                          duration: K.motion,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _loading
                  ? ListView(
                      padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
                      children: const [AnimeListSkeleton(count: 5)],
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
    final rows = <Widget>[];
    if (tab == 0 && _unreadChat > 0) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _kartu(
            leading: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: K.accent.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(KyoraIcons.chatBubble, color: K.accent, size: 24),
            ),
            title: 'Pesan belum dibaca',
            subtitle: '$_unreadChat pesan di Chat Manager',
            onTap: () => openPage(context, const ChatManagerScreen()),
          ),
        ),
      );
    }
    for (final item in _untukTab(tab)) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _NotifTile(
            item: item,
            waktu: _waktu(item.createdAt),
            aksi: _aksiPermintaan(item),
            onTap: () => _buka(item),
            onDelete: () => _hapus(item),
          ),
        ),
      );
    }
    if (rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 80),
            StatusPanel(
              title: 'Belum ada notifikasi',
              subtitle:
                  'Kabar update bookmark, balasan komentar, permintaan '
                  'teman, dan afinitas akan tampil di sini.',
              icon: KyoraIcons.notif,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
        children: rows,
      ),
    );
  }

  /// Terima/Tolak hanya bila permintaan itu masih masuk di server.
  List<Widget> _aksiPermintaan(InboxItem item) {
    if (item.isFriend) {
      final masih = _friends.incoming.any((f) => f.requestId == item.refId);
      if (!masih) return const [];
      return [
        _tombol(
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
        _tombol(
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
        _tombol(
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
        _tombol(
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

  Widget _kartu({
    required Widget leading,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    List<Widget> actions = const [],
    bool belumDibaca = false,
    String waktu = '',
  }) => Material(
    color: belumDibaca ? kartuFotoDalam : kartuFoto,
    borderRadius: BorderRadius.circular(radiusFotoDalam),
    child: InkWell(
      borderRadius: BorderRadius.circular(radiusFotoDalam),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (belumDibaca) ...[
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
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (waktu.isNotEmpty)
                        Text(
                          waktu,
                          style: TextStyle(color: mutedFoto, fontSize: 11.5),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: mutedFoto, fontSize: 13),
                  ),
                ],
              ),
            ),
            ...actions,
          ],
        ),
      ),
    ),
  );

  Widget _tombol(String label, VoidCallback? onTap) => TextButton(
    onPressed: onTap,
    child: Text(
      label,
      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
    ),
  );
}

class _Pil extends StatelessWidget {
  const _Pil({
    required this.label,
    required this.aktif,
    required this.titik,
    required this.onTap,
  });
  final String label;
  final bool aktif, titik;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      decoration: BoxDecoration(
        color: aktif ? null : kartuFoto,
        gradient: aktif ? gradasiFoto : null,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: aktif ? Colors.white : mutedFoto,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (titik) ...[
            const SizedBox(width: 5),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: aktif ? K.gold : K.accent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _NotifTile extends StatelessWidget {
  const _NotifTile({
    required this.item,
    required this.waktu,
    required this.aksi,
    required this.onTap,
    required this.onDelete,
  });
  final InboxItem item;
  final String waktu;
  final List<Widget> aksi;
  final VoidCallback onTap, onDelete;

  String get _judul {
    if (item.isReply && item.refSlug.isNotEmpty) {
      return '${item.fromName} membalas komentarmu';
    }
    if (item.title.isNotEmpty) return item.title;
    return item.isAffinity ? 'Kabar Afinitas' : 'Kabar Kyora';
  }

  @override
  Widget build(BuildContext context) => Material(
    color: item.isRead ? kartuFoto : kartuFotoDalam,
    borderRadius: BorderRadius.circular(radiusFotoDalam),
    child: InkWell(
      borderRadius: BorderRadius.circular(radiusFotoDalam),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FramedAvatar(
              url: item.fromAvatar,
              size: 54,
              frameId: item.fromAvatarFrame,
              userId: item.fromId,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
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
                      Expanded(
                        child: Text(
                          _judul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        waktu,
                        style: TextStyle(color: mutedFoto, fontSize: 11.5),
                      ),
                    ],
                  ),
                  if (item.fromId.isNotEmpty &&
                      (item.fromDeveloper ||
                          item.fromRole == 'admin' ||
                          item.fromTag.isNotEmpty ||
                          item.fromPremium)) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: NamaBercentangUser(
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
                            warna: K.text,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        LencanaPeranUser(
                          developer: item.fromDeveloper,
                          admin: item.fromRole == 'admin',
                          tag: item.fromTag,
                          devTagStyle: item.fromDevTagStyle,
                          adminTagStyle: item.fromAdminTagStyle,
                          fontSize: 8.5,
                        ),
                        // Badge clan pengirim: diketuk masuk clan-nya,
                        // tanpa memicu ketuk tile notifikasi.
                        LencanaClanUser(item.fromId, tinggi: 22),
                      ],
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    item.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.secondaryText,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  if (item.replyPreview.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: kartuFotoLembut,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          Icon(KyoraIcons.reply, size: 12, color: K.accent),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              item.replyPreview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (aksi.isNotEmpty)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: aksi,
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Hapus notifikasi',
              onPressed: onDelete,
              icon: Icon(
                KyoraIcons.deleteSweep,
                size: K.ikonKecil,
                color: K.rose,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
