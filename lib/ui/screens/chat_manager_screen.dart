import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/cloud_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/chat_ui.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'global_chat_screen.dart';
import 'premium_screen.dart';
import 'public_profile_screen.dart';
import 'system_screen.dart';

/// Chat Manager — port `ChatManagerScreen.kt`: cari orang, teman dan
/// permintaan, room global, serta percakapan pribadi.
class ChatManagerScreen extends StatefulWidget {
  const ChatManagerScreen({super.key, this.embedded = false, this.onClose});
  final bool embedded;
  final VoidCallback? onClose;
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
  ChatPerson? _developer;
  int _systemUnread = 0;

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

    final app = context.read<AppState>();
    final staf =
        app.user != null &&
        (app.user!.isAdmin ||
            app.user!.isDeveloper ||
            AppConfig.isOwner(app.user!.email));
    // Tiap bagian berdiri sendiri: satu yang gagal tidak mengosongkan lainnya.
    await Future.wait([
      part(() async => _rooms = await cloud.globalRooms()),
      part(() async => _threads = await cloud.chatThreads()),
      part(() async => _friends = await cloud.friends()),
      if (staf)
        part(() async {
          final items = await cloud.systemFeedback();
          _systemUnread = items.where((i) => !i.isRead).length;
        }),
      if (_developer == null && !_loading)
        part(() async {
          final found = await cloud.searchPeople('gxyenndev@gmail.com');
          _developer =
              found.where((p) => p.isOwner || p.isDeveloper).firstOrNull ??
              found.firstOrNull;
        }),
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

  Future<void> _bukaProfil(ChatPerson p) async {
    await openPage(context, PublicProfileScreen(userId: p.id));
    if (mounted) await _load();
  }

  Future<void> _pengaturanChat() async {
    final app = context.read<AppState>();
    await showKyoraDialog<void>(
      context,
      judul: 'Pengaturan chat',
      labelBatal: null,
      anak: StatefulBuilder(
        builder: (context, atur) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KyoraListGroup(
              jarakBawah: 0,
              baris: [
                if (!app.premiumAccess)
                  KyoraListRow(
                    judul: 'Popup chat',
                    subjudul: 'Gelembung chat mengambang · khusus Premium',
                    ikon: KyoraIcons.lock,
                    warnaIkon: K.premiumText,
                    jenis: KyoraJenisBaris.pilihan,
                    nilai: 'Premium',
                    onTap: () {
                      Navigator.pop(context);
                      if (mounted) {
                        openPage(this.context, const PremiumScreen());
                      }
                    },
                  )
                else
                  KyoraListRow(
                    judul: 'Popup chat',
                    subjudul: 'Gelembung chat mengambang di dalam aplikasi',
                    ikon: KyoraIcons.chatBubble,
                    warnaIkon: K.accent,
                    jenis: KyoraJenisBaris.sakelar,
                    sakelar: app.chatPopupAktif,
                    onSakelar: (v) async {
                      await app.setChatPopupAktif(v);
                      atur(() {});
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _remove(ChatPerson friend) async {
    final yes = await showKyoraDialog<bool>(
      context,
      judul: 'Hapus teman?',
      isi: 'Hapus ${friend.name} dari daftar teman?',
      labelKonfirmasi: 'Hapus',
      bahaya: true,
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
      body: GlowChat(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: widget.embedded ? 'Tutup' : 'Kembali',
                      onPressed: widget.embedded
                          ? (widget.onClose ??
                                () => Navigator.of(context).maybePop())
                          : () => Navigator.of(context).maybePop(),
                      icon: Icon(
                        widget.embedded
                            ? KyoraIcons.close
                            : KyoraIcons.arrowBack,
                        color: K.accent,
                      ),
                    ),
                    Expanded(
                      child: KyoraKolom(
                        controller: _query,
                        hint: 'Cari',
                        ikonAwal: KyoraIcons.search,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        onChanged: (v) {
                          if (v.isEmpty) setState(() => _results = null);
                        },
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
                        backgroundColor: K.danger,
                        textColor: K.onDanger,
                        label: Text('${_friends.incoming.length}'),
                        child: Icon(
                          _friendsTab
                              ? KyoraIcons.chatBubble
                              : KyoraIcons.groups,
                          color: K.accent,
                        ),
                      ),
                    ),
                    if (!widget.embedded)
                      IconButton(
                        tooltip: 'Pengaturan chat',
                        onPressed: _pengaturanChat,
                        icon: Icon(KyoraIcons.settings, color: K.accent),
                      ),
                  ],
                ),
              ),
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: _loading
                    ? ListView(
                        padding: EdgeInsets.fromLTRB(pad, 8, pad, 24),
                        children: const [
                          Skeleton(height: 72, radius: K.radiusBaris),
                          SizedBox(height: 8),
                          Skeleton(height: 72, radius: K.radiusBaris),
                          SizedBox(height: 8),
                          Skeleton(height: 72, radius: K.radiusBaris),
                        ],
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(pad, 8, pad, 24),
                          children: [
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Icon(
                                      KyoraIcons.cloudOff,
                                      size: 16,
                                      color: K.dangerText,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: const TextStyle(
                                          color: K.danger,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ),
                                    KyoraTombol(
                                      label: 'Coba lagi',
                                      ikon: KyoraIcons.refresh,
                                      jenis: KyoraJenisTombol.teks,
                                      onTap: _load,
                                    ),
                                  ],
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
      ),
    );
  }

  List<Widget> _chatItems() {
    final app = context.read<AppState>();
    final staf =
        app.user != null &&
        (app.user!.isAdmin ||
            app.user!.isDeveloper ||
            AppConfig.isOwner(app.user!.email));
    final dev = _developer;
    final sudahAdaDev = dev == null || _threads.any((t) => t.id == dev.id);
    return [
      if (_friends.incoming.isNotEmpty)
        _row(
          icon: KyoraIcons.groups,
          title: '${_friends.incoming.length} permintaan teman',
          onTap: () => setState(() => _friendsTab = true),
        ),
      if (staf) ...[
        _label('Sistem'),
        _row(
          icon: KyoraIcons.campaign,
          title: 'System',
          subtitle: 'Masukan pengguna',
          unread: _systemUnread,
          onTap: () async {
            await openPage(context, const SystemScreen());
            if (mounted) await _load();
          },
        ),
      ],
      _label('Global'),
      if (_rooms.isEmpty) _empty('Belum ada room'),
      for (final room in _rooms)
        _row(
          icon: room.isAnnouncement
              ? KyoraIcons.campaign
              : KyoraIcons.chatBubble,
          title: room.name,
          subtitle: room.isAnnouncement
              ? 'Kabar resmi'
              : 'Ngobrol bareng semua',
          unread: room.unread,
          onTap: () => _open(roomId: room.id),
        ),
      _label('Pesan'),
      if (dev != null && !sudahAdaDev)
        _personRow(
          dev,
          subtitle: dev.isFriend ? 'Ketuk untuk chat' : 'Developer Utama',
          onTap: dev.isFriend ? () => _open(peer: dev) : () => _bukaProfil(dev),
        ),
      if (_threads.isEmpty && dev == null) _empty('Belum ada pesan'),
      for (final person in _threads)
        _personRow(
          person,
          subtitle: _summary(person.last),
          unread: person.unread,
          onTap: () => _open(peer: person),
        ),
    ];
  }

  Color? _centang(ChatPerson p) => warnaCentang(
    developer: p.isDeveloper || p.isOwner,
    admin: p.role == 'admin',
    premium: p.premium,
    tag: p.tag,
    devTagStyle: p.devTagStyle,
    adminTagStyle: p.adminTagStyle,
  );

  Widget _personRow(
    ChatPerson p, {
    String? subtitle,
    int unread = 0,
    VoidCallback? onTap,
    List<Widget> actions = const [],
  }) => _row(
    avatar: p.avatar,
    frame: p.avatarFrame,
    userId: p.id,
    verified: _centang(p),
    bingkai: bingkaiCentangUntuk(
      developer: p.isDeveloper || p.isOwner,
      admin: p.role == 'admin',
      tag: p.tag,
      devTagStyle: p.devTagStyle,
      adminTagStyle: p.adminTagStyle,
    ),
    lencana: LencanaPeranUser(
      developer: p.isDeveloper || p.isOwner,
      admin: p.role == 'admin',
      tag: p.tag,
      devTagStyle: p.devTagStyle,
      adminTagStyle: p.adminTagStyle,
      fontSize: 11,
    ),
    title: p.name,
    subtitle: subtitle,
    unread: unread,
    onTap: onTap,
    actions: actions,
  );

  List<Widget> _friendItems() {
    final cloud = context.read<AppState>().cloud;
    return [
      if (_friends.incoming.isNotEmpty) _label('Permintaan masuk'),
      for (final p in _friends.incoming)
        _personRow(
          p,
          subtitle: 'Ingin berteman',
          onTap: () => _bukaProfil(p),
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
        _personRow(
          p,
          subtitle: 'Menunggu',
          onTap: () => _bukaProfil(p),
          actions: [
            _button('Batal', () => _act(() => cloud.cancelFriend(p.requestId))),
          ],
        ),
      _label('Teman · ${_friends.friends.length}'),
      if (_friends.friends.isEmpty) _empty('Belum ada teman'),
      for (final p in _friends.friends)
        _personRow(
          p,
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
      for (final p in results) _searchRow(cloud, p),
    ];
  }

  Widget _searchRow(CloudApi cloud, ChatPerson p) {
    final self = context.read<AppState>().user?.id == p.id;
    final friend = p.isFriend || _friends.friends.any((f) => f.id == p.id);
    final masuk = _friends.incoming.where((f) => f.id == p.id).firstOrNull;
    final keluar = _friends.outgoing.where((f) => f.id == p.id).firstOrNull;
    return _personRow(
      p,
      subtitle: p.publicId.isEmpty ? null : 'ID ${p.publicId}',
      onTap: () {
        if (friend) {
          _open(peer: p);
        } else {
          _bukaProfil(p);
        }
      },
      actions: [
        if (!self && !friend && masuk != null) ...[
          _button(
            'Terima',
            () => _act(() => cloud.decideFriend(masuk.requestId, true)),
          ),
          _button(
            'Tolak',
            () => _act(() => cloud.decideFriend(masuk.requestId, false)),
          ),
        ],
        if (!self && !friend && masuk == null && keluar != null)
          _button(
            'Batal',
            () => _act(() => cloud.cancelFriend(keluar.requestId)),
          ),
        if (!self && !friend && masuk == null && keluar == null)
          _button('Tambah', () => _act(() => cloud.requestFriend(p.id))),
      ],
    );
  }

  String _summary(String body) {
    if (body.startsWith('#stk ')) return 'Stiker';
    if (body.startsWith('#img')) return 'Foto';
    return body;
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(text, style: KyoraTeks.judulSeksi),
  );

  Widget _empty(String text) => Padding(
    padding: const EdgeInsets.all(8),
    child: Row(
      children: [
        Icon(KyoraIcons.chatBubble, size: 16, color: K.accentText),
        const SizedBox(width: 8),
        Text(text, style: KyoraTeks.caption),
      ],
    ),
  );

  Widget _button(String label, VoidCallback onTap) {
    final warna = switch (label) {
      'Terima' => K.successText,
      'Hapus' || 'Tolak' => K.dangerText,
      _ => K.accentText,
    };
    return TextButton.icon(
      onPressed: _busy ? null : onTap,
      style: TextButton.styleFrom(
        foregroundColor: warna,
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      icon: Icon(
        switch (label) {
          'Terima' => KyoraIcons.checkCircle,
          'Hapus' => KyoraIcons.deleteSweep,
          'Tambah' => KyoraIcons.plus,
          _ => KyoraIcons.close,
        },
        size: 15,
        color: warna,
      ),
      label: Text(label),
    );
  }

  Widget _row({
    required String title,
    String? subtitle,
    String? avatar,
    String? frame,
    String userId = '',
    Color? verified,
    BingkaiTagUser? bingkai,
    Widget? lencana,
    IconData? icon,
    int unread = 0,
    VoidCallback? onTap,
    List<Widget> actions = const [],
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Material(
      color: K.surface1,
      borderRadius: BorderRadius.circular(K.radiusBaris),
      // Tanpa clip: bingkai avatar boleh meluber dari baris.
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(K.radiusBaris),
        ),
        minTileHeight: 56,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: onTap,
        leading: icon != null
            ? Icon(icon, color: K.accent)
            : FramedAvatar(
                url: avatar ?? '',
                size: 44,
                frameId: frame ?? '',
                badgeColor: verified,
                userId: userId,
              ),
        title: Row(
          children: [
            Flexible(
              child: NamaBercentangUser(
                nama: title,
                centang: verified,
                bingkai: bingkai,
                avatarFrame: frame ?? '',
                warna: K.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (lencana != null) ...[const SizedBox(width: 6), lencana],
          ],
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KyoraTeks.caption,
              ),
        trailing: actions.isNotEmpty
            ? Row(mainAxisSize: MainAxisSize.min, children: actions)
            : unread > 0
            ? Badge(
                backgroundColor: K.accent,
                textColor: K.onAccent,
                label: Text(unread > 9 ? '9+' : '$unread'),
              )
            : null,
      ),
    ),
  );
}
