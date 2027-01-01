import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../../state/kyroom_session.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/clan_gaya.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/kyroom_interaksi.dart';
import '../widgets/kyroom_nobar.dart';
import '../widgets/suara_widgets.dart';
import '../widgets/warna_nama.dart';

/// Lobi Kyroom: daftar room (segar tiap 3 detik), buat, dan gabung.
/// Masuk room memulai [KyroomSession] global; halaman room penuh adalah
/// overlay di atas semua layar, bukan route (port `KyroomScreen` Kotlin).
class KyroomScreen extends StatefulWidget {
  const KyroomScreen({super.key});
  @override
  State<KyroomScreen> createState() => _KyroomScreenState();
}

class _KyroomScreenState extends State<KyroomScreen> {
  List<KyroomRoom>? _rooms;
  String _galat = '';
  String _galatMuat = '';
  bool _sibuk = false;
  bool _mengisiNama = false;
  String? _idSesi;
  Timer? _timer;

  KyroomSession get sesi => KyroomSession.instance;

  @override
  void initState() {
    super.initState();
    sesi.pasangGateway(KyroomGatewayApp(context.read<AppState>()));
    _idSesi = sesi.room?.id;
    sesi.addListener(_sesiBerubah);
    unawaited(_muat());
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_muat()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    sesi.removeListener(_sesiBerubah);
    super.dispose();
  }

  /// Sesi sering memberi tahu (suara, emote): bangun ulang hanya saat masuk
  /// atau keluar room, lalu segarkan daftarnya.
  void _sesiBerubah() {
    if (!mounted || sesi.room?.id == _idSesi) return;
    setState(() => _idSesi = sesi.room?.id);
    unawaited(_muat());
  }

