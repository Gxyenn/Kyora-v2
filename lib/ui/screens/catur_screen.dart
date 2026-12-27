import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../data/game_models.dart';
import '../../data/suara_native.dart';
import '../../data/suara_pcm.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/chat_ui.dart';
import '../widgets/common.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/suara_widgets.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';

/// 4 tema papan catur (port `TemaCatur.kt`).
class _TemaPapan {
  const _TemaPapan(this.id, this.nama, this.terang, this.gelap);
  final String id, nama;
  final Color terang, gelap;
}

const List<_TemaPapan> _temaPapanList = [
  _TemaPapan('kayu', 'Klasik Kayu', Color(0xFFEED9B7), Color(0xFFB58863)),
  _TemaPapan('zamrud', 'Zamrud', Color(0xFFEEEED2), Color(0xFF769656)),
  _TemaPapan('biru', 'Batu Biru', Color(0xFFDEE3E6), Color(0xFF8CA2AD)),
  _TemaPapan('kyora', 'Ungu Kyora', Color(0xFFE6E0F8), Color(0xFF6D5BD0)),
];

/// Lobi Duel Catur 2D: Matching, Room, dan Tonton (port `GameScreen.kt`).
class GameCaturScreen extends StatefulWidget {
  const GameCaturScreen({super.key});
  @override
  State<GameCaturScreen> createState() => _GameCaturScreenState();
}

class _GameCaturScreenState extends State<GameCaturScreen> {
  List<RoomGame> _rooms = [];
  bool _loading = true, _busy = false;
  String? _error;
  int _tab = 0; // 0 = Matching, 1 = Room, 2 = Tonton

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
      final list = await context.read<AppState>().cloud.gameDaftar();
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

