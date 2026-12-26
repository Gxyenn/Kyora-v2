import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/kyroom_nobar.dart';
import '../widgets/warna_nama.dart';

/// Kyroom — daftar room, buat/gabung, chat, emote, mic state, dan sinyal nobar.
/// Catatan: transport suara belum tersedia di build Flutter ini.
class KyroomScreen extends StatefulWidget {
  const KyroomScreen({super.key});
  @override
  State<KyroomScreen> createState() => _KyroomScreenState();
}

class _KyroomScreenState extends State<KyroomScreen> {
  List<KyroomRoom> _rooms = [];
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<AppState>().cloud.kyroomRooms();
      if (!mounted) return;
      setState(() {
        _rooms = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _buat() async {
    final ctrl = TextEditingController();
    final nama = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Buat Kyroom'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Nama room',
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, ctrl.text.trim()),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nama == null || nama.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final room = await context.read<AppState>().cloud.kyroomBuat(nama);
      if (!mounted) return;
      await openPage(context, KyroomRoomScreen(roomId: room.id, awal: room));
      if (mounted) await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _gabung(KyroomRoom room) async {
    setState(() => _busy = true);
    try {
      final joined = await context.read<AppState>().cloud.kyroomGabung(room.id);
      if (!mounted) return;
      await openPage(context, KyroomRoomScreen(roomId: room.id, awal: joined));
      if (mounted) await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      title: const Text('Kyroom'),
      actions: [
        IconButton(
          tooltip: 'Buat room',
          onPressed: _busy ? null : _buat,
          icon: Icon(KyoraIcons.plus, color: K.accent),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (_loading)
            const AnimeListSkeleton(count: 3)
          else if (_error != null)
            StatusPanel(title: _error!, onRetry: _load)
          else if (_rooms.isEmpty)
            StatusPanel(
              title: 'Belum ada room',
              subtitle: 'Buat room baru dan undang teman untuk nobar.',
              icon: KyoraIcons.volumeUp,
            )
          else
            for (final r in _rooms)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: K.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        KyoraIcons.volumeUp,
                        color: K.accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${r.anggota.length}/${r.maks} anggota${r.nobar?.eps.isNotEmpty == true ? ' · nobar aktif' : ''}',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : () => _gabung(r),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: const Text('Gabung'),
                    ),
                  ],
                ),
              ),
        ],
      ),
    ),
  );
}

class KyroomRoomScreen extends StatefulWidget {
  const KyroomRoomScreen({super.key, required this.roomId, this.awal});
  final String roomId;
  final KyroomRoom? awal;
  @override
  State<KyroomRoomScreen> createState() => _KyroomRoomScreenState();
}