  Future<void> _muat() async {
    try {
      final list = await sesi.gateway.rooms();
      if (mounted) {
        setState(() {
          _rooms = list;
          _galatMuat = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _galatMuat = friendlyError(e));
    }
  }

  /// [tujuan]: room yang digabung; keanggotaan di room itu tidak dilepas
  /// (melepasnya bisa menutup room yang hanya berisi kita).
  Future<void> _masuk(
    Future<KyroomRoom> Function() aksi, {
    String? tujuan,
  }) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    try {
      // Masih di room lain: tinggalkan dulu sampai server melepas
      // membership, kalau tidak buat/gabung kena 409.
      if (sesi.room != null) await sesi.keluarDanTunggu();
      // Pindah room: keanggotaan tertinggal tetap dianggap hidup oleh
      // server, jadi lepas dulu. Saat membuat room ini tidak pernah terjadi.
      if (tujuan != null) {
        for (final r in await sesi.gateway.rooms()) {
          if (r.id != tujuan && r.anggota.any((a) => a.saya)) {
            await sesi.gateway.keluar(r.id);
          }
        }
      }
      final room = await aksi();
      await sesi.mulai(room);
      if (mounted) setState(() => _galat = '');
    } catch (e) {
      if (mounted) setState(() => _galat = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  bool _sudahPunya(List<KyroomRoom> rooms) =>
      sesi.room != null || rooms.any((r) => r.anggota.any((a) => a.saya));

  /// Satu akun satu room: ditolak bila masih tercatat di room mana pun.
  Future<KyroomRoom> _buatBaru(String nama) async {
    if (_sudahPunya(await sesi.gateway.rooms())) {
      throw const AppFailure(
        'You already have a room. Open it from the list and leave it first.',
      );
    }
    return sesi.gateway.buat(nama);
  }

  Future<void> _buat() async {
    if (_sibuk || _mengisiNama || _sudahPunya(_rooms ?? const [])) return;
    _mengisiNama = true;
    // Tanpa controller: sheet masih beranimasi tutup setelah Future selesai.
    var ketikan = '';
    void kirim(BuildContext sheet) {
      final v = ketikan.trim();
      if (v.length >= 3) Navigator.pop(sheet, v);
    }

    final nama = await sheetKyroom<String>(
      context,
      (sheet) => IsiSheetKyroom(
        judul: 'Create room',
        label: 'Create',
        onTap: () => kirim(sheet),
        anak: TextField(
          onChanged: (v) => ketikan = v,
          onSubmitted: (_) => kirim(sheet),
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
            hintText: 'Room name (min. 3 letters)',
            counterText: '',
          ),
        ),
      ),
    );
    _mengisiNama = false;
    if (nama == null || nama.length < 3 || !mounted) return;
    await _masuk(() => _buatBaru(nama));
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final pesan = _galat.isNotEmpty ? _galat : _galatMuat;
    final daftar = _rooms;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Kyroom')),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            pad,
            4,
            pad,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (daftar != null && !_sudahPunya(daftar))
              _SampulKyroom(onBuat: _sibuk ? null : _buat),
            if (pesan.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  pesan,
                  style: const TextStyle(color: K.rose, fontSize: 12),
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Live rooms',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${daftar?.length ?? 0}',
                  style: const TextStyle(color: K.muted, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (daftar == null)
              const _KartuKosong(
                ikon: Icons.hourglass_top_rounded,
                judul: 'Loading...',
                isi: 'Looking for open rooms.',
              )
            else if (daftar.isEmpty)
              const _KartuKosong(
                ikon: Icons.meeting_room_rounded,
                judul: 'No rooms yet',
                isi: 'Create one and your friends can join from this list.',
              )
            else
              for (final r in daftar) ...[
                _KartuRoom(
                  room: r,
                  onTap: _sibuk
                      ? null
                      : () {
                          if (sesi.room?.id == r.id) {
                            sesi.bukaPenuh();
                          } else {
                            unawaited(
                              _masuk(
                                () => sesi.gateway.gabung(r.id),
                                tujuan: r.id,
                              ),
                            );
                          }
                        },
                ),
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }
}

/// Kartu pembuka lobi: penjelasan singkat, fitur, dan tombol buat room.
class _SampulKyroom extends StatelessWidget {
  const _SampulKyroom({required this.onBuat});
  final VoidCallback? onBuat;

  static const _fitur = [
    (Icons.mic_rounded, 'Voice chat'),
    (Icons.live_tv_rounded, 'Watch together'),
    (Icons.emoji_emotions_rounded, 'Emotes'),
  ];

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: GayaClan.kartuUtama(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Hang out in a room',
          style: TextStyle(
            color: K.text,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Talk, chat, and watch anime in sync with up to 8 people.',
          style: TextStyle(color: K.muted, fontSize: 12, height: 1.4),
        ),
        const SizedBox(height: 14),
        Row(
          spacing: 8,
          children: [
            for (final (ikon, label) in _fitur)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: GayaClan.kartuUtama(),
                  child: Column(
                    spacing: 5,
                    children: [
                      Icon(ikon, size: 20, color: K.accent),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: const TextStyle(color: K.text, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: onBuat,
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(50),
            ),
            child: const Text(
              '+ Create room',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _KartuKosong extends StatelessWidget {
  const _KartuKosong({
    required this.ikon,
    required this.judul,
    required this.isi,
  });
  final IconData ikon;
  final String judul, isi;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
    decoration: GayaClan.kartuUtama(),
    child: Column(
      children: [
        Icon(ikon, size: 30, color: K.accent),
        const SizedBox(height: 10),
        Text(
          judul,
          style: const TextStyle(
            color: K.text,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          isi,
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
      ],
    ),
  );
}

/// Satu room di lobi: host, nama room, tontonan aktif, dan isi room.
class _KartuRoom extends StatelessWidget {
  const _KartuRoom({required this.room, required this.onTap});
  final KyroomRoom room;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final host = room.anggota.where((a) => a.id == room.host).firstOrNull;
    final tonton = room.nobar?.judul ?? '';
    final penuh = room.anggota.length >= room.maks;
    return Material(
      color: K.kartuTipis,
      borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
      child: InkWell(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 70,
                child: Center(
                  child: FramedAvatar(
                    url: host?.avatarUrl ?? '',
                    size: 40,
                    frameId: host?.bingkai ?? '',
                    userId: room.host,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      room.nama,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    NamaWarna(
                      host?.nama ?? '',
                      id: idWarnaNama(host?.bingkai ?? ''),
                      cadangan: K.muted,
                      ukuran: 12,
                    ),
                    if (tonton.isNotEmpty)
                      Text(
                        'Watching $tonton',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: K.accent, fontSize: 11),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                penuh ? 'Full' : '${room.anggota.length}/${room.maks}',
                style: TextStyle(
                  color: penuh ? K.rose : K.accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halaman room penuh (overlay). Kembali hanya memperkecil; sesinya
/// dipegang [KyroomSession] (port `RuangKyroom` Kotlin).
class RuangKyroom extends StatefulWidget {
  const RuangKyroom({super.key, required this.sesi});
  final KyroomSession sesi;
  @override
  State<RuangKyroom> createState() => RuangKyroomState();
}

class RuangKyroomState extends State<RuangKyroom> {
  bool _besar = false;
  final _kunciRoot = GlobalKey();
  final Map<String, GlobalKey> _kunciAvatar = {};
  final Map<String, Offset> _posisiAvatar = {};

  KyroomSession get sesi => widget.sesi;

  @override
  void initState() {
    super.initState();
    sesi.addListener(_berubah);
  }

  @override
  void dispose() {
    sesi.removeListener(_berubah);
    if (_besar) _kembalikanLayar();
    super.dispose();
  }

  void _berubah() {
    if (!mounted) return;
    if (sesi.room?.nobar == null && _besar) {
      _besar = false;
      _kembalikanLayar();
    }
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _ukurAvatar());
  }

  void _ukurAvatar() {
    if (!mounted) return;
    final konteksRoot = _kunciRoot.currentContext;
    if (konteksRoot == null || !konteksRoot.mounted) return;
    final root = konteksRoot.findRenderObject() as RenderBox?;
    if (root == null || !root.hasSize) return;
    var berubah = false;
    for (final entry in _kunciAvatar.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final pusat = box.localToGlobal(
        Offset(box.size.width / 2, box.size.height / 2),
        ancestor: root,
      );
      if (_posisiAvatar[entry.key] != pusat) {
        _posisiAvatar[entry.key] = pusat;
        berubah = true;
      }
    }
    if (berubah && mounted) setState(() {});
  }

  /// Tombol kembali sistem saat room penuh: tutup chat, keluar layar
  /// besar, atau perkecil — tidak pernah keluar sesi.
  bool tanganiKembali() {
    if (sesi.chatTerbuka) {
      sesi.aturChatTerbuka(false);
    } else if (_besar) {
      _aturBesar(false);
    } else {
      sesi.perkecil();
    }
    return true;
  }

  void _kembalikanLayar() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _aturBesar(bool besar) {
    setState(() => _besar = besar);
    if (besar) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      _kembalikanLayar();
    }
  }

  Future<void> _cariNobar() async {
    final pilih =
        await showSheetHalus<({String eps, String judul, String animeSlug})>(
          context: konteksDialogKyora(context),
          isScrollControlled: true,
          showDragHandle: true,
          backgroundColor: K.sheetSurface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          builder: (_) => const CariNobar(),
        );
    if (pilih == null || !mounted) return;
    await sesi.kirimNobar(
      eps: pilih.eps,
      judul: pilih.judul,
      animeSlug: pilih.animeSlug,
      posisiMs: 0,
      main: true,
      speed: 1,
    );
  }

  Future<void> _tanyaKeluar() async {
    final room = sesi.room;
    final yakin = await sheetKyroom<bool>(
      context,
      (sheet) => IsiSheetKyroom(
        judul: 'Leave room?',
        label: 'Leave',
        bahaya: true,
        onTap: () => Navigator.pop(sheet, true),
        anak: Text(
          room != null && room.sayaHost && room.anggota.length > 1
              ? 'Another member will become the host.'
              : 'You will stop hearing the chat.',
          style: const TextStyle(color: K.muted, fontSize: 13),
        ),
      ),
    );
    if (yakin == true) sesi.keluar();
  }

  @override
  Widget build(BuildContext context) {
    final room = sesi.room;
    if (room == null) return const SizedBox.shrink();
    // Di dalam PiP hanya video yang tampil memenuhi jendela popup.
    if (sesi.diPip && room.nobar != null) {
      return Material(
        color: Colors.black,
        child: PanelNobar(sesi: sesi, besar: true, onBesar: (_) {}),
      );
    }
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final layarBesar = _besar && room.nobar != null;
    final modeKomik = const {
      'manga',
      'manhwa',
      'manhua',
    }.contains(context.watch<AppState>().contentMode);
    final suara = sesi.suara;
    return Material(
      color: K.background,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, batas) {
            sesi.catatUkuranLayarChat(batas.biggest);
            return Stack(
              key: _kunciRoot,
              children: [
                Column(
                  children: [
                    if (!layarBesar)
                      Padding(
                        padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Perkecil',
                              visualDensity: VisualDensity.compact,
                              onPressed: sesi.perkecil,
                              icon: const Icon(
                                KyoraIcons.arrowBack,
                                color: K.text,
                                size: K.ikonAksi,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                room.nama,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.4,
                                ),
                              ),
                            ),
                            if (room.sayaHost && !modeKomik)
                              GestureDetector(
                                onTap: _cariNobar,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: K.kartuTipis,
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.movie_filter_rounded,
                                        color: K.accent,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 6),
                                      const Text(
                                        'Pick anime',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (room.nobar != null)
                      Padding(
                        padding: EdgeInsets.zero,
                        child: PanelNobar(
                          sesi: sesi,
                          besar: layarBesar,
                          onBesar: _aturBesar,
                        ),
                      ),
                    if (!layarBesar) ...[
                      if (sesi.menyambung)
                        Padding(
                          padding: EdgeInsets.fromLTRB(pad, 4, pad, 0),
                          child: const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Connection lost. Reconnecting...',
                              style: TextStyle(color: K.rose, fontSize: 12),
                            ),
                          ),
                        ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(pad, 4, pad, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            sesi.dibisukan
                                ? 'You are muted by the host'
                                : '${room.anggota.length}/${room.maks} people',
                            style: TextStyle(
                              color: sesi.dibisukan ? K.rose : K.muted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      if (sesi.pengendaliSementara)
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: pad),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Host is away. You control the video for now.',
                              style: TextStyle(color: K.accent, fontSize: 12),
                            ),
                          ),
                        ),
                      Expanded(
                        // Daftar dari kiri atas; saat anime diputar otomatis
                        // turun ke bawah pemutar.
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (_) {
                            _ukurAvatar();
                            return false;
                          },
                          // Avatar mengalir horizontal lalu turun ke baris
                          // berikutnya (grid), bukan satu kolom vertikal.
                          child: GridView.extent(
                            maxCrossAxisExtent: 92,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 6,
                            childAspectRatio: 0.68,
                            padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
                            children: [
                              for (final a in room.anggota)
                                _KartuAnggota(
                                  key: ValueKey(a.id),
                                  kunciAvatar: _kunciAvatar.putIfAbsent(
                                    a.id,
                                    GlobalKey.new,
                                  ),
                                  anggota: a,
                                  host: a.id == room.host,
                                  level: a.saya
                                      ? (suara?.levelSaya ?? 0)
                                      : (suara?.levelBicara(a.id) ?? 0),
                                  micLokalHidup: sesi.micHidup,
                                  tuli: a.saya && (suara?.tuli ?? false),
                                  disenyapkan:
                                      suara?.senyap.contains(a.id) ?? false,
                                  terkenaEmoteId:
                                      sesi.emoteAktif
                                          .where((e) => e.emote.ke == a.id)
                                          .lastOrNull
                                          ?.emote
                                          .n ??
                                      0,
                                  onTap: a.saya
                                      ? null
                                      : () => tampilPopupAnggotaKyroom(
                                          context,
                                          sesi: sesi,
                                          target: a,
                                        ),
                                ),
                              if (room.maks > room.anggota.length)
                                _KursiSisa(room.maks - room.anggota.length),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          pad,
                          pad,
                          pad + MediaQuery.paddingOf(context).bottom,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            TombolPanggilan(
                              ikon: sesi.micHidup ? Icons.mic : Icons.mic_off,
                              label: sesi.micHidup ? 'Mic on' : 'Mic off',
                              aktif: sesi.micHidup,
                              onTap: () =>
                                  unawaited(sesi.aturMic(!sesi.micDiminta)),
                            ),
                            TombolPanggilan(
                              ikon: KyoraIcons.volumeUp,
                              label: 'Speaker',
                              aktif: suara?.keras ?? true,
                              onTap: () => unawaited(
                                sesi.aturPengeras(!(suara?.keras ?? true)),
                              ),
                            ),
                            TombolPanggilan(
                              ikon: KyoraIcons.volumeOff,
                              label: 'Deafen',
                              aktif: suara?.tuli ?? false,
                              onTap: () =>
                                  sesi.aturTuli(!(suara?.tuli ?? false)),
                            ),
                            TombolPanggilan(
                              ikon: KyoraIcons.forum,
                              label: 'Chat',
                              aktif: sesi.chatTerbuka,
                              lencana: sesi.belumDibaca,
                              onTap: () =>
                                  sesi.aturChatTerbuka(!sesi.chatTerbuka),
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
                  ],
                ),
                if (!layarBesar)
                  LapisanLemparEmote(
                    emoteAktif: sesi.emoteAktif,
                    posisiAvatar: _posisiAvatar,
                    ukuranLayar: batas.biggest,
                  ),
                if (sesi.chatTerbuka && !layarBesar)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom:
                        MediaQuery.viewInsetsOf(context).bottom +
                        MediaQuery.paddingOf(context).bottom +
                        12,
                    child: Center(
                      child: PopupChatKyroom(
                        sesi: sesi,
                        area: batas.biggest,
                        atasAman: MediaQuery.paddingOf(context).top,
                        bawahAman: MediaQuery.paddingOf(context).bottom + 12,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Satu penanda untuk semua kursi yang masih kosong.
class _KursiSisa extends StatelessWidget {
  const _KursiSisa(this.sisa);
  final int sisa;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 80,
        height: 80,
        child: Center(
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: K.kartuTipis,
              shape: BoxShape.circle,
            ),
            child: Text(
              '+$sisa',
              style: const TextStyle(
                color: K.muted,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
      const Text('Open seats', style: TextStyle(color: K.muted, fontSize: 12)),
    ],
  );
}

class _KartuAnggota extends StatefulWidget {
  const _KartuAnggota({
    super.key,
    required this.kunciAvatar,
    required this.anggota,
    required this.host,
    required this.level,
    required this.micLokalHidup,
    required this.tuli,
    required this.disenyapkan,
    required this.terkenaEmoteId,
    required this.onTap,
  });
  final GlobalKey kunciAvatar;
  final KyroomMember anggota;
  final bool host;
  final double level;
  final bool micLokalHidup;
  final bool tuli;
  final bool disenyapkan;
  final int terkenaEmoteId;
  final VoidCallback? onTap;

  @override
  State<_KartuAnggota> createState() => _KartuAnggotaState();
}

class _KartuAnggotaState extends State<_KartuAnggota>
    with SingleTickerProviderStateMixin {
  late final AnimationController _guncang = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  Timer? _tunda;

  @override
  void didUpdateWidget(_KartuAnggota old) {
    super.didUpdateWidget(old);
    if (widget.terkenaEmoteId != 0 &&
        widget.terkenaEmoteId != old.terkenaEmoteId) {
      // Guncang saat proyektil mendarat (~520 ms setelah dilempar).
      _tunda?.cancel();
      _tunda = Timer(const Duration(milliseconds: 520), () {
        if (mounted) _guncang.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    _tunda?.cancel();
    _guncang.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.anggota;
    final mati = a.saya ? !widget.micLokalHidup : (a.bisu || a.dibisukan);
    final bersuara =
        widget.level > 0.05 && !mati && !widget.tuli && !widget.disenyapkan;
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _guncang,
            builder: (_, anak) {
              final fase = _guncang.value;
              final geserX = fase > 0
                  ? math.sin(fase * 4 * math.pi) * (1 - fase) * 16
                  : 0.0;
              final skala = fase > 0 ? 1 + math.sin(fase * math.pi) * .09 : 1.0;
              return Transform.translate(
                offset: Offset(geserX, 0),
                child: Transform.scale(scale: skala, child: anak),
              );
            },
            child: SizedBox(
              key: widget.kunciAvatar,
              width: 80,
              height: 80,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  CincinBicara(level: bersuara ? widget.level : 0, ukuran: 80),
                  FramedAvatar(
                    url: a.avatarUrl,
                    size: 40,
                    frameId: a.bingkai,
                    userId: a.id,
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (widget.tuli || widget.disenyapkan || mati)
                            ? K.rose
                            : K.accent,
                      ),
                      child: Icon(
                        (widget.tuli || widget.disenyapkan)
                            ? KyoraIcons.volumeOff
                            : mati
                            ? Icons.mic_off
                            : Icons.mic,
                        color: Colors.white,
                        size: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: NamaWarna(
              a.saya ? 'You' : a.nama,
              id: idWarnaNama(a.bingkai),
              cadangan: K.text,
              ukuran: 12.5,
              fontWeight: FontWeight.w700,
              textAlign: TextAlign.center,
            ),
          ),
          if (widget.host)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: K.gold.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(50),
              ),
              child: const Text(
                'HOST',
                style: TextStyle(
                  color: K.gold,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .6,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
