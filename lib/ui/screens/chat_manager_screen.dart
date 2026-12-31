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
import '../widgets/chat_manager_ui.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'global_chat_screen.dart';
import 'kyroom_screen.dart';
import 'premium_screen.dart';
import 'public_profile_screen.dart';
import 'system_screen.dart';

/// Chat Manager — port `ChatManagerScreen.kt`: cari orang, teman dan
/// permintaan, serta percakapan pribadi.
class ChatManagerScreen extends StatefulWidget {
  const ChatManagerScreen({
    super.key,
    this.embedded = false,
    this.onClose,
    this.tampilanAwal = 0,
  });
  final bool embedded;

  /// 0 = Umum, 1 = Permintaan, 2 = Teman.
  final int tampilanAwal;
  final VoidCallback? onClose;
  @override
  State<ChatManagerScreen> createState() => _ChatManagerScreenState();
}

class _ChatManagerScreenState extends State<ChatManagerScreen> {
  final _query = TextEditingController();
  final _fokusCari = FocusNode();
  final _gulir = ScrollController();
  Timer? _poll;
  List<ChatPerson> _threads = [];
  FriendState _friends = const FriendState();
  List<ChatPerson>? _results;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  /// 0 = Umum, 1 = Permintaan, 2 = Teman.
  late int _tampilan = widget.tampilanAwal;
  ChatPerson? _developer;
  int _systemUnread = 0;

