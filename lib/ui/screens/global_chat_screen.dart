import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/cache_swr.dart';
import '../../data/clan.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../data/cloud_api.dart';
import '../../data/kata_kasar.dart';
import '../../data/media_upload.dart' show urlGif;
import '../../data/push_service.dart';
import '../theme.dart';
import 'clan_subscreens.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_ui.dart';
import '../widgets/chat_extras.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/gift_card.dart';
import '../widgets/level.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/warna_nama.dart';
import '../kyora_icons.dart';
import 'public_profile_screen.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';

/// Chat Global — port `GlobalChatScreen.kt`.
///
/// Pesan sendiri di kanan, geser untuk membalas, tekan lama untuk aksi, ketuk
/// kutipan untuk melompat ke pesan asal. Pengumuman hanya ditulis Developer
/// Utama. Semua izin tetap ditegakkan server.
class GlobalChatScreen extends StatefulWidget {
  const GlobalChatScreen({super.key, this.roomId, this.peer, this.pesanAwal});

  /// Room yang langsung dibuka; `null` = room percakapan pertama.
  final String? roomId;

  /// Diisi untuk chat pribadi dengan seorang teman.
  final ChatPerson? peer;

  /// Pesan tujuan lompatan dari notifikasi.
  final String? pesanAwal;

  @override
  State<GlobalChatScreen> createState() => _GlobalChatScreenState();
}

class _GlobalChatScreenState extends State<GlobalChatScreen> {
  static const _cooldownSeconds = 5;

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  late final _panel = PanelChatController(_focus);
  final _keys = <String, GlobalKey>{};
  Timer? _poll, _tick;
  List<GlobalRoom> _rooms = [];
  List<GlobalMessage> _messages = [];
  final Map<String, HasilPoll> _pollHasil = {};
  GlobalMessage? _reply, _edit;
  String? _roomId, _error, _highlight;
  bool _loading = true;
  bool _sending = false;
  bool _modeClan = false;
  ClanChatScreen? _clan;
  ClanMe? _clanSaya;
  bool _sudahLompat = false;
  int _cooldown = 0;
  int _quiet = 0;
  XFile? _photo;
  Uint8List? _photoBytes;
  List<SaranTag> _mentions = [];
  ChatPeerInfo? _peerSegar;
  bool? _peerOnline;
  Timer? _peerPoll;
  int? _onlineGlobal;
  Timer? _onlinePoll;
  Timer? _mentionDebounce;

  GlobalRoom? get _room => _rooms.where((r) => r.id == _roomId).firstOrNull;

