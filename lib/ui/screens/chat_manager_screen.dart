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
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/profile_backdrop.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'global_chat_screen.dart';
import 'premium_screen.dart';
import 'public_profile_screen.dart';
import 'system_screen.dart';

/// Pesan — daftar percakapan gaya foto: judul besar, kolom cari pill,
/// tab pill Umum/Permintaan, baris kartu radius 28 (avatar, nama,
/// pratinjau, tanggal, badge belum dibaca), FAB pill ungu.
/// Logika datanya port `ChatManagerScreen.kt`: cari orang, teman dan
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
  final _cariFokus = FocusNode();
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
    // Cache-first: daftar room/percakapan terakhir langsung tampil,
    // _load menyegarkannya di latar dengan merge per-id.
    final cloud = context.read<AppState>().cloud;
    _rooms = cloud.cacheDaftarRoom() ?? [];
    _threads = cloud.cacheDaftarChat() ?? [];
    _loading = _rooms.isEmpty && _threads.isEmpty;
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
    _cariFokus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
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
    if (!mounted || !cloud.ruangCacheSama(uid, generasi)) return;
    setState(() {
      // Galat latar tidak menimpa daftar cache yang sedang tampil.
      _error = (_rooms.isEmpty && _threads.isEmpty) ? error : null;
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
            if (!app.premiumAccess)
              Material(
                color: kartuFotoDalam,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: const Icon(KyoraIcons.lock, color: K.gold, size: 22),
                  title: const Text(
                    'Popup chat',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: const Text(
                    'Gelembung chat mengambang · khusus Premium',
                    style: TextStyle(fontSize: 12.5, color: mutedFoto),
                  ),
                  trailing: const Text(
                    'Premium',
                    style: TextStyle(
                      color: K.gold,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    if (mounted) {
                      openPage(this.context, const PremiumScreen());
                    }
                  },
                ),
              )
            else
              Material(
                color: kartuFotoDalam,
                borderRadius: BorderRadius.circular(24),
                child: SwitchListTile.adaptive(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  secondary: Icon(
                    KyoraIcons.chatBubble,
                    color: K.accent,
                    size: 22,
                  ),
                  title: const Text(
                    'Popup chat',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: const Text(
                    'Gelembung chat mengambang di dalam aplikasi',
                    style: TextStyle(fontSize: 12.5, color: mutedFoto),
                  ),
                  value: app.chatPopupAktif,
                  onChanged: (v) async {
                    await app.setChatPopupAktif(v);
                    atur(() {});
                  },
                ),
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

  int get _belumDibaca =>
      _rooms.fold(0, (a, r) => a + r.unread) +
      _threads.fold(0, (a, t) => a + t.unread);

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: widget.embedded ? null : _fab(),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.embedded)
              // Jendela popup mini: header ringkas satu baris supaya
              // daftar tetap kebagian ruang (judul besar + subjudul
              // membuat kolom overflow di tinggi jendela kecil).
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 4, pad, 0),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Pesan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: K.text,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    TombolIkonBulatFoto(
                      ikon: KyoraIcons.close,
                      tooltip: 'Tutup',
                      ukuran: 40,
                      onTap:
                          widget.onClose ??
                          () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              )
            else
              HeaderFoto(
                judul: 'Pesan',
                subjudul: _belumDibaca > 0
                    ? '$_belumDibaca pesan belum dibaca'
                    : 'Ngobrol bareng teman & komunitas',
                onKembali: widget.embedded
                    ? (widget.onClose ?? () => Navigator.of(context).maybePop())
                    : () => Navigator.of(context).maybePop(),
                aksi: [
                  if (!widget.embedded)
                    TombolIkonBulatFoto(
                      ikon: KyoraIcons.settings,
                      tooltip: 'Pengaturan chat',
                      ukuran: 46,
                      onTap: _pengaturanChat,
                    ),
                ],
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 6, pad, 0),
              child: _kolomCari(),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 14, pad, 0),
              child: _tabPil(),
            ),
            if (_busy)
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(50),
                  child: const LinearProgressIndicator(minHeight: 3),
                ),
              ),
            Expanded(
              child: _loading
                  ? ListView(
                      padding: EdgeInsets.fromLTRB(pad, 20, pad, 28),
                      children: const [KyoraUserListSkeleton(count: 6)],
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          4,
                          pad,
                          widget.embedded ? 28 : 110,
                        ),
                        children: [
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: KartuFoto(
                                radius: radiusFotoDalam,
                                padding: const EdgeInsets.all(18),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: K.rose,
                                    fontSize: 13.5,
                                  ),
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

  /// Kolom cari pill solid; pencarian jalan saat Enter/ikon ditekan.
  Widget _kolomCari() => TextField(
    controller: _query,
    focusNode: _cariFokus,
    textInputAction: TextInputAction.search,
    style: const TextStyle(fontSize: 15, color: K.text),
    onSubmitted: (_) => _search(),
    onChanged: (v) {
      if (v.isEmpty) setState(() => _results = null);
    },
    decoration: InputDecoration(
      hintText: 'Cari nama atau ID…',
      hintStyle: const TextStyle(color: mutedFoto, fontSize: 15),
      filled: true,
      fillColor: kartuFoto,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      prefixIcon: IconButton(
        tooltip: 'Cari',
        onPressed: _search,
        icon: const Icon(KyoraIcons.search, size: 22, color: mutedFoto),
      ),
      suffixIcon: _results == null && _query.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Bersihkan pencarian',
              onPressed: () => setState(() {
                _query.clear();
                _results = null;
              }),
              icon: const Icon(KyoraIcons.close, size: 20, color: mutedFoto),
            ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(50),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(50),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(50),
        borderSide: BorderSide(color: K.accent.withValues(alpha: 0.55)),
      ),
    ),
  );

  /// Tab pill Umum/Permintaan dalam wadah solid; aktif gradasi ungu,
  /// Permintaan membawa badge jumlah permintaan masuk.
  Widget _tabPil() => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: kartuFoto,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      children: [
        _segmenTab(
          label: 'Umum',
          aktif: !_friendsTab && _results == null,
          onTap: () => setState(() {
            _friendsTab = false;
            _results = null;
            _query.clear();
          }),
        ),
        _segmenTab(
          label: 'Permintaan',
          aktif: _friendsTab && _results == null,
          badge: _friends.incoming.length,
          onTap: () => setState(() {
            _friendsTab = true;
            _results = null;
            _query.clear();
          }),
        ),
      ],
    ),
  );

  Widget _segmenTab({
    required String label,
    required bool aktif,
    int badge = 0,
    required VoidCallback onTap,
  }) => Expanded(
    child: TekanFoto(
      onTap: onTap,
      label: label,
      child: AnimatedContainer(
        duration: durasiFoto(context),
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(minHeight: 46),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          gradient: aktif ? gradasiFoto : null,
          borderRadius: BorderRadius.circular(50),
          boxShadow: aktif ? K.bayanganAksen : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: aktif ? Colors.white : mutedFoto,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (badge > 0) ...[
              const SizedBox(width: 7),
              Container(
                constraints: const BoxConstraints(minWidth: 22),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: aktif ? K.gold : K.rose,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  badge > 9 ? '9+' : '$badge',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: aktif ? K.latarBawah : Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  /// FAB pill ungu: mulai pesan baru = fokus ke pencarian orang.
  Widget _fab() => TekanFoto(
    label: 'Pesan baru',
    onTap: () {
      setState(() => _friendsTab = false);
      _cariFokus.requestFocus();
    },
    child: Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        gradient: gradasiFoto,
        borderRadius: BorderRadius.circular(50),
        boxShadow: K.bayanganAksen,
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(KyoraIcons.edit, size: 21, color: Colors.white),
          SizedBox(width: 9),
          Text(
            'Pesan baru',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );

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
          subtitle: 'Ketuk untuk meninjau',
          unread: _friends.incoming.length,
          onTap: () => setState(() => _friendsTab = true),
        ),
      if (staf) ...[
        _label('Sistem'),
        _row(
          icon: KyoraIcons.campaign,
          title: 'Sistem',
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
          key: ValueKey('room-${room.id}'),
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
      _label('Pesan pribadi'),
      if (dev != null && !sudahAdaDev)
        _personRow(
          dev,
          seksi: 'dev',
          subtitle: dev.isFriend ? 'Ketuk untuk chat' : 'Developer Utama',
          onTap: dev.isFriend ? () => _open(peer: dev) : () => _bukaProfil(dev),
        ),
      if (_threads.isEmpty && dev == null) _empty('Belum ada pesan'),
      for (final person in _threads)
        _personRow(
          person,
          seksi: 'thread',
          subtitle: _summary(person.last),
          unread: person.unread,
          waktu: _tanggal(person.lastAt),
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
    String seksi = 'orang',
    String? subtitle,
    int unread = 0,
    String waktu = '',
    VoidCallback? onTap,
    List<Widget> actions = const [],
  }) => _row(
    key: ValueKey('$seksi-${p.id}'),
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
    // Peran + badge clan dari store (payload daftar chat/teman tidak
    // membawa field clan, persis Kotlin yang membaca LencanaClanStore).
    lencana: ValueListenableBuilder(
      valueListenable: lencanaClan,
      builder: (_, peta, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LencanaPeranUser(
            developer: p.isDeveloper || p.isOwner,
            admin: p.role == 'admin',
            tag: p.tag,
            devTagStyle: p.devTagStyle,
            adminTagStyle: p.adminTagStyle,
            fontSize: 9.5,
          ),
          if (peta.containsKey(p.id)) ...[
            const SizedBox(width: 5),
            LencanaClanUser(p.id, tinggi: 30, sentuhMin: 30),
          ],
        ],
      ),
    ),
    title: p.name,
    subtitle: subtitle,
    unread: unread,
    waktu: waktu,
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
          seksi: 'masuk',
          subtitle: 'Ingin berteman',
          onTap: () => _bukaProfil(p),
          actions: [
            _button(
              'Terima',
              () => _act(() => cloud.decideFriend(p.requestId, true)),
              utama: true,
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
          seksi: 'keluar',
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
          seksi: 'teman',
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
      _label(results.isEmpty ? 'Tidak ada hasil' : 'Hasil pencarian'),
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
      seksi: 'cari',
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
            utama: true,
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
          _button(
            'Tambah',
            () => _act(() => cloud.requestFriend(p.id)),
            utama: true,
          ),
      ],
    );
  }

  String _summary(String body) {
    if (body.startsWith('#stk ')) return 'Stiker';
    if (body.startsWith('#img')) return 'Foto';
    return body;
  }

  /// Tanggal pesan terakhir: jam hari ini, "Kemarin", atau `12 Des`.
  /// `last_at` bisa detik atau milidetik epoch tergantung payload.
  String _tanggal(int lastAt) {
    if (lastAt <= 0) return '';
    final ms = lastAt < 100000000000 ? lastAt * 1000 : lastAt;
    final waktu = DateTime.fromMillisecondsSinceEpoch(ms);
    final kini = DateTime.now();
    final hariIni = DateTime(kini.year, kini.month, kini.day);
    final hari = DateTime(waktu.year, waktu.month, waktu.day);
    if (hari == hariIni) {
      final jam = waktu.hour.toString().padLeft(2, '0');
      final menit = waktu.minute.toString().padLeft(2, '0');
      return '$jam.$menit';
    }
    if (hari == hariIni.subtract(const Duration(days: 1))) return 'Kemarin';
    const bulan = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final tahun = waktu.year == kini.year ? '' : ' ${waktu.year}';
    return '${waktu.day} ${bulan[waktu.month - 1]}$tahun';
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 12),
    child: LabelKapitalFoto(text),
  );

  Widget _empty(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: KartuFoto(
      radius: radiusFotoDalam,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      child: Center(
        child: Text(
          text,
          style: const TextStyle(color: mutedFoto, fontSize: 13.5),
        ),
      ),
    ),
  );

  Widget _button(String label, VoidCallback onTap, {bool utama = false}) =>
      TekanFoto(
        label: label,
        onTap: _busy ? null : onTap,
        child: AnimatedOpacity(
          opacity: _busy ? 0.5 : 1,
          duration: durasiFoto(context),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              gradient: utama ? gradasiFoto : null,
              color: utama ? null : kartuFotoDalam,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: utama ? Colors.white : K.secondaryText,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );

  /// Baris percakapan kartu radius 28: avatar/ikon, nama + lencana,
  /// pratinjau, tanggal & badge belum dibaca di kanan.
  Widget _row({
    Key? key,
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
    String waktu = '',
    VoidCallback? onTap,
    List<Widget> actions = const [],
  }) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 10),
    child: KartuFoto(
      radius: radiusFotoDalam,
      warna: unread > 0 ? kartuFotoDalam : kartuFoto,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      label: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null)
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: gradasiFoto,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(icon, color: Colors.white, size: 26),
                )
              else
                FramedAvatar(
                  url: avatar ?? '',
                  size: 56,
                  frameId: frame ?? '',
                  badgeColor: verified,
                  userId: userId,
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: NamaBercentangUser(
                            nama: title,
                            centang: verified,
                            bingkai: bingkai,
                            avatarFrame: frame ?? '',
                            warna: K.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (lencana != null) ...[
                          const SizedBox(width: 6),
                          Flexible(child: lencana),
                        ],
                      ],
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: unread > 0 ? K.secondaryText : mutedFoto,
                          fontSize: 13.5,
                          fontWeight: unread > 0
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (waktu.isNotEmpty || unread > 0) ...[
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (waktu.isNotEmpty)
                      Text(
                        waktu,
                        style: TextStyle(
                          color: unread > 0 ? K.accent : mutedFoto,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (unread > 0) ...[
                      const SizedBox(height: 6),
                      Container(
                        constraints: const BoxConstraints(minWidth: 24),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          gradient: gradasiFoto,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          unread > 99 ? '99+' : '$unread',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ],
        ],
      ),
    ),
  );
}
