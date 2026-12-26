import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import 'afinitas_screen.dart';
import 'chat_manager_screen.dart';
import 'episode_open.dart';
import 'global_chat_screen.dart';

/// Notifikasi — port `NotificationScreen` Kotlin: balasan komentar (inbox),
/// permintaan teman, dan ringkasan chat belum dibaca.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  int _tab = 0;
  List<InboxItem> _items = [];
  FriendState _friends = const FriendState();
  AffinityState _affinity = AffinityState.fromJson(const {});
  int _unreadInbox = 0;
  int _unreadChat = 0;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    String? error;
    await Future.wait([
      () async {
        try {
          final inbox = await cloud.inbox();
          _items = inbox.items;
          _unreadInbox = inbox.unread;
        } catch (e) {
          error ??= friendlyError(e);
        }
      }(),
      () async {
        try {
          _friends = await cloud.friends();
        } catch (e) {
          error ??= friendlyError(e);
        }
      }(),
      () async {
        try {
          _unreadChat = await cloud.chatUnread();
        } catch (_) {
          _unreadChat = 0;
        }
      }(),
      () async {
        try {
          _affinity = await cloud.affinityState();
        } catch (_) {
          // Permintaan afinitas opsional; tab lain tetap tampil.
        }
      }(),
    ]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
    });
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

  Future<void> _openReply(InboxItem item) async {
    final cloud = context.read<AppState>().cloud;
    if (!item.isRead) {
      try {
        await cloud.markInboxRead(ids: [item.id]);
      } catch (_) {}
    }
    if (!mounted) return;
    await openEpisodeSlug(context, item.refSlug);
    if (mounted) await _load();
  }

  Future<void> _delete(InboxItem item) async {
    final cloud = context.read<AppState>().cloud;
    try {
      await cloud.deleteInbox(item.id);
      if (!mounted) return;
      setState(() => _items = _items.where((i) => i.id != item.id).toList());
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  String _waktu(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    return '${d.day}/${d.month} ${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final jumlahTemanMasuk = _friends.incoming.length;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                  Expanded(
                    child: Text(
                      'Notifikasi',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  if (_unreadInbox > 0)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _act(
                              () => context
                                  .read<AppState>()
                                  .cloud
                                  .markInboxRead(all: true),
                            ),
                      child: const Text(
                        'Baca semua',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Segarkan',
                    onPressed: _loading ? null : _load,
                    icon: Icon(KyoraIcons.refresh, color: K.accent),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    _Pil(
                      label: 'Semua',
                      aktif: _tab == 0,
                      titik: _unreadInbox + jumlahTemanMasuk > 0,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    _Pil(
                      label: 'Komentar',
                      aktif: _tab == 1,
                      titik: _unreadInbox > 0,
                      onTap: () => setState(() => _tab = 1),
                    ),
                    _Pil(
                      label: 'Teman',
                      aktif: _tab == 2,
                      titik: jumlahTemanMasuk > 0,
                      onTap: () => setState(() => _tab = 2),
                    ),
                    _Pil(
                      label: 'Afinitas',
                      aktif: _tab == 3,
                      titik: _affinity.incoming.isNotEmpty,
                      onTap: () => setState(() => _tab = 3),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _body(pad)),
          ],
        ),
      ),
    );
  }

  Widget _body(double pad) {
    if (_loading) {
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
        children: const [AnimeListSkeleton(count: 5)],
      );
    }
    if (_error != null) return StatusPanel(title: _error!, onRetry: _load);
    final rows = <Widget>[];
    if (_tab == 0 && _unreadChat > 0) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _kartu(
            leading: Icon(KyoraIcons.chatBubble, color: K.accent, size: 22),
            title: 'Pesan belum dibaca',
            subtitle: '$_unreadChat pesan di Chat Manager',
            onTap: () => openPage(context, const ChatManagerScreen()),
          ),
        ),
      );
    }
    if (_tab == 0 || _tab == 1) {
      for (final item in _items) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _NotifTile(
              item: item,
              waktu: _waktu(item.createdAt),
              onTap: () => _openReply(item),
              onDelete: () => _delete(item),
            ),
          ),
        );
      }
    }
    if (_tab == 0 || _tab == 3) {
      for (final a in _affinity.incoming) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _kartu(
              leading: FramedAvatar(
                url: a.avatarUrl,
                size: 42,
                frameId: a.avatarFrame,
              ),
              title: '${a.kind.label} dari ${a.name}',
              subtitle: a.status == 'pending'
                  ? 'Ingin terhubung sebagai ${a.kind.label.toLowerCase()}'
                  : a.status,
              onTap: () => openPage(context, const AfinitasScreen()),
              actions: a.status == 'pending' && !a.fromMe
                  ? [
                      _tombol(
                        'Terima',
                        _busy
                            ? null
                            : () => _act(
                                () => context
                                    .read<AppState>()
                                    .cloud
                                    .decideAffinity(a.id, a.kind, true),
                              ),
                      ),
                      _tombol(
                        'Tolak',
                        _busy
                            ? null
                            : () => _act(
                                () => context
                                    .read<AppState>()
                                    .cloud
                                    .decideAffinity(a.id, a.kind, false),
                              ),
                      ),
                    ]
                  : const [],
            ),
          ),
        );
      }
    }
    if (_tab == 0 || _tab == 2) {
      for (final p in _friends.incoming) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _kartu(
              leading: ClipOval(
                child: Poster(p.avatar, width: 42, height: 42, label: p.name),
              ),
              title: p.name,
              subtitle: 'Ingin berteman',
              actions: [
                _tombol(
                  'Terima',
                  _busy
                      ? null
                      : () => _act(
                          () => context.read<AppState>().cloud.decideFriend(
                            p.requestId,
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
                            p.requestId,
                            false,
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      }
      for (final p in _friends.outgoing) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _kartu(
              leading: ClipOval(
                child: Poster(p.avatar, width: 42, height: 42, label: p.name),
              ),
              title: p.name,
              subtitle: 'Permintaan terkirim',
              actions: [
                _tombol(
                  'Batal',
                  _busy
                      ? null
                      : () => _act(
                          () => context.read<AppState>().cloud.cancelFriend(
                            p.requestId,
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      }
      if (_tab == 2) {
        for (final p in _friends.friends) {
          rows.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _kartu(
                leading: ClipOval(
                  child: Poster(p.avatar, width: 42, height: 42, label: p.name),
                ),
                title: p.name,
                subtitle: 'Teman · ketuk untuk chat',
                onTap: () => openPage(context, GlobalChatScreen(peer: p)),
              ),
            ),
          );
        }
      }
    }
    if (rows.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada notifikasi',
        subtitle:
            'Kabar balasan komentar, permintaan teman, dan pesan akan tampil di sini.',
        icon: KyoraIcons.notif,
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

  Widget _kartu({
    required Widget leading,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    List<Widget> actions = const [],
  }) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 11.5),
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
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: aktif ? K.pilihanBrush : K.surface,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: aktif ? K.accent : K.muted,
              fontSize: 12.5,
              fontWeight: aktif ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          if (titik) ...[
            const SizedBox(width: 5),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: K.accent,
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
    required this.onTap,
    required this.onDelete,
  });
  final InboxItem item;
  final String waktu;
  final VoidCallback onTap, onDelete;

  @override
  Widget build(BuildContext context) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FramedAvatar(
              url: item.fromAvatar,
              size: 42,
              frameId: item.fromAvatarFrame,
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
                          '${item.fromName} membalas komentarmu',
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
                        style: const TextStyle(color: K.muted, fontSize: 10),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.secondaryText,
                      fontSize: 12.5,
                      height: 1.35,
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
                        color: K.elevated,
                        borderRadius: BorderRadius.circular(12),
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
                ],
              ),
            ),
            IconButton(
              tooltip: 'Hapus notifikasi',
              onPressed: onDelete,
              icon: Icon(KyoraIcons.deleteSweep, size: 17, color: K.rose),
            ),
          ],
        ),
      ),
    ),
  );
}