  @override
  void initState() {
    super.initState();
    // Cache-first: daftar room/percakapan terakhir langsung tampil,
    // _load menyegarkannya di latar dengan merge per-id.
    final cloud = context.read<AppState>().cloud;
    _threads = cloud.cacheDaftarChat() ?? [];
    _loading = _threads.isEmpty;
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
    _fokusCari.dispose();
    _gulir.dispose();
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
      _error = _threads.isEmpty ? error : null;
      _loading = false;
    });
  }

  /// Pencarian hanya jalan saat Enter ditekan, seperti di Kotlin.
  /// Angka = ID publik persis ("1" hanya mencari ID 1, bukan 10/21/dst).
  /// Teks = @username (handle), bukan nama tampilan.
  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    setState(() => _busy = true);
    try {
      final found = await context.read<AppState>().cloud.searchPeople(query);
      if (mounted) {
        setState(() => _results = saringHasilCariOrang(found, query));
      }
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

  Future<void> _open({ChatPerson? peer}) async {
    await openPage(context, GlobalChatScreen(peer: peer), ringan: true);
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
                color: K.surface,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: const Icon(KyoraIcons.lock, color: K.gold, size: 20),
                  title: const Text(
                    'Popup chat',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Gelembung chat mengambang · khusus VIP',
                    style: TextStyle(fontSize: 11, color: K.muted),
                  ),
                  trailing: const Text(
                    'VIP',
                    style: TextStyle(
                      color: K.gold,
                      fontSize: 11,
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
                color: K.surface,
                borderRadius: BorderRadius.circular(18),
                child: SwitchListTile.adaptive(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  secondary: Icon(
                    KyoraIcons.chatBubble,
                    color: K.accent,
                    size: 19,
                  ),
                  title: const Text(
                    'Popup chat',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Gelembung chat mengambang di dalam aplikasi',
                    style: TextStyle(fontSize: 11, color: K.muted),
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

  void _pilihTampilan(int tampilan) {
    setState(() {
      _tampilan = tampilan;
      _results = null;
      _query.clear();
    });
  }

  int get _belumDibaca =>
      _systemUnread + _threads.fold<int>(0, (n, t) => n + t.unread);

  Future<void> _bacaSemua() async {
    final orang = [
      for (final t in _threads)
        if (t.unread > 0) t.id,
    ];
    if (orang.isEmpty) {
      message(context, 'Tidak ada pesan baru');
      return;
    }
    final cloud = context.read<AppState>().cloud;
    await _act(() async {
      // Membuka utas menandai pesannya terbaca.
      for (final id in orang) {
        await cloud.directMessages(id);
      }
    });
  }

  /// Tombol tulis: kembali ke atas lalu fokus ke kolom cari.
  Widget _header(double pad, double ubin) => Padding(
    padding: EdgeInsets.fromLTRB(pad, 10, pad, 6),
    child: Row(
      children: [
        UbinPesan(
          ikon: widget.embedded ? IkonPesan.tutup : IkonPesan.kembali,
          tooltip: widget.embedded ? 'Tutup' : 'Kembali',
          size: ubin,
          onTap: widget.embedded
              ? (widget.onClose ?? () => Navigator.of(context).maybePop())
              : () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              height: ubin,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: K.surfaceTint,
                borderRadius: BorderRadius.circular(ubin / 2),
              ),
              child: GestureDetector(
                onLongPress: _pengaturanChat,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GambarIkonPesan(IkonPesan.obrolan, warna: K.accent),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'Pesan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: K.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        UbinPesan(
          ikon: IkonPesan.atur,
          tooltip: 'Pengaturan chat',
          size: ubin,
          onTap: _pengaturanChat,
        ),
        const SizedBox(width: 8),
        UbinPesan(
          ikon: IkonPesan.bacaSemua,
          tooltip: 'Tandai semua dibaca',
          size: ubin,
          onTap: _bacaSemua,
        ),
        if (!widget.embedded) ...[
          const SizedBox(width: 8),
          UbinPesan(
            ikon: IkonPesan.kyroom,
            tooltip: 'Kyroom',
            size: ubin,
            onTap: () => openPage(context, const KyroomScreen()),
          ),
        ],
      ],
    ),
  );

  Widget _barisTab() {
    final teman = _tampilan == 2;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Tooltip(
            message: 'Teman',
            child: Material(
              color: teman ? K.action : K.action.withValues(alpha: .22),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _pilihTampilan(teman ? 0 : 2),
                child: SizedBox.square(
                  dimension: 50,
                  child: Center(
                    child: GambarIkonPesan(
                      IkonPesan.teman,
                      size: 26,
                      warna: teman ? Colors.white : K.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TabPesan(
              label: const ['Umum', 'Permintaan'],
              jumlah: [_belumDibaca, _friends.incoming.length],
              terpilih: _tampilan,
              onPilih: _pilihTampilan,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kolomCari() => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: _query,
      focusNode: _fokusCari,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _search(),
      onChanged: (v) {
        if (v.isEmpty) setState(() => _results = null);
      },
      decoration: InputDecoration(
        hintText: 'Cari @username atau ID',
        isDense: true,
        prefixIcon: IconButton(
          tooltip: 'Cari',
          onPressed: _search,
          icon: const GambarIkonPesan(IkonPesan.cari, size: 20, warna: K.muted),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final dimens = KyoraDimensScope.of(context);
    final pad = dimens.paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _header(pad, dimens.kompak ? 40 : 44),
                if (_busy) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            controller: _gulir,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(pad, 8, pad, 96),
                            children: [
                              _barisTab(),
                              _kolomCari(),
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
                                  : switch (_tampilan) {
                                      1 => _requestItems(),
                                      2 => _friendItems(),
                                      _ => _chatItems(),
                                    }),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ],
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
      if (staf)
        _row(
          icon: IkonPesan.sistem,
          title: 'System',
          subtitle: 'Masukan pengguna',
          unread: _systemUnread,
          onTap: () async {
            await openPage(context, const SystemScreen());
            if (mounted) await _load();
          },
        ),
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
          waktu: _waktu(person.lastAt),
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
            LencanaClanUser(p.id, tinggi: 36, sentuhMin: 36),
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

  List<Widget> _requestItems() {
    final cloud = context.read<AppState>().cloud;
    return [
      if (_friends.incoming.isEmpty && _friends.outgoing.isEmpty)
        _empty('Belum ada permintaan'),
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
    ];
  }

  List<Widget> _friendItems() {
    return [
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
      _label(results.isEmpty ? 'Tidak ada hasil' : 'Hasil'),
      for (final p in results) _searchRow(cloud, p),
    ];
  }

  Widget _searchRow(CloudApi cloud, ChatPerson p) {
    final self = context.read<AppState>().user?.id == p.id;
    final friend = p.isFriend || _friends.friends.any((f) => f.id == p.id);
    final masuk = _friends.incoming.where((f) => f.id == p.id).firstOrNull;
    final keluar = _friends.outgoing.where((f) => f.id == p.id).firstOrNull;
    final info = [
      if (p.handle.isNotEmpty) '@${p.handle}',
      if (p.publicId.isNotEmpty) 'ID ${p.publicId}',
    ].join(' · ');
    return _personRow(
      p,
      seksi: 'cari',
      subtitle: info.isEmpty ? null : info,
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
    if (body.startsWith('#stk ')) return 'Mengirim stiker';
    if (body.startsWith('#img')) return 'Foto';
    return body;
  }

  /// Jam untuk hari ini, selain itu tanggal (dd/MM/yy).
  String _waktu(int cap) {
    if (cap <= 0) return '';
    final t = DateTime.fromMillisecondsSinceEpoch(
      cap < 100000000000 ? cap * 1000 : cap,
    );
    final kini = DateTime.now();
    String dua(int v) => v.toString().padLeft(2, '0');
    if (t.year == kini.year && t.month == kini.month && t.day == kini.day) {
      return '${dua(t.hour)}:${dua(t.minute)}';
    }
    return '${dua(t.day)}/${dua(t.month)}/${dua(t.year % 100)}';
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
    child: Text(
      text,
      style: const TextStyle(
        color: K.text,
        fontSize: 13,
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
    Key? key,
    required String title,
    String? subtitle,
    String? avatar,
    String? frame,
    String userId = '',
    Color? verified,
    BingkaiTagUser? bingkai,
    Widget? lencana,
    IkonPesan? icon,
    int unread = 0,
    String waktu = '',
    VoidCallback? onTap,
    List<Widget> actions = const [],
  }) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Material(
      color: K.kartuTipis,
      borderRadius: BorderRadius.circular(18),
      // Tanpa pemotong: sayap/mahkota bingkai avatar boleh keluar kotaknya.
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
            child: Row(
              children: [
                // Ruang 64 di sekitar avatar 46 untuk ornamen bingkai.
                SizedBox.square(
                  dimension: 64,
                  child: Center(
                    child: icon != null
                        ? Container(
                            width: 46,
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: K.action.withValues(alpha: .2),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: GambarIkonPesan(
                              icon,
                              size: 24,
                              warna: K.accent,
                            ),
                          )
                        : FramedAvatar(
                            url: avatar ?? '',
                            size: 46,
                            frameId: frame ?? '',
                            badgeColor: verified,
                            userId: userId,
                          ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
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
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (lencana != null) ...[
                            const SizedBox(width: 6),
                            // Mengecil bila sempit (jendela popup chat).
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: lencana,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: unread > 0 ? K.text : K.muted,
                            fontSize: 12,
                            fontWeight: unread > 0
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (actions.isNotEmpty)
                  ...actions
                else if (waktu.isNotEmpty || unread > 0) ...[
                  const SizedBox(width: 8),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (waktu.isNotEmpty)
                        Text(
                          waktu,
                          style: const TextStyle(color: K.muted, fontSize: 11),
                        ),
                      if (unread > 0) ...[
                        const SizedBox(height: 5),
                        AngkaPesan(unread),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Saring hasil pencarian orang di Chat Manager:
/// - Angka saja (`1`, `ID 1`, `#1`) -> hanya akun dengan `publicId` persis itu.
/// - Teks / `@nama` -> hanya akun yang sudah punya `handle` (@username) cocok
///   (persis menang, jika tidak ada yang persis maka diawali kata tersebut).
///   Nama tampilan (`name`) tidak pernah dicocokkan.
List<ChatPerson> saringHasilCariOrang(List<ChatPerson> daftar, String kueri) {
  final mentah = kueri.trim().toLowerCase();
  if (mentah.isEmpty) return daftar;
  final idPublik = mentah.replaceFirst(RegExp(r'^(id\s*[:#]?\s*|#)'), '');
  if (RegExp(r'^\d{1,12}$').hasMatch(idPublik)) {
    return daftar.where((p) => p.publicId.trim() == idPublik).toList();
  }
  final handle = mentah
      .replaceFirst(RegExp(r'^@+'), '')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (handle.isEmpty) return const [];
  final persis = daftar
      .where((p) => p.handle.trim().toLowerCase() == handle)
      .toList();
  if (persis.isNotEmpty) return persis;
  return daftar
      .where((p) => p.handle.trim().toLowerCase().startsWith(handle))
      .toList();
}
