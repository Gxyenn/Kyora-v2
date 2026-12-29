import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';

/// Pengumuman terbaru di Beranda. Diketuk membuka halaman Pengumuman.
/// Tidak tampil sama sekali bila belum ada pengumuman.
class BannerPengumuman extends StatefulWidget {
  const BannerPengumuman({super.key, required this.onOpen});
  final Future<void> Function(String roomId) onOpen;

  @override
  State<BannerPengumuman> createState() => _BannerPengumumanState();
}

class _BannerPengumumanState extends State<BannerPengumuman> {
  GlobalRoom? _room;
  GlobalMessage? _pesan;
  Timer? _timer;
  bool _busy = false;
  bool _dibuka = false;

  @override
  void initState() {
    super.initState();
    final cloud = context.read<AppState>().cloud;
    _room = cloud
        .cacheDaftarRoom()
        ?.where((r) => r.isAnnouncement)
        .firstOrNull;
    final id = _room?.id;
    if (id != null) {
      _pesan = cloud.cachePesanGlobal(id)?.where((m) => !m.deleted).lastOrNull;
    }
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _muat());
    ChatAktif.sinyal.addListener(_muat);
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  @override
  void dispose() {
    ChatAktif.sinyal.removeListener(_muat);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _muat() async {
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
      final rooms = await cloud.globalRooms();
      final room = rooms.where((r) => r.isAnnouncement).firstOrNull;
      if (room == null) return;
      final pesan = await cloud.globalMessages(room.id);
      if (!mounted) return;
      if (room.unread > (_room?.unread ?? 0)) _dibuka = false;
      setState(() {
        _room = room;
        _pesan = pesan.lastOrNull;
      });
    } catch (_) {
      // Banner hanya pelengkap; dicoba lagi pada putaran berikutnya.
    } finally {
      _busy = false;
    }
  }

  Future<void> _buka(String id) async {
    setState(() => _dibuka = true);
    final cloud = context.read<AppState>().cloud;
    unawaited(cloud.markGlobalRead(id).then((_) {}, onError: (_) {}));
    await widget.onOpen(id);
    if (mounted) await _muat();
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final pesan = _pesan;
    if (room == null || pesan == null) return const SizedBox.shrink();
    final baru = !_dibuka && room.unread > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: K.space12),
      child: Material(
        color: Color.alphaBlend(K.accent.withValues(alpha: .14), K.surface),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _buka(room.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Icon(KyoraIcons.campaign, color: K.accent, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        baru ? 'Pengumuman baru' : 'Pengumuman',
                        style: TextStyle(
                          color: K.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pesan.preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.text, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  KyoraIcons.chevronRight,
                  size: 20,
                  color: K.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
