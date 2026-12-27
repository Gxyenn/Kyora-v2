import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../data/catur.dart';
import '../../data/cloud_api.dart';
import '../../data/game_models.dart';
import '../../data/suara_catur.dart';
import '../../data/suara_native.dart';
import '../../data/suara_pcm.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/suara_widgets.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';

/// Warna tetap layar duel (`PapanCaturScreen.kt`): panel kaca, teks, redup.
/// Aksen mengikuti tema aplikasi (`EmasCatur` = KyoraPrimary Kotlin).
const Color _panelCatur = K.panelIsi;
const Color _teksCatur = K.text;
const Color _redupCatur = K.muted;
const Color _latarKartuLobi = Color(0xE61B1830);
Color get _emasCatur => K.accent;

/// Lobi Duel Catur: Matching, Custom, dan Tonton (port `GameScreen.kt`).
/// Selama terbuka layar mendatar, bilah sistem disembunyikan, dan layar
/// tidak mati sendiri (`ModeGame` Kotlin); semua dikembalikan saat keluar.
class GameCaturScreen extends StatefulWidget {
  const GameCaturScreen({super.key});
  @override
  State<GameCaturScreen> createState() => _GameCaturScreenState();
}

enum _MenuLobi { matching, custom, tonton }

class _GameCaturScreenState extends State<GameCaturScreen>
    with WidgetsBindingObserver {
  late final CloudApi _cloud;
  List<RoomGame>? _rooms;
  String _galat = '';
  String _galatMuat = '';
  String _ajak = '';
  _MenuLobi _menu = _MenuLobi.matching;
  bool _sibuk = false;
  String _tonton = '';
  final Set<String> _ditinggal = {};
  bool _tanyaKeluar = false;
  Timer? _poll;
  int _generasiPoll = 0;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _cloud = context.read<AppState>().cloud;
    WidgetsBinding.instance.addObserver(this);
    _pasangModeGame();
    _segarkanDaftar();
  }

  /// `ModeGame` Kotlin: sensor lanskap, bilah sistem sembunyi (muncul
  /// sementara saat digeser), layar tetap menyala.
  void _pasangModeGame() {
    SystemChrome.setPreferredOrientations(orientasiLayarPenuh);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemControls.setKeepScreenOn(true);
  }

  void _lepasModeGame() {
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemControls.setKeepScreenOn(false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pasangModeGame();
    // Pindah aplikasi = matching batal; di tengah partai = menyerah
    // (`ON_STOP` Kotlin).
    if (state == AppLifecycleState.paused && _tinggalkan()) {
      _galat =
          'Kamu keluar, jadi pencarian lawan atau pertandinganmu dihentikan.';
      if (mounted) setState(() {});
      _segarkanDaftar();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tinggalkan();
    _lepasModeGame();
    super.dispose();
  }

  /// Keluar dari room milik sendiri + room tontonan. [ulang]: ada
  /// buat/gabung yang belum dijawab server, jadi daftar dicek lagi.
  void _tinggalkanRoom(Set<String> ids, bool ulang) {
    unawaited(() async {
      for (final id in ids) {
        try {
          await _cloud.gameKeluar(id);
        } catch (_) {}
      }
      for (var ke = 0; ke < (ulang ? 2 : 1); ke++) {
        if (ke > 0) {
          await Future<void>.delayed(const Duration(milliseconds: 2500));
        }
        try {
          final semua = await _cloud.gameDaftar();
          for (final r in semua.where((r) => r.peranSaya.isNotEmpty)) {
            try {
              await _cloud.gameKeluar(r.id);
            } catch (_) {}
          }
        } catch (_) {}
      }
    }());
  }

  /// Tinggalkan room sendiri/tontonan; true bila ada yang ditinggalkan.
  /// Room yang sudah ditinggalkan tidak boleh membuka papan lagi.
  bool _tinggalkan() {
    final milik = (_rooms ?? const <RoomGame>[])
        .where((r) => r.peranSaya.isNotEmpty)
        .map((r) => r.id)
        .toSet();
    final ids = _tonton.isEmpty ? milik : {...milik, _tonton};
    if (ids.isEmpty && !_sibuk) return false;
    _tinggalkanRoom(ids, _sibuk);
    _ditinggal.addAll(milik);
    _tonton = '';
    _rooms = null;
    _tanyaKeluar = false;
    return true;
  }

  /// Polling daftar room tiap 3 detik; [segarkan] memuat ulang sekarang.
  void _segarkanDaftar() {
    _poll?.cancel();
    final generasi = ++_generasiPoll;
    unawaited(_muatDaftar(generasi));
    _poll = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _muatDaftar(generasi),
    );
  }

  Future<void> _muatDaftar(int generasi) async {
    try {
      final semua = await _cloud.gameDaftar();
      if (_disposed || generasi != _generasiPoll || !mounted) return;
      setState(() {
        _rooms = semua.where((r) => !_ditinggal.contains(r.id)).toList();
        _galatMuat = '';
      });
    } catch (_) {
      if (_disposed || generasi != _generasiPoll || !mounted) return;
      setState(() {
        _galatMuat =
            'Koneksi putus. Pencarian lawan dijeda sampai kamu daring lagi.';
        // Ruang tunggu dikosongkan; papan yang sedang dibuka dibiarkan.
        final rooms = _rooms;
        if (rooms != null &&
            rooms.every(
              (r) => r.main == null || (r.peranSaya.isEmpty && r.id != _tonton),
            )) {
          _rooms = null;
        }
      });
    }
  }

  Future<void> _jalankan(Future<void> Function() aksi) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    try {
      await aksi();
      if (mounted) {
        setState(() {
          _galat = '';
          _ajak = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _galat = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
      if (!_disposed) _segarkanDaftar();
    }
  }

  void _terima(RoomGame r) {
    final milik = (_rooms ?? const <RoomGame>[])
        .where((x) => x.peranSaya.isNotEmpty)
        .map((x) => x.id)
        .toList();
    _jalankan(() async {
      // Masih menunggu di room sendiri: tutup dulu, baru masuk.
      for (final id in milik) {
        await _cloud.gameKeluar(id);
      }
      await _cloud.gameGabung(r.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Begitu lawan bergabung, pemain langsung masuk ke papan.
    final pertandingan = pertandinganCatur(_rooms, _tonton, _ditinggal);
    if (pertandingan != null) {
      final nonton = pertandingan.peranSaya.isEmpty;
      return PapanCaturScreen(
        key: ValueKey('papan-${pertandingan.id}'),
        awal: pertandingan,
        onSelesaiKeluar: () {
          if (!mounted) return;
          setState(() {
            if (!nonton) _ditinggal.add(pertandingan.id);
            _tonton = '';
            _rooms = null;
          });
          _segarkanDaftar();
        },
      );
    }

    final semua = _rooms ?? const <RoomGame>[];
    final roomSaya = roomSayaCatur(semua);
    final permintaan = permintaanCatur(semua);
    final berlangsung = berlangsungCatur(semua);
    final pesan = _galat.isNotEmpty ? _galat : _galatMuat;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Selalu tampilkan popup konfirmasi saat mau keluar dari lobi.
        setState(() => _tanyaKeluar = !_tanyaKeluar);
      },
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            _LatarCatur(
              iLatar: latarArenaCatur,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _sidebar(permintaan.length, berlangsung.length),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Ajakan custom masuk terlihat dari menu mana pun.
                            if (permintaan.isNotEmpty) ...[
                              _KartuAjakan(
                                permintaan.first,
                                onTolak: () => _jalankan(
                                  () => _cloud.gameKeluar(permintaan.first.id),
                                ),
                                onTerima: () => _terima(permintaan.first),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (pesan.isNotEmpty) ...[
                              Text(
                                pesan,
                                style: const TextStyle(
                                  color: Color(0xFFF87171),
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            Expanded(child: _konten(roomSaya, berlangsung)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_tanyaKeluar) _popupKeluar(roomSaya),
          ],
        ),
      ),
    );
  }

  Widget _konten(RoomGame? roomSaya, List<RoomGame> berlangsung) {
    if (_rooms == null) {
      return const _Tengah(
        child: Text(
          'Menyambung…',
          style: TextStyle(color: _redupCatur, fontSize: 14),
        ),
      );
    }
    // Sedang menunggu: satu layar khusus, apa pun menunya.
    if (roomSaya != null) {
      return _Menunggu(
        roomSaya,
        onBatal: () => _jalankan(() => _cloud.gameKeluar(roomSaya.id)),
      );
    }
    return switch (_menu) {
      _MenuLobi.matching => _PanelMatching(
        _sibuk,
        onMulai: () => _jalankan(() async {
          await _cloud.gameBuat(cari: true);
        }),
      ),
      _MenuLobi.custom => _PanelCustom(
        ajak: _ajak,
        sibuk: _sibuk,
        onUbah: (v) => setState(() {
          _ajak = v;
          _galat = '';
        }),
        onBuat: () => _jalankan(() async {
          await _cloud.gameBuat(ajak: _ajak.trim());
        }),
      ),
      _MenuLobi.tonton => _KisiRoom(
        berlangsung,
        kosong: 'Belum ada permainan berlangsung.',
        kartu: (r) =>
            _KartuRoom(r, onTonton: () => setState(() => _tonton = r.id)),
      ),
    };
  }

  Widget _sidebar(int jumlahPermintaan, int jumlahBerlangsung) => Container(
    width: 204,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _latarKartuLobi,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: K.hairlineSoft),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: K.primaryBrush,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  KyoraIcons.caturKuda,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Catur',
                    style: TextStyle(
                      color: _teksCatur,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Text(
                    '15 menit',
                    style: TextStyle(
                      color: K.gold,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _itemMenu(_MenuLobi.matching, 'Cari Lawan', KyoraIcons.caturKuda, 0),
        _itemMenu(
          _MenuLobi.custom,
          'Undangan',
          KyoraIcons.groups,
          jumlahPermintaan,
        ),
        _itemMenu(_MenuLobi.tonton, 'Tonton', null, jumlahBerlangsung),
        const Spacer(),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _tanyaKeluar = true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(50),
            ),
            child: const Row(
              children: [
                Icon(KyoraIcons.logout, color: Color(0xFFF87171), size: 16),
                SizedBox(width: 8),
                Text(
                  'Keluar',
                  style: TextStyle(
                    color: _teksCatur,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _itemMenu(_MenuLobi menu, String judul, IconData? ikon, int jumlah) {
    final aktif = _menu == menu;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          _menu = menu;
          _galat = '';
        }),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: aktif ? K.primaryBrush : null,
            borderRadius: BorderRadius.circular(50),
          ),
          child: Row(
            children: [
              if (ikon != null)
                Icon(ikon, color: aktif ? Colors.white : _redupCatur, size: 20)
              else
                _IkonPath(_pathMata, aktif ? Colors.white : _redupCatur, 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  judul,
                  style: TextStyle(
                    color: aktif ? Colors.white : _redupCatur,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (jumlah > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: K.gold,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$jumlah',
                    style: const TextStyle(
                      color: Color(0xFF241A00),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _popupKeluar(RoomGame? roomSaya) {
    final (judul, isi, labelBatal) = teksKeluarLobiCatur(roomSaya);
    return _PopupGame(
      onTutup: () => setState(() => _tanyaKeluar = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            judul,
            style: const TextStyle(
              color: _teksCatur,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isi,
            style: const TextStyle(
              color: _redupCatur,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TombolBawah(
                  labelBatal,
                  onKlik: () => setState(() => _tanyaKeluar = false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TombolBawah(
                  'Keluar',
                  latar: const Color(0xFFDC4C64),
                  onKlik: () {
                    setState(() => _tanyaKeluar = false);
                    if (roomSaya != null) _tinggalkan();
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Widget lobi (`GameScreen.kt`) ──────────────────────────────────────

class _Tengah extends StatelessWidget {
  const _Tengah({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, batas) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: batas.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}

class _PilInfo extends StatelessWidget {
  const _PilInfo(this.teks);
  final String teks;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      teks,
      style: const TextStyle(
        color: _teksCatur,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _TombolGame extends StatelessWidget {
  const _TombolGame(this.teks, {this.ikon, required this.onKlik});
  final String teks;
  final IconData? ikon;
  final VoidCallback onKlik;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onKlik,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        gradient: K.primaryBrush,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[
            Icon(ikon, color: Colors.white, size: 19),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              teks,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Aksi keluar/tolak: ikon kecil dan teks redup, tidak mencolok.
class _TombolHalus extends StatelessWidget {
  const _TombolHalus(this.teks, this.onKlik);
  final String teks;
  final VoidCallback onKlik;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onKlik,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(KyoraIcons.close, color: _redupCatur, size: 16),
          const SizedBox(width: 6),
          Text(
            teks,
            style: const TextStyle(
              color: _teksCatur,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PanelMatching extends StatelessWidget {
  const _PanelMatching(this.sibuk, {required this.onMulai});
  final bool sibuk;
  final VoidCallback onMulai;
  @override
  Widget build(BuildContext context) => _Tengah(
    child: Container(
      constraints: const BoxConstraints(maxWidth: 420),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
      decoration: BoxDecoration(
        color: _latarKartuLobi,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: K.hairlineSoft),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  _emasCatur.withValues(alpha: 0.35),
                  _emasCatur.withValues(alpha: 0.08),
                ],
              ),
            ),
            child: const Icon(
              KyoraIcons.caturKuda,
              color: _teksCatur,
              size: 34,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Cari Lawan Catur',
            style: TextStyle(
              color: _teksCatur,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _PilInfo('10:00 / Pemain'),
              SizedBox(width: 8),
              _PilInfo('Otomatis'),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Lawan dicarikan otomatis. Tiap pemain punya 10 menit. '
            'Waktu habis, kamu kalah.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _redupCatur, fontSize: 13.5, height: 1.45),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: _TombolGame(
              sibuk ? 'Mencari…' : 'Mulai Cari Lawan',
              ikon: KyoraIcons.playArrow,
              onKlik: onMulai,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Sudah punya room: mencari lawan atau menunggu jawaban undangan custom.
class _Menunggu extends StatefulWidget {
  const _Menunggu(this.room, {required this.onBatal});
  final RoomGame room;
  final VoidCallback onBatal;
  @override
  State<_Menunggu> createState() => _MenungguState();
}

class _MenungguState extends State<_Menunggu> {
  int _detik = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _detik++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.room;
    return _Tengah(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
        decoration: BoxDecoration(
          color: _latarKartuLobi,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: K.hairlineSoft),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 116, child: _SisiPemain(r.tuan, 'Kamu')),
                const SizedBox(width: 24),
                const _Radar(),
                const SizedBox(width: 24),
                SizedBox(width: 116, child: _SisiPemain(r.diajak, '?')),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              judulMenungguCatur(r),
              style: const TextStyle(
                color: _teksCatur,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${_detik ~/ 60}:${(_detik % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(
                color: _redupCatur,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            _TombolHalus(
              r.mode == 'room' ? 'Tutup room' : 'Batalkan',
              widget.onBatal,
            ),
          ],
        ),
      ),
    );
  }
}

/// Animasi mencari lawan: gelombang melebar dari tengah.
class _Radar extends StatefulWidget {
  const _Radar();
  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          size: const Size.square(56),
          painter: _RadarPainter(_c.value, _emasCatur),
        ),
      ),
      const Text(
        'Mencari',
        style: TextStyle(
          color: _redupCatur,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter(this.t, this.warna);
  final double t;
  final Color warna;
  @override
  void paint(Canvas canvas, Size size) {
    final pusat = Offset(size.width / 2, size.height / 2);
    for (var i = 0; i < 3; i++) {
      final f = (t + i / 3) % 1;
      canvas.drawCircle(
        pusat,
        size.shortestSide / 2 * f,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = warna.withValues(alpha: 1 - f),
      );
    }
    canvas.drawCircle(pusat, 5, Paint()..color = warna);
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.t != t || old.warna != warna;
}

class _KisiRoom extends StatelessWidget {
  const _KisiRoom(this.daftar, {required this.kosong, required this.kartu});
  final List<RoomGame> daftar;
  final String kosong;
  final Widget Function(RoomGame) kartu;
  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) {
      return _Tengah(
        child: Text(
          kosong,
          style: const TextStyle(color: _redupCatur, fontSize: 13),
        ),
      );
    }
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisExtent: 190,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: daftar.length,
      itemBuilder: (_, i) => kartu(daftar[i]),
    );
  }
}

/// Mode Custom: cari username teman, lalu kirim undangan main.
class _PanelCustom extends StatefulWidget {
  const _PanelCustom({
    required this.ajak,
    required this.sibuk,
    required this.onUbah,
    required this.onBuat,
  });
  final String ajak;
  final bool sibuk;
  final ValueChanged<String> onUbah;
  final VoidCallback onBuat;
  @override
  State<_PanelCustom> createState() => _PanelCustomState();
}

class _PanelCustomState extends State<_PanelCustom> {
  final _ctrl = TextEditingController();
  List<SaranTag> _saran = const [];
  Timer? _debounce;

  String get _kata =>
      widget.ajak.trim().replaceFirst(RegExp(r'^@'), '').toLowerCase();

  @override
  void didUpdateWidget(_PanelCustom old) {
    super.didUpdateWidget(old);
    if (widget.ajak != _ctrl.text) _ctrl.text = widget.ajak;
    if (old.ajak != widget.ajak) _cariSaran();
  }

  void _cariSaran() {
    _debounce?.cancel();
    final kata = _kata;
    setState(() => _saran = const []);
    if (kata.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final hasil = await context.read<AppState>().cloud.mentionSuggestions(
          kata,
        );
        if (mounted && _kata == kata) {
          setState(() => _saran = hasil.take(3).toList());
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kata = _kata;
    return SingleChildScrollView(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _latarKartuLobi,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: K.hairlineSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: const [
                Text(
                  'Undangan',
                  style: TextStyle(
                    color: _teksCatur,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(width: 8),
                _PilInfo('10:00'),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Undang teman lewat @username untuk duel catur.',
              style: TextStyle(
                color: _redupCatur,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(50),
              ),
              child: Row(
                children: [
                  const Icon(KyoraIcons.search, color: _redupCatur, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      maxLength: 21,
                      style: const TextStyle(color: _teksCatur, fontSize: 14),
                      cursorColor: _emasCatur,
                      decoration: const InputDecoration(
                        hintText: '@username',
                        hintStyle: TextStyle(color: _redupCatur, fontSize: 14),
                        border: InputBorder.none,
                        counterText: '',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 11),
                      ),
                      onChanged: widget.onUbah,
                    ),
                  ),
                ],
              ),
            ),
            for (final u in _saran.where((u) => u.handle != kata)) ...[
              const SizedBox(height: 10),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onUbah('@${u.handle}'),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      FramedAvatar(url: u.avatarUrl, size: 32, userId: u.id),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '@${u.handle}',
                              style: const TextStyle(
                                color: _teksCatur,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              u.nama,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _redupCatur,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            _TombolGame(
              kata.isEmpty ? 'Undang Teman' : 'Undang @$kata',
              ikon: KyoraIcons.send,
              onKlik: () {
                if (!widget.sibuk && kata.isNotEmpty) widget.onBuat();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuAjakan extends StatelessWidget {
  const _KartuAjakan(
    this.room, {
    required this.onTolak,
    required this.onTerima,
  });
  final RoomGame room;
  final VoidCallback onTolak, onTerima;
  @override
  Widget build(BuildContext context) {
    final p = room.tuan;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          _emasCatur.withValues(alpha: 0.12),
          _latarKartuLobi,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: K.gold.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          FramedAvatar(
            url: p?.avatarUrl ?? '',
            size: 40,
            frameId: p?.bingkai ?? '',
            userId: p?.id ?? '',
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p?.nama ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _teksCatur,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text(
                    'Undangan duel catur · 10 menit',
                    style: TextStyle(color: _redupCatur, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          _TombolHalus('Tolak', onTolak),
          _TombolGame('Terima', onKlik: onTerima),
        ],
      ),
    );
  }
}

class _KartuRoom extends StatelessWidget {
  const _KartuRoom(this.room, {this.onTonton});
  final RoomGame room;
  final VoidCallback? onTonton;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _latarKartuLobi,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: K.hairlineSoft),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (room.main != null)
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _IkonPath(_pathMata, _redupCatur, 15),
                const SizedBox(width: 5),
                Text(
                  '${room.penonton.length}',
                  style: const TextStyle(
                    color: _redupCatur,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _SisiPemain(room.tuan, 'Pemain')),
            const Text(
              'VS',
              style: TextStyle(
                color: K.gold,
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
            Expanded(
              child: _SisiPemain(
                room.tamu,
                room.diajak != null
                    ? 'Menunggu ${room.diajak!.nama}'
                    : 'Menunggu lawan',
              ),
            ),
          ],
        ),
        if (onTonton != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _TombolGame('Tonton', onKlik: onTonton!),
          ),
        ],
      ],
    ),
  );
}

class _SisiPemain extends StatelessWidget {
  const _SisiPemain(this.pemain, this.kosong);
  final PemainGame? pemain;
  final String kosong;
  @override
  Widget build(BuildContext context) {
    final p = pemain;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FramedAvatar(
          url: p?.avatarUrl ?? '',
          size: 54,
          frameId: p?.bingkai ?? '',
          userId: p?.id ?? '',
        ),
        const SizedBox(height: 6),
        Text(
          p == null ? kosong : (p.handle.isEmpty ? p.nama : '@${p.handle}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p == null ? _redupCatur : _teksCatur,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ── Papan duel (`PapanCaturScreen.kt`) ─────────────────────────────────

/// Layar duel. Aturan diperiksa server; layar ini hanya menampilkan dan
/// mengirim langkah. Tata letak mendatar: pemain di kiri, papan di
/// tengah, kendali dan catatan langkah di kanan.
class PapanCaturScreen extends StatefulWidget {
  const PapanCaturScreen({super.key, required this.awal, this.onSelesaiKeluar});
  final RoomGame awal;

  /// Dipanggil saat keluar dari papan (kembali ke lobi). Kosong = pop.
  final VoidCallback? onSelesaiKeluar;
  @override
  State<PapanCaturScreen> createState() => _PapanCaturScreenState();
}

class _LemparanAktif {
  const _LemparanAktif(this.n, this.item, this.keAtas);
  final int n;
  final ItemEmoteCatur item;

  /// true = terbang dari kartu bawah ke kartu atas.
  final bool keAtas;
}

class _PapanCaturScreenState extends State<PapanCaturScreen>
    with TickerProviderStateMixin {
  late RoomGame _room = widget.awal;
  late final CloudApi _cloud;
  String _pilih = '';
  String _promosi = '';
  String _galat = '';
  bool _sibuk = false;
  int _gagalBeruntun = 0;
  bool _yakinKeluar = false;
  bool _senyap = false;
  final SuaraCatur _suaraPapan = SuaraCatur();
  late int _iPapan;
  late int _iLatar;
  bool _tampilTema = false;
  bool _tampilEmote = false;
  bool _tampilChat = false;
  bool _tampilPenonton = false;
  late int _dibaca;
  final _chatCtrl = TextEditingController();
  final _gulirLangkah = ScrollController();
  Map<String, String>? _sementara;
  late bool _perkenalan;
  Timer? _timerPerkenalan;
  bool _tutupHasil = false;
  Timer? _poll;
  Timer? _jamTimer;
  bool _aktif = true;

  // Jam catur: nilai dasar server + waktu berlalu sejak sinkron.
  int _dasarTuanMs = 600000;
  int _dasarTamuMs = 600000;
  int _jamLewatMs = 0;
  (int, int, String, bool, int)? _kunciJam;
  bool _jamHabisDicek = false;

  // Suara pemain (PCM) + bunyi papan.
  late final SesiSuara _suara;
  int _generasiDengar = 0;
  late (String, String, int) _sebelumnyaBunyi;

  // Emote lempar.
  late int _terakhirEmoteN;
  _LemparanAktif? _lemparanAktif;
  late final AnimationController _terbang = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late final AnimationController _tumbuk = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );

  bool get _pemain => widget.awal.peranSaya.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _cloud = app.cloud;
    _iPapan = jepitIndeksTema(
      app.preferences.getInt(kunciTemaPapanCatur),
      papanKayuCatur,
      temaPapanCatur.length,
    );
    _iLatar = jepitIndeksTema(
      app.preferences.getInt(kunciTemaLatarCatur),
      latarArenaCatur,
      temaLatarCatur.length,
    );
    _dibaca = widget.awal.pesan.isEmpty ? 0 : widget.awal.pesan.last.n;
    final mainAwal = widget.awal.main;
    _perkenalan =
        _pemain &&
        mainAwal != null &&
        mainAwal.alasan.isEmpty &&
        mainAwal.riwayat.isEmpty &&
        mainAwal.terakhir.isEmpty;
    if (_perkenalan) {
      _timerPerkenalan = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _perkenalan = false);
      });
    }
    _sebelumnyaBunyi = (
      mainAwal?.terakhir ?? '',
      mainAwal?.alasan ?? '',
      mainAwal?.riwayat.length ?? 0,
    );
    _terakhirEmoteN = 0;
    for (final p in widget.awal.pesan) {
      if (p.emote) _terakhirEmoteN = p.n;
    }
    _sinkronJam(_room);
    _suara = SesiSuara(
      kirimSuara: (data) => _cloud.gameKirimSuara(_room.id, data),
      potongMs: SuaraPcm.potongCaturMs,
      masaBicara: const Duration(milliseconds: 900),
      pakaiRuteAudio: false,
    )..addListener(_suaraBerubah);
    _dengarSuara();
    _poll = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => _refresh(),
    );
    _jamTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted) return;
      _jamLewatMs += 200;
      final (tuan, tamu) = _waktuKini();
      final main = _room.main;
      if (main != null &&
          main.alasan.isEmpty &&
          main.giliran.isNotEmpty &&
          !_jamHabisDicek &&
          ((main.giliran == _room.tuan?.id && tuan == 0) ||
              (main.giliran != _room.tuan?.id && tamu == 0))) {
        _jamHabisDicek = true;
        _refresh();
      }
      setState(() {});
    });
  }

  void _suaraBerubah() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _aktif = false;
    _poll?.cancel();
    _jamTimer?.cancel();
    _timerPerkenalan?.cancel();
    _terbang.dispose();
    _tumbuk.dispose();
    _suara.removeListener(_suaraBerubah);
    _suara.dispose();
    _suaraPapan.lepas();
    _chatCtrl.dispose();
    _gulirLangkah.dispose();
    super.dispose();
  }

  void _sinkronJam(RoomGame room) {
    final main = room.main;
    if (main == null) return;
    final kunci = (
      main.waktuTuanMs,
      main.waktuTamuMs,
      main.giliran,
      main.alasan.isNotEmpty,
      main.riwayat.length,
    );
    if (kunci == _kunciJam) return;
    _kunciJam = kunci;
    _dasarTuanMs = main.waktuTuanMs;
    _dasarTamuMs = main.waktuTamuMs;
    _jamHabisDicek = false;
    _jamLewatMs = 0;
  }

  /// Sisa waktu (tuan, tamu): hanya jam pemain yang giliran berkurang.
  (int, int) _waktuKini() {
    final main = _room.main;
    if (main == null || main.alasan.isNotEmpty || main.giliran.isEmpty) {
      return (_dasarTuanMs, _dasarTamuMs);
    }
    final lewat = _jamLewatMs;
    if (main.giliran == _room.tuan?.id) {
      return (math.max(0, _dasarTuanMs - lewat), _dasarTamuMs);
    }
    return (_dasarTuanMs, math.max(0, _dasarTamuMs - lewat));
  }

  /// Terapkan keadaan room baru: jam, bunyi papan, emote lempar, dan
  /// bersihkan pilihan tiap langkah baru.
  void _terapkanRoom(RoomGame baru) {
    final riwayatLama = _room.main?.riwayat.length ?? 0;
    setState(() {
      _room = baru;
      if ((baru.main?.riwayat.length ?? 0) != riwayatLama) {
        _pilih = '';
        _promosi = '';
      }
      if (_tampilChat && baru.pesan.isNotEmpty) _dibaca = baru.pesan.last.n;
    });
    _sinkronJam(baru);
    final main = baru.main;
    if (main != null) {
      final bunyi = bunyiUntukPerubahanCatur(
        sebelumnya: _sebelumnyaBunyi,
        main: main,
      );
      _sebelumnyaBunyi = (main.terakhir, main.alasan, main.riwayat.length);
      // Tombol suara juga membisukan suara papan.
      if (bunyi != null && !_senyap) _suaraPapan.putar(bunyi);
      if (main.riwayat.length != riwayatLama) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_gulirLangkah.hasClients) {
            _gulirLangkah.animateTo(
              _gulirLangkah.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        });
      }
    }
    final emote = emoteTerbaruCatur(baru, _terakhirEmoteN);
    if (emote != null) {
      _terakhirEmoteN = emote.n;
      _lempar(emote);
    }
  }

  Future<void> _lempar(PesanGame emote) async {
    final aktif = _LemparanAktif(
      emote.n,
      cariEmoteCatur(emote.teks),
      emote.dari == sayaCatur(_room)?.id,
    );
    setState(() => _lemparanAktif = aktif);
    _terbang.value = 0;
    _tumbuk.value = 0;
    await _terbang.animateTo(1, curve: Curves.fastOutSlowIn);
    if (!_aktif) return;
    await _tumbuk.animateTo(1, curve: Curves.linear);
    if (_aktif && mounted && _lemparanAktif?.n == emote.n) {
      setState(() => _lemparanAktif = null);
    }
  }

  Future<void> _refresh() async {
    try {
      final baru = await _cloud.gameLihat(_room.id);
      if (!mounted) return;
      _gagalBeruntun = 0;
      // Jawaban lama yang telat tidak boleh memundurkan papan.
      if (!_sibuk &&
          (baru.main?.riwayat.length ?? 0) >=
              (_room.main?.riwayat.length ?? 0)) {
        _terapkanRoom(baru);
      }
      if (_galat.isNotEmpty) setState(() => _galat = '');
    } catch (e) {
      if (!mounted) return;
      // Sudah tersambung tetapi room-nya tidak ada lagi: kembali ke lobi.
      if (e is AppFailure &&
          e.status == 404 &&
          (_room.main?.alasan.isEmpty ?? true)) {
        _selesaiKeluar();
        return;
      }
      setState(() {
        _gagalBeruntun++;
        _galat = friendlyError(e);
      });
    }
  }

  void _kirim(String dari, String ke, String jadi) {
    if (_sibuk) return;
    final bidak = _bidakKini();
    setState(() {
      _sibuk = true;
      _pilih = '';
      _promosi = '';
      // Bidak langsung pindah di layar sebelum server menjawab.
      final huruf = bidak[dari];
      if (huruf != null) {
        _sementara = {...bidak}
          ..remove(dari)
          ..[ke] = huruf;
      }
    });
    unawaited(() async {
      try {
        final baru = await _cloud.gameJalan(_room.id, dari, ke, jadi);
        if (mounted) {
          _terapkanRoom(baru);
          setState(() => _galat = '');
        }
      } catch (e) {
        if (mounted) setState(() => _galat = friendlyError(e));
      } finally {
        if (mounted) {
          setState(() {
            _sementara = null;
            _sibuk = false;
          });
        }
      }
    }());
  }

  void _obrol(String teks, bool emote) {
    unawaited(() async {
      try {
        final baru = await _cloud.gameChat(_room.id, teks, emote: emote);
        if (!mounted) return;
        if (!_sibuk) _terapkanRoom(baru);
        if (!emote) _chatCtrl.clear();
      } catch (e) {
        if (mounted) setState(() => _galat = friendlyError(e));
      }
    }());
  }

  Map<String, String> _bidakKini() =>
      _sementara ?? bacaFenCatur(_room.main?.fen ?? '');

  void _ketuk(String petak) {
    final main = _room.main;
    if (_sibuk || main == null) return;
    switch (keputusanKetukCatur(
      pilih: _pilih,
      petak: petak,
      langkah: main.langkah,
      bidak: _bidakKini(),
    )) {
      case KirimLangkahCatur(:final dari, :final ke, :final promosi):
        _kirim(dari, ke, promosi);
      case MintaPromosiCatur(:final dari, :final ke):
        setState(() => _promosi = '$dari$ke');
      case PilihPetakCatur(petak: final pilihan):
        setState(() {
          _pilih = pilihan;
          _promosi = '';
        });
    }
  }

  void _selesaiKeluar() {
    final cb = widget.onSelesaiKeluar;
    if (cb != null) {
      cb();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _keluar() {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    unawaited(() async {
      try {
        await _cloud.gameKeluar(_room.id);
        _selesaiKeluar();
      } catch (e) {
        if (nontonCatur(_room)) {
          _selesaiKeluar();
        } else if (mounted) {
          setState(() => _galat = friendlyError(e));
        }
      } finally {
        if (mounted) setState(() => _sibuk = false);
      }
    }());
  }

  // Tombol kembali: pemain & penonton ditanya konfirmasi saat partai
  // masih berjalan; selesai = langsung keluar (menyerah, bukan seri).
  void _mintaKeluar() {
    if ((_room.main?.alasan.isNotEmpty ?? false)) {
      _keluar();
    } else {
      setState(() => _yakinKeluar = true);
    }
  }

  void _tombolKembali() {
    if (_gagalBeruntun >= 3 && (_room.main?.alasan.isEmpty ?? true)) return;
    if (_yakinKeluar) {
      setState(() => _yakinKeluar = false);
    } else if (_tampilEmote) {
      setState(() => _tampilEmote = false);
    } else if (_tampilTema) {
      setState(() => _tampilTema = false);
    } else if (_tampilPenonton) {
      setState(() => _tampilPenonton = false);
    } else if (_perkenalan) {
      setState(() => _perkenalan = false);
    } else if ((_room.main?.alasan.isNotEmpty ?? false) && !_tutupHasil) {
      setState(() => _tutupHasil = true);
    } else {
      _mintaKeluar();
    }
  }

  /// Long-poll suara pemain (400 ms/potongan). Tombol suara (senyap)
  /// menghentikan pendengaran sepenuhnya, persis Kotlin.
  Future<void> _dengarSuara() async {
    final generasi = ++_generasiDengar;
    var sejak = -1;
    while (_aktif && generasi == _generasiDengar && !_senyap) {
      try {
        final d = await _cloud.gameDengarSuara(_room.id, sejak);
        if (!_aktif || generasi != _generasiDengar) return;
        sejak = d.n;
        for (final potongan in d.suara) {
          _suara.terimaPotongan(potongan);
        }
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    }
  }

  Future<void> _toggleMic() async {
    if (_suara.mic) {
      await _suara.aturMic(false);
      return;
    }
    final hidup = await _suara.aturMic(true);
    if (!hidup && mounted) {
      setState(() => _galat = 'Microphone permission denied.');
    }
  }

  void _toggleSenyap() {
    setState(() => _senyap = !_senyap);
    if (_senyap) {
      _generasiDengar++;
      _suara.aturTuli(true);
    } else {
      _suara.aturTuli(false);
      _dengarSuara();
    }
  }

  double _levelSuara(String? id) {
    if (id == null) return 0;
    if (_pemain && id == sayaCatur(_room)?.id) {
      return _suara.mic ? _suara.levelSaya : 0;
    }
    return _suara.levelBicara(id);
  }

  @override
  Widget build(BuildContext context) {
    final main = _room.main;
    if (main == null) {
      return _LatarCatur(iLatar: _iLatar, child: const SizedBox.expand());
    }
    final selesai = main.alasan.isNotEmpty;
    final nonton = nontonCatur(_room);
    final putih = putihCatur(_room);
    final saya = sayaCatur(_room);
    final lawan = lawanCatur(_room);
    final bidak = _bidakKini();
    final tema = temaPapanCatur[_iPapan];
    final (waktuTuanMs, waktuTamuMs) = _waktuKini();
    final waktuSayaMs = putih ? waktuTuanMs : waktuTamuMs;
    final waktuLawanMs = putih ? waktuTamuMs : waktuTuanMs;
    final pesanChat = _room.pesan.where((p) => !p.emote).toList();
    final belumDibaca = pesanChat
        .where((p) => p.n > _dibaca && p.dari != saya?.id)
        .length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _tombolKembali();
      },
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            _LatarCatur(
              iLatar: _iLatar,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _kolomPemain(
                          lawan,
                          saya,
                          selesai,
                          tema,
                          waktuLawanMs,
                          waktuSayaMs,
                        ),
                      ),
                      const SizedBox(width: 10),
                      AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          key: const ValueKey('papan-catur'),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: _iPapan == papanKayuCatur
                                  ? const [
                                      Color(0xFF8A5A36),
                                      Color(0xFF4A2C1A),
                                      Color(0xFF75492B),
                                    ]
                                  : [tema.bingkai, tema.bingkai],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: tema.aksen.withValues(alpha: 0.55),
                                blurRadius: 24,
                              ),
                            ],
                          ),
                          child: _Papan2D(
                            bidak: bidak,
                            pilih: _pilih,
                            langkah: main.langkah,
                            terakhir: main.terakhir,
                            skak: rajaSkakCatur(main, bidak),
                            sisiHitam: !putih,
                            tema: tema,
                            onKetuk: _ketuk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _panelKanan(
                          main,
                          selesai,
                          nonton,
                          pesanChat,
                          belumDibaca,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_perkenalan)
              _LayarVs(
                saya,
                lawan,
                onTutup: () => setState(() => _perkenalan = false),
              ),
            if (selesai && !_tutupHasil) _layarHasil(),
            if (_gagalBeruntun >= 3 && !selesai) _popupKoneksi(),
            if (_tampilEmote && !nonton) _popupEmote(),
            if (_tampilTema) _popupTema(),
            if (_yakinKeluar && !selesai) _popupKeluar(nonton),
            if (_tampilPenonton) _popupPenonton(),
          ],
        ),
      ),
    );
  }

  Widget _kolomPemain(
    PemainGame? lawan,
    PemainGame? saya,
    bool selesai,
    TemaPapanCatur tema,
    int waktuLawanMs,
    int waktuSayaMs,
  ) {
    final main = _room.main!;
    return AnimatedBuilder(
      animation: Listenable.merge([_terbang, _tumbuk]),
      builder: (_, _) {
        double goyang(bool keAtas) {
          final aktif = _lemparanAktif;
          if (aktif == null || aktif.keAtas != keAtas) return 0;
          final t = _tumbuk.value;
          if (t <= 0.001 || t > 0.45) return 0;
          final f = t / 0.45;
          return math.sin(f * math.pi * 5) * (1 - f) * 9;
        }

        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Transform.translate(
                    offset: Offset(goyang(true), 0),
                    child: _KartuPemain(
                      lawan,
                      giliran: !selesai && main.giliran == lawan?.id,
                      waktuMs: waktuLawanMs,
                      micOn: false,
                      levelSuara: _levelSuara(lawan?.id),
                      aksen: tema.aksen,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Transform.translate(
                    offset: Offset(goyang(false), 0),
                    child: _KartuPemain(
                      saya,
                      giliran: !selesai && main.giliran == saya?.id,
                      waktuMs: waktuSayaMs,
                      micOn: _suara.mic && _pemain,
                      levelSuara: _levelSuara(saya?.id),
                      aksen: tema.aksen,
                    ),
                  ),
                ),
              ],
            ),
            if (_lemparanAktif != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: _OverlayLemparan(
                    _lemparanAktif!,
                    _terbang.value,
                    _tumbuk.value,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _panelKanan(
    PapanGame main,
    bool selesai,
    bool nonton,
    List<PesanGame> pesanChat,
    int belumDibaca,
  ) {
    final insetBawah = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insetBawah),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _latarKartuLobi,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              statusCatur(_room),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _teksCatur,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (_galat.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _galat,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFFFF8A8A), fontSize: 11),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: _tampilChat
                  ? _panelChat(pesanChat)
                  : _CatatanLangkah(main.riwayat, _gulirLangkah),
            ),
            if (_promosi.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (kode, simbol) in const [
                    ('q', '♛'),
                    ('r', '♜'),
                    ('b', '♝'),
                    ('n', '♞'),
                  ]) ...[
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _kirim(
                          _promosi.substring(0, 2),
                          _promosi.substring(2, 4),
                          kode,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: _emasCatur.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$simbol\uFE0E',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _teksCatur,
                              fontSize: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (kode != 'n') const SizedBox(width: 4),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (!nonton) ...[
                  Expanded(
                    child: _TombolMicGame(
                      micAktif: _suara.mic,
                      levelSuara: _levelSuara(sayaCatur(_room)?.id),
                      onKlik: _toggleMic,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _TombolAksiGame(
                      pathIkon: _pathEmote,
                      label: 'Emote',
                      aktif: _tampilEmote,
                      warnaAktif: _emasCatur,
                      onKlik: () => setState(() => _tampilEmote = true),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: _TombolAksiGame(
                    ikon: _tampilChat
                        ? KyoraIcons.history
                        : KyoraIcons.chatBubble,
                    label: _tampilChat
                        ? 'Langkah'
                        : belumDibaca > 0
                        ? 'Obrolan $belumDibaca'
                        : 'Obrolan',
                    aktif: _tampilChat || belumDibaca > 0,
                    warnaAktif: belumDibaca > 0 && !_tampilChat
                        ? const Color(0xFFDC4C64)
                        : _emasCatur,
                    onKlik: () => setState(() {
                      _tampilChat = !_tampilChat;
                      if (_tampilChat && _room.pesan.isNotEmpty) {
                        _dibaca = _room.pesan.last.n;
                      }
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _tampilPenonton = true),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _IkonPath(_pathMata, _redupCatur, 16),
                          const SizedBox(width: 4),
                          Text(
                            '${_room.penonton.length}',
                            style: const TextStyle(
                              color: _teksCatur,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _TombolIkonPath(
                    key: const ValueKey('catur-tema'),
                    _pathPalet,
                    warna: _redupCatur,
                    onKlik: () => setState(() => _tampilTema = true),
                  ),
                  _TombolIkon(
                    key: const ValueKey('catur-suara'),
                    _senyap ? KyoraIcons.volumeOff : KyoraIcons.volumeUp,
                    warna: _senyap ? const Color(0xFFF87171) : _teksCatur,
                    onKlik: _toggleSenyap,
                  ),
                  if (!selesai && !nonton)
                    _TombolIkonPath(
                      key: const ValueKey('catur-menyerah'),
                      _pathBendera,
                      warna: const Color(0xFFF87171),
                      onKlik: () => setState(() => _yakinKeluar = true),
                    )
                  else
                    _TombolIkon(
                      KyoraIcons.logout,
                      warna: const Color(0xFFF87171),
                      onKlik: _mintaKeluar,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _panelChat(List<PesanGame> pesanChat) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: pesanChat.isEmpty
            ? const Align(
                alignment: Alignment.topLeft,
                child: Text(
                  'Belum ada pesan',
                  style: TextStyle(color: _redupCatur, fontSize: 13),
                ),
              )
            : ListView.builder(
                reverse: true,
                itemCount: pesanChat.length,
                itemBuilder: (_, i) {
                  final p = pesanChat[pesanChat.length - 1 - i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.nama,
                          style: TextStyle(
                            color: _emasCatur,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          p.teks,
                          style: const TextStyle(
                            color: _teksCatur,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: _panelCatur,
                borderRadius: BorderRadius.circular(50),
              ),
              child: TextField(
                controller: _chatCtrl,
                maxLength: 200,
                style: const TextStyle(color: _teksCatur, fontSize: 13),
                cursorColor: _emasCatur,
                textInputAction: TextInputAction.send,
                decoration: const InputDecoration(
                  hintText: 'Tulis pesan…',
                  hintStyle: TextStyle(color: _redupCatur, fontSize: 13),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  counterText: '',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 11),
                ),
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) _obrol(v, false);
                },
              ),
            ),
          ),
          const SizedBox(width: 6),
          _TombolIkon(
            KyoraIcons.send,
            onKlik: () {
              if (_chatCtrl.text.trim().isNotEmpty) {
                _obrol(_chatCtrl.text, false);
              }
            },
          ),
        ],
      ),
    ],
  );

  Widget _layarHasil() {
    final main = _room.main!;
    final (judul, meriah) = judulHasilCatur(_room);
    final juara = main.pemenang == _room.tuan?.id ? _room.tuan : _room.tamu;
    return _LayarHasil(
      judul,
      alasanCatur(main.alasan),
      main.pemenang.isEmpty ? null : juara,
      meriah: meriah,
      onLihat: () => setState(() => _tutupHasil = true),
      onKeluar: _keluar,
    );
  }

  Widget _popupKoneksi() => _PopupGame(
    bisaTutup: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Koneksi putus',
          style: TextStyle(
            color: _teksCatur,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Menyambung lagi… Permainan dibatalkan setelah 60 detik.',
          style: TextStyle(color: _redupCatur, fontSize: 14, height: 1.45),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: _TombolBawah('Keluar', onKlik: _selesaiKeluar),
        ),
      ],
    ),
  );

  Widget _popupEmote() => _PopupGame(
    onTutup: () => setState(() => _tampilEmote = false),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Lempar Emote',
          style: TextStyle(
            color: _teksCatur,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Pilih emote lucu untuk dilempar ke lawanmu.',
          style: TextStyle(color: _redupCatur, fontSize: 13.5, height: 1.45),
        ),
        const SizedBox(height: 10),
        for (var baris = 0; baris < 3; baris++) ...[
          Row(
            children: [
              for (var kolom = 0; kolom < 4; kolom++) ...[
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final item = emoteLemparCatur[baris * 4 + kolom];
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _tampilEmote = false);
                          _obrol('lempar:${item.kode}', true);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 4,
                          ),
                          decoration: BoxDecoration(
                            color: item.warna.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.ikon,
                                style: const TextStyle(fontSize: 22),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                item.nama,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _teksCatur,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (kolom < 3) const SizedBox(width: 8),
              ],
            ],
          ),
          if (baris < 2) const SizedBox(height: 8),
        ],
      ],
    ),
  );

  Widget _popupTema() {
    final prefs = context.read<AppState>().preferences;
    return _PopupGame(
      onTutup: () => setState(() => _tampilTema = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tema papan',
            style: TextStyle(
              color: _teksCatur,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          _PilihTema(
            [
              for (final t in temaPapanCatur) (t.nama, [t.terang, t.gelap]),
            ],
            _iPapan,
            (i) {
              setState(() => _iPapan = i);
              prefs.setInt(kunciTemaPapanCatur, i);
            },
          ),
          const SizedBox(height: 10),
          const Text(
            'Latar',
            style: TextStyle(
              color: _teksCatur,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          _PilihTema(
            [for (final t in temaLatarCatur) (t.nama, t.warna)],
            _iLatar,
            (i) {
              setState(() => _iLatar = i);
              prefs.setInt(kunciTemaLatarCatur, i);
            },
          ),
        ],
      ),
    );
  }

  Widget _popupKeluar(bool nonton) => _PopupGame(
    onTutup: () => setState(() => _yakinKeluar = false),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          nonton ? 'Berhenti menonton?' : 'Keluar permainan?',
          style: const TextStyle(
            color: _teksCatur,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          nonton
              ? 'Kamu akan kembali ke lobi catur.'
              : 'Kamu menyerah dan lawanmu menang.',
          style: const TextStyle(
            color: _redupCatur,
            fontSize: 14,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _TombolBawah(
                nonton ? 'Tetap menonton' : 'Tetap main',
                onKlik: () => setState(() => _yakinKeluar = false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TombolBawah(
                nonton ? 'Keluar' : 'Menyerah',
                latar: const Color(0xFFDC4C64),
                onKlik: () {
                  setState(() => _yakinKeluar = false);
                  _keluar();
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _popupPenonton() => _PopupGame(
    onTutup: () => setState(() => _tampilPenonton = false),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Penonton (${_room.penonton.length})',
          style: const TextStyle(
            color: _teksCatur,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        if (_room.penonton.isEmpty)
          const Text(
            'Belum ada yang menonton',
            style: TextStyle(color: _redupCatur, fontSize: 13.5),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 180),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _room.penonton.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _BarisPenonton(_room.penonton[i]),
            ),
          ),
      ],
    ),
  );
}

// ── Latar, popup, tombol (`GameScreen.kt` + `PapanCaturScreen.kt`) ─────

/// Latar arena: gelap elegan dengan petak catur samar (`latarCatur`
/// Kotlin) untuk tema Arena; tema lain gradien vertikal polos.
class _LatarCatur extends StatelessWidget {
  const _LatarCatur({required this.iLatar, required this.child});
  final int iLatar;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (iLatar != latarArenaCatur) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: temaLatarCatur[iLatar].warna,
          ),
        ),
        child: child,
      );
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          colors: [Color(0xFF281B3E), Color(0xFF130E20), Color(0xFF0A0812)],
          radius: 1.8,
        ),
      ),
      child: CustomPaint(painter: _PetakSamarPainter(), child: child),
    );
  }
}

class _PetakSamarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / 6;
    if (s <= 0) return;
    final cat = Paint()..color = Colors.white.withValues(alpha: 0.022);
    var y = 0;
    while (y * s < size.height) {
      var x = y % 2;
      while (x * s < size.width) {
        canvas.drawRect(Rect.fromLTWH(x * s, y * s, s, s), cat);
        x += 2;
      }
      y++;
    }
  }

  @override
  bool shouldRepaint(_PetakSamarPainter old) => false;
}

/// Isi popup: latar pekat supaya papan di belakang tidak tembus.
class _PopupGame extends StatelessWidget {
  const _PopupGame({required this.child, this.onTutup, this.bisaTutup = true});
  final Widget child;
  final VoidCallback? onTutup;
  final bool bisaTutup;
  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: bisaTutup ? onTutup : null,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.6),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              constraints: const BoxConstraints(maxWidth: 380),
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
              decoration: BoxDecoration(
                color: K.sheetSurface,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: K.hairline),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: K.gold.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(height: 16),
                    child,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _TombolBawah extends StatelessWidget {
  const _TombolBawah(
    this.teks, {
    this.latar = _panelCatur,
    required this.onKlik,
  });
  final String teks;
  final Color latar;
  final VoidCallback onKlik;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onKlik,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        teks,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: _teksCatur,
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _TombolIkon extends StatelessWidget {
  const _TombolIkon(
    this.ikon, {
    super.key,
    this.warna = _teksCatur,
    required this.onKlik,
  });
  final IconData ikon;
  final Color warna;
  final VoidCallback onKlik;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onKlik,
    child: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        shape: BoxShape.circle,
      ),
      child: Icon(ikon, color: warna, size: 18),
    ),
  );
}

class _TombolIkonPath extends StatelessWidget {
  const _TombolIkonPath(
    this.path, {
    super.key,
    this.warna = _teksCatur,
    required this.onKlik,
  });
  final String path;
  final Color warna;
  final VoidCallback onKlik;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onKlik,
    child: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        shape: BoxShape.circle,
      ),
      child: Center(child: _IkonPath(path, warna, 18)),
    ),
  );
}

class _TombolAksiGame extends StatelessWidget {
  const _TombolAksiGame({
    this.ikon,
    this.pathIkon,
    required this.label,
    required this.aktif,
    required this.warnaAktif,
    required this.onKlik,
  });
  final IconData? ikon;
  final String? pathIkon;
  final String label;
  final bool aktif;
  final Color warnaAktif;
  final VoidCallback onKlik;
  @override
  Widget build(BuildContext context) {
    final tint = aktif ? Colors.white : _teksCatur;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onKlik,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: aktif
              ? warnaAktif.withValues(alpha: 0.32)
              : Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pathIkon != null)
              _IkonPath(pathIkon!, tint, 18)
            else
              Icon(ikon, color: tint, size: 18),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tint,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tombol Mic: ikon mic, berubah jadi gelombang suara hidup saat bicara.
class _TombolMicGame extends StatefulWidget {
  const _TombolMicGame({
    required this.micAktif,
    required this.levelSuara,
    required this.onKlik,
  });
  final bool micAktif;
  final double levelSuara;
  final VoidCallback onKlik;
  @override
  State<_TombolMicGame> createState() => _TombolMicGameState();
}

class _TombolMicGameState extends State<_TombolMicGame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _riak;

  @override
  void initState() {
    super.initState();
    _riak = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat();
  }

  @override
  void dispose() {
    _riak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: widget.levelSuara),
    duration: const Duration(milliseconds: 180),
    builder: (_, levelHalus, _) => _isi(levelHalus),
  );

  Widget _isi(double levelSuara) {
    final berbicara = widget.micAktif && levelSuara > 0.05;
    final latar = berbicara
        ? const Color(0xFF22C55E).withValues(alpha: 0.32 + levelSuara * 0.14)
        : widget.micAktif
        ? const Color(0xFF1F9D55).withValues(alpha: 0.25)
        : Colors.white.withValues(alpha: 0.07);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onKlik,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: latar,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (berbicara)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _riak,
                  builder: (_, _) => CustomPaint(
                    painter: _RiakPainter(_riak.value, levelSuara),
                  ),
                ),
              ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (berbicara)
                  GelombangSuara(level: levelSuara, warna: Colors.white)
                else
                  _IkonPath(
                    widget.micAktif ? _pathMic : _pathMicOff,
                    widget.micAktif ? Colors.white : _teksCatur,
                    16,
                  ),
                const SizedBox(height: 2),
                Text(
                  berbicara ? 'Bicara' : 'Mik',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.micAktif ? Colors.white : _teksCatur,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RiakPainter extends CustomPainter {
  const _RiakPainter(this.f, this.level);
  final double f, level;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.shortestSide * (0.35 + f * 0.9),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(
          0xFF4ADE80,
        ).withValues(alpha: (1 - f) * 0.45 * level),
    );
  }

  @override
  bool shouldRepaint(_RiakPainter old) => old.f != f || old.level != level;
}

/// Kartu pemain bersih: avatar, username, jam catur 10 menit.
class _KartuPemain extends StatelessWidget {
  const _KartuPemain(
    this.pemain, {
    required this.giliran,
    required this.waktuMs,
    required this.micOn,
    required this.levelSuara,
    required this.aksen,
  });
  final PemainGame? pemain;
  final bool giliran;
  final int waktuMs;
  final bool micOn;
  final double levelSuara;
  final Color aksen;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: levelSuara),
    duration: const Duration(milliseconds: 180),
    builder: (_, levelHalus, _) => _isi(levelHalus),
  );

  Widget _isi(double levelSuara) {
    final p = pemain;
    final kritis = waktuMs <= 60000;
    final berbicara = levelSuara > 0.05;
    final latarJam = giliran && kritis
        ? const Color(0xFFDC4C64)
        : giliran
        ? aksen.withValues(alpha: 0.3)
        : Colors.black.withValues(alpha: 0.28);
    final teksJam = giliran && kritis
        ? Colors.white
        : giliran
        ? _teksCatur
        : _redupCatur;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          berbicara
              ? const Color(0xFF22C55E).withValues(alpha: 0.18)
              : giliran
              ? _emasCatur.withValues(alpha: 0.22)
              : Colors.transparent,
          _latarKartuLobi,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: giliran ? K.gold.withValues(alpha: 0.55) : K.hairlineSoft,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (berbicara)
                  Positioned.fill(child: _RiakAvatar(level: levelSuara)),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    FramedAvatar(
                      url: p?.avatarUrl ?? '',
                      size: 48,
                      frameId: p?.bingkai ?? '',
                      userId: p?.id ?? '',
                    ),
                    if (berbicara)
                      Positioned(
                        right: -6,
                        bottom: -2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF22C55E),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: GelombangSuara(
                            level: levelSuara,
                            warna: Colors.white,
                            jumlahBar: 3,
                            tinggiMax: 10,
                            lebarBar: 2,
                          ),
                        ),
                      )
                    else if (micOn)
                      Positioned(
                        right: -3,
                        bottom: -3,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF1F9D55),
                          ),
                          child: Center(
                            child: _IkonPath(_pathMic, Colors.white, 11),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (p != null) ...[
            const SizedBox(height: 6),
            NamaBercentangUser(
              nama: p.nama,
              centang: warnaCentang(
                developer: p.developer,
                admin: p.peran == 'admin',
                tag: p.tag,
                devTagStyle: p.gayaDev,
                adminTagStyle: p.gayaAdmin,
              ),
              bingkai: bingkaiCentangUntuk(
                developer: p.developer,
                admin: p.peran == 'admin',
                tag: p.tag,
                devTagStyle: p.gayaDev,
                adminTagStyle: p.gayaAdmin,
              ),
              avatarFrame: p.bingkai,
              warna: _teksCatur,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ],
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: latarJam,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              formatJamCatur(waktuMs),
              style: TextStyle(
                color: teksJam,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RiakAvatar extends StatefulWidget {
  const _RiakAvatar({required this.level});
  final double level;
  @override
  State<_RiakAvatar> createState() => _RiakAvatarState();
}

class _RiakAvatarState extends State<_RiakAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) =>
        CustomPaint(painter: _RiakAvatarPainter(_c.value, widget.level)),
  );
}

class _RiakAvatarPainter extends CustomPainter {
  const _RiakAvatarPainter(this.f, this.level);
  final double f, level;
  @override
  void paint(Canvas canvas, Size size) {
    final pusat = Offset(size.width / 2, size.height / 2);
    for (var idx = 0; idx < 2; idx++) {
      final t = (f + idx * 0.5) % 1;
      canvas.drawCircle(
        pusat,
        23 + t * (15 + level * 7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(
            0xFF22C55E,
          ).withValues(alpha: (1 - t) * (0.45 + level * 0.45)),
      );
    }
  }

  @override
  bool shouldRepaint(_RiakAvatarPainter old) =>
      old.f != f || old.level != level;
}

/// Lembar notasi: nomor, langkah putih, langkah hitam.
class _CatatanLangkah extends StatelessWidget {
  const _CatatanLangkah(this.riwayat, this.gulir);
  final List<String> riwayat;
  final ScrollController gulir;
  @override
  Widget build(BuildContext context) {
    final pasangan = (riwayat.length + 1) ~/ 2;
    if (pasangan == 0) {
      return const Align(
        alignment: Alignment.topLeft,
        child: Text(
          'Putih jalan dulu',
          style: TextStyle(color: _redupCatur, fontSize: 13),
        ),
      );
    }
    return ListView.builder(
      controller: gulir,
      itemCount: pasangan,
      itemBuilder: (_, i) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        color: i.isEven ? _panelCatur : Colors.transparent,
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '${i + 1}.',
                style: const TextStyle(color: _redupCatur, fontSize: 12),
              ),
            ),
            Expanded(
              child: Text(
                riwayat[i * 2],
                style: const TextStyle(
                  color: _teksCatur,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: Text(
                i * 2 + 1 < riwayat.length ? riwayat[i * 2 + 1] : '',
                style: const TextStyle(
                  color: _teksCatur,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarisPenonton extends StatelessWidget {
  const _BarisPenonton(this.pemain);
  final PemainGame pemain;
  @override
  Widget build(BuildContext context) {
    final p = pemain;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _panelCatur,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          FramedAvatar(
            url: p.avatarUrl,
            size: 34,
            frameId: p.bingkai,
            userId: p.id,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: NamaBercentangUser(
              nama: p.nama,
              centang: warnaCentang(
                developer: p.developer,
                admin: p.peran == 'admin',
                tag: p.tag,
                devTagStyle: p.gayaDev,
                adminTagStyle: p.gayaAdmin,
              ),
              bingkai: bingkaiCentangUntuk(
                developer: p.developer,
                admin: p.peran == 'admin',
                tag: p.tag,
                devTagStyle: p.gayaDev,
                adminTagStyle: p.gayaAdmin,
              ),
              avatarFrame: p.bingkai,
              warna: _teksCatur,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PilihTema extends StatelessWidget {
  const _PilihTema(this.pilihan, this.terpilih, this.onPilih);
  final List<(String, List<Color>)> pilihan;
  final int terpilih;
  final ValueChanged<int> onPilih;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < pilihan.length; i++)
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onPilih(i),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: pilihan[i].$2,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: i == terpilih
                      ? Center(
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withValues(alpha: 0.7),
                            ),
                            child: const Icon(
                              KyoraIcons.checkCircle,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 4),
                Text(
                  pilihan[i].$1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: i == terpilih ? _teksCatur : _redupCatur,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

/// Perkenalan lawan hanya saat partai baru dimulai.
class _LayarVs extends StatefulWidget {
  const _LayarVs(this.saya, this.lawan, {required this.onTutup});
  final PemainGame? saya, lawan;
  final VoidCallback onTutup;
  @override
  State<_LayarVs> createState() => _LayarVsState();
}

class _LayarVsState extends State<_LayarVs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _sisi(PemainGame? p, double arah, double t) => Transform.translate(
    offset: Offset(arah * 220 * (1 - t), 0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FramedAvatar(
          url: p?.avatarUrl ?? '',
          size: 64,
          frameId: p?.bingkai ?? '',
          userId: p?.id ?? '',
        ),
        const SizedBox(height: 6),
        Text(
          p?.nama ?? '-',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTutup,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.6),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final t = Curves.elasticOut.transform(_c.value);
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _sisi(widget.saya, -1, t),
                Transform.scale(
                  scale: t,
                  child: const Text(
                    'VS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                _sisi(widget.lawan, 1, t),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Kartu hasil yang memantul masuk, dengan konfeti bila dirayakan.
class _LayarHasil extends StatefulWidget {
  const _LayarHasil(
    this.judul,
    this.alasan,
    this.juara, {
    required this.meriah,
    required this.onLihat,
    required this.onKeluar,
  });
  final String judul, alasan;
  final PemainGame? juara;
  final bool meriah;
  final VoidCallback onLihat, onKeluar;
  @override
  State<_LayarHasil> createState() => _LayarHasilState();
}

class _LayarHasilState extends State<_LayarHasil>
    with TickerProviderStateMixin {
  late final AnimationController _muncul = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();
  late final AnimationController _jatuh = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _muncul.dispose();
    _jatuh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onLihat,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.6),
        child: Stack(
          children: [
            if (widget.meriah)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _jatuh,
                  builder: (_, _) => CustomPaint(
                    painter: _KonfetiPainter(_jatuh.value, _emasCatur),
                  ),
                ),
              ),
            Center(
              child: GestureDetector(
                onTap: () {},
                child: AnimatedBuilder(
                  animation: _muncul,
                  builder: (_, anak) => Transform.scale(
                    scale:
                        0.6 + 0.4 * Curves.elasticOut.transform(_muncul.value),
                    child: anak,
                  ),
                  child: Container(
                    width: 280,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: const Color(0xF21C1830),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: K.hairline),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.juara != null) ...[
                          FramedAvatar(
                            url: widget.juara!.avatarUrl,
                            size: 68,
                            frameId: widget.juara!.bingkai,
                            userId: widget.juara!.id,
                          ),
                          const SizedBox(height: 8),
                        ],
                        Text(
                          widget.judul,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _teksCatur,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.alasan,
                          style: const TextStyle(
                            color: _redupCatur,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onKeluar,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              gradient: K.primaryBrush,
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: const Text(
                              'Kembali ke Lobi',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onLihat,
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Text(
                              'Lihat papan',
                              style: TextStyle(
                                color: _teksCatur,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _KonfetiPainter extends CustomPainter {
  const _KonfetiPainter(this.jatuh, this.emas);
  final double jatuh;
  final Color emas;
  @override
  void paint(Canvas canvas, Size size) {
    final warna = [
      const Color(0xFFFFC94D),
      emas,
      const Color(0xFFF472B6),
      const Color(0xFF5EEAD4),
    ];
    for (var i = 0; i < 70; i++) {
      final f = (jatuh + i * 0.137) % 1;
      final x = (i * 0.618) % 1 * size.width + math.sin(f * 12 + i) * 14;
      final y = f * size.height;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate((f * 720 + i * 40) * math.pi / 180);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 6, 10),
        Paint()..color = warna[i % warna.length],
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_KonfetiPainter old) => old.jatuh != jatuh;
}

/// Proyektil emote terbang dari pelempar ke target + efek tumbukan.
class _OverlayLemparan extends StatelessWidget {
  const _OverlayLemparan(this.aktif, this.terbang, this.tumbuk);
  final _LemparanAktif aktif;
  final double terbang, tumbuk;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, batas) {
      final lebar = batas.maxWidth;
      final tinggi = batas.maxHeight;
      final yAwal = aktif.keAtas ? tinggi * 0.74 : tinggi * 0.26;
      final yAkhir = aktif.keAtas ? tinggi * 0.26 : tinggi * 0.74;
      final xTengah = lebar * 0.5;
      if (terbang < 1) {
        final y = yAwal + (yAkhir - yAwal) * terbang;
        final lengkungX =
            math.sin(terbang * math.pi) *
            lebar *
            0.22 *
            (aktif.keAtas ? 1 : -1);
        final skala = 0.85 + math.sin(terbang * math.pi) * 0.75;
        final rotasi = aktif.item.putar
            ? terbang * 720
            : (aktif.keAtas ? -15.0 : 15.0);
        return Stack(
          children: [
            Positioned(
              left: xTengah + lengkungX - 20,
              top: y - 20,
              child: Transform.rotate(
                angle: rotasi * math.pi / 180,
                child: Transform.scale(
                  scale: skala,
                  child: Text(
                    aktif.item.ikon,
                    style: const TextStyle(fontSize: 34),
                  ),
                ),
              ),
            ),
          ],
        );
      }
      final pudar = (1 - ((tumbuk - 0.55) / 0.45).clamp(0.0, 1.0)).toDouble();
      final skalaDampak = math.max(0.95, 1.35 - tumbuk * 0.25);
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _TumbukPainter(
                aktif.item.warna,
                tumbuk,
                xTengah,
                yAkhir,
              ),
            ),
          ),
          Positioned(
            left: xTengah - 40,
            top: yAkhir - 34,
            width: 80,
            child: Opacity(
              opacity: pudar,
              child: Transform.scale(
                scale: skalaDampak,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(aktif.item.ikon, style: const TextStyle(fontSize: 36)),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: aktif.item.warna,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        aktif.item.reaksi,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _TumbukPainter extends CustomPainter {
  const _TumbukPainter(this.warna, this.t, this.x, this.y);
  final Color warna;
  final double t, x, y;
  @override
  void paint(Canvas canvas, Size size) {
    final pusat = Offset(x, y);
    canvas.drawCircle(
      pusat,
      18 + t * 52,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = warna.withValues(alpha: (1 - t) * 0.75),
    );
    for (var i = 0; i < 8; i++) {
      final sudut = i * 45 * math.pi / 180;
      final jarak = 14 + t * 44;
      canvas.drawCircle(
        Offset(
          pusat.dx + math.cos(sudut) * jarak,
          pusat.dy + math.sin(sudut) * jarak,
        ),
        math.max(1.0, 4.5 * (1 - t)),
        Paint()..color = warna.withValues(alpha: (1 - t) * 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(_TumbukPainter old) => old.t != t;
}

// ── Ikon vektor persis Kotlin (`ikon(...)` PapanCaturScreen.kt) ────────

const String _pathMata =
    'M12 5C6 5 2.5 10 1.5 12C2.500 14 6 19 12 19S21.500 14 22.500 12C21.500 10 18 5 12 5ZM12 16A4 4 0 1 1 12 8A4 4 0 1 1 12 16ZM12 14A2 2 0 1 0 12 10A2 2 0 1 0 12 14Z';
const String _pathBendera = 'M14.4 6L14 4H5v17h2v-7h5.600l0.400 2h7V6z';
const String _pathMic =
    'M12 14c1.66 0 3-1.34 3-3V5c0-1.66-1.34-3-3-3S9 3.34 9 5v6c0 1.66 1.34 3 3 3zm5.3-3c0 3-2.54 5.1-5.3 5.1S6.7 14 6.7 11H5c0 3.41 2.72 6.23 6 6.72V21h2v-3.28c3.28-.48 6-3.3 6-6.72h-1.7z';
const String _pathMicOff =
    'M19 11h-1.7c0 .74-.16 1.43-.43 2.05l1.23 1.23c.56-.98.9-2.09.9-3.28zm-4.02.17c0-.06.02-.11.02-.17V5c0-1.66-1.34-3-3-3S9 3.34 9 5v.18l5.98 5.99zM4.27 3L3 4.27l6.01 6.01V11c0 1.66 1.33 3 2.99 3 .22 0 .44-.03.65-.08l1.66 1.66c-.71.33-1.5.52-2.31.52-2.76 0-5.3-2.1-5.3-5.1H5c0 3.41 2.72 6.23 6 6.72V21h2v-3.28c.91-.13 1.77-.45 2.54-.9L19.73 21 21 19.73 4.27 3z';
const String _pathEmote =
    'M11.99 2C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8zm3.5-9c.83 0 1.5-.67 1.5-1.5S16.33 8 15.5 8 14 8.67 14 9.5s.67 1.5 1.5 1.5zm-7 0c.83 0 1.5-.67 1.5-1.5S9.33 8 8.5 8 7 8.67 7 9.5 7.67 11 8.5 11zm3.5 6.5c2.33 0 4.31-1.46 5.11-3.5H6.89c.8 2.04 2.78 3.5 5.11 3.5z';
const String _pathPalet =
    'M12 3c-4.97 0-9 4.03-9 9s4.03 9 9 9c.83 0 1.5-.67 1.5-1.5 0-.39-.15-.74-.39-1.01-.23-.26-.38-.61-.38-.99 0-.83.67-1.5 1.5-1.5H16c2.76 0 5-2.24 5-5 0-4.42-4.03-8-9-8zm-5.5 9c-.83 0-1.5-.67-1.5-1.5S5.67 9 6.5 9 8 9.67 8 10.5 7.33 12 6.5 12zm3-4C8.67 8 8 7.33 8 6.5S8.67 5 9.5 5s1.5.67 1.5 1.5S10.33 8 9.5 8zm5 0c-.83 0-1.5-.67-1.5-1.5S13.67 5 14.5 5s1.5.67 1.5 1.5S15.33 8 14.5 8zm3 4c-.83 0-1.5-.67-1.5-1.5S16.67 9 17.5 9s1.5.67 1.5 1.5-.67 1.5-1.5 1.5z';

class _IkonPath extends StatelessWidget {
  const _IkonPath(this.data, this.warna, this.ukuran);
  final String data;
  final Color warna;
  final double ukuran;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(ukuran),
    painter: _IkonPainter(data, warna),
  );
}

class _IkonPainter extends CustomPainter {
  const _IkonPainter(this.data, this.warna);
  final String data;
  final Color warna;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      _uraiPathSvg(data)..fillType = PathFillType.evenOdd,
      Paint()..color = warna,
    );
  }

  @override
  bool shouldRepaint(_IkonPainter old) =>
      old.data != data || old.warna != warna;
}

/// Pengurai path SVG kecil untuk bentuk bidak (kanvas 45) dan ikon
/// (kanvas 24) Kotlin: M/L/H/V/C/S/A/Z absolut + relatif.
Path _uraiPathSvg(String data) {
  final path = Path();
  final token = RegExp(
    r'[MLHVCSAZmlhvcsaz]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?',
  ).allMatches(data.replaceAll(',', ' ')).map((m) => m.group(0)!).toList();
  var i = 0;
  var perintah = '';
  var x = 0.0, y = 0.0, awalX = 0.0, awalY = 0.0;
  double? kontrolX, kontrolY;

  bool adaAngka() => i < token.length && double.tryParse(token[i]) != null;
  double angka() => double.parse(token[i++]);

  while (i < token.length) {
    if (!adaAngka()) {
      perintah = token[i++];
      if (perintah == 'Z' || perintah == 'z') {
        path.close();
        x = awalX;
        y = awalY;
        kontrolX = kontrolY = null;
        continue;
      }
    }
    final relatif = perintah == perintah.toLowerCase();
    switch (perintah.toUpperCase()) {
      case 'M':
        var nx = angka(), ny = angka();
        if (relatif) {
          nx += x;
          ny += y;
        }
        path.moveTo(nx, ny);
        x = awalX = nx;
        y = awalY = ny;
        kontrolX = kontrolY = null;
        perintah = relatif ? 'l' : 'L';
      case 'L':
        var nx = angka(), ny = angka();
        if (relatif) {
          nx += x;
          ny += y;
        }
        path.lineTo(nx, ny);
        x = nx;
        y = ny;
        kontrolX = kontrolY = null;
      case 'H':
        var nx = angka();
        if (relatif) nx += x;
        path.lineTo(nx, y);
        x = nx;
        kontrolX = kontrolY = null;
      case 'V':
        var ny = angka();
        if (relatif) ny += y;
        path.lineTo(x, ny);
        y = ny;
        kontrolX = kontrolY = null;
      case 'C':
        var x1 = angka(), y1 = angka(), x2 = angka(), y2 = angka();
        var nx = angka(), ny = angka();
        if (relatif) {
          x1 += x;
          y1 += y;
          x2 += x;
          y2 += y;
          nx += x;
          ny += y;
        }
        path.cubicTo(x1, y1, x2, y2, nx, ny);
        kontrolX = x2;
        kontrolY = y2;
        x = nx;
        y = ny;
      case 'S':
        var x2 = angka(), y2 = angka();
        var nx = angka(), ny = angka();
        if (relatif) {
          x2 += x;
          y2 += y;
          nx += x;
          ny += y;
        }
        final kx = kontrolX;
        final x1 = kx == null ? x : 2 * x - kx;
        final ky = kontrolY;
        final y1 = ky == null ? y : 2 * y - ky;
        path.cubicTo(x1, y1, x2, y2, nx, ny);
        kontrolX = x2;
        kontrolY = y2;
        x = nx;
        y = ny;
      case 'A':
        final rx = angka(), ry = angka();
        angka(); // rotasi sumbu, selalu 0 di ikon Kotlin
        final besar = angka() != 0;
        final searah = angka() != 0;
        var nx = angka(), ny = angka();
        if (relatif) {
          nx += x;
          ny += y;
        }
        path.arcToPoint(
          Offset(nx, ny),
          radius: Radius.elliptical(rx, ry),
          largeArc: besar,
          clockwise: searah,
        );
        kontrolX = kontrolY = null;
        x = nx;
        y = ny;
      default:
        i++;
    }
  }
  return path;
}

// ── Papan 2D (`PapanCatur2D.kt`) ───────────────────────────────────────

const Color _sorotCatur = Color(0xB3F7EC59);
const Color _panahCatur = Color(0xC04E9A3A);

/// Bentuk bidak di kanvas 45×45.
const Map<String, String> _bentukBidak = {
  'p':
      'M22.5 9C19 9 17 11.7 17 14.5C17 16.5 18 18 19.5 19C16.500 20.500 15 23 15 26H19C19 30 16 33 12 35.500V39H33V35.500C29 33 26 30 26 26H30C30 23 28.500 20.500 25.500 19C27 18 28 16.500 28 14.500C28 11.700 26 9 22.500 9Z',
  'r':
      'M11 9H16V12.500H20V9H25V12.500H29V9H34V16L30.500 19V30L34 34V39H11V34L14.500 30V19L11 16Z',
  'n':
      'M13 39H35C35 27 34 14 23 10L21 6L18.500 10.500C14 13 12 19 8 25C7 28 10 31 13 29.500C16 27 19 27 22 25C21 31 13 32 13 39Z',
  'b':
      'M22.500 6C24.500 6 25.500 7.500 25 9.500C29 13 32 17.500 32 22C32 26 30 28 28.500 29.500L30 33.500C32 34.500 34 35.500 36 36V39H9V36C11 35.500 13 34.500 15 33.500L16.500 29.500C15 28 13 26 13 22C13 17.500 16 13 20 9.500C19.500 7.500 20.500 6 22.500 6Z',
  'q':
      'M9 13L15 24L16.500 9L22.500 23L28.500 9L30 24L36 13L33 30L35 39H10L12 30Z',
  'k':
      'M20.500 4H24.500V7H27.500V11H24.500V15C29 11.500 38 13 38 21C38 26 33 29 31 31L33 39H12L14 31C12 29 7 26 7 21C7 13 16 11.500 20.500 15V11H17.500V7H20.500Z',
};

/// Garis hiasan di dalam bidak.
const Map<String, String> _hiasanBidak = {
  'p': 'M16 35.500H29',
  'r': 'M14.500 19H30.500M14.500 30H30.500',
  'n': 'M17 18L19 17M24 14C29 18 30 26 30 35',
  'b': 'M22.500 15V24M18 19.500H27M16.500 30H28.500',
  'q': 'M13 31H32M12 35H33',
  'k': 'M14 31H31M13.500 35H31.500',
};

final Map<String, (Path, Path)> _gambarBidak = {
  for (final e in _bentukBidak.entries)
    e.key: (_uraiPathSvg(e.value), _uraiPathSvg(_hiasanBidak[e.key]!)),
};

/// Papan 2D dengan animasi geser bidak 340 ms.
class _Papan2D extends StatefulWidget {
  const _Papan2D({
    required this.bidak,
    required this.pilih,
    required this.langkah,
    required this.terakhir,
    required this.skak,
    required this.sisiHitam,
    required this.tema,
    required this.onKetuk,
  });
  final Map<String, String> bidak;
  final String pilih;
  final List<String> langkah;
  final String terakhir;
  final String skak;
  final bool sisiHitam;
  final TemaPapanCatur tema;
  final ValueChanged<String> onKetuk;
  @override
  State<_Papan2D> createState() => _Papan2DState();
}

class _Papan2DState extends State<_Papan2D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _geser = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    value: 1,
  );
  GerakBidakCatur _gerak = const GerakBidakCatur({}, {});

  @override
  void didUpdateWidget(_Papan2D old) {
    super.didUpdateWidget(old);
    if (!_petaSama(old.bidak, widget.bidak)) {
      _gerak = gerakBidakCatur(old.bidak, widget.bidak);
      if (_gerak.asal.isEmpty) {
        _geser.value = 1;
      } else {
        _geser.forward(from: 0);
      }
    }
  }

  static bool _petaSama(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _geser.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, batas) {
      final sisi = batas.maxWidth;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) {
          final s = sisi / 8;
          final x = (d.localPosition.dx / s).floor().clamp(0, 7);
          final y = (d.localPosition.dy / s).floor().clamp(0, 7);
          widget.onKetuk(petakDiCatur(x, y, widget.sisiHitam));
        },
        child: AnimatedBuilder(
          animation: _geser,
          builder: (_, _) => CustomPaint(
            size: Size.square(sisi),
            painter: _PapanPainter(
              bidak: widget.bidak,
              pilih: widget.pilih,
              langkah: widget.langkah,
              terakhir: widget.terakhir,
              skak: widget.skak,
              sisiHitam: widget.sisiHitam,
              tema: widget.tema,
              gerak: _gerak,
              t: Curves.fastOutSlowIn.transform(_geser.value),
            ),
          ),
        ),
      );
    },
  );
}

class _PapanPainter extends CustomPainter {
  const _PapanPainter({
    required this.bidak,
    required this.pilih,
    required this.langkah,
    required this.terakhir,
    required this.skak,
    required this.sisiHitam,
    required this.tema,
    required this.gerak,
    required this.t,
  });
  final Map<String, String> bidak;
  final String pilih;
  final List<String> langkah;
  final String terakhir;
  final String skak;
  final bool sisiHitam;
  final TemaPapanCatur tema;
  final GerakBidakCatur gerak;
  final double t;

  Offset _pojok(String petak, double s) {
    final (x, y) = sudutPetakCatur(petak, sisiHitam);
    return Offset(x * s, y * s);
  }

  void _bidakDi(Canvas canvas, String huruf, Offset pojok, double ukuran) {
    final gambar = _gambarBidak[huruf.toLowerCase()];
    if (gambar == null) return;
    final putih = huruf == huruf.toUpperCase();
    canvas.save();
    canvas.translate(pojok.dx, pojok.dy);
    canvas.scale(ukuran / 45);
    canvas.drawPath(
      gambar.$1,
      Paint()..color = putih ? Colors.white : const Color(0xFF3A3533),
    );
    canvas.drawPath(
      gambar.$1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round
        ..color = putih ? const Color(0xFF3A3533) : const Color(0xFF110F0E),
    );
    canvas.drawPath(
      gambar.$2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..color = putih ? const Color(0xFF3A3533) : const Color(0xFFCFC7C0),
    );
    canvas.restore();
  }

  void _panah(Canvas canvas, Offset dari, Offset ke, double s) {
    final a = math.atan2(ke.dy - dari.dy, ke.dx - dari.dx);
    final panjang = (ke - dari).distance;
    final kepala = s * 0.42;
    Offset titik(double maju, double samping) => Offset(
      dari.dx + maju * math.cos(a) - samping * math.sin(a),
      dari.dy + maju * math.sin(a) + samping * math.cos(a),
    );
    final tebal = s * 0.09;
    final jalur = Path();
    final titik2 = [
      titik(s * 0.3, -tebal),
      titik(panjang - kepala, -tebal),
      titik(panjang - kepala, -tebal * 2.8),
      titik(panjang, 0),
      titik(panjang - kepala, tebal * 2.8),
      titik(panjang - kepala, tebal),
      titik(s * 0.3, tebal),
    ];
    for (var i = 0; i < titik2.length; i++) {
      if (i == 0) {
        jalur.moveTo(titik2[i].dx, titik2[i].dy);
      } else {
        jalur.lineTo(titik2[i].dx, titik2[i].dy);
      }
    }
    jalur.close();
    canvas.drawPath(jalur, Paint()..color = _panahCatur);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 8;
    final tengah = Offset(s / 2, s / 2);
    for (var x = 0; x < 8; x++) {
      for (var y = 0; y < 8; y++) {
        final petak = petakDiCatur(x, y, sisiHitam);
        final terang = (x + y) % 2 == 0;
        final pojok = Offset(x * s, y * s);
        canvas.drawRect(
          Rect.fromLTWH(pojok.dx, pojok.dy, s + 0.5, s + 0.5),
          Paint()..color = terang ? tema.terang : tema.gelap,
        );
        if (petak == pilih ||
            (terakhir.length == 4 &&
                (petak == terakhir.substring(0, 2) ||
                    petak == terakhir.substring(2, 4)))) {
          canvas.drawRect(
            Rect.fromLTWH(pojok.dx, pojok.dy, s, s),
            Paint()..color = _sorotCatur,
          );
        }
        if (petak == skak) {
          canvas.drawCircle(
            pojok + tengah,
            s * 0.48,
            Paint()..color = const Color(0xD9E5484D),
          );
        }
        final gaya = TextStyle(
          color: terang ? tema.gelap : tema.terang,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        );
        if (x == 0) {
          _teks(
            canvas,
            petak.substring(1),
            gaya,
            pojok + Offset(s * 0.06, s * 0.02),
          );
        }
        if (y == 7) {
          final huruf = petak.substring(0, 1);
          final ukur = _ukurTeks(huruf, gaya);
          _teks(
            canvas,
            huruf,
            gaya,
            pojok + Offset(s - ukur.width - s * 0.06, s - ukur.height),
          );
        }
      }
    }
    // Panah digambar di bawah bidak supaya tidak menutupi.
    if (terakhir.length == 4) {
      _panah(
        canvas,
        _pojok(terakhir.substring(0, 2), s) + tengah,
        _pojok(terakhir.substring(2, 4), s) + tengah,
        s,
      );
    }
    void gambarBidak(String huruf, Offset pojok, double ukuran) {
      final tepi = (s - ukuran) / 2;
      _bidakDi(canvas, huruf, pojok + Offset(tepi, tepi), ukuran);
    }

    // Bidak termakan mengecil saat penyerang tiba.
    if (t < 1) {
      gerak.hilang.forEach((petak, h) {
        gambarBidak(h, _pojok(petak, s), s * (1 - t * t));
      });
    }
    // Yang sedang bergerak digambar terakhir dan sedikit terangkat.
    final entri = bidak.entries.toList()
      ..sort(
        (a, b) => (gerak.asal.containsKey(a.key) ? 1 : 0).compareTo(
          gerak.asal.containsKey(b.key) ? 1 : 0,
        ),
      );
    for (final e in entri) {
      var pojok = _pojok(e.key, s);
      var ukuran = s;
      final asal = gerak.asal[e.key];
      if (asal != null) {
        final asalPojok = _pojok(asal, s);
        pojok = asalPojok + (pojok - asalPojok) * t;
        ukuran = s * (1 + 0.16 * math.sin(t * math.pi));
      }
      gambarBidak(e.value, pojok, ukuran);
    }
    if (pilih.isNotEmpty) {
      final tujuan = <String>{
        for (final l in langkah)
          if (l.startsWith(pilih) && l.length >= 4) l.substring(2, 4),
      };
      for (final ke in tujuan) {
        final o = _pojok(ke, s) + tengah;
        if (bidak.containsKey(ke)) {
          canvas.drawCircle(
            o,
            s * 0.45,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = s * 0.08
              ..color = const Color(0x66000000),
          );
        } else {
          canvas.drawCircle(
            o,
            s * 0.16,
            Paint()..color = const Color(0x55000000),
          );
        }
      }
    }
  }

  Size _ukurTeks(String teks, TextStyle gaya) {
    final pelukis = TextPainter(
      text: TextSpan(text: teks, style: gaya),
      textDirection: TextDirection.ltr,
    )..layout();
    return pelukis.size;
  }

  void _teks(Canvas canvas, String teks, TextStyle gaya, Offset pojok) {
    TextPainter(
        text: TextSpan(text: teks, style: gaya),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, pojok);
  }

  @override
  bool shouldRepaint(_PapanPainter old) => true;
}
