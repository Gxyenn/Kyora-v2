import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'common.dart';
import 'level.dart';
import '../kyora_icons.dart';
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

  Widget _chip(String label) => Container(
    margin: const EdgeInsets.only(right: 5),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(
      color: K.tagIsi,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: K.tagTeks,
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final chat = _latest;
    return Material(
      color: K.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onOpen,
        child: SizedBox(
          height: 84,
          child: chat == null
              ? const Center(
                  child: Text(
                    'Obrolan Global',
                    style: TextStyle(color: K.muted, fontSize: 12),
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
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        ClipOval(
                          child: Poster(
                            chat.authorAvatar,
                            width: 36,
                            height: 36,
                            label: 'Avatar',
                          ),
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
                                    child: Text(
                                      chat.authorName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: K.text,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (warnaCentang(
                                        developer: chat.authorDeveloper,
                                        admin: chat.authorAdmin,
                                        tag: chat.authorTag,
                                        devTagStyle: chat.authorDevTagStyle,
                                        adminTagStyle: chat.authorAdminTagStyle,
                                      )
                                      case final centang?) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      KyoraIcons.verified,
                                      size: 14,
                                      color: centang,
                                    ),
                                  ],
                                ],
                              ),
                              if (_xp != null || chat.authorTag.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Row(
                                    children: [
                                      if (_xp != null) ...[
                                        LencanaLevel(xp: _xp!),
                                        const SizedBox(width: 5),
                                      ],
                                      if (chat.authorTag.isNotEmpty &&
                                          !adalahTagPremium(chat.authorTag))
                                        Flexible(child: _chip(chat.authorTag)),
                                    ],
                                  ),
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
    );
  }
}
