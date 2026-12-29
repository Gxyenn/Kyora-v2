import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'avatar_frame.dart';
import 'clan_badge.dart';
import 'level.dart';
import '../kyora_icons.dart';
import 'tag_user.dart';
import 'verified_badge.dart';

/// Pesan terbaru Obrolan Global di beranda — port `ChatTicker` Kotlin.
class ChatTicker extends StatefulWidget {
  const ChatTicker({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  State<ChatTicker> createState() => _ChatTickerState();
}

class _ChatTickerState extends State<ChatTicker> {
  GlobalMessage? _latest;
  String? _roomId;
  int? _xp;
  Timer? _timer;
  bool _busy = false;
  final _xpCache = <String, int?>{};

  @override
  void initState() {
    super.initState();
    _pulihkan();
    // Polling ringan 4 dtk (hanya 10 pesan terakhir) + muat seketika
    // begitu push chat masuk, supaya banner tidak terasa tertinggal.
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _load());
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
    _latest = cloud.cachePesanGlobal(id)?.lastOrNull;
  }

  @override
  void dispose() {
    ChatAktif.sinyal.removeListener(_load);
    _timer?.cancel();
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
      final list = (await cloud.globalMessages(
        id,
        limit: 10,
      )).where((m) => !m.deleted).toList();
      if (!mounted || list.isEmpty) return;
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (list.last.id != _latest?.id || list.last.body != _latest?.body) {
        final latest = list.last;
        // Tampilkan pesan terbaru SEGERA; level/XP menyusul di latar
        // (dulu banner menunggu fetchXp selesai, terasa lambat).
        setState(() {
          _latest = latest;
          _xp = latest.authorDeveloper
              ? xpEternal
              : _xpCache[latest.userId];
        });
        if (!latest.authorDeveloper &&
            !_xpCache.containsKey(latest.userId)) {
          try {
            final xp = await cloud.fetchXp(latest.userId);
            _xpCache[latest.userId] = xp;
            if (mounted && _latest?.id == latest.id) {
              setState(() => _xp = xp);
            }
          } catch (_) {
            // Tanpa XP, banner tetap tampil tanpa level.
          }
        }
      }
    } catch (_) {
      // Ticker hanya pelengkap; dicoba lagi pada putaran berikutnya.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = _latest;
    // Banner tetap ukuran semula (84); bingkai avatar digambar
    // meluber keluar kartu (overflow), bukan bannernya diperbesar.
    return SizedBox(
      height: 84,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Material(
              color: K.surface,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: widget.onOpen),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutQuart,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.12),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: chat == null
              ? const Center(
                  child: Text(
                    'Obrolan Global',
                    style: TextStyle(color: K.muted, fontSize: 12),
                  ),
                )
              : Padding(
                    key: ValueKey(chat.id),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        // Slot tata letak tetap ringkas; avatar +
                        // bingkainya meluber keluar banner ke segala
                        // arah, jadi sayap/halo tidak terpotong.
                        SizedBox(
                          width: 52,
                          child: OverflowBox(
                            maxWidth: 104,
                            maxHeight: 112,
                            child: FramedAvatar(
                              url: chat.authorAvatar,
                              size: 64,
                              frameId: chat.authorAvatarFrame,
                              userId: chat.userId,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: NamaBercentangUser(
                                      nama: chat.authorName,
                                      centang: warnaCentang(
                                        developer: chat.authorDeveloper,
                                        admin: chat.authorAdmin,
                                        tag: chat.authorTag,
                                        devTagStyle: chat.authorDevTagStyle,
                                        adminTagStyle: chat.authorAdminTagStyle,
                                      ),
                                      bingkai: bingkaiCentangUntuk(
                                        developer: chat.authorDeveloper,
                                        admin: chat.authorAdmin,
                                        tag: chat.authorTag,
                                        devTagStyle: chat.authorDevTagStyle,
                                        adminTagStyle: chat.authorAdminTagStyle,
                                      ),
                                      avatarFrame: chat.authorAvatarFrame,
                                      warna: K.text,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              // Level + badge clan (tinggi 24 sejajar pil level,
                              // Kotlin) + peran; badge dari store karena
                              // payload ticker tidak membawa field clan.
                              ValueListenableBuilder(
                                valueListenable: lencanaClan,
                                builder: (_, peta, _) {
                                  final adaClan = peta.containsKey(chat.userId);
                                  if (_xp == null &&
                                      chat.authorTag.isEmpty &&
                                      !adaClan) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    // Semua lencana utuh: diperkecil bila
                                    // tidak muat, bukan dipotong.
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_xp != null) ...[
                                          LencanaLevel(xp: _xp!),
                                          const SizedBox(width: 5),
                                        ],
                                        if (adaClan) ...[
                                          LencanaClanUser(
                                            chat.userId,
                                            tinggi: 32,
                                            sentuhMin: 32,
                                          ),
                                          const SizedBox(width: 5),
                                        ],
                                        LencanaPeranUser(
                                          developer: chat.authorDeveloper,
                                          admin: chat.authorAdmin,
                                          tag: chat.authorTag,
                                          devTagStyle: chat.authorDevTagStyle,
                                          adminTagStyle: chat.authorAdminTagStyle,
                                          fontSize: 8.5,
                                          tampilkanSemua: true,
                                        ),
                                      ],
                                    ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 3),
                              Text(
                                chat.preview,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          KyoraIcons.chevronRight,
                          size: 16,
                          color: K.muted,
                        ),
                      ],
                    ),
                  ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