  @override
  void initState() {
    super.initState();
    // Cache-first: salinan terakhir langsung tampil di bingkai pertama,
    // refresh latar menggabungkannya per-id (tanpa kedip/lompat).
    final cloud = context.read<AppState>().cloud;
    if (widget.peer != null) {
      _roomId = widget.peer!.id;
      _messages = cloud.cachePesanDm(widget.peer!.id) ?? [];
      _loading = _messages.isEmpty;
    } else {
      _rooms = cloud.cacheDaftarRoom() ?? [];
      final awal =
          _rooms.where((r) => r.id == widget.roomId).firstOrNull ??
          _rooms.where((r) => !r.isAnnouncement).firstOrNull ??
          _rooms.firstOrNull;
      if (awal != null) {
        _roomId = awal.id;
        ChatAktif.room = awal.id;
        _messages = cloud.cachePesanGlobal(awal.id) ?? [];
        _loading = _messages.isEmpty;
      }
    }
    if (widget.peer != null) {
      ChatAktif.peer = widget.peer!.id;
      _muatPeer();
      _muatOnline();
      // Status online lawan DM disegarkan tiap 15 detik (Kotlin ChatScreen).
      _peerPoll = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _muatOnline(),
      );
    }
    ChatAktif.sinyal.addListener(_sinyalPush);
    if (widget.peer == null) {
      _muatClanSaya();
      _muatOnlineGlobal();
      _onlinePoll = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _muatOnlineGlobal(),
      );
    }
    _loadRooms();
  }

  void _sinyalPush() {
    if (mounted) unawaited(_refresh());
  }

  @override
  void dispose() {
    ChatAktif.sinyal.removeListener(_sinyalPush);
    if (ChatAktif.peer == widget.peer?.id) ChatAktif.peer = null;
    if (widget.peer == null && ChatAktif.room == _roomId) {
      ChatAktif.room = null;
    }
    _poll?.cancel();
    _tick?.cancel();
    _mentionDebounce?.cancel();
    _peerPoll?.cancel();
    _onlinePoll?.cancel();
    _panel.dispose();
    _focus.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRooms() async {
    final peer = widget.peer;
    if (peer != null) {
      _roomId = peer.id;
      await _refresh();
      _schedule();
      return;
    }
    // Sudah ada cache room+pesan: tampilkan itu, segarkan keduanya di
    // latar tanpa keadaan memuat.
    if (_rooms.isNotEmpty && _roomId != null) {
      unawaited(_segarkanRooms());
      await _refresh();
      _schedule();
      return;
    }
    setState(() {
      _loading = _messages.isEmpty;
      _error = null;
    });
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
    try {
      final rooms = await cloud.globalRooms();
      if (!mounted || !cloud.ruangCacheSama(uid, generasi)) return;
      // Bawaan: room percakapan, bukan Pengumuman.
      final first =
          rooms.where((r) => r.id == widget.roomId).firstOrNull ??
          rooms.where((r) => !r.isAnnouncement).firstOrNull ??
          rooms.firstOrNull;
      setState(() {
        _rooms = rooms;
        _roomId = first?.id;
        ChatAktif.room = _roomId;
        if (first != null && _messages.isEmpty) {
          _messages = cloud.cachePesanGlobal(first.id) ?? [];
        }
        _loading = first != null && _messages.isEmpty;
      });
      await _refresh();
      _schedule();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_messages.isEmpty) _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  /// Segarkan daftar room di latar (jumlah belum dibaca dsb.) tanpa
  /// mengganggu room yang sedang dibuka.
  Future<void> _segarkanRooms() async {
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
    try {
      final rooms = await cloud.globalRooms();
      if (!mounted || !cloud.ruangCacheSama(uid, generasi)) return;
      if (!daftarIdentik(_rooms, rooms)) {
        setState(() => _rooms = rooms);
      }
    } catch (_) {
      // Daftar cache tetap tampil.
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
          (ModalRoute.of(context)?.isCurrent ?? true) &&
          !_modeClan) {
        await _refresh();
      }
      _schedule();
    });
  }

  Future<void> _refresh() async {
    final roomId = _roomId;
    if (roomId == null) return;
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
    try {
      final segar =
          (widget.peer == null
                  ? await cloud.globalMessages(roomId)
                  : await cloud.directMessages(roomId))
              .where((m) => !m.deleted)
              .toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (!mounted ||
          _roomId != roomId ||
          !cloud.ruangCacheSama(uid, generasi)) {
        return;
      }
      // Merge per-id terhadap yang sedang tampil: baris tak berubah
      // mempertahankan instance+key-nya, pesan baru muncul di tempatnya.
      final list = gabungPerId(
        _messages,
        segar,
        id: (m) => m.id,
        sama: pesanGlobalSama,
      );
      final changed = list.lastOrNull?.id != _messages.lastOrNull?.id;
      final identik = daftarIdentik(_messages, list);
      _quiet = identik ? _quiet + 1 : 0;
      if (!identik || _loading || _error != null) {
        // Jangkar gulir: pengguna yang sedang membaca pesan lama tidak
        // ditarik/digeser saat pesan baru masuk di bawah.
        final offsetSebelum = _scroll.hasClients ? _scroll.offset : 0.0;
        final extentSebelum = _scroll.hasClients
            ? _scroll.position.maxScrollExtent
            : 0.0;
        setState(() {
          _messages = list;
          _loading = false;
          _error = null;
        });
        if (offsetSebelum > 240) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!_scroll.hasClients) return;
            final delta = _scroll.position.maxScrollExtent - extentSebelum;
            if (delta != 0) {
              _scroll.jumpTo(
                (offsetSebelum + delta).clamp(
                  0.0,
                  _scroll.position.maxScrollExtent,
                ),
              );
            }
          });
        }
      }
      unawaited(_refreshExtras(list));
      final awal = widget.pesanAwal;
      if (!_sudahLompat && awal != null && awal.isNotEmpty) {
        _sudahLompat = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_jumpTo(awal, diam: true));
        });
      }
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

  Future<void> _refreshExtras(List<GlobalMessage> list) async {
    if (widget.peer != null) return;
    final cloud = context.read<AppState>().cloud;
    final pollIds = list
        .where((m) => m.poll.valid)
        .map((m) => m.id)
        .take(50)
        .toList();
    try {
      final polls = await cloud.pollHasil(pollIds);
      if (!mounted) return;
      setState(() => _pollHasil.addAll(polls));
    } catch (_) {
      // Hasil polling opsional; pesan tetap tampil.
    }
  }

  Future<void> _kirimStiker(String url) async {
    final roomId = _roomId;
    if (roomId == null || _sending) return;
    final cloud = context.read<AppState>().cloud;
    final reply = _reply;
    setState(() => _sending = true);
    try {
      if (widget.peer != null) {
        await cloud.sendDirectMessage(
          roomId,
          '#stk $url',
          replyId: reply?.id,
          replyPreview: reply?.preview,
        );
      } else {
        await cloud.sendGlobalMessage(roomId, '#stk $url', replyId: reply?.id);
      }
      if (!mounted) return;
      setState(() => _reply = null);
      _startCooldown(
        _room?.isAnnouncement == true ? _room!.slowSeconds : _cooldownSeconds,
      );
      await _refresh();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _kirimPoll(ChatPoll poll) async {
    final roomId = _roomId;
    if (roomId == null || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<AppState>().cloud.sendGlobalMessage(
        roomId,
        poll.toBody(),
      );
      if (!mounted) return;
      await _refresh();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pilihFoto() async {
    // Tanpa maxWidth/imageQuality: pemilih yang me-resize akan membekukan
    // GIF jadi gambar diam. Kompresi statis dilakukan saat unggah.
    final pick = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pick == null || !mounted) return;
    // Bytes untuk pratinjau thumbnail di atas kolom tulis (Kotlin
    // LampiranPreview 86dp); GIF tetap beranimasi di pratinjau.
    final bytes = await pick.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photo = pick;
      _photoBytes = bytes;
    });
  }

  void _onInputChanged(String value) {
    _mentionDebounce?.cancel();
    final match = RegExp(r'(?:^|\s)@([a-zA-Z0-9_]{1,30})$').firstMatch(value);
    if (match == null) {
      if (_mentions.isNotEmpty) setState(() => _mentions = []);
      return;
    }
    final q = match.group(1)!;
    _mentionDebounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final list = await context.read<AppState>().cloud.mentionSuggestions(q);
        if (mounted) setState(() => _mentions = list.take(6).toList());
      } catch (_) {}
    });
  }

  void _insertMention(String handle) {
    final text = _input.text;
    final match = RegExp(r'@([a-zA-Z0-9_]{1,30})$').firstMatch(text);
    if (match == null) return;
    final next = '${text.substring(0, match.start)}@$handle ';
    _input.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    setState(() => _mentions = []);
  }

  /// Segarkan header DM dari server (`GET /inbox/peer`): nama, avatar,
  /// frame, tag, rank, dan premium lawan bicara selalu yang terbaru.
  Future<void> _muatPeer() async {
    final peer = widget.peer;
    if (peer == null) return;
    try {
      final segar = await context.read<AppState>().cloud.chatPeer(peer.id);
      if (mounted && segar != null) setState(() => _peerSegar = segar);
    } catch (_) {
      // Header tetap memakai data lawan yang dibawa layar sebelumnya.
    }
  }

  /// Status online lawan DM lewat `GET /people` (endpoint yang sama dengan
  /// poll 15 detik Kotlin); gagal diam-diam, status lama dipertahankan.
  Future<void> _muatOnline() async {
    final peer = widget.peer;
    if (peer == null || !mounted) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    try {
      final profil = await context.read<AppState>().cloud.publicProfile(
        peer.id,
      );
      if (mounted) setState(() => _peerOnline = profil.online);
    } catch (_) {}
  }

  /// Jumlah online global (`GET /presence/online`, poll 30 detik) untuk
  /// header chat global. Gagal/bentuk tak dikenal → disembunyikan, tidak
  /// menampilkan angka tebakan atau angka lama.
  Future<void> _muatOnlineGlobal() async {
    if (widget.peer != null || !mounted) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    try {
      final n = await context.read<AppState>().cloud.presenceOnline();
      if (mounted) setState(() => _onlineGlobal = n);
    } catch (_) {
      if (mounted && _onlineGlobal != null) {
        setState(() => _onlineGlobal = null);
      }
    }
  }

  /// Ketuk `@nama` di gelembung → profil pemilik handle (`GET /handle/id`,
  /// cadangan saran persis seperti Kotlin). Tak ditemukan: snackbar ringan.
  Future<void> _bukaMention(String handle) async {
    final cloud = context.read<AppState>().cloud;
    String? id;
    try {
      id =
          await cloud.handleId(handle) ??
          (await cloud.mentionSuggestions(handle))
              .where((s) => s.handle.toLowerCase() == handle.toLowerCase())
              .firstOrNull
              ?.id;
    } catch (_) {
      id = null;
    }
    if (!mounted) return;
    if (id == null || id.isEmpty) {
      message(context, 'Pengguna @$handle tidak ditemukan.');
      return;
    }
    openPage(context, PublicProfileScreen(userId: id));
  }

  /// Hapus seluruh percakapan DM (dialog + `DELETE /inbox/thread` Kotlin),
  /// lalu kembali ke daftar percakapan.
  Future<void> _hapusPercakapan() async {
    final peer = _peerSegar?.person ?? widget.peer;
    if (peer == null) return;
    if (!await _confirm(
      'Delete the whole chat?',
      'Delete all',
      isi:
          'All messages with ${peer.name} will be deleted for both of you, '
          'including from notifications. You cannot undo this.',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.read<AppState>().cloud.deleteChatThread(peer.id);
      if (mounted) Navigator.of(context).maybePop();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  void _selectRoom(GlobalRoom room) {
    if (_modeClan) {
      setState(() => _modeClan = false);
      ChatAktif.room = room.id;
    }
    if (room.id == _roomId) return;
    ChatAktif.room = room.id;
    final cache = context.read<AppState>().cloud.cachePesanGlobal(room.id);
    setState(() {
      _roomId = room.id;
      _messages = cache ?? [];
      _keys.clear();
      _pollHasil.clear();
      _photo = null;
      _photoBytes = null;
      _mentions = [];
      _reply = null;
      if (_edit != null) _input.clear();
      _edit = null;
      _cooldown = 0;
      _quiet = 0;
      _loading = _messages.isEmpty;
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
    final photo = _photo;
    if ((text.isEmpty && (photo == null || edit != null)) ||
        roomId == null ||
        _sending) {
      return;
    }
    if (edit == null && _cooldown > 0) return;
    final app = context.read<AppState>();
    final rc = app.remoteConfig;
    if (text.isNotEmpty && rc != null) {
      final kena = KataKasar.temukan(
        text,
        aktif: rc.chatFilterEnabled,
        daftarKata: rc.chatFilterWords,
      );
      if (kena != null) {
        message(
          context,
          const AppFailure('Pesan mengandung kata yang dibatasi.'),
        );
        return;
      }
    }
    final cloud = app.cloud;
    setState(() => _sending = true);
    String? fotoTerunggah;
    try {
      var body = text;
      if (photo != null && edit == null) {
        final url = await uploadChatPhoto(
          context: context,
          file: photo,
          jenis: widget.peer == null ? 'chat_global' : 'chat_pb',
        );
        fotoTerunggah = url;
        body = '#imgs $url${text.isEmpty ? '' : '\n$text'}';
      }
      if (widget.peer != null) {
        if (edit != null) {
          await cloud.editDirectMessage(edit.id, body);
        } else {
          await cloud.sendDirectMessage(
            roomId,
            body,
            replyId: reply?.id,
            replyPreview: reply?.preview,
          );
        }
      } else if (edit != null) {
        await cloud.editGlobalMessage(edit.id, body);
      } else {
        await cloud.sendGlobalMessage(roomId, body, replyId: reply?.id);
      }
      if (!mounted) return;
      _input.clear();
      setState(() {
        _edit = null;
        _reply = null;
        _photo = null;
        _photoBytes = null;
        _mentions = [];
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
      // Foto terunggah tapi pesan gagal terkirim: jangan jadi media yatim.
      cloud.hapusDiLatar(fotoTerunggah);
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _jumpTo(String id, {bool diam = false}) async {
    final target = _keys[id]?.currentContext;
    if (target == null) {
      if (diam) return;
      message(
        context,
        const AppFailure('Pesan yang dibalas tidak ada di sini.'),
      );
      return;
    }
    setState(() => _highlight = id);
    await Scrollable.ensureVisible(
      target,
      alignment: .35,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted && _highlight == id) setState(() => _highlight = null);
  }

  Future<bool> _confirm(String title, String action, {String? isi}) async =>
      await showKyoraDialog<bool>(
        context,
        judul: title,
        isi: isi,
        labelKonfirmasi: action,
        bahaya: true,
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
    showKyoraSheet<void>(
      context,
      builder: (sheet) {
        Widget item(
          IconData icon,
          String label,
          VoidCallback onTap, {
          Color? warna,
        }) => ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          leading: CircleAvatar(
            radius: 21,
            backgroundColor: (warna ?? K.accent).withValues(alpha: .16),
            child: Icon(icon, size: 20, color: warna ?? K.accent),
          ),
          title: Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          onTap: () {
            Navigator.pop(sheet);
            onTap();
          },
        );
        return Column(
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
            // GIF punya aksi "Lihat GIF". GIF dan stiker orang lain disimpan
            // ke satu koleksi pribadi di server.
            if (msg.images.any(urlGif))
              item(KyoraIcons.image, 'Lihat GIF', () {
                _viewImage(msg.images.firstWhere(urlGif));
              }),
            if ((msg.sticker.isNotEmpty && !mine) || msg.images.any(urlGif))
              item(KyoraIcons.bookmarkBorder, 'Simpan ke koleksi', () async {
                try {
                  await context.read<AppState>().cloud.stikerTambah(
                    msg.sticker.isNotEmpty
                        ? msg.sticker
                        : msg.images.firstWhere(urlGif),
                  );
                  if (mounted) {
                    message(context, const AppFailure('Disimpan ke koleksi.'));
                  }
                } catch (e) {
                  if (mounted) message(context, e);
                }
              }),
            // Stiker, gift, dan polling tidak bisa diedit (ditolak server).
            if (mine &&
                msg.sticker.isEmpty &&
                !msg.body.startsWith('#gift ') &&
                !msg.body.startsWith('#poll '))
              item(KyoraIcons.edit, 'Ubah pesan', () {
                setState(() {
                  _panel.tutup();
                  _edit = msg;
                  _reply = null;
                  _input.text = msg.caption;
                });
              }),
            if (mine || owner)
              item(KyoraIcons.deleteSweep, 'Hapus', warna: K.rose, () async {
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
        );
      },
    );
  }

  Future<void> _purge() async {
    final roomId = _roomId;
    if (roomId == null) return;
    // Teks konfirmasi persis Kotlin (GlobalChatScreen): nama room, jumlah
    // pesan hidup, dan akibatnya untuk balasan lama.
    final jumlah = _messages.where((m) => !m.deleted).length;
    if (!await _confirm(
      'Hapus semua pesan di "${_room?.name ?? 'room ini'}"?',
      'Hapus semua',
      isi:
          'Seluruh pesan ($jumlah) hilang untuk semua orang dan tidak bisa '
          'dikembalikan. Balasan yang menunjuk ke pesan lama tetap ada, '
          'tetapi isinya tidak ditampilkan lagi.',
    )) {
      return;
    }
    if (!mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() => cloud.purgeGlobalRoom(roomId));
  }

  String _lalu(int millis) {
    if (millis <= 0) return '';
    final d = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(millis),
    );
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inHours < 1) return '${d.inMinutes} menit lalu';
    if (d.inDays < 1) return '${d.inHours} jam lalu';
    return '${d.inDays} hari lalu';
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final user = context.watch<AppState>().user;
    // Di chat pribadi, hanya pesan sendiri yang bisa dihapus.
    final owner = widget.peer == null && AppConfig.isOwner(user?.email ?? '');
    final readOnly = (_room?.isAnnouncement ?? false) && !owner;
    // Latar = latar Home (KyoraBackdrop di main); tanpa tema obrolan.
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            _header(pad, owner),
            if (widget.peer == null && !_modeClan && _onlineGlobal != null)
              Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: K.secondary,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.circle, size: 8, color: K.success),
                        const SizedBox(width: 6),
                        Text(
                          '$_onlineGlobal daring',
                          style: const TextStyle(
                            color: K.secondaryText,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_modeClan)
              Expanded(child: _clan!)
            else ...[
              Expanded(child: _list(pad, user?.id ?? '', owner)),
              if (_roomId != null && !readOnly) ...[
                _composer(pad),
                // Panel lampiran/stiker-GIF menggantikan area keyboard.
                PanelBawahChat(
                  controller: _panel,
                  lampiran: _aksiTambah(owner),
                  stikerGif: PanelStikerGif(
                    jenisUpload: widget.peer == null
                        ? 'chat_global'
                        : 'chat_pb',
                    onSend: _kirimStiker,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// Identitas lawan DM di header: avatar + nama segar dari `/inbox/peer`,
  /// subjudul online/premium/rank, ketuk → profil orangnya (Kotlin).
  Widget _identitasDm() {
    final segar = _peerSegar;
    final peer = segar?.person ?? widget.peer!;
    final rank = segar == null
        ? ''
        : segar.levelRank > 0
        ? '#${segar.levelRank} Level'
        : segar.donorRank > 0
        ? '#${segar.donorRank} Donatur'
        : segar.giveawayRank > 0
        ? '#${segar.giveawayRank} Giveaway'
        : '';
    final subjudul = [
      if (_peerOnline == true) 'Daring',
      if (peer.role == 'admin') 'Admin Kyora',
      if (peer.premium) 'Premium',
      if (rank.isNotEmpty) rank,
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: K.hairlineSoft),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () =>
                  openPage(context, PublicProfileScreen(userId: peer.id)),
              child: Row(
                children: [
                  FramedAvatar(
                    url: peer.avatar,
                    size: 44,
                    frameId: peer.avatarFrame,
                    userId: peer.id,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: NamaBercentangUser(
                                nama: peer.name,
                                centang: warnaCentang(
                                  developer: peer.isDeveloper || peer.isOwner,
                                  admin: peer.role == 'admin',
                                  premium: peer.premium,
                                  tag: peer.tag,
                                  devTagStyle: peer.devTagStyle,
                                  adminTagStyle: peer.adminTagStyle,
                                ),
                                bingkai: bingkaiCentangUntuk(
                                  developer: peer.isDeveloper || peer.isOwner,
                                  admin: peer.role == 'admin',
                                  tag: peer.tag,
                                  devTagStyle: peer.devTagStyle,
                                  adminTagStyle: peer.adminTagStyle,
                                ),
                                avatarFrame: peer.avatarFrame,
                                warna: K.text,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 6),
                            LencanaPeranUser(
                              developer: peer.isDeveloper || peer.isOwner,
                              admin: peer.role == 'admin',
                              tag: peer.tag,
                              devTagStyle: peer.devTagStyle,
                              adminTagStyle: peer.adminTagStyle,
                              fontSize: 10.5,
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            if (_peerOnline == true) ...[
                              const Icon(
                                Icons.circle,
                                size: 7,
                                color: K.success,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                subjudul.isEmpty
                                    ? 'Percakapan pribadi'
                                    : subjudul,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Badge clan lawan DM: diketuk masuk clan-nya.
          LencanaClanUser(peer.id, tinggi: 24),
        ],
      ),
    );
  }

  /// Tombol kembali dan tab room dalam satu kapsul, seperti di Kotlin.
  Widget _header(double pad, bool owner) => Padding(
    padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
    child: Row(
      children: [
        if (widget.peer != null)
          IconButton(
            tooltip: 'Kembali',
            onPressed: () => Navigator.of(context).maybePop(),
            style: IconButton.styleFrom(backgroundColor: K.secondary),
            icon: const Icon(
              KyoraIcons.arrowBack,
              size: K.ikonAksi,
              color: K.text,
            ),
          ),
        const SizedBox(width: 8),
        if (widget.peer != null)
          Expanded(child: _identitasDm())
        else
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: K.chatAksiIsi,
                borderRadius: BorderRadius.circular(50),
                border: Border.all(color: K.hairlineSoft),
              ),
              child: Row(
                children: [
                  for (final room in _rooms) _tab(room),
                  if (_clanSaya != null)
                    Expanded(
                      child: TextButton(
                        onPressed: _bukaChatClan,
                        style: TextButton.styleFrom(
                          backgroundColor: _modeClan ? K.action : null,
                          minimumSize: const Size(0, 42),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(50),
                          ),
                        ),
                        child: Text(
                          'Clan',
                          style: TextStyle(
                            color: _modeClan ? Colors.white : K.secondaryText,
                            fontSize: 14,
                            fontWeight: _modeClan
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (widget.peer != null)
          PopupMenuButton<String>(
            tooltip: 'Menu percakapan',
            color: K.sheetSurface,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            icon: const Icon(
              KyoraIcons.moreVert,
              size: K.ikonAksi,
              color: K.text,
            ),
            onSelected: (v) {
              if (v == 'hapus') _hapusPercakapan();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'hapus',
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(0x22F43F5E),
                      child: Icon(
                        KyoraIcons.deleteSweep,
                        size: 18,
                        color: K.rose,
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Hapus percakapan',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (owner && !_modeClan && _messages.isNotEmpty)
          IconButton(
            tooltip: 'Hapus semua pesan room ini',
            onPressed: _purge,
            icon: const Icon(
              KyoraIcons.deleteSweep,
              size: K.ikonAksi,
              color: K.rose,
            ),
          ),
      ],
    ),
  );

  /// Tab Clan hanya tampil bila pengguna punya clan (GlobalChatScreen.kt).
  Future<void> _muatClanSaya() async {
    try {
      final me = await context.read<AppState>().cloud.myClanMe();
      if (mounted && me.clan != null && me.clan!.id.isNotEmpty) {
        setState(() => _clanSaya = me);
      }
    } catch (_) {}
  }

  /// Chat clan tampil di tempat, seperti pindah ke room Pengumuman.
  void _bukaChatClan() {
    final me = _clanSaya;
    final clan = me?.clan;
    if (_modeClan || me == null || clan == null) return;
    FocusScope.of(context).unfocus();
    ChatAktif.room = null;
    setState(() {
      _modeClan = true;
      _clan = ClanChatScreen(
        clanId: clan.id,
        clanName: clan.name,
        canModerate: me.permissions.contains('moderate_chat'),
        tertanam: true,
      );
    });
  }

  Widget _tab(GlobalRoom room) {
    final active = !_modeClan && room.id == _roomId;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectRoom(room),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          height: 42,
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
                    color: active ? Colors.white : K.secondaryText,
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              if (!active && room.unread > 0) ...[
                const SizedBox(width: 5),
                Badge(
                  backgroundColor: K.gold,
                  textColor: const Color(0xFF241A00),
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
    final daftar = Align(
      alignment: Alignment.bottomCenter,
      child: SingleChildScrollView(
        controller: _scroll,
        reverse: true,
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
        child: Column(
          children: [
            for (var i = 0; i < _messages.length; i++)
              // Animasi bingkai/nama tidak ikut melukis ulang gelembung lain.
              AnimasiHemat(
                key: ValueKey('pesan-${_messages[i].id}'),
                child: _bubble(
                  _messages[i],
                  mine: !announcement && _messages[i].userId == userId,
                  own: _messages[i].userId == userId,
                  owner: owner,
                  announcement: announcement,
                  showAuthor:
                      i == 0 || _messages[i - 1].userId != _messages[i].userId,
                ),
              ),
          ],
        ),
      ),
    );
    return Stack(
      children: [
        daftar,
        Positioned(
          right: pad,
          bottom: 8,
          child: ListenableBuilder(
            listenable: _scroll,
            builder: (_, _) => _scroll.hasClients && _scroll.offset > 240
                ? TombolChat(
                    KyoraIcons.keyboardArrowDown,
                    'Pesan terbaru',
                    () => _scroll.animateTo(
                      0,
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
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
    final centang = warnaCentang(
      developer: msg.authorDeveloper,
      admin: msg.authorAdmin,
      tag: msg.authorTag,
      devTagStyle: msg.authorDevTagStyle,
      adminTagStyle: msg.authorAdminTagStyle,
    );
    void profil() {
      if (msg.userId.isEmpty) return;
      openPage(context, PublicProfileScreen(userId: msg.userId));
    }

    final card = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * (announcement ? 1 : .78),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      // Tanpa tema obrolan: sendiri dan lawan sama-sama kaca putih tipis;
      // pengumuman kartu rata tengah.
      decoration: announcement
          ? BoxDecoration(
              color: _highlight == msg.id
                  ? K.gold.withValues(alpha: .22)
                  : K.chatBubbleLain,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: K.hairlineSoft),
            )
          : dekorasiGelembung(dariAku: mine, sorot: _highlight == msg.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (msg.replyId.isNotEmpty) _quote(msg),
          if (showAuthor) ...[
            GestureDetector(
              onTap: profil,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: NamaWarna(
                      msg.authorName,
                      id: idWarnaNama(msg.authorAvatarFrame),
                      cadangan: K.text,
                      ukuran: 16.5,
                    ),
                  ),
                  if (centang != null) ...[
                    const SizedBox(width: 3),
                    CentangUser(
                      warna: centang,
                      ukuran: 16.5,
                      bingkai: bingkaiCentangUntuk(
                        developer: msg.authorDeveloper,
                        admin: msg.authorAdmin,
                        tag: msg.authorTag,
                        devTagStyle: msg.authorDevTagStyle,
                        adminTagStyle: msg.authorAdminTagStyle,
                      ),
                    ),
                  ],
                  if (msg.authorPublicId.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      '#${msg.authorPublicId}',
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 5,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LencanaPeranUser(
                  developer: msg.authorDeveloper,
                  admin: msg.authorAdmin,
                  tag: msg.authorTag,
                  devTagStyle: msg.authorDevTagStyle,
                  adminTagStyle: msg.authorAdminTagStyle,
                  fontSize: 10.5,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: LencanaLevelUser(
                    cloud: context.read<AppState>().cloud,
                    userId: msg.userId,
                    developer: msg.authorDeveloper,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
          ],
          for (final url in msg.images)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: GestureDetector(
                // Kotlin: ketuk GIF membuka menu pesan (ada "Lihat GIF"),
                // ketuk foto diam membuka penampil.
                onTap: () =>
                    urlGif(url) ? _actions(msg, own, owner) : _viewImage(url),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Poster(
                        url,
                        width: 220,
                        height: 220,
                        label: urlGif(url) ? 'GIF' : 'Foto',
                      ),
                    ),
                    if (urlGif(url))
                      const Positioned(left: 8, bottom: 8, child: LencanaGif()),
                  ],
                ),
              ),
            ),
          if (msg.sticker.isNotEmpty)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => tampilkanPopupStiker(context, msg.sticker),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.network(
                      msg.sticker,
                      width: 128,
                      height: 128,
                      // Fit seperti Kotlin (ContentScale.Fit): GIF/stiker
                      // tidak terpotong cover.
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: 128,
                        height: 128,
                        child: Icon(KyoraIcons.brokenImage, color: K.muted),
                      ),
                    ),
                  ),
                  if (urlGif(msg.sticker))
                    const Positioned(left: 6, bottom: 6, child: LencanaGif()),
                ],
              ),
            ),
          if (msg.poll.valid)
            PollCard(
              poll: msg.poll,
              hasil: _pollHasil[msg.id],
              onVote: (opsi) async {
                final cloud = context.read<AppState>().cloud;
                try {
                  await cloud.pollPilih(msg.id, opsi);
                  final hasil = await cloud.pollHasil([msg.id]);
                  if (mounted && hasil[msg.id] != null) {
                    setState(() => _pollHasil[msg.id] = hasil[msg.id]!);
                  }
                } catch (e) {
                  if (mounted) message(context, e);
                }
              },
            ),
          if (msg.giftId.isNotEmpty)
            GiftCard(giftId: msg.giftId, compact: true),
          if (msg.caption.isNotEmpty && !msg.poll.valid && msg.giftId.isEmpty)
            TeksMention(
              msg.caption,
              style: const TextStyle(color: K.text, fontSize: 15, height: 1.45),
              onMention: _bukaMention,
            ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: Text(
              '${msg.edited ? 'diedit · ' : ''}${_lalu(msg.createdAt)}',
              style: const TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );

    final avatar = SizedBox(
      width: 52,
      child: showAuthor
          ? GestureDetector(
              onTap: profil,
              child: FramedAvatar(
                url: msg.authorAvatar,
                size: 52,
                frameId: msg.authorAvatarFrame,
                userId: msg.userId,
              ),
            )
          : null,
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
          if (!mine && !announcement) ...[avatar, const SizedBox(width: 6)],
          Flexible(
            child: GeserBalasChat(
              aktif: !announcement,
              onBalas: () => setState(() {
                _reply = msg;
                _edit = null;
              }),
              child: GestureDetector(
                onLongPress: () => _actions(msg, own, owner),
                child: card,
              ),
            ),
          ),
          if (mine) ...[const SizedBox(width: 6), avatar],
        ],
      ),
    );

    final key = _keys.putIfAbsent(msg.id, GlobalKey.new);
    return KeyedSubtree(key: key, child: row);
  }

  Widget _quote(GlobalMessage msg) {
    final asal = _messages.where((m) => m.id == msg.replyId).firstOrNull;
    return GestureDetector(
      onTap: () => _jumpTo(msg.replyId),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
        decoration: BoxDecoration(
          color: K.panelIsi,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 4,
              height: 36,
              decoration: BoxDecoration(
                color: K.gold,
                borderRadius: BorderRadius.circular(50),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NamaWarna(
                    asal?.authorName ?? 'Balasan',
                    id: idWarnaNama(asal?.authorAvatarFrame ?? ''),
                    cadangan: K.accent,
                    ukuran: 13,
                  ),
                  Text(
                    msg.replyIsPhoto ? 'Foto' : msg.replyPreview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.secondaryText,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _viewImage(String url) => showDialog<void>(
    context: context,
    builder: (dialog) => GestureDetector(
      onTap: () => Navigator.pop(dialog),
      child: InteractiveViewer(child: Poster(url, fit: BoxFit.contain)),
    ),
  );

  /// Pilihan tombol + di panel lampiran (area keyboard).
  List<AksiTambah> _aksiTambah(bool owner) {
    final announcement = _room?.isAnnouncement ?? false;
    return [
      if (!announcement)
        (
          ikon: KyoraIcons.sticker,
          label: 'Stiker & GIF',
          onTap: () => _panel.buka(ModePanelChat.stikerGif),
        ),
      (
        ikon: KyoraIcons.image,
        label: 'Foto',
        onTap: () {
          _panel.tutup();
          _pilihFoto();
        },
      ),
      if (announcement && owner)
        (
          ikon: KyoraIcons.campaign,
          label: 'Buat polling',
          onTap: () {
            _panel.tutup();
            _buatPolling();
          },
        ),
      // Gift hanya untuk akun yang masih punya sisa Premium.
      if (!announcement && (context.read<AppState>().user?.isPremium ?? false))
        (
          ikon: KyoraIcons.gift,
          label: 'Hadiah Premium',
          onTap: () {
            _panel.tutup();
            _bukaGift();
          },
        ),
    ];
  }

  Future<void> _buatPolling() async {
    final poll = await showDialog<ChatPoll>(
      context: context,
      builder: (_) => const PollDialog(),
    );
    if (poll != null) await _kirimPoll(poll);
  }

  Future<void> _bukaGift() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => GiftDialog(
        contextKind: widget.peer == null ? 'chat_global' : 'profil',
        roomId: _roomId ?? '',
        fixedTarget: widget.peer?.id,
      ),
    );
    if (ok != true || !mounted) return;
    if (widget.peer != null) message(context, 'Hadiah Premium terkirim.');
    await _refresh();
  }

  Widget _composer(double pad) {
    final target = _edit ?? _reply;
    final waiting = _edit == null && _cooldown > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 6, pad, 12),
      child: BarInputChat(
        controller: _input,
        focusNode: _focus,
        petunjuk: _photo != null ? 'Keterangan foto…' : 'Tulis pesan…',
        onChanged: _onInputChanged,
        onKirim: _send,
        mengirim: _sending,
        labelTunggu: waiting ? '$_cooldown' : null,
        atas: [
          if (_mentions.isNotEmpty)
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 6),
                itemCount: _mentions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final saran = _mentions[i];
                  return ActionChip(
                    backgroundColor: K.secondary,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(50),
                    ),
                    labelStyle: const TextStyle(
                      color: K.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    avatar: saran.avatarUrl.isEmpty
                        ? null
                        : CircleAvatar(
                            backgroundImage: NetworkImage(saran.avatarUrl),
                          ),
                    label: Text(
                      saran.nama.isEmpty
                          ? '@${saran.handle}'
                          : '@${saran.handle} · ${saran.nama}',
                    ),
                    onPressed: () => _insertMention(saran.handle),
                  );
                },
              ),
            ),
          if (_photo != null && _edit == null)
            Container(
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
              decoration: BoxDecoration(
                color: K.chatAksiIsi,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  if (_photoBytes != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(
                        _photoBytes!,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          KyoraIcons.image,
                          size: K.ikonKecil,
                          color: K.secondaryText,
                        ),
                      ),
                    )
                  else
                    const Icon(
                      KyoraIcons.image,
                      size: K.ikonKecil,
                      color: K.secondaryText,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _photo!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hapus foto',
                    style: IconButton.styleFrom(
                      minimumSize: const Size(40, 40),
                      fixedSize: const Size(40, 40),
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: K.secondaryText,
                    ),
                    onPressed: () => setState(() {
                      _photo = null;
                      _photoBytes = null;
                    }),
                    icon: const Icon(KyoraIcons.close, size: K.ikonKecil),
                  ),
                ],
              ),
            ),
          if (target != null)
            ChatBalasBar(
              ikon: _edit != null ? KyoraIcons.edit : KyoraIcons.reply,
              judul: _edit != null
                  ? 'Ubah pesan'
                  : 'Membalas ${target.authorName}',
              cuplikan: target.preview,
              onBatal: () => setState(() {
                if (_edit != null) _input.clear();
                _edit = null;
                _reply = null;
              }),
            ),
        ],
        kiri: [
          if (_edit == null)
            AnimatedBuilder(
              animation: _panel,
              builder: (_, _) => TombolTambahChat(
                aktif: !_sending,
                terbuka: _panel.mode == ModePanelChat.lampiran,
                onTap: () => _panel.alih(ModePanelChat.lampiran),
              ),
            ),
        ],
      ),
    );
  }
}
