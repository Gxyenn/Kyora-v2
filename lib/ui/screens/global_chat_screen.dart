import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Chat Global — port `GlobalChatScreen.kt`.
class GlobalChatScreen extends StatefulWidget {
  const GlobalChatScreen({super.key});
  @override
  State<GlobalChatScreen> createState() => _GlobalChatScreenState();
}

class _GlobalChatScreenState extends State<GlobalChatScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _poll;
  List<GlobalRoom> _rooms = [];
  List<GlobalMessage> _messages = [];
  String? _roomId;
  String? _error;
  bool _loadingRooms = true;
  bool _loadingMessages = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _loadRooms();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && _roomId != null && !_loadingMessages) {
        _loadMessages(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRooms() async {
    setState(() {
      _loadingRooms = true;
      _error = null;
    });
    try {
      final rooms = await context.read<AppState>().cloud.globalRooms();
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _loadingRooms = false;
        _roomId = rooms.isNotEmpty ? rooms.first.id : null;
      });
      if (_roomId != null) await _loadMessages();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loadingRooms = false;
      });
    }
  }

  Future<void> _loadMessages({bool silent = false}) async {
    final roomId = _roomId;
    if (roomId == null) return;
    if (!silent) {
      setState(() {
        _loadingMessages = true;
        _error = null;
        _messages = [];
      });
    }
    try {
      final cloud = context.read<AppState>().cloud;
      final list = await cloud.globalMessages(roomId);
      if (!mounted || _roomId != roomId) return;
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      setState(() {
        _messages = list;
        _loadingMessages = false;
      });
      unawaited(cloud.markGlobalRead(roomId).then((_) {}, onError: (_) {}));
      if (!silent) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!silent) _error = friendlyError(e);
        _loadingMessages = false;
      });
    }
  }

  void _toBottom() {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final roomId = _roomId;
    if (text.isEmpty || roomId == null || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<AppState>().cloud.sendGlobalMessage(roomId, text);
      _input.clear();
      if (mounted) setState(() => _sending = false);
      await _loadMessages(silent: true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom());
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    }
  }

  void _pilihRoom(GlobalRoom room) {
    if (_roomId == room.id) return;
    setState(() => _roomId = room.id);
    _loadMessages();
  }

  String _namaRoom() {
    for (final room in _rooms) {
      if (room.id == _roomId) return room.name;
    }
    return 'Room komunitas Kyora';
  }

  String _waktu(int millis) {
    if (millis <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    final jam = d.hour.toString().padLeft(2, '0');
    final menit = d.minute.toString().padLeft(2, '0');
    final now = DateTime.now();
    final samaHari =
        d.year == now.year && d.month == now.month && d.day == now.day;
    return samaHari ? '$jam:$menit' : '${d.day}/${d.month} $jam:$menit';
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
              padding: EdgeInsets.fromLTRB(pad, 10, pad, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back_rounded, color: K.text),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Obrolan global',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          _namaRoom(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_rooms.isNotEmpty)
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  itemCount: _rooms.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final room = _rooms[i];
                    final selected = room.id == _roomId;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _pilihRoom(room),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected ? K.pilihanBrush : K.elevated,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          room.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? K.text : K.secondaryText,
                            fontSize: 12,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            Expanded(child: _buildMessages()),
            _buildInput(pad),
          ],
        ),
      ),
    );
  }

  Widget _buildMessages() {
    if (_loadingRooms || _loadingMessages) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return StatusPanel(title: _error!, onRetry: _loadRooms);
    }
    if (_roomId == null || _rooms.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada room',
        subtitle: 'Room obrolan global belum tersedia saat ini.',
        icon: Icons.forum_outlined,
      );
    }
    if (_messages.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada pesan',
        subtitle: 'Mulai percakapan dengan mengirim pesan pertama.',
        icon: Icons.chat_bubble_outline_rounded,
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      itemCount: _messages.length,
      itemBuilder: (context, i) {
        final msg = _messages[i];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Poster(msg.authorAvatar, width: 34, height: 34, label: 'Avatar'),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: K.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              msg.authorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: msg.authorAdmin ? K.admin : K.text,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (msg.authorAdmin) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.verified_rounded,
                              size: 13,
                              color: K.admin,
                            ),
                          ],
                          const SizedBox(width: 6),
                          Text(
                            _waktu(msg.createdAt),
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        msg.deleted ? 'Pesan ini sudah dihapus.' : msg.body,
                        style: TextStyle(
                          color: msg.deleted ? K.muted : K.text,
                          fontSize: 13.5,
                          height: 1.4,
                          fontStyle: msg.deleted
                              ? FontStyle.italic
                              : FontStyle.normal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInput(double pad) {
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: const InputDecoration(
                hintText: 'Tulis pesan…',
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
              onTap: _sending ? null : _send,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: K.primaryBrush,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.send_rounded,
                        size: 19,
                        color: Colors.white,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
