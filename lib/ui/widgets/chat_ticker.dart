import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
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

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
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
      )).where((m) => !m.deleted).toList();
      if (!mounted || list.isEmpty) return;
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (list.last.id != _latest?.id || list.last.body != _latest?.body) {
        final latest = list.last;
        int? xp;
        try {
          xp = await cloud.fetchXp(latest.userId);
        } catch (_) {
          // Tanpa XP, banner tetap tampil tanpa level.
        }
        if (!mounted) return;
        setState(() {
          _latest = latest;
          _xp = latest.authorDeveloper ? xpEternal : xp;
        });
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
    return Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onOpen,
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 90,
          child: chat == null
              ? Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(KyoraIcons.forum, color: K.accent, size: 22),
                      const SizedBox(width: 10),
                      const Text(
                        'Obrolan Global',
                        style: TextStyle(
                          color: K.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                )
              : AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : K.motion,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, .5),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Padding(
                    key: ValueKey(chat.id),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        FramedAvatar(
                          url: chat.authorAvatar,
                          size: 44,
                          frameId: chat.authorAvatarFrame,
                          userId: chat.userId,
                        ),
                        const SizedBox(width: 12),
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
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              // Level + badge clan (tinggi 22, persis ticker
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
                                              tinggi: 22,
                                              sentuhMin: 22,
                                            ),
                                            const SizedBox(width: 5),
                                          ],
                                          LencanaPeranUser(
                                            developer: chat.authorDeveloper,
                                            admin: chat.authorAdmin,
                                            tag: chat.authorTag,
                                            devTagStyle: chat.authorDevTagStyle,
                                            adminTagStyle:
                                                chat.authorAdminTagStyle,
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
                                  color: K.secondaryText,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: K.action.withValues(alpha: .20),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            KyoraIcons.chevronRight,
                            size: 18,
                            color: K.accent,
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
