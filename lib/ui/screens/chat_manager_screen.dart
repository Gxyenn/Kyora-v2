import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'global_chat_screen.dart';

/// Chat Manager — port `ChatManagerScreen.kt`: cari orang, teman dan
/// permintaan, room global, serta percakapan pribadi.
class ChatManagerScreen extends StatefulWidget {
  const ChatManagerScreen({super.key});
  @override
  State<ChatManagerScreen> createState() => _ChatManagerScreenState();
}

class _ChatManagerScreenState extends State<ChatManagerScreen> {
  final _query = TextEditingController();
  Timer? _poll;
  List<GlobalRoom> _rooms = [];
  List<ChatPerson> _threads = [];
  FriendState _friends = const FriendState();
  List<ChatPerson>? _results;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _friendsTab = false;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (mounted &&
          (state == null || state == AppLifecycleState.resumed) &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        _load();
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    String? error;
    Future<void> part(Future<void> Function() run) async {
      try {
        await run();
      } catch (e) {
        error = friendlyError(e);
      }
    }

    // Tiap bagian berdiri sendiri: satu yang gagal tidak mengosongkan lainnya.
    await Future.wait([
      part(() async => _rooms = await cloud.globalRooms()),
      part(() async => _threads = await cloud.chatThreads()),
      part(() async => _friends = await cloud.friends()),
    ]);
    if (!mounted) return;
    setState(() {
      _error = error;
      _loading = false;
    });
  }

