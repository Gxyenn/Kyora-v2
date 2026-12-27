import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/suara_native.dart';
import '../../data/suara_pcm.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/chat_ui.dart';
import '../widgets/common.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/kyroom_nobar.dart';
import '../widgets/suara_widgets.dart';
import '../widgets/warna_nama.dart';

/// Batasi geseran panel chat Kyroom agar tetap di layar dan tidak menutupi
/// status bar / bilah navigasi (DESIGN.md §9.1). Panel berjangkar bawah-tengah;
/// [geser] adalah translasi dari posisi jangkar itu.
Offset batasiGeserPanelChat({
  required Offset geser,
  required Size layar,
  required double lebarPanel,
  required double tinggiPanel,
  required double atasAman,
  required double bawahDasar,
  required double bawahMin,
}) {
  final dxMaks = math.max(0.0, (layar.width - lebarPanel) / 2 - 8);
  final dyMin = atasAman + 8 - (layar.height - bawahDasar - tinggiPanel);
  final dyMaks = bawahDasar - bawahMin;
  return Offset(
    geser.dx.clamp(-dxMaks, dxMaks),
    geser.dy.clamp(math.min(dyMin, dyMaks), math.max(dyMin, dyMaks)),
  );
}

/// Kyroom — daftar room, buat/gabung, chat, emote, suara PCM (160 ms,
/// long-poll gabungan suara/nobar/emote/chat), dan sinyal nobar.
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
    final nama = await showKyoraDialog<String>(
      context,
      judul: 'Buat Kyroom',
      anak: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 40,
        decoration: const InputDecoration(
          labelText: 'Nama room',
          counterText: '',
        ),
      ),
      labelKonfirmasi: 'Buat',
      onKonfirmasi: () => Navigator.pop(context, ctrl.text.trim()),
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
        padding: EdgeInsets.fromLTRB(
          KyoraDimensScope.of(context).paddingLayar,
          4,
          KyoraDimensScope.of(context).paddingLayar,
          32,
        ),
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
                        minimumSize: const Size(0, 44),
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
  late final SesiSuara _suara;
  String? _judulLayanan;
  final _panel = GlobalKey();
  final Map<String, (int, String)> _lemparan = {};
  // Panel chat mengambang §9.1: posisi awet selama di room ini (state baru =
  // room baru = reset), lencana belum dibaca bersih saat panel dibuka.
  bool _chatTerbuka = false;
  int _belumDibaca = 0;
  int? _chatTerakhir;
  Offset _geserPanel = Offset.zero;
  Size? _ukuranLayar;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _room = widget.awal;
    _chatTerakhir = _room?.chatN;
    _suara = SesiSuara(
      kirimSuara: (data) => _cloud.kyroomKirimSuara(widget.roomId, data),
      potongMs: SuaraPcm.potongKyroomMs,
      penguat: 1.6,
      onKeluarLayanan: () {
        if (mounted) _keluar();
      },
    )..addListener(_suaraBerubah);
    // Layanan latar depan menahan sesi suara saat aplikasi di latar/layar mati.
    _perbaruiLayanan(_room?.nama ?? 'Kyroom');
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    // §9.1: posisi panel reset saat ukuran layar berubah (rotasi/resize).
    final ukuran = MediaQuery.sizeOf(context);
    if (_ukuranLayar != null && _ukuranLayar != ukuran) {
      _geserPanel = Offset.zero;
    }
    _ukuranLayar = ukuran;
  }

  void _suaraBerubah() {
    if (mounted) setState(() {});
  }

  void _perbaruiLayanan(String judul) {
    if (_judulLayanan == judul) return;
    _judulLayanan = judul;
    _suara.mulaiLayanan(judul);
  }

  @override
  void dispose() {
    _aktif = false;
    _suara.removeListener(_suaraBerubah);
    _suara.berhentiLayanan();
    _suara.dispose();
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
        sejak = d.n;
        emoteN = d.emoteN;
        // Potongan suara langsung diputar; jangan ditahan jeda buatan.
        for (final potongan in d.suara) {
          _suara.terimaPotongan(potongan);
        }
        setState(() {
          if (d.adaNobarRev) _terimaNobar(d.nobar, d.nobarRev);
          for (final e in d.emote) {
            _lemparan[e.ke] = (e.n, e.kode);
          }
        });
        if (d.chat.isNotEmpty) {
          // Chat baru: segarkan daftar tanpa menahan long-poll suara.
          _muat(silent: true);
        }
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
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
      // §9.1: pesan baru saat panel tertutup hanya menaikkan lencana.
      if (_chatTerbuka) {
        _belumDibaca = 0;
        _chatTerakhir = room.chatN;
      } else if (_chatTerakhir == null || room.chatN < _chatTerakhir!) {
        _chatTerakhir = room.chatN;
      } else if (room.chatN > _chatTerakhir!) {
        _belumDibaca += room.chatN - _chatTerakhir!;
        _chatTerakhir = room.chatN;
      }
      setState(() {
        _room = room;
        _terimaNobar(room.nobar, room.nobarRev);
        _loading = false;
        _error = null;
      });
      _perbaruiLayanan(room.nama);
      // Dibisukan host saat mic hidup: siaran berhenti (persis KyroomSesi).
      final saya = room.anggota.where((a) => a.saya).firstOrNull;
      if (saya?.dibisukan == true && _suara.mic) {
        _suara.aturMic(false);
        _cloud.kyroomMic(widget.roomId, true).catchError((_) {});
      }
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

  /// Tombol Mic persis Kotlin: dibisukan host = tidak bereaksi; menyalakan
  /// meminta izin RECORD_AUDIO; status bisu dilaporkan ke server.
  Future<void> _toggleMic() async {
    final saya = _room?.anggota.where((a) => a.saya).firstOrNull;
    if (saya?.dibisukan == true) return;
    if (_suara.mic) {
      await _suara.aturMic(false);
      try {
        await _cloud.kyroomMic(widget.roomId, true);
      } catch (_) {}
      return;
    }
    final hidup = await _suara.aturMic(true);
    if (!hidup || !mounted) return;
    // Jenis layanan microphone dinyalakan ulang selagi aplikasi terlihat.
    _judulLayanan = null;
    _perbaruiLayanan(_room?.nama ?? 'Kyroom');
    try {
      await _cloud.kyroomMic(widget.roomId, false);
    } catch (_) {}
  }

  Future<void> _tanyaKeluar() async {
    final room = _room;
    final yakin = await showKyoraDialog<bool>(
      context,
      judul: 'Leave room?',
      isi: room != null && room.sayaHost && room.anggota.length > 1
          ? 'Another member will become the host.'
          : 'You will stop hearing the chat.',
      labelBatal: 'Cancel',
      labelKonfirmasi: 'Leave',
      bahaya: true,
    );
    if (yakin == true && mounted) await _keluar();
  }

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
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          ),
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
    // Diri sendiri memakai status mic lokal agar indikator langsung menyala.
    final mati = a.saya ? !_suara.mic : (a.bisu || a.dibisukan);
    final tuli = a.saya && _suara.tuli;
    final disenyapkan = _suara.senyap.contains(a.id);
    final level = a.saya ? _suara.levelSaya : _suara.levelBicara(a.id);
    final bersuara = level > 0.05 && !mati && !tuli && !disenyapkan;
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
                CincinBicara(level: bersuara ? level : 0, ukuran: 76),
                FramedAvatar(
                  url: a.avatarUrl,
                  size: 52,
                  frameId: a.bingkai,
                  userId: a.id,
                ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (tuli || disenyapkan || mati) ? K.rose : K.accent,
                    ),
                    child: Icon(
                      (tuli || disenyapkan)
                          ? KyoraIcons.volumeOff
                          : mati
                          ? Icons.mic_off
                          : Icons.mic,
                      color: Colors.white,
                      size: 13,
                    ),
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

  /// Popup anggota (§6/§9.1): emote custom (bukan emoji OS), mute lokal
  /// sebagai ikon di bar emote, aksi host/destruktif terpisah berwarna
  /// rose/#DC2626, tutup via X kanan-atas (bukan tombol Close bawah).
  Future<void> _pilihEmoteLempar(KyroomMember target) async {
    final senyap = _suara.senyap.contains(target.id);
    final sayaHost = _room?.sayaHost ?? false;
    Widget barisHost(
      IconData ikon,
      String label,
      Color warna,
      VoidCallback aksi,
    ) => InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: aksi,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Icon(ikon, size: 20, color: warna),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: warna,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
    final kode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: K.kacaKuat,
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FramedAvatar(
                    url: target.avatarUrl,
                    size: 36,
                    frameId: target.bingkai,
                    userId: target.id,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      target.nama,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Close',
                    child: GestureDetector(
                      onTap: () => Navigator.pop(s),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: K.secondary,
                        ),
                        child: const Icon(
                          KyoraIcons.close,
                          size: 18,
                          color: K.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Bar emote: label + mute/unmute lokal sebagai ikon (§6).
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Send emote',
                      style: TextStyle(
                        color: K.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: senyap ? 'Unmute' : 'Mute',
                    child: GestureDetector(
                      onTap: () {
                        _suara.aturSenyap(target.id, !senyap);
                        Navigator.pop(s);
                      },
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: senyap
                              ? K.rose.withValues(alpha: .18)
                              : K.kacaSedang,
                        ),
                        child: Icon(
                          senyap ? KyoraIcons.volumeOff : KyoraIcons.volumeUp,
                          size: 20,
                          color: senyap ? K.rose : K.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final e in _daftarEmoteKyroom)
                    Semantics(
                      button: true,
                      label: e.label,
                      child: GestureDetector(
                        onTap: () => Navigator.pop(s, e.kode),
                        child: Container(
                          decoration: BoxDecoration(
                            color: K.kacaTipis,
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
                    ),
                ],
              ),
              if (sayaHost) ...[
                const SizedBox(height: 14),
                barisHost(
                  KyoraIcons.volumeOff,
                  target.dibisukan
                      ? 'Unmute for everyone'
                      : 'Mute for everyone',
                  K.rose,
                  () {
                    Navigator.pop(s);
                    _aksiHost(target, target.dibisukan ? 'izinkan' : 'bisukan');
                  },
                ),
                barisHost(
                  KyoraIcons.logout,
                  'Remove from room',
                  K.destructiveDeep,
                  () {
                    Navigator.pop(s);
                    _aksiHost(target, 'keluarkan');
                  },
                ),
              ],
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

  void _aturChat(bool buka) {
    setState(() {
      _chatTerbuka = buka;
      if (buka) {
        // §9.1: lencana bersih segera saat panel dibuka.
        _belumDibaca = 0;
        _chatTerakhir = _room?.chatN ?? _chatTerakhir;
      }
    });
    if (!buka) FocusScope.of(context).unfocus();
  }

  /// Panel chat mengambang kompak non-blocking (§9.1): solid #141319,
  /// ~292dp, maxWidth 340, tanpa scrim layar penuh, bisa diseret dari
  /// handle/header, ketuk dua kali header kembali ke bawah-tengah.
  Widget _panelChat(KyroomRoom room) {
    final mq = MediaQuery.of(context);
    final layar = mq.size;
    final ime = mq.viewInsets.bottom;
    final nav = mq.padding.bottom;
    final lebar = math.min(340.0, layar.width - 24);
    final tinggi = (layar.height - mq.padding.top - ime - nav - 140).clamp(
      200.0,
      292.0,
    );
    // Keyboard terbuka: abaikan offset vertikal agar input tetap terlihat.
    final bawahDasar = ime > 0 ? ime + 10 : 104 + nav;
    final geser = batasiGeserPanelChat(
      geser: ime > 0 ? Offset(_geserPanel.dx, 0) : _geserPanel,
      layar: layar,
      lebarPanel: lebar,
      tinggiPanel: tinggi,
      atasAman: mq.padding.top,
      bawahDasar: bawahDasar,
      bawahMin: (ime > 0 ? ime : nav) + 8,
    );
    return Positioned(
      left: (layar.width - lebar) / 2,
      bottom: bawahDasar,
      width: lebar,
      height: tinggi,
      child: Transform.translate(
        offset: geser,
        child: IgnorePointer(
          ignoring: !_chatTerbuka,
          child: AnimatedOpacity(
            opacity: _chatTerbuka ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: AnimatedSlide(
              offset: _chatTerbuka ? Offset.zero : const Offset(0, .05),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: Material(
                color: K.sheetSurface,
                elevation: 12,
                shadowColor: Colors.black54,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    // Seret hanya dari handle/header; daftar tetap bisa scroll.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (d) => setState(() {
                        _geserPanel = batasiGeserPanelChat(
                          geser: _geserPanel + d.delta,
                          layar: layar,
                          lebarPanel: lebar,
                          tinggiPanel: tinggi,
                          atasAman: mq.padding.top,
                          bawahDasar: bawahDasar,
                          bawahMin: nav + 8,
                        );
                      }),
                      onDoubleTap: () =>
                          setState(() => _geserPanel = Offset.zero),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: K.kacaKuat,
                                borderRadius: BorderRadius.circular(50),
                              ),
                            ),
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Room chat',
                                    style: TextStyle(
                                      color: K.text,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Semantics(
                                  button: true,
                                  label: 'Close chat',
                                  child: GestureDetector(
                                    onTap: () => _aturChat(false),
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: K.secondary,
                                      ),
                                      child: const Icon(
                                        KyoraIcons.close,
                                        size: 18,
                                        color: K.text,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: room.chat.isEmpty
                          ? const Center(
                              child: Text(
                                'No messages yet. Say hi.',
                                style: TextStyle(
                                  color: K.muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scroll,
                              reverse: true,
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                              itemCount: room.chat.length,
                              itemBuilder: (_, i) {
                                final m = room.chat[room.chat.length - 1 - i];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      FramedAvatar(
                                        url: m.avatarUrl,
                                        size: 28,
                                        frameId: m.bingkai,
                                        userId: m.dari,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 9,
                                          ),
                                          decoration: dekorasiGelembung(
                                            dariAku: m.saya,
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
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                      child: BarInputChat(
                        controller: _chat,
                        petunjuk: 'Message',
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _kirimChat(),
                        onKirim: _kirimChat,
                        mengirim: _busy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
              icon: const Icon(
                KyoraIcons.logout,
                size: K.ikonAksi,
                color: K.rose,
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          (_loading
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
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 12,
                            children: [
                              for (final a in room.anggota) _anggota(room, a),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Baris kontrol panggilan: Mic/Speaker/Deafen/Chat/Leave.
                    // Chat membuka panel mengambang §9.1 dengan lencana unread.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          TombolPanggilan(
                            ikon: _suara.mic ? Icons.mic : Icons.mic_off,
                            label: _suara.mic ? 'Mic on' : 'Mic off',
                            aktif: _suara.mic,
                            onTap: _toggleMic,
                          ),
                          TombolPanggilan(
                            ikon: KyoraIcons.volumeUp,
                            label: 'Speaker',
                            aktif: _suara.keras,
                            onTap: () => _suara.aturPengeras(!_suara.keras),
                          ),
                          TombolPanggilan(
                            ikon: KyoraIcons.volumeOff,
                            label: 'Deafen',
                            aktif: _suara.tuli,
                            onTap: () => _suara.aturTuli(!_suara.tuli),
                          ),
                          TombolPanggilan(
                            ikon: KyoraIcons.chatBubble,
                            label: 'Chat',
                            aktif: _chatTerbuka,
                            lencana: _belumDibaca,
                            onTap: () => _aturChat(!_chatTerbuka),
                          ),
                          TombolPanggilan(
                            ikon: KyoraIcons.logout,
                            label: 'Leave',
                            aktif: true,
                            warna: K.rose,
                            onTap: _tanyaKeluar,
                          ),
                        ],
                      ),
                    ),
                  ],
                )),
          if (room != null && !_loading && _error == null) _panelChat(room),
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