  Future<void> _cariLawan() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final room = await context.read<AppState>().cloud.gameBuat(cari: true);
      if (!mounted) return;
      await openPage(context, PapanCaturScreen(awal: room));
      if (mounted) await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buatRoom() async {
    final ctrl = TextEditingController();
    final ajak = await showKyoraDialog<String>(
      context,
      judul: 'Buat Room Catur',
      anak: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 32,
        decoration: const InputDecoration(
          labelText: 'Username lawan (opsional, kosong = terbuka)',
          counterText: '',
        ),
      ),
      labelKonfirmasi: 'Buat',
      onKonfirmasi: () => Navigator.pop(context, ctrl.text.trim()),
    );
    ctrl.dispose();
    if (ajak == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final room = await context.read<AppState>().cloud.gameBuat(ajak: ajak);
      if (!mounted) return;
      await openPage(context, PapanCaturScreen(awal: room));
      if (mounted) await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _gabung(RoomGame room, {bool tonton = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final cloud = context.read<AppState>().cloud;
      if (!tonton) await cloud.gameGabung(room.id);
      final latest = await cloud.gameLihat(room.id);
      if (!mounted) return;
      await openPage(context, PapanCaturScreen(awal: latest));
      if (mounted) await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final menunggu = _rooms.where((r) => r.tamu == null).toList();
    final berlangsung = _rooms.where((r) => r.tamu != null).toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Duel Catur'),
        actions: [
          IconButton(
            tooltip: 'Buat room',
            onPressed: _busy ? null : _buatRoom,
            icon: Icon(KyoraIcons.plus, color: K.accent),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    K.accent.withValues(alpha: .18),
                    K.accent.withValues(alpha: .04),
                  ],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: K.accent.withValues(alpha: .22),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      KyoraIcons.caturKuda,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Arena Catur 2D',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Duel cepat 10 menit, undang teman, atau tonton pertandingan langsung.',
                          style: TextStyle(color: K.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: K.kacaTipis,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Row(
                children: [
                  for (final (i, label) in const [
                    (0, 'Matching'),
                    (1, 'Room'),
                    (2, 'Tonton'),
                  ])
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _tab = i),
                        child: AnimatedContainer(
                          duration: K.motion,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: _tab == i ? K.kacaKuat : Colors.transparent,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _tab == i ? K.text : K.muted,
                              fontSize: 12,
                              fontWeight: _tab == i
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_tab == 0) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: K.kacaTipis,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  children: [
                    const Icon(KyoraIcons.caturKuda, color: K.text, size: 38),
                    const SizedBox(height: 10),
                    const Text(
                      'Cari lawan otomatis',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Server akan memasangkanmu dengan pemain lain secara acak (waktu 10 menit per pemain).',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _cariLawan,
                        child: Text(_busy ? 'Mencari…' : 'Mulai Matching'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _buatRoom,
                        style: FilledButton.styleFrom(
                          backgroundColor: K.kacaSedang,
                          foregroundColor: K.text,
                        ),
                        child: const Text('Buat Room / Undang Teman'),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_loading)
              const AnimeListSkeleton(count: 3)
            else if (_error != null)
              StatusPanel(title: _error!, onRetry: _load)
            else ...[
              for (final r in (_tab == 1 ? menunggu : berlangsung))
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: K.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      FramedAvatar(
                        url: r.tuan?.avatarUrl ?? '',
                        size: 42,
                        frameId: r.tuan?.bingkai ?? '',
                        userId: r.tuan?.id ?? '',
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.tamu == null
                                  ? '${r.tuan?.nama ?? 'Pemain'} menunggu lawan'
                                  : '${r.tuan?.nama ?? '?'} vs ${r.tamu?.nama ?? '?'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              r.tamu == null
                                  ? (r.diajak != null
                                        ? 'Undangan untuk @${r.diajak!.handle}'
                                        : 'Room terbuka · 10 menit')
                                  : '${r.main?.riwayat.length ?? 0} langkah · ${r.penonton.length} penonton',
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _gabung(r, tonton: _tab == 2),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text(_tab == 2 ? 'Tonton' : 'Gabung'),
                      ),
                    ],
                  ),
                ),
              if ((_tab == 1 ? menunggu : berlangsung).isEmpty)
                StatusPanel(
                  title: _tab == 1
                      ? 'Belum ada room terbuka'
                      : 'Belum ada duel berlangsung',
                  subtitle: _tab == 1
                      ? 'Buat room baru atau mulai Matching.'
                      : 'Tarik ke bawah untuk memuat ulang.',
                  icon: KyoraIcons.caturKuda,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Papan Catur 2D interaktif penuh (port `PapanCaturScreen.kt` + `PapanCatur2D.kt`).
class PapanCaturScreen extends StatefulWidget {
  const PapanCaturScreen({super.key, required this.awal});
  final RoomGame awal;
  @override
  State<PapanCaturScreen> createState() => _PapanCaturScreenState();
}

class _PapanCaturScreenState extends State<PapanCaturScreen> {
  late RoomGame _room = widget.awal;
  Timer? _poll, _clock;
  String? _selectedSq;
  bool _busy = false;
  int _temaIdx = 0;
  int _wTuanMs = 600000, _wTamuMs = 600000;
  final _chatCtrl = TextEditingController();
  late final SesiSuara _suara;
  bool _senyap = false;
  bool _aktif = true;
  int _generasiDengar = 0;

  @override
  void initState() {
    super.initState();
    _syncClock(_room);
    final cloud = context.read<AppState>().cloud;
    _suara = SesiSuara(
      kirimSuara: (data) => cloud.gameKirimSuara(_room.id, data),
      potongMs: SuaraPcm.potongCaturMs,
      masaBicara: const Duration(milliseconds: 900),
      pakaiRuteAudio: false,
    )..addListener(_suaraBerubah);
    _dengarSuara();
    _loadTema();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      final m = _room.main;
      if (m == null || m.alasan.isNotEmpty || !mounted) return;
      setState(() {
        if (m.giliran == 'tuan' && _wTuanMs > 0) {
          _wTuanMs = math.max(0, _wTuanMs - 1000);
        } else if (m.giliran == 'tamu' && _wTamuMs > 0) {
          _wTamuMs = math.max(0, _wTamuMs - 1000);
        }
      });
    });
  }

  Future<void> _loadTema() async {
    final p = await SharedPreferences.getInstance();
    final saved = p.getString('tema_catur') ?? 'kayu';
    final idx = _temaPapanList.indexWhere((t) => t.id == saved);
    if (idx >= 0 && mounted) setState(() => _temaIdx = idx);
  }

  Future<void> _setTema(int idx) async {
    setState(() => _temaIdx = idx);
    final p = await SharedPreferences.getInstance();
    await p.setString('tema_catur', _temaPapanList[idx].id);
  }

  void _syncClock(RoomGame r) {
    if (r.main != null) {
      _wTuanMs = r.main!.waktuTuanMs;
      _wTamuMs = r.main!.waktuTamuMs;
    }
  }

  void _suaraBerubah() {
    if (mounted) setState(() {});
  }

  /// Long-poll suara catur (400 ms/potongan). Tombol suara (senyap)
  /// menghentikan pendengaran sepenuhnya, persis Kotlin; menyalakannya
  /// lagi mulai dari posisi terakhir server.
  Future<void> _dengarSuara() async {
    final generasi = ++_generasiDengar;
    final cloud = context.read<AppState>().cloud;
    var sejak = -1;
    while (_aktif && generasi == _generasiDengar && !_senyap) {
      try {
        final d = await cloud.gameDengarSuara(_room.id, sejak);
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
      message(context, const AppFailure('Microphone permission denied.'));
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

  @override
  void dispose() {
    _aktif = false;
    _poll?.cancel();
    _clock?.cancel();
    _suara.removeListener(_suaraBerubah);
    _suara.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final next = await context.read<AppState>().cloud.gameLihat(_room.id);
      if (!mounted) return;
      setState(() {
        _room = next;
        _syncClock(next);
      });
    } catch (_) {}
  }

  Future<void> _keluar() async {
    try {
      await context.read<AppState>().cloud.gameKeluar(_room.id);
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  Future<void> _kirimLangkah(
    String dari,
    String ke, [
    String promosi = '',
  ]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _selectedSq = null;
    });
    try {
      final next = await context.read<AppState>().cloud.gameJalan(
        _room.id,
        dari,
        ke,
        promosi,
      );
      if (!mounted) return;
      setState(() {
        _room = next;
        _syncClock(next);
      });
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _tapPetak(String sq, Map<String, String> board) async {
    final m = _room.main;
    if (m == null || m.alasan.isNotEmpty || _busy) return;
    if (_room.peranSaya.isEmpty || m.giliran != _room.peranSaya) return;

    if (_selectedSq != null) {
      final prefix = '$_selectedSq$sq';
      final cocok = m.langkah.where((l) => l.startsWith(prefix)).toList();
      if (cocok.isNotEmpty) {
        if (cocok.any((l) => l.length == 5)) {
          final promo = await _pilihPromosi();
          if (promo != null) await _kirimLangkah(_selectedSq!, sq, promo);
        } else {
          await _kirimLangkah(_selectedSq!, sq);
        }
        return;
      }
    }

    final piece = board[sq];
    final putih = _room.peranSaya == 'tuan';
    if (piece != null &&
        (putih ? piece == piece.toUpperCase() : piece == piece.toLowerCase())) {
      setState(() => _selectedSq = _selectedSq == sq ? null : sq);
    } else {
      setState(() => _selectedSq = null);
    }
  }

  Future<String?> _pilihPromosi() => showModalBottomSheet<String>(
    context: context,
    backgroundColor: K.sheetSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Promosi Pion',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(s),
                  icon: const Icon(KyoraIcons.close, size: 18, color: K.text),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final (code, nama) in const [
                  ('q', 'Menteri'),
                  ('r', 'Benteng'),
                  ('b', 'Gajah'),
                  ('n', 'Kuda'),
                ])
                  FilledButton(
                    onPressed: () => Navigator.pop(s, code),
                    child: Text(nama),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _kirimChat() async {
    final teks = _chatCtrl.text.trim();
    if (teks.isEmpty) return;
    _chatCtrl.clear();
    try {
      final next = await context.read<AppState>().cloud.gameChat(
        _room.id,
        teks,
      );
      if (mounted) setState(() => _room = next);
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  void _bukaTemaSheet() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: K.sheetSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tema Papan Catur',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(s),
                  icon: const Icon(KyoraIcons.close, size: 18, color: K.text),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < _temaPapanList.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: _temaPapanList[i].terang,
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(6),
                        ),
                      ),
                    ),
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: _temaPapanList[i].gelap,
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(6),
                        ),
                      ),
                    ),
                  ],
                ),
                title: Text(
                  _temaPapanList[i].nama,
                  style: const TextStyle(color: K.text, fontSize: 13.5),
                ),
                trailing: i == _temaIdx
                    ? Icon(KyoraIcons.checkCircle, color: K.accent, size: 20)
                    : null,
                onTap: () {
                  _setTema(i);
                  Navigator.pop(s);
                },
              ),
          ],
        ),
      ),
    ),
  );

  static String _fmtClock(int ms) {
    final sec = (ms / 1000).ceil().clamp(0, 3600);
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  static Map<String, String> _parseFen(String fen) {
    final out = <String, String>{};
    if (fen.isEmpty) return out;
    final rows = fen.split(' ').first.split('/');
    for (var r = 0; r < rows.length && r < 8; r++) {
      var col = 0;
      for (final ch in rows[r].split('')) {
        final d = int.tryParse(ch);
        if (d != null) {
          col += d;
        } else {
          final sq = '${String.fromCharCode(97 + col)}${8 - r}';
          out[sq] = ch;
          col++;
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final m = _room.main;
    final flipped = _room.peranSaya == 'tamu';
    final tema = _temaPapanList[_temaIdx];
    final board = _parseFen(
      m?.fen.isNotEmpty == true
          ? m!.fen
          : 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
    );
    final legalTargets = <String>{
      if (_selectedSq != null && m != null)
        for (final l in m.langkah)
          if (l.startsWith(_selectedSq!) && l.length >= 4) l.substring(2, 4),
    };
    final lastFrom = (m != null && m.terakhir.length >= 4)
        ? m.terakhir.substring(0, 2)
        : '';
    final lastTo = (m != null && m.terakhir.length >= 4)
        ? m.terakhir.substring(2, 4)
        : '';

    final sayaId = _room.peranSaya == 'tuan'
        ? _room.tuan?.id
        : _room.peranSaya == 'tamu'
        ? _room.tamu?.id
        : null;
    double levelPemain(PemainGame? p) {
      if (p == null) return 0;
      if (p.id == sayaId) return _suara.mic ? _suara.levelSaya : 0;
      return _suara.levelBicara(p.id);
    }

    final atasPemain = flipped ? _room.tuan : _room.tamu;
    final bawahPemain = flipped ? _room.tamu : _room.tuan;
    final atasWaktu = flipped ? _wTuanMs : _wTamuMs;
    final bawahWaktu = flipped ? _wTamuMs : _wTuanMs;
    final atasAktif =
        m != null &&
        m.alasan.isEmpty &&
        m.giliran == (flipped ? 'tuan' : 'tamu');
    final bawahAktif =
        m != null &&
        m.alasan.isEmpty &&
        m.giliran == (flipped ? 'tamu' : 'tuan');

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Duel Catur'),
        actions: [
          IconButton(
            tooltip: 'Tema papan',
            onPressed: _bukaTemaSheet,
            icon: const Icon(
              KyoraIcons.settings,
              size: K.ikonAksi,
              color: K.text,
            ),
          ),
          IconButton(
            tooltip: 'Keluar',
            onPressed: _keluar,
            icon: const Icon(KyoraIcons.close, size: K.ikonAksi, color: K.rose),
          ),
        ],
      ),
      body: Column(
        children: [
          if (m != null && m.alasan.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: K.pilihanBrush,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                m.pemenang.isEmpty
                    ? 'Permainan berakhir seri (${m.alasan})'
                    : 'Pemenang: ${m.pemenang == 'tuan' ? (_room.tuan?.nama ?? 'Putih') : (_room.tamu?.nama ?? 'Hitam')} (${m.alasan})',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          _playerCard(
            atasPemain,
            atasWaktu,
            atasAktif,
            flipped ? 'Putih' : 'Hitam',
            level: levelPemain(atasPemain),
            micOn: false,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Column(
                  children: [
                    for (var r = 0; r < 8; r++)
                      Expanded(
                        child: Row(
                          children: [
                            for (var c = 0; c < 8; c++)
                              Expanded(
                                child: Builder(
                                  builder: (_) {
                                    final rank = flipped ? r + 1 : 8 - r;
                                    final fileIdx = flipped ? 7 - c : c;
                                    final sq =
                                        '${String.fromCharCode(97 + fileIdx)}$rank';
                                    final isLight = (r + c).isEven;
                                    final piece = board[sq];
                                    final selected = _selectedSq == sq;
                                    final isLegal = legalTargets.contains(sq);
                                    final isLast =
                                        sq == lastFrom || sq == lastTo;
                                    final kingCheck =
                                        m != null &&
                                        m.skak &&
                                        ((m.giliran == 'tuan' &&
                                                piece == 'K') ||
                                            (m.giliran == 'tamu' &&
                                                piece == 'k'));
                                    return GestureDetector(
                                      onTap: () => _tapPetak(sq, board),
                                      child: Container(
                                        color: selected
                                            ? K.accent.withValues(alpha: .72)
                                            : kingCheck
                                            ? K.rose.withValues(alpha: .75)
                                            : isLast
                                            ? K.gold.withValues(alpha: .42)
                                            : isLight
                                            ? tema.terang
                                            : tema.gelap,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            if (piece != null)
                                              CustomPaint(
                                                size: const Size.square(36),
                                                painter: _BidakPainter(piece),
                                              ),
                                            if (isLegal)
                                              Container(
                                                width: piece == null ? 11 : 28,
                                                height: piece == null ? 11 : 28,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: piece == null
                                                      ? Colors.black.withValues(
                                                          alpha: .28,
                                                        )
                                                      : Colors.transparent,
                                                  border: piece == null
                                                      ? null
                                                      : Border.all(
                                                          color: Colors.black
                                                              .withValues(
                                                                alpha: .35,
                                                              ),
                                                          width: 3,
                                                        ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          _playerCard(
            bawahPemain,
            bawahWaktu,
            bawahAktif,
            flipped ? 'Hitam' : 'Putih',
            level: levelPemain(bawahPemain),
            micOn: _suara.mic && _room.peranSaya.isNotEmpty,
          ),
          if (m != null && m.riwayat.isNotEmpty)
            SizedBox(
              height: 28,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  for (var i = 0; i < m.riwayat.length; i++)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: K.kacaTipis,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        '${i.isEven ? '${i ~/ 2 + 1}. ' : ''}${m.riwayat[i]}',
                        style: const TextStyle(color: K.muted, fontSize: 10.5),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              reverse: true,
              children: [
                for (final p in _room.pesan.reversed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: dekorasiGelembung(dariAku: false),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${p.nama}: ',
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text: p.teks,
                                style: const TextStyle(
                                  color: K.secondaryText,
                                  fontSize: 11.5,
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
          // Baris suara persis Kotlin: tombol Mic (khusus pemain) + senyap.
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
            child: Row(
              children: [
                if (_room.peranSaya.isNotEmpty) ...[
                  Expanded(child: _tombolMic()),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: GestureDetector(
                    onTap: _toggleSenyap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: _senyap
                            ? K.rose.withValues(alpha: .18)
                            : K.kacaSedang,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _senyap
                                ? KyoraIcons.volumeOff
                                : KyoraIcons.volumeUp,
                            size: 16,
                            color: _senyap ? K.rose : K.text,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Suara',
                            style: TextStyle(
                              color: _senyap ? K.rose : K.text,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              KyoraDimensScope.of(context).paddingLayar,
              6,
              KyoraDimensScope.of(context).paddingLayar,
              10 + MediaQuery.paddingOf(context).bottom,
            ),
            child: BarInputChat(
              controller: _chatCtrl,
              petunjuk: 'Chat pertandingan…',
              maxLength: 200,
              maxLines: 2,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _kirimChat(),
              onKirim: _kirimChat,
            ),
          ),
        ],
      ),
    );
  }

  /// Tombol Mic catur persis Kotlin: berubah jadi gelombang hidup saat
  /// berbicara, latar hijau saat mic aktif.
  Widget _tombolMic() {
    final berbicara = _suara.mic && _suara.levelSaya > 0.05;
    final latar = berbicara
        ? K.success.withValues(alpha: 0.32 + _suara.levelSaya * 0.14)
        : _suara.mic
        ? K.success.withValues(alpha: 0.25)
        : K.kacaSedang;
    return GestureDetector(
      onTap: _toggleMic,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: latar,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (berbicara)
              GelombangSuara(level: _suara.levelSaya, warna: Colors.white)
            else
              Icon(
                _suara.mic ? Icons.mic : Icons.mic_off,
                size: 16,
                color: _suara.mic ? Colors.white : K.text,
              ),
            const SizedBox(height: 2),
            Text(
              berbicara ? 'Bicara' : 'Mic',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _suara.mic ? Colors.white : K.text,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _playerCard(
    PemainGame? p,
    int ms,
    bool active,
    String sisi, {
    double level = 0,
    bool micOn = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: active ? K.pilihanBrush : K.kacaTipis,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              FramedAvatar(
                url: p?.avatarUrl ?? '',
                size: 32,
                frameId: p?.bingkai ?? '',
                userId: p?.id ?? '',
              ),
              if (level > 0.05)
                Positioned(
                  right: -6,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: K.success,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: GelombangSuara(
                      level: level,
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
                      color: K.success,
                    ),
                    child: const Icon(Icons.mic, color: Colors.white, size: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: NamaBercentangUser(
                        nama: p?.nama ?? 'Menunggu lawan…',
                        centang: p == null
                            ? null
                            : warnaCentang(
                                developer: p.developer,
                                admin: p.peran == 'admin',
                                tag: p.tag,
                                devTagStyle: p.gayaDev,
                                adminTagStyle: p.gayaAdmin,
                              ),
                        bingkai: p == null
                            ? null
                            : bingkaiCentangUntuk(
                                developer: p.developer,
                                admin: p.peran == 'admin',
                                tag: p.tag,
                                devTagStyle: p.gayaDev,
                                adminTagStyle: p.gayaAdmin,
                              ),
                        avatarFrame: p?.bingkai ?? '',
                        warna: K.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (p != null) ...[
                      const SizedBox(width: 5),
                      LencanaPeranUser(
                        developer: p.developer,
                        admin: p.peran == 'admin',
                        tag: p.tag,
                        devTagStyle: p.gayaDev,
                        adminTagStyle: p.gayaAdmin,
                        fontSize: 8.5,
                      ),
                    ],
                  ],
                ),
                Text(
                  sisi,
                  style: const TextStyle(color: K.muted, fontSize: 10),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: active ? K.action : K.sheetSurface,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              _fmtClock(ms),
              style: TextStyle(
                color: active ? Colors.white : K.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Gambar vektor bidak catur bersih di Canvas (tanpa emoji OS).
class _BidakPainter extends CustomPainter {
  const _BidakPainter(this.code);
  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final isWhite = code == code.toUpperCase();
    final fill = Paint()
      ..color = isWhite ? const Color(0xFFFAFAFC) : const Color(0xFF1E1B28);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..color = isWhite ? const Color(0xFF2B2638) : const Color(0xFFE2E0EC);

    final w = size.width;
    final h = size.height;
    final base = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * .20, h * .76, w * .60, h * .14),
      const Radius.circular(4),
    );

    final type = code.toLowerCase();
    final body = Path();
    switch (type) {
      case 'p':
        canvas.drawCircle(Offset(w * .50, h * .34), w * .15, fill);
        canvas.drawCircle(Offset(w * .50, h * .34), w * .15, stroke);
        body
          ..moveTo(w * .32, h * .76)
          ..quadraticBezierTo(w * .38, h * .50, w * .50, h * .46)
          ..quadraticBezierTo(w * .62, h * .50, w * .68, h * .76)
          ..close();
      case 'r':
        body
          ..moveTo(w * .26, h * .76)
          ..lineTo(w * .30, h * .38)
          ..lineTo(w * .24, h * .38)
          ..lineTo(w * .24, h * .20)
          ..lineTo(w * .36, h * .20)
          ..lineTo(w * .36, h * .28)
          ..lineTo(w * .44, h * .28)
          ..lineTo(w * .44, h * .20)
          ..lineTo(w * .56, h * .20)
          ..lineTo(w * .56, h * .28)
          ..lineTo(w * .64, h * .28)
          ..lineTo(w * .64, h * .20)
          ..lineTo(w * .76, h * .20)
          ..lineTo(w * .76, h * .38)
          ..lineTo(w * .70, h * .38)
          ..lineTo(w * .74, h * .76)
          ..close();
      case 'n':
        body
          ..moveTo(w * .28, h * .76)
          ..lineTo(w * .32, h * .46)
          ..lineTo(w * .24, h * .40)
          ..lineTo(w * .34, h * .22)
          ..lineTo(w * .46, h * .16)
          ..lineTo(w * .66, h * .28)
          ..quadraticBezierTo(w * .74, h * .48, w * .68, h * .76)
          ..close();
      case 'b':
        canvas.drawCircle(Offset(w * .50, h * .20), w * .07, fill);
        canvas.drawCircle(Offset(w * .50, h * .20), w * .07, stroke);
        body
          ..moveTo(w * .30, h * .76)
          ..quadraticBezierTo(w * .28, h * .46, w * .50, h * .26)
          ..quadraticBezierTo(w * .72, h * .46, w * .70, h * .76)
          ..close();
      case 'q':
        body
          ..moveTo(w * .28, h * .76)
          ..lineTo(w * .18, h * .30)
          ..lineTo(w * .36, h * .48)
          ..lineTo(w * .50, h * .22)
          ..lineTo(w * .64, h * .48)
          ..lineTo(w * .82, h * .30)
          ..lineTo(w * .72, h * .76)
          ..close();
      default: // king
        body
          ..moveTo(w * .28, h * .76)
          ..lineTo(w * .24, h * .42)
          ..quadraticBezierTo(w * .36, h * .30, w * .50, h * .38)
          ..quadraticBezierTo(w * .64, h * .30, w * .76, h * .42)
          ..lineTo(w * .72, h * .76)
          ..close();
        canvas.drawLine(
          Offset(w * .50, h * .14),
          Offset(w * .50, h * .36),
          stroke,
        );
        canvas.drawLine(
          Offset(w * .40, h * .22),
          Offset(w * .60, h * .22),
          stroke,
        );
    }

    canvas.drawPath(body, fill);
    canvas.drawPath(body, stroke);
    canvas.drawRRect(base, fill);
    canvas.drawRRect(base, stroke);
  }

  @override
  bool shouldRepaint(_BidakPainter old) => old.code != code;
}