  /// Pencarian hanya jalan saat Enter ditekan, seperti di Kotlin.
  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    setState(() => _busy = true);
    try {
      final found = await context.read<AppState>().cloud.searchPeople(query);
      if (mounted) setState(() => _results = found);
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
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

  Future<void> _open({String? roomId, ChatPerson? peer}) async {
    await openPage(context, GlobalChatScreen(roomId: roomId, peer: peer));
    if (mounted) await _load();
  }

  Future<void> _remove(ChatPerson friend) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Hapus teman?'),
        content: Text('Hapus ${friend.name} dari daftar teman?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text(
              'Hapus',
              style: TextStyle(color: K.destructive),
            ),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _act(() => cloud.removeFriend(friend.requestId));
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
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back_rounded, color: K.accent),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _query,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _search(),
                      onChanged: (v) {
                        if (v.isEmpty) setState(() => _results = null);
                      },
                      decoration: InputDecoration(
                        hintText: 'Cari',
                        isDense: true,
                        prefixIcon: IconButton(
                          tooltip: 'Cari',
                          onPressed: _search,
                          icon: const Icon(Icons.search_rounded, size: 20),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _friendsTab ? 'Percakapan' : 'Teman',
                    onPressed: () => setState(() {
                      _friendsTab = !_friendsTab;
                      _results = null;
                      _query.clear();
                    }),
                    icon: Badge(
                      isLabelVisible: _friends.incoming.isNotEmpty,
                      backgroundColor: K.rose,
                      label: Text('${_friends.incoming.length}'),
                      child: Icon(
                        _friendsTab
                            ? Icons.chat_bubble_rounded
                            : Icons.group_rounded,
                        color: K.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(pad, 8, pad, 24),
                        children: [
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: K.rose,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ...(_results != null
                              ? _searchItems()
                              : _friendsTab
                              ? _friendItems()
                              : _chatItems()),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _chatItems() => [
    if (_friends.incoming.isNotEmpty)
      _row(
        icon: Icons.group_rounded,
        title: '${_friends.incoming.length} permintaan teman',
        onTap: () => setState(() => _friendsTab = true),
      ),
    _label('Global'),
    for (final room in _rooms)
      _row(
        icon: room.isAnnouncement
            ? Icons.campaign_rounded
            : Icons.chat_bubble_rounded,
        title: room.name,
        subtitle: room.isAnnouncement
            ? 'Kabar resmi'
            : 'Ngobrol bareng semua',
        unread: room.unread,
        onTap: () => _open(roomId: room.id),
      ),
    _label('Pesan'),
    if (_threads.isEmpty) _empty('Belum ada pesan'),
    for (final person in _threads)
      _row(
        avatar: person.avatar,
        title: person.name,
        subtitle: _summary(person.last),
        unread: person.unread,
        onTap: () => _open(peer: person),
      ),
  ];

  List<Widget> _friendItems() {
    final cloud = context.read<AppState>().cloud;
    return [
      if (_friends.incoming.isNotEmpty) _label('Permintaan masuk'),
      for (final p in _friends.incoming)
        _row(
          avatar: p.avatar,
          title: p.name,
          subtitle: 'Ingin berteman',
          actions: [
            _button(
              'Terima',
              () => _act(() => cloud.decideFriend(p.requestId, true)),
            ),
            _button(
              'Tolak',
              () => _act(() => cloud.decideFriend(p.requestId, false)),
            ),
          ],
        ),
      if (_friends.outgoing.isNotEmpty) _label('Terkirim'),
      for (final p in _friends.outgoing)
        _row(
          avatar: p.avatar,
          title: p.name,
          subtitle: 'Menunggu',
          actions: [
            _button(
              'Batal',
              () => _act(() => cloud.cancelFriend(p.requestId)),
            ),
          ],
        ),
      _label('Teman · ${_friends.friends.length}'),
      if (_friends.friends.isEmpty) _empty('Belum ada teman'),
      for (final p in _friends.friends)
        _row(
          avatar: p.avatar,
          title: p.name,
          subtitle: 'Ketuk untuk chat',
          onTap: () => _open(peer: p),
          actions: [_button('Hapus', () => _remove(p))],
        ),
    ];
  }

  List<Widget> _searchItems() {
    final cloud = context.read<AppState>().cloud;
    final results = _results!;
    return [
      _label(results.isEmpty ? 'Tidak ada hasil' : 'Hasil'),
      for (final p in results) _searchRow(cloud.requestFriend, p),
    ];
  }

  Widget _searchRow(Future<void> Function(String) request, ChatPerson p) {
    final friend = p.isFriend || _friends.friends.any((f) => f.id == p.id);
    final pending =
        _friends.outgoing.any((f) => f.id == p.id) ||
        _friends.incoming.any((f) => f.id == p.id);
    return _row(
      avatar: p.avatar,
      title: p.name,
      subtitle: p.publicId.isEmpty ? null : 'ID ${p.publicId}',
      onTap: friend ? () => _open(peer: p) : null,
      actions: [
        if (!friend && pending)
          _button('Lihat', () {
            setState(() {
              _results = null;
              _friendsTab = true;
              _query.clear();
            });
          }),
        if (!friend && !pending)
          _button('Tambah', () => _act(() => request(p.id))),
      ],
    );
  }

  String _summary(String body) {
    if (body.startsWith('#stk ')) return 'Stiker';
    if (body.startsWith('#img')) return 'Foto';
    return body;
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
    child: Text(
      text,
      style: const TextStyle(
        color: K.text,
        fontSize: 16,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  Widget _empty(String text) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(text, style: const TextStyle(color: K.muted, fontSize: 12)),
  );

  Widget _button(String label, VoidCallback onTap) =>
      TextButton(onPressed: _busy ? null : onTap, child: Text(label));

  Widget _row({
    required String title,
    String? subtitle,
    String? avatar,
    IconData? icon,
    int unread = 0,
    VoidCallback? onTap,
    List<Widget> actions = const [],
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        minTileHeight: 72,
        onTap: onTap,
        leading: icon != null
            ? Icon(icon, color: K.accent)
            : ClipOval(
                child: Poster(
                  avatar ?? '',
                  width: 46,
                  height: 46,
                  label: 'Avatar',
                ),
              ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
        trailing: actions.isNotEmpty
            ? Row(mainAxisSize: MainAxisSize.min, children: actions)
            : unread > 0
            ? Badge(
                backgroundColor: K.action,
                label: Text(unread > 9 ? '9+' : '$unread'),
              )
            : null,
      ),
    ),
  );
}
