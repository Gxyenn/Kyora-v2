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
  Timer? _timer;

  KyroomSession get sesi => KyroomSession.instance;

  @override
  void initState() {
    super.initState();
    sesi.pasangGateway(KyroomGatewayApp(context.read<AppState>()));
    unawaited(_muat());
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_muat()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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

  Future<void> _masuk(Future<KyroomRoom> Function() aksi) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    try {
      // Masih di room lain: tinggalkan dulu sampai server melepas
      // membership, kalau tidak buat/gabung kena 409.
      if (sesi.room != null) await sesi.keluarDanTunggu();
      final room = await aksi();
      await sesi.mulai(room);
      if (mounted) setState(() => _galat = '');
    } catch (e) {
      if (mounted) setState(() => _galat = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _buat() async {
    final ctrl = TextEditingController();
    final nama = await showKyoraDialog<String>(
      context,
      judul: 'Buat Room',
      labelBatal: 'Batal',
      labelKonfirmasi: 'Buat',
      anak: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 40,
        decoration: const InputDecoration(
          labelText: 'Nama room',
          counterText: '',
        ),
      ),
      onKonfirmasi: () {
        final v = ctrl.text.trim();
        if (v.length >= 3) Navigator.pop(context, v);
      },
    );
    ctrl.dispose();
    if (nama == null || nama.length < 3 || !mounted) return;
    await _masuk(() => sesi.gateway.buat(nama));
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final pesan = _galat.isNotEmpty ? _galat : _galatMuat;
    final daftar = _rooms;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Kyroom',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: pad),
            child: GestureDetector(
              onTap: _sibuk ? null : _buat,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  gradient: K.primaryBrush,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(KyoraIcons.plus, color: Colors.white, size: 18),
                    SizedBox(width: 5),
                    Text(
                      'Buat',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (pesan.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  pesan,
                  style: const TextStyle(color: K.rose, fontSize: 12),
                ),
              ),
            ),
          Expanded(
            child: daftar == null || daftar.isEmpty
                ? Center(
                    child: Container(
                      margin: EdgeInsets.symmetric(horizontal: pad),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 20,
                      ),
                      decoration: BoxDecoration(
                        color: K.kartuTipis,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: K.hairlineSoft),
                      ),
                      child: Text(
                        daftar == null
                            ? 'Memuat room…'
                            : 'Belum ada room. Buat satu yuk.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: K.secondaryText,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      pad,
                      4,
                      pad,
                      32 + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: daftar.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final r = daftar[i];
                      final host = r.anggota
                          .where((a) => a.id == r.host)
                          .firstOrNull;
                      return Material(
                        color: K.kartuTipis,
                        borderRadius: BorderRadius.circular(28),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(28),
                          onTap: _sibuk
                              ? null
                              : () {
                                  if (sesi.room?.id == r.id) {
                                    sesi.bukaPenuh();
                                  } else {
                                    unawaited(
                                      _masuk(() => sesi.gateway.gabung(r.id)),
                                    );
                                  }
                                },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 58,
                                  child: Center(
                                    child: FramedAvatar(
                                      url: host?.avatarUrl ?? '',
                                      size: 48,
                                      frameId: host?.bingkai ?? '',
                                      userId: r.host,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.nama,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: K.text,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      NamaWarna(
                                        host?.nama ?? '',
                                        id: idWarnaNama(host?.bingkai ?? ''),
                                        cadangan: K.muted,
                                        ukuran: 13,
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: K.action.withValues(alpha: .22),
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        KyoraIcons.groups,
                                        size: 15,
                                        color: K.accent,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        '${r.anggota.length}/${r.maks}',
                                        style: TextStyle(
                                          color: K.accent,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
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
        await showModalBottomSheet<
          ({String eps, String judul, String animeSlug})
        >(
          context: konteksDialogKyora(context),
          isScrollControlled: true,
          backgroundColor: K.sheetSurface,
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
    final yakin = await showKyoraDialog<bool>(
      konteksDialogKyora(context),
      judul: 'Keluar room?',
      isi: room != null && room.sayaHost && room.anggota.length > 1
          ? 'Anggota lain akan jadi host.'
          : 'Kamu tidak akan mendengar obrolan lagi.',
      labelBatal: 'Batal',
      labelKonfirmasi: 'Keluar',
      bahaya: true,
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
                              onPressed: sesi.perkecil,
                              style: IconButton.styleFrom(
                                backgroundColor: K.secondary,
                              ),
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
                                  fontSize: 24,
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
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: K.primaryBrush,
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        KyoraIcons.liveTv,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Nonton anime',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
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
                        padding: layarBesar
                            ? EdgeInsets.zero
                            : EdgeInsets.symmetric(horizontal: pad),
                        child: PanelNobar(
                          sesi: sesi,
                          besar: layarBesar,
                          onBesar: _aturBesar,
                        ),
                      ),
                    if (!layarBesar) ...[
                      Padding(
                        padding: EdgeInsets.fromLTRB(pad, 6, pad, 2),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _PilStatusKyroom(
                              ikon: KyoraIcons.groups,
                              teks: sesi.dibisukan
                                  ? 'Kamu dibisukan host'
                                  : '${room.anggota.length}/${room.maks} orang',
                              warna: sesi.dibisukan ? K.rose : K.accent,
                            ),
                            if (sesi.menyambung)
                              const _PilStatusKyroom(
                                ikon: KyoraIcons.cloudOff,
                                teks: 'Koneksi putus, menyambung lagi…',
                                warna: K.rose,
                              ),
                            if (sesi.pengendaliSementara)
                              const _PilStatusKyroom(
                                ikon: KyoraIcons.liveTv,
                                teks: 'Host pergi, kamu pegang video',
                                warna: K.gold,
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: GridView.builder(
                          padding: EdgeInsets.symmetric(
                            horizontal: pad,
                            vertical: 12,
                          ),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                mainAxisExtent: 174,
                              ),
                          itemCount: room.anggota.length,
                          itemBuilder: (_, i) {
                            final a = room.anggota[i];
                            final terkena = sesi.emoteAktif
                                .where((e) => e.emote.ke == a.id)
                                .lastOrNull
                                ?.emote
                                .n;
                            return _KartuAnggota(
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
                              terkenaEmoteId: terkena ?? 0,
                              onTap: a.saya
                                  ? null
                                  : () => tampilPopupAnggotaKyroom(
                                      context,
                                      sesi: sesi,
                                      target: a,
                                    ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          8,
                          pad,
                          12 + MediaQuery.paddingOf(context).bottom,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: K.sheetSurface,
                            borderRadius: BorderRadius.circular(32),
                            border: Border.all(color: K.hairline),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TombolPanggilan(
                                  ikon: sesi.micHidup
                                      ? Icons.mic
                                      : Icons.mic_off,
                                  label: sesi.micHidup
                                      ? 'Mik nyala'
                                      : 'Mik mati',
                                  aktif: sesi.micHidup,
                                  onTap: () =>
                                      unawaited(sesi.aturMic(!sesi.micDiminta)),
                                ),
                              ),
                              Expanded(
                                child: TombolPanggilan(
                                  ikon: KyoraIcons.volumeUp,
                                  label: 'Pengeras',
                                  aktif: suara?.keras ?? true,
                                  onTap: () => unawaited(
                                    sesi.aturPengeras(!(suara?.keras ?? true)),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: TombolPanggilan(
                                  ikon: KyoraIcons.volumeOff,
                                  label: 'Bisu',
                                  aktif: suara?.tuli ?? false,
                                  onTap: () =>
                                      sesi.aturTuli(!(suara?.tuli ?? false)),
                                ),
                              ),
                              Expanded(
                                child: TombolPanggilan(
                                  ikon: KyoraIcons.forum,
                                  label: 'Obrolan',
                                  aktif: sesi.chatTerbuka,
                                  lencana: sesi.belumDibaca,
                                  onTap: () =>
                                      sesi.aturChatTerbuka(!sesi.chatTerbuka),
                                ),
                              ),
                              Expanded(
                                child: TombolPanggilan(
                                  ikon: KyoraIcons.logout,
                                  label: 'Keluar',
                                  aktif: true,
                                  warna: K.rose,
                                  onTap: _tanyaKeluar,
                                ),
                              ),
                            ],
                          ),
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
    duration: const Duration(milliseconds: 300),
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
        if (mounted && !MediaQuery.disableAnimationsOf(context)) {
          _guncang.forward(from: 0);
        }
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: K.kartuTipis,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: widget.host ? K.gold.withValues(alpha: .55) : K.hairlineSoft,
          ),
        ),
        child: Column(
          children: [
            AnimatedBuilder(
              animation: _guncang,
              builder: (_, anak) {
                final fase = _guncang.value;
                final geserX = fase > 0
                    ? math.sin(fase * 4 * math.pi) * (1 - fase) * 16
                    : 0.0;
                final skala = fase > 0
                    ? 1 + math.sin(fase * math.pi) * .09
                    : 1.0;
                return Transform.translate(
                  offset: Offset(geserX, 0),
                  child: Transform.scale(scale: skala, child: anak),
                );
              },
              child: SizedBox(
                key: widget.kunciAvatar,
                width: 108,
                height: 108,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    CincinBicara(
                      level: bersuara ? widget.level : 0,
                      ukuran: 108,
                    ),
                    FramedAvatar(
                      url: a.avatarUrl,
                      size: 56,
                      frameId: a.bingkai,
                      userId: a.id,
                    ),
                    Positioned(
                      right: 19,
                      bottom: 19,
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
            NamaWarna(
              a.saya ? 'Kamu' : a.nama,
              id: idWarnaNama(a.bingkai),
              cadangan: K.text,
              ukuran: 13.5,
              fontWeight: FontWeight.w700,
            ),
            if (widget.host)
              Container(
                margin: const EdgeInsets.only(top: 3),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                  color: K.gold,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Text(
                  'Host',
                  style: TextStyle(
                    color: Color(0xFF241A00),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pil status kecil di bawah header room (jumlah orang / koneksi / host).
class _PilStatusKyroom extends StatelessWidget {
  const _PilStatusKyroom({
    required this.ikon,
    required this.teks,
    required this.warna,
  });
  final IconData ikon;
  final String teks;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: warna.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(ikon, size: 15, color: warna),
        const SizedBox(width: 6),
        Text(
          teks,
          style: TextStyle(
            color: warna,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