class _KyroomRoomScreenState extends State<KyroomRoomScreen>
    with WidgetsBindingObserver {
  final _chat = TextEditingController();
  final _scroll = ScrollController();
  KyroomRoom? _room;
  Timer? _poll;
  bool _loading = true, _busy = false, _layarPenuh = false, _aktif = true;
  String? _error;
  SinyalNobar? _nobar;
  final _panel = GlobalKey();
  final Map<String, (int, String)> _lemparan = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _room = widget.awal;
    if (_room != null) {
      _loading = false;
      _terimaNobar(_room!.nobar, _room!.nobarRev);
    }
    _muat();
    _layar(true);
    _dengar();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      final route = ModalRoute.of(context);
      if (mounted && (route?.isCurrent ?? true)) _muat(silent: true);
    });
  }

  @override
  void dispose() {
    _aktif = false;
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _layar(false);
    if (_layarPenuh) _kembalikanLayar();
    _chat.dispose();
    _scroll.dispose();
    super.dispose();
  }

  late final _cloud = context.read<AppState>().cloud;
  int _rev = -1;

  void _terimaNobar(KyroomNobar? n, int rev) {
    // Balasan lama yang datang belakangan tidak boleh memundurkan video.
    if (rev < _rev) return;
    _rev = rev;
    _nobar = n == null || n.eps.isEmpty ? null : SinyalNobar(n);
  }

  Future<void> _layar(bool aktif) async {
    try {
      await _cloud.kyroomLayar(widget.roomId, aktif);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      (_panel.currentState as dynamic)?.jeda();
      _layar(false);
    } else if (state == AppLifecycleState.resumed) {
      _layar(true);
      _muat(silent: true);
    }
  }

  /// Long-poll: sinyal nobar dan emote sampai tanpa menunggu poll berkala.
  Future<void> _dengar() async {
    var sejak = -1, emoteN = -1;
    while (_aktif) {
      try {
        final d = await _cloud.kyroomSuara(
          widget.roomId,
          sejak: sejak,
          nobarRev: _rev < 0 ? null : _rev,
          emoteN: emoteN,
          chatN: _room?.chatN,
        );
        if (!mounted) return;
        final awal = sejak < 0;
        sejak = d.n;
        emoteN = d.emoteN;
        final chatBaru = d.chat.isNotEmpty;
        setState(() {
          if (d.adaNobarRev) _terimaNobar(d.nobar, d.nobarRev);
          for (final e in d.emote) {
            _lemparan[e.ke] = (e.n, e.kode);
          }
        });
        if (chatBaru) {
          await _muat(silent: true);
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        if (awal) await Future<void>.delayed(const Duration(seconds: 1));
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    }
  }

  Future<void> _muat({bool silent = false}) async {
    try {
      final room = await context.read<AppState>().cloud.kyroomLihat(
        widget.roomId,
      );
      if (!mounted) return;
      final sebelumnya = _room?.chat.length ?? 0;
      setState(() {
        _room = room;
        _terimaNobar(room.nobar, room.nobarRev);
        _loading = false;
        _error = null;
      });
      if (room.chat.length != sebelumnya && _scroll.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(
              0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (silent && _room != null) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() aksi) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await aksi();
      await _muat(silent: true);
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _kirimChat() async {
    final text = _chat.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final msg = await context.read<AppState>().cloud.kyroomChat(
        widget.roomId,
        text,
      );
      if (!mounted) return;
      _chat.clear();
      setState(() {
        final r = _room;
        if (r != null) {
          _room = KyroomRoom.fromJson({
            ..._roomJson(r),
            'chat': [...r.chat.map(_pesanJson), _pesanJson(msg)],
          });
        }
      });
      await _muat(silent: true);
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, dynamic> _roomJson(KyroomRoom r) => {
    'id': r.id,
    'nama': r.nama,
    'host': r.host,
    'maks': r.maks,
    'pengendali': r.pengendali,
    'nobar_rev': r.nobarRev,
    'emote_n': r.emoteN,
    'chat_n': r.chatN,
    'anggota': [
      for (final a in r.anggota)
        {
          'id': a.id,
          'saya': a.saya,
          'nama': a.nama,
          'avatar_url': a.avatarUrl,
          'avatar_frame': a.bingkai,
          'bisu': a.bisu,
          'dibisukan': a.dibisukan,
        },
    ],
    'nobar': r.nobar == null
        ? null
        : {
            'eps': r.nobar!.eps,
            'judul': r.nobar!.judul,
            'anime_slug': r.nobar!.animeSlug,
            'posisi': r.nobar!.posisi,
            'main': r.nobar!.main,
            'speed': r.nobar!.speed,
            'rev': r.nobar!.rev,
          },
    'chat': r.chat.map(_pesanJson).toList(),
  };

  Map<String, dynamic> _pesanJson(KyroomMessage m) => {
    'n': m.n,
    'dari': m.dari,
    'saya': m.saya,
    'nama': m.nama,
    'avatar_url': m.avatarUrl,
    'avatar_frame': m.bingkai,
    'teks': m.teks,
    'waktu': m.waktu,
  };

  Future<void> _keluar() async {
    try {
      await context.read<AppState>().cloud.kyroomKeluar(widget.roomId);
    } catch (_) {}
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _mulaiNobar() async {
    final pilih =
        await showModalBottomSheet<
          ({String eps, String judul, String animeSlug})
        >(
          context: context,
          isScrollControlled: true,
          backgroundColor: K.sheetSurface,
          builder: (_) => const CariNobar(),
        );
    if (pilih == null || !mounted) return;
    await _kirimNobar(
      eps: pilih.eps,
      judul: pilih.judul,
      animeSlug: pilih.animeSlug,
      posisiMs: 0,
      main: true,
      speed: 1,
    );
  }

  Future<void> _kirimNobar({
    required String eps,
    required String judul,
    required String animeSlug,
    required int posisiMs,
    required bool main,
    required double speed,
  }) async {
    try {
      final room = await _cloud.kyroomNobar(
        widget.roomId,
        eps: eps,
        judul: judul,
        animeSlug: animeSlug,
        posisiMs: posisiMs,
        main: main,
        speed: speed,
      );
      if (!mounted) return;
      setState(() {
        _room = room;
        _terimaNobar(room.nobar, room.nobarRev);
        if (_nobar == null && _layarPenuh) _aturLayarPenuh(false);
      });
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  void _kembalikanLayar() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _aturLayarPenuh(bool penuh) {
    setState(() => _layarPenuh = penuh);
    if (penuh) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      _kembalikanLayar();
    }
  }

  Future<void> _aksiHost(KyroomMember target, String aksi) => _run(() async {
    await _cloud.kyroomAksi(widget.roomId, target.id, aksi);
  });

  Widget _anggota(KyroomRoom room, KyroomMember a) {
    final lempar = _lemparan[a.id];
    final emote = lempar == null
        ? null
        : _daftarEmoteKyroom.where((e) => e.kode == lempar.$2).firstOrNull;
    return SizedBox(
      width: 76,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: a.saya ? null : () => _pilihEmoteLempar(a),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                ClipOval(
                  child: Poster(
                    a.avatarUrl,
                    width: 52,
                    height: 52,
                    label: a.nama,
                  ),
                ),
                if (emote != null)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(lempar!.$1),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1600),
                    builder: (_, t, _) => Opacity(
                      opacity: t < .7 ? 1 : (1 - t) / .3,
                      child: Transform.scale(
                        scale: Curves.elasticOut.transform(
                          (t * 2).clamp(0.0, 1.0),
                        ),
                        child: CustomPaint(
                          size: const Size.square(38),
                          painter: _EmoteKyroomPainter(emote.kode, emote.warna),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            NamaWarna(
              a.saya ? 'You' : a.nama,
              id: idWarnaNama(a.bingkai),
              cadangan: K.text,
              ukuran: 12.5,
              fontWeight: FontWeight.w700,
            ),
            if (a.id == room.host || a.dibisukan)
              Text(
                a.id == room.host ? 'Host' : 'Muted',
                style: const TextStyle(color: K.muted, fontSize: 10),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pilihEmoteLempar(KyroomMember target) async {
    final kode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lempar emote ke ${target.nama}',
                style: const TextStyle(
                  color: K.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_room?.sayaHost ?? false)
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(s);
                        _aksiHost(
                          target,
                          target.dibisukan ? 'izinkan' : 'bisukan',
                        );
                      },
                      icon: const Icon(KyoraIcons.volumeOff, size: 18),
                      label: Text(target.dibisukan ? 'Unmute' : 'Mute'),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(s);
                        _aksiHost(target, 'keluarkan');
                      },
                      icon: const Icon(
                        KyoraIcons.logout,
                        size: 18,
                        color: K.rose,
                      ),
                      label: const Text('Remove'),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final e in _daftarEmoteKyroom)
                    GestureDetector(
                      onTap: () => Navigator.pop(s, e.kode),
                      child: Container(
                        decoration: BoxDecoration(
                          color: K.surface,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CustomPaint(
                              size: const Size.square(26),
                              painter: _EmoteKyroomPainter(e.kode, e.warna),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              e.label,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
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
        ),
      ),
    );
    if (kode == null || !mounted) return;
    try {
      await context.read<AppState>().cloud.kyroomEmote(
        widget.roomId,
        target.id,
        kode,
      );
      if (mounted) {
        setState(
          () => _lemparan[target.id] = (
            DateTime.now().millisecondsSinceEpoch,
            kode,
          ),
        );
      }
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final saya = room?.anggota.where((a) => a.saya).firstOrNull;
    final sayaHost = room?.sayaHost ?? false;
    final sinyal = _nobar;
    final video = sinyal == null || room == null
        ? null
        : PanelNobar(
            key: _panel,
            sinyal: sinyal,
            pegang: saya != null && saya.id == room.pengendali,
            layarPenuh: _layarPenuh,
            onLayarPenuh: _aturLayarPenuh,
            onKirim: _kirimNobar,
            onStop: sayaHost
                ? () => _kirimNobar(
                    eps: '',
                    judul: '',
                    animeSlug: '',
                    posisiMs: 0,
                    main: false,
                    speed: 1,
                  )
                : null,
          );
    if (_layarPenuh && video != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _aturLayarPenuh(false);
        },
        child: Scaffold(backgroundColor: Colors.black, body: video),
      );
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(room?.nama ?? 'Kyroom'),
        actions: [
          if (room != null)
            IconButton(
              tooltip: 'Keluar room',
              onPressed: _keluar,
              icon: const Icon(KyoraIcons.logout, color: K.rose),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || room == null
          ? StatusPanel(title: _error ?? 'Room not found', onRetry: _muat)
          : Column(
              children: [
                if (video != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                    child: video,
                  )
                else if (sayaHost)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _mulaiNobar,
                        icon: const Icon(KyoraIcons.playArrow, size: 18),
                        label: const Text('Watch together'),
                      ),
                    ),
                  ),
                if (video != null && sayaHost)
                  TextButton.icon(
                    onPressed: _mulaiNobar,
                    icon: const Icon(KyoraIcons.search, size: 16),
                    label: const Text('Change series'),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              saya?.dibisukan == true
                                  ? 'You are muted by the host'
                                  : '${room.anggota.length}/${room.maks} people',
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: saya?.bisu == false ? 'Mic on' : 'Mic off',
                            onPressed: _busy || saya == null
                                ? null
                                : () => _run(
                                    () => _cloud.kyroomMic(
                                      widget.roomId,
                                      !saya.bisu,
                                    ),
                                  ),
                            icon: Icon(
                              saya?.bisu == false
                                  ? KyoraIcons.volumeUp
                                  : KyoraIcons.volumeOff,
                              color: saya?.bisu == false ? K.success : K.muted,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 12,
                        children: [
                          for (final a in room.anggota) _anggota(room, a),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Room chat',
                        style: TextStyle(
                          color: K.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (room.chat.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Text(
                            'No messages yet. Say hi.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: K.muted, fontSize: 11.5),
                          ),
                        )
                      else
                        for (final m in room.chat.reversed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipOval(
                                  child: Poster(
                                    m.avatarUrl,
                                    width: 28,
                                    height: 28,
                                    label: m.nama,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      color: K.surface,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        NamaWarna(
                                          m.nama,
                                          id: idWarnaNama(m.bingkai),
                                          cadangan: K.accent,
                                          ukuran: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        Text(
                                          m.teks,
                                          style: const TextStyle(
                                            color: K.text,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    4,
                    12,
                    10 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _chat,
                          maxLength: 1000,
                          decoration: const InputDecoration(
                            hintText: 'Message',
                            counterText: '',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Kirim chat',
                        onPressed: _busy ? null : _kirimChat,
                        icon: Icon(KyoraIcons.send, color: K.accent),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _ItemEmoteKyroom {
  const _ItemEmoteKyroom(this.kode, this.label, this.warna);
  final String kode, label;
  final Color warna;
}

const List<_ItemEmoteKyroom> _daftarEmoteKyroom = [
  _ItemEmoteKyroom('tomat', 'Tomat', Color(0xFFEF4444)),
  _ItemEmoteKyroom('hati', 'Hati', Color(0xFFF43F5E)),
  _ItemEmoteKyroom('kue', 'Kue', Color(0xFFF5B301)),
  _ItemEmoteKyroom('bunga', 'Bunga', Color(0xFFEC4899)),
  _ItemEmoteKyroom('salju', 'Salju', Color(0xFF38BDF8)),
  _ItemEmoteKyroom('api', 'Api', Color(0xFFF97316)),
  _ItemEmoteKyroom('bintang', 'Bintang', Color(0xFFFACC15)),
  _ItemEmoteKyroom('petir', 'Petir', Color(0xFFA855F7)),
];

class _EmoteKyroomPainter extends CustomPainter {
  const _EmoteKyroomPainter(this.kode, this.warna);
  final String kode;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = warna;
    final hi = Paint()..color = Colors.white.withValues(alpha: .75);
    switch (kode) {
      case 'tomat':
        canvas.drawCircle(Offset(w * .5, h * .58), w * .36, fill);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(w * .5, h * .24),
            width: w * .38,
            height: h * .14,
          ),
          Paint()..color = const Color(0xFF22C55E),
        );
      case 'hati':
        canvas.drawCircle(Offset(w * .34, h * .38), w * .22, fill);
        canvas.drawCircle(Offset(w * .66, h * .38), w * .22, fill);
        canvas.drawPath(
          Path()
            ..moveTo(w * .14, h * .46)
            ..lineTo(w * .86, h * .46)
            ..lineTo(w * .5, h * .86)
            ..close(),
          fill,
        );
      case 'kue':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * .16, h * .44, w * .68, h * .40),
            const Radius.circular(6),
          ),
          fill,
        );
        canvas.drawRect(Rect.fromLTWH(w * .45, h * .20, w * .10, h * .24), hi);
        canvas.drawCircle(
          Offset(w * .5, h * .16),
          w * .08,
          Paint()..color = const Color(0xFFF97316),
        );
      case 'bunga':
        for (var i = 0; i < 5; i++) {
          final dx = i == 0
              ? 1.0
              : (i == 1 ? .31 : (i == 2 ? -.81 : (i == 3 ? -.81 : .31)));
          final dy = i == 0
              ? 0.0
              : (i == 1 ? .95 : (i == 2 ? .59 : (i == 3 ? -.59 : -.95)));
          canvas.drawCircle(
            Offset(w * .5 + w * .24 * dx, h * .5 + h * .24 * dy),
            w * .17,
            fill,
          );
        }
        canvas.drawCircle(
          Offset(w * .5, h * .5),
          w * .13,
          Paint()..color = const Color(0xFFFEF08A),
        );
      case 'salju':
        final p = Paint()
          ..color = warna
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(w * .5, h * .14), Offset(w * .5, h * .86), p);
        canvas.drawLine(Offset(w * .14, h * .5), Offset(w * .86, h * .5), p);
        canvas.drawLine(Offset(w * .24, h * .24), Offset(w * .76, h * .76), p);
        canvas.drawLine(Offset(w * .76, h * .24), Offset(w * .24, h * .76), p);
      case 'api':
        canvas.drawPath(
          Path()
            ..moveTo(w * .5, h * .12)
            ..quadraticBezierTo(w * .86, h * .46, w * .72, h * .82)
            ..quadraticBezierTo(w * .5, h * .94, w * .28, h * .82)
            ..quadraticBezierTo(w * .14, h * .46, w * .5, h * .12)
            ..close(),
          fill,
        );
        canvas.drawCircle(
          Offset(w * .5, h * .66),
          w * .16,
          Paint()..color = const Color(0xFFFEF08A),
        );
      case 'bintang':
        canvas.drawPath(
          Path()
            ..moveTo(w * .5, h * .10)
            ..lineTo(w * .62, h * .38)
            ..lineTo(w * .90, h * .50)
            ..lineTo(w * .62, h * .62)
            ..lineTo(w * .50, h * .90)
            ..lineTo(w * .38, h * .62)
            ..lineTo(w * .10, h * .50)
            ..lineTo(w * .38, h * .38)
            ..close(),
          fill,
        );
      default: // petir
        canvas.drawPath(
          Path()
            ..moveTo(w * .58, h * .10)
            ..lineTo(w * .24, h * .54)
            ..lineTo(w * .48, h * .54)
            ..lineTo(w * .40, h * .90)
            ..lineTo(w * .76, h * .44)
            ..lineTo(w * .52, h * .44)
            ..close(),
          fill,
        );
    }
  }

  @override
  bool shouldRepaint(_EmoteKyroomPainter old) =>
      old.kode != kode || old.warna != warna;
}
