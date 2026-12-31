import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'avatar_frame.dart';
import 'cahaya_soft.dart';
import 'common.dart';
import '../kyora_icons.dart';

/// Jumlah pesan terakhir yang dijejer di ticker.
const int _maksPesan = 8;

List<GlobalMessage> _terbaru(Iterable<GlobalMessage> semua) {
  final list = semua.where((m) => !m.deleted).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return list.length > _maksPesan
      ? list.sublist(list.length - _maksPesan)
      : list;
}

/// Obrolan Global di beranda: deretan gelembung pesan yang bergeser ke
/// samping setiap ada pesan baru.
class ChatTicker extends StatefulWidget {
  const ChatTicker({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  State<ChatTicker> createState() => _ChatTickerState();
}

class _ChatTickerState extends State<ChatTicker> {
  List<GlobalMessage> _pesan = const [];

  /// Pesan yang baru datang; hanya gelembung ini yang dianimasikan masuk.
  String? _idBaru;
  String? _roomId;
  Timer? _timer;
  bool _busy = false;

  /// Muat pertama selesai: sebelum itu gelembung skeleton, bukan teks
  /// kosong "Obrolan Global".
  bool _pernahMuat = false;
  final _gulir = ScrollController();

  @override
  void initState() {
    super.initState();
    _pulihkan();
    // Polling ringan 8 dtk (hanya 10 pesan terakhir) + muat seketika
    // begitu push chat masuk, supaya banner tidak terasa tertinggal.
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _load());
    ChatAktif.sinyal.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  /// Pesan terakhir dari cache langsung tampil sebelum server menjawab.
  void _pulihkan() {
    final cloud = context.read<AppState>().cloud;
    _roomId = cloud
        .cacheDaftarRoom()
        ?.where((r) => !r.isAnnouncement)
        .firstOrNull
        ?.id;
    final id = _roomId;
    if (id == null) return;
    _pesan = _terbaru(cloud.cachePesanGlobal(id) ?? const []);
  }

  @override
  void dispose() {
    ChatAktif.sinyal.removeListener(_load);
    _timer?.cancel();
    _gulir.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // Hanya memantau saat beranda benar-benar di depan.
    final state = WidgetsBinding.instance.lifecycleState;
    if (!mounted ||
        _busy ||
        (state != null && state != AppLifecycleState.resumed) ||
        !TickerMode.of(context) ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    _busy = true;
    try {
      final cloud = context.read<AppState>().cloud;
      if (_roomId == null) {
        final rooms = await cloud.globalRooms();
        _roomId = rooms.where((r) => !r.isAnnouncement).firstOrNull?.id;
      }
      final id = _roomId;
      if (id == null) return;
      final list = _terbaru(await cloud.globalMessages(id, limit: 10));
      if (!mounted || list.isEmpty) return;
      String sidik(List<GlobalMessage> l) =>
          l.map((m) => '${m.id}:${m.body}').join('|');
      if (sidik(list) == sidik(_pesan)) return;
      final adaBaru =
          _pesan.isNotEmpty && !_pesan.any((m) => m.id == list.last.id);
      setState(() {
        _pesan = list;
        if (adaBaru) _idBaru = list.last.id;
      });
      // Kalau pengguna sedang menengok pesan lama, kembali ke yang terbaru.
      if (adaBaru && _gulir.hasClients && _gulir.offset > 0) {
        unawaited(
          _gulir.animateTo(
            0,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    } catch (_) {
      // Ticker hanya pelengkap; dicoba lagi pada putaran berikutnya.
    } finally {
      _busy = false;
      if (mounted && !_pernahMuat) setState(() => _pernahMuat = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onOpen,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              const SizedBox(width: 10),
              // Cahaya mengikuti warna ikon chat (aksen pekat).
              CahayaSoft(
                warna: K.action,
                intensitas: .9,
                sebaran: 10,
                child: _ikon(),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _pesan.isEmpty && !_pernahMuat
                    ? const Row(
                        children: [
                          // Fleksibel: lebar tetap overflow di layar
                          // sempit (320dp ruangnya hanya ±202).
                          Flexible(
                            flex: 3,
                            child: Skeleton(height: 34, radius: 17),
                          ),
                          SizedBox(width: 8),
                          Flexible(
                            flex: 2,
                            child: Skeleton(height: 34, radius: 17),
                          ),
                        ],
                      )
                    : _pesan.isEmpty
                    ? const Text(
                        'Obrolan Global',
                        style: TextStyle(color: K.muted, fontSize: 12),
                      )
                    : ShaderMask(
                        // Gelembung lama memudar di tepi kiri.
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (r) => const LinearGradient(
                          stops: [0, .12],
                          colors: [Colors.transparent, Colors.black],
                        ).createShader(r),
                        // reverse: posisi 0 selalu menempel di pesan terbaru.
                        child: SingleChildScrollView(
                          controller: _gulir,
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          child: Row(
                            children: [for (final m in _pesan) _masuk(m, diam)],
                          ),
                        ),
                      ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(KyoraIcons.chevronRight, size: 20, color: K.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ikon kotak membulat dengan titik "langsung".
  Widget _ikon() => SizedBox(
    width: 38,
    height: 38,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              KyoraIcons.chatBubble,
              color: Colors.white,
              size: 19,
            ),
          ),
        ),
        const Positioned(
          right: -2,
          top: -2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xFF34D399),
              shape: BoxShape.circle,
            ),
            child: SizedBox(width: 9, height: 9),
          ),
        ),
      ],
    ),
  );

  /// Gelembung baru melebar dari kanan sehingga yang lama terdorong ke kiri.
  Widget _masuk(GlobalMessage m, bool diam) {
    final baru = m.id == _idBaru && !diam;
    return TweenAnimationBuilder<double>(
      key: ValueKey(m.id),
      tween: Tween(begin: baru ? 0 : 1, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => ClipRect(
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: t,
          child: child,
        ),
      ),
      child: _gelembung(m),
    );
  }

  Widget _gelembung(GlobalMessage m) {
    final terbaru = m.id == _pesan.last.id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Container(
        height: 36,
        padding: const EdgeInsets.fromLTRB(5, 0, 12, 0),
        decoration: BoxDecoration(
          color: terbaru
              ? K.accent.withValues(alpha: .18)
              : const Color(0x0FFFFFFF),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FramedAvatar(url: m.authorAvatar, size: 26, userId: m.userId),
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 90),
              child: Text(
                m.authorName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: K.tagTeks,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Text(
                m.preview,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: K.text, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
