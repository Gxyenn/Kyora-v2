import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'cahaya_soft.dart';
import 'common.dart';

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

  /// Muat pertama selesai (berhasil/gagal): sebelum itu tampil skeleton,
  /// bukan ruang kosong yang lalu terisi tiba-tiba.
  bool _pernahMuat = false;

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
      if (room == null) {
        if (mounted) setState(() => _pernahMuat = true);
        return;
      }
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
      if (mounted && !_pernahMuat) setState(() => _pernahMuat = true);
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
    if (room == null || pesan == null) {
      // Selama muat pertama: skeleton seukuran banner (isi ±74 +
      // jarak bawah 16). Sesudahnya, tanpa pengumuman = tidak tampil.
      if (!_pernahMuat) {
        return const Padding(
          padding: EdgeInsets.only(bottom: K.space16),
          child: Skeleton(height: 74, radius: 22),
        );
      }
      return const SizedBox.shrink();
    }
    final baru = !_dibuka && room.unread > 0;
    final radius = BorderRadius.circular(22);
    return Padding(
      padding: const EdgeInsets.only(bottom: K.space16),
      // Cahaya aksen di sekitar kartu, lebih terang saat ada yang baru.
      child: CahayaSoft(
        warna: K.accent,
        intensitas: baru ? 1 : .7,
        sebaran: 24,
        posisi: const Alignment(-.72, 0),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    K.accent.withValues(alpha: .28),
                    const Color(0xFF14151D),
                  ),
                  Color.alphaBlend(
                    K.accent.withValues(alpha: .08),
                    const Color(0xFF14151D),
                  ),
                ],
              ),
            ),
            child: InkWell(
              onTap: () => _buka(room.id),
              child: Stack(
                children: [
                  // Toa besar samar sebagai hiasan latar.
                  Positioned(
                    right: 34,
                    bottom: -18,
                    child: Transform.rotate(
                      angle: -.25,
                      child: Icon(
                        KyoraIcons.campaign,
                        size: 84,
                        color: K.accent.withValues(alpha: .09),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        CahayaSoft(
                          warna: K.accent,
                          intensitas: .8,
                          sebaran: 14,
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: K.accent.withValues(alpha: .24),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              KyoraIcons.campaign,
                              color: K.text,
                              size: 24,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Pengumuman',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Color.lerp(
                                          K.text,
                                          K.accent,
                                          .55,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: .3,
                                      ),
                                    ),
                                  ),
                                  if (baru) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: K.rose,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: const Text(
                                        'Baru',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                pesan.preview,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 13.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          KyoraIcons.chevronRight,
                          size: 22,
                          color: K.muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
