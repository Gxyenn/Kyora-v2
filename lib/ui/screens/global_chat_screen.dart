import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import '../kyora_icons.dart';
import 'public_profile_screen.dart';
import '../widgets/verified_badge.dart';

/// Chat Global — port `GlobalChatScreen.kt`.
///
/// Pesan sendiri di kanan, geser untuk membalas, tekan lama untuk aksi, ketuk
/// kutipan untuk melompat ke pesan asal. Pengumuman hanya ditulis Developer
/// Utama. Semua izin tetap ditegakkan server.
class GlobalChatScreen extends StatefulWidget {
  const GlobalChatScreen({super.key, this.roomId, this.peer});

  /// Room yang langsung dibuka; `null` = room percakapan pertama.
  final String? roomId;

  /// Diisi untuk chat pribadi dengan seorang teman.
  final ChatPerson? peer;

  @override
  State<GlobalChatScreen> createState() => _GlobalChatScreenState();
}

class _GlobalChatScreenState extends State<GlobalChatScreen> {
  static const _cooldownSeconds = 5;

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};
  Timer? _poll, _tick;
  List<GlobalRoom> _rooms = [];
  List<GlobalMessage> _messages = [];
  GlobalMessage? _reply, _edit;
  String? _roomId, _error, _highlight;
  bool _loading = true;
  bool _sending = false;
  int _cooldown = 0;
  int _quiet = 0;

  GlobalRoom? get _room => _rooms.where((r) => r.id == _roomId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRooms() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final peer = widget.peer;
    if (peer != null) {
      _roomId = peer.id;
      await _refresh();
      _schedule();
      return;
    }
    try {
      final rooms = await context.read<AppState>().cloud.globalRooms();
      if (!mounted) return;
      // Bawaan: room percakapan, bukan Pengumuman.
      final first =
          rooms.where((r) => r.id == widget.roomId).firstOrNull ??
          rooms.where((r) => !r.isAnnouncement).firstOrNull ??
          rooms.firstOrNull;
      setState(() {
        _rooms = rooms;
        _roomId = first?.id;
        _loading = first != null;
      });
      await _refresh();
      _schedule();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  /// Room ramai dipantau tiap 3,5 detik; setelah 10 putaran sepi jadi 10 detik.
  void _schedule() {
    _poll?.cancel();
    if (!mounted) return;
    _poll = Timer(Duration(milliseconds: _quiet < 10 ? 3500 : 10000), () async {
      final state = WidgetsBinding.instance.lifecycleState;
      if (mounted &&
          (state == null || state == AppLifecycleState.resumed) &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        await _refresh();
      }
      _schedule();
    });
  }

  Future<void> _refresh() async {
    final roomId = _roomId;
    if (roomId == null) return;
    final cloud = context.read<AppState>().cloud;
    try {
      final list =
          (widget.peer == null
                  ? await cloud.globalMessages(roomId)
                  : await cloud.directMessages(roomId))
              .where((m) => !m.deleted)
              .toList();
      if (!mounted || _roomId != roomId) return;
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      final changed = list.lastOrNull?.id != _messages.lastOrNull?.id;
      _quiet = changed ? 0 : _quiet + 1;
      setState(() {
        _messages = list;
        _loading = false;
        _error = null;
      });
      if (changed && widget.peer == null) {
        unawaited(cloud.markGlobalRead(roomId).then((_) {}, onError: (_) {}));
      }
    } catch (e) {
      if (!mounted || _roomId != roomId) return;
      setState(() {
        if (_messages.isEmpty) _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  void _selectRoom(GlobalRoom room) {
    if (room.id == _roomId) return;
    setState(() {
      _roomId = room.id;
      _messages = [];
      _keys.clear();
      _reply = null;
      if (_edit != null) _input.clear();
      _edit = null;
      _cooldown = 0;
      _quiet = 0;
      _loading = true;
      _error = null;
    });
    _tick?.cancel();
    _refresh();
  }

  void _startCooldown(int seconds) {
    _tick?.cancel();
    setState(() => _cooldown = seconds);
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldown <= 1) timer.cancel();
      if (mounted) setState(() => _cooldown--);
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final roomId = _roomId;
    final edit = _edit;
    final reply = _reply;
    if (text.isEmpty || roomId == null || _sending) return;
    if (edit == null && _cooldown > 0) return;
    final cloud = context.read<AppState>().cloud;
    setState(() => _sending = true);
    try {
      if (widget.peer != null) {
        if (edit != null) {
          await cloud.editDirectMessage(edit.id, text);
        } else {
          await cloud.sendDirectMessage(
            roomId,
            text,
            replyId: reply?.id,
            replyPreview: reply?.preview,
          );
        }
      } else if (edit != null) {
        await cloud.editGlobalMessage(edit.id, text);
      } else {
        await cloud.sendGlobalMessage(roomId, text, replyId: reply?.id);
      }
      if (!mounted) return;
      _input.clear();
      setState(() {
        _edit = null;
        _reply = null;
      });
      if (edit == null) {
        final room = _room;
        _startCooldown(
          room != null && room.isAnnouncement
              ? room.slowSeconds
              : _cooldownSeconds,
        );
      }
      _quiet = 0;
      await _refresh();
      if (edit == null && _scroll.hasClients) _scroll.jumpTo(0);
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _jumpTo(String id) async {
    final target = _keys[id]?.currentContext;
    if (target == null) {
      message(
        context,
        const AppFailure('Pesan yang dibalas tidak ada di sini.'),
      );
      return;
    }
    setState(() => _highlight = id);
    await Scrollable.ensureVisible(target, alignment: .35, duration: K.motion);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted && _highlight == id) setState(() => _highlight = null);
  }

  Future<bool> _confirm(String title, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: K.sheetSurface,
          title: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action, style: const TextStyle(color: K.destructive)),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _refresh();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  void _actions(GlobalMessage msg, bool mine, bool owner) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: K.sheetSurface,
      showDragHandle: true,
      builder: (sheet) {
        Widget item(IconData icon, String label, VoidCallback onTap) =>
            ListTile(
              leading: Icon(icon, color: K.accent),
              title: Text(label),
              onTap: () {
                Navigator.pop(sheet);
                onTap();
              },
            );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!(_room?.isAnnouncement ?? false))
                item(KyoraIcons.reply, 'Balas', () {
                  setState(() {
                    _reply = msg;
                    _edit = null;
                  });
                }),
              if (msg.caption.isNotEmpty)
                item(KyoraIcons.contentCopy, 'Salin', () {
                  Clipboard.setData(ClipboardData(text: msg.caption));
                }),
              // Stiker, gift, dan polling tidak bisa diedit (ditolak server).
              if (mine &&
                  msg.sticker.isEmpty &&
                  !msg.body.startsWith('#gift ') &&
                  !msg.body.startsWith('#poll '))
                item(KyoraIcons.edit, 'Edit', () {
                  setState(() {
                    _edit = msg;
                    _reply = null;
                    _input.text = msg.caption;
                  });
                }),
              if (mine || owner)
                item(KyoraIcons.deleteSweep, 'Hapus', () async {
                  if (!await _confirm('Hapus pesan ini?', 'Hapus')) return;
                  if (!mounted) return;
                  final cloud = context.read<AppState>().cloud;
                  await _run(
                    () => widget.peer == null
                        ? cloud.deleteGlobalMessage(msg.id)
                        : cloud.deleteDirectMessage(msg.id),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _purge() async {
    final roomId = _roomId;
    if (roomId == null) return;
    if (!await _confirm('Hapus semua pesan room ini?', 'Hapus semua')) return;
    if (!mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() => cloud.purgeGlobalRoom(roomId));
  }

  String _time(int millis) {
    if (millis <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    final time =
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    final today =
        d.year == now.year && d.month == now.month && d.day == now.day;
    return today ? time : '${d.day}/${d.month} $time';
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final user = context.watch<AppState>().user;
    // Di chat pribadi, hanya pesan sendiri yang bisa dihapus.
    final owner = widget.peer == null && AppConfig.isOwner(user?.email ?? '');
    final readOnly = (_room?.isAnnouncement ?? false) && !owner;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            _header(pad, owner),
            Expanded(child: _list(pad, user?.id ?? '', owner)),
            if (_roomId != null && !readOnly) _composer(pad),
          ],
        ),
      ),
    );
  }

  /// Tombol kembali dan tab room dalam satu kapsul, seperti di Kotlin.
  Widget _header(double pad, bool owner) => Padding(
    padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Kembali',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(KyoraIcons.arrowBack, color: K.accent),
        ),
        if (widget.peer case final peer?)
          Expanded(
            child: Text(
              peer.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          )
        else
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Row(children: [for (final room in _rooms) _tab(room)]),
            ),
          ),
        if (owner && _messages.isNotEmpty)
          IconButton(
            tooltip: 'Hapus semua pesan room ini',
            onPressed: _purge,
            icon: Icon(KyoraIcons.deleteSweep, color: K.accent),
          ),
      ],
    ),
  );

  Widget _tab(GlobalRoom room) {
    final active = room.id == _roomId;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectRoom(room),
        child: Container(
          height: 34,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            gradient: active ? K.primaryBrush : null,
            borderRadius: BorderRadius.circular(50),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  room.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? Colors.white : K.muted,
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (!active && room.unread > 0) ...[
                const SizedBox(width: 5),
                Badge(
                  backgroundColor: K.rose,
                  label: Text(room.unread > 9 ? '9+' : '${room.unread}'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(double pad, String userId, bool owner) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return StatusPanel(title: _error!, onRetry: _loadRooms);
    }
    if (_roomId == null) {
      return const StatusPanel(
        title: 'Belum ada room',
        icon: KyoraIcons.chatBubble,
      );
    }
    if (_messages.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada pesan',
        subtitle: 'Jadilah yang pertama menyapa.',
        icon: KyoraIcons.chatBubble,
      );
    }
    final announcement = _room?.isAnnouncement ?? false;
    // Semua (maks 50) dibangun sekaligus supaya lompat ke kutipan selalu bisa.
    return Align(
      alignment: Alignment.bottomCenter,
      child: SingleChildScrollView(
        controller: _scroll,
        reverse: true,
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
        child: Column(
          children: [
            for (var i = 0; i < _messages.length; i++)
              _bubble(
                _messages[i],
                mine: !announcement && _messages[i].userId == userId,
                own: _messages[i].userId == userId,
                owner: owner,
                announcement: announcement,
                showAuthor:
                    i == 0 || _messages[i - 1].userId != _messages[i].userId,
              ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(
    GlobalMessage msg, {
    required bool mine,
    required bool own,
    required bool owner,
    required bool announcement,
    required bool showAuthor,
  }) {
    final card = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * (announcement ? 1 : .76),
      ),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
      decoration: BoxDecoration(
        color: _highlight == msg.id
            ? K.tagIsi
            : mine
            ? K.pilihanBrush
            : K.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine && showAuthor)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: GestureDetector(
                      onTap: msg.userId.isEmpty
                          ? null
                          : () => openPage(
                              context,
                              PublicProfileScreen(userId: msg.userId),
                            ),
                      child: Text(
                        msg.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: msg.authorAdmin ? K.admin : K.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (warnaCentang(
                        developer: msg.authorDeveloper,
                        admin: msg.authorAdmin,
                        tag: msg.authorTag,
                        devTagStyle: msg.authorDevTagStyle,
                        adminTagStyle: msg.authorAdminTagStyle,
                      )
                      case final centang?) ...[
                    const SizedBox(width: 4),
                    Icon(KyoraIcons.verified, size: 13, color: centang),
                  ],
                  const SizedBox(width: 6),
                  LencanaLevelUser(
                    cloud: context.read<AppState>().cloud,
                    userId: msg.userId,
                    developer: msg.authorDeveloper,
                  ),
                ],
              ),
            ),
          if (msg.replyId.isNotEmpty) _quote(msg),
          for (final url in msg.images)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: GestureDetector(
                onTap: () => _viewImage(url),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Poster(url, width: 220, height: 220, label: 'Foto'),
                ),
              ),
            ),
          if (msg.sticker.isNotEmpty)
            Poster(
              msg.sticker,
              width: 128,
              height: 128,
              fit: BoxFit.contain,
              label: 'Stiker',
            ),
          if (msg.caption.isNotEmpty)
            Text(
              msg.caption,
              style: const TextStyle(
                color: K.text,
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
          const SizedBox(height: 2),
          Text(
            '${msg.edited ? 'diedit · ' : ''}${_time(msg.createdAt)}',
            style: const TextStyle(color: K.muted, fontSize: 10),
          ),
        ],
      ),
    );

    final row = Padding(
      padding: EdgeInsets.only(top: showAuthor ? 10 : 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: announcement
            ? MainAxisAlignment.center
            : mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (!mine && !announcement) ...[
            SizedBox(
              width: 32,
              child: showAuthor
                  ? GestureDetector(
                      onTap: msg.userId.isEmpty
                          ? null
                          : () => openPage(
                              context,
                              PublicProfileScreen(userId: msg.userId),
                            ),
                      child: ClipOval(
                        child: Poster(
                          msg.authorAvatar,
                          width: 32,
                          height: 32,
                          label: 'Avatar',
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: () => _actions(msg, own, owner),
              child: card,
            ),
          ),
        ],
      ),
    );

    final key = _keys.putIfAbsent(msg.id, GlobalKey.new);
    if (announcement) return KeyedSubtree(key: key, child: row);
    // Geser ke kanan untuk membalas; pesan tidak ikut terhapus.
    return Dismissible(
      key: key,
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: .25},
      confirmDismiss: (_) async {
        setState(() {
          _reply = msg;
          _edit = null;
        });
        return false;
      },
      background: Align(
        alignment: Alignment.centerLeft,
        child: Icon(KyoraIcons.reply, color: K.accent),
      ),
      child: row,
    );
  }

  Widget _quote(GlobalMessage msg) => GestureDetector(
    onTap: () => _jumpTo(msg.replyId),
    child: Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: K.elevated,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        msg.replyIsPhoto ? 'Foto' : msg.replyPreview,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: K.secondaryText, fontSize: 11.5),
      ),
    ),
  );

  void _viewImage(String url) => showDialog<void>(
    context: context,
    builder: (dialog) => GestureDetector(
      onTap: () => Navigator.pop(dialog),
      child: InteractiveViewer(child: Poster(url, fit: BoxFit.contain)),
    ),
  );

  Widget _composer(double pad) {
    final target = _edit ?? _reply;
    final waiting = _edit == null && _cooldown > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
      child: Column(
        children: [
          if (target != null)
            Row(
              children: [
                Icon(
                  _edit != null ? KyoraIcons.edit : KyoraIcons.reply,
                  size: 18,
                  color: K.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _edit != null
                        ? 'Edit pesan'
                        : '${target.authorName}: ${target.preview}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ),
                IconButton(
                  tooltip: 'Batal',
                  onPressed: () => setState(() {
                    if (_edit != null) _input.clear();
                    _edit = null;
                    _reply = null;
                  }),
                  icon: const Icon(KyoraIcons.close, size: 18),
                ),
              ],
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Tulis pesan…',
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Kirim pesan',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _sending || waiting ? null : _send,
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: K.primaryBrush,
                      shape: BoxShape.circle,
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : waiting
                        ? Text(
                            '$_cooldown',
                            style: const TextStyle(color: Colors.white),
                          )
                        : const Icon(
                            KyoraIcons.send,
                            size: 19,
                            color: Colors.white,
                          ),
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
