import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'common.dart';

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
      final list = (await cloud.globalMessages(id))
          .where((m) => !m.deleted)
          .toList();
      if (!mounted || list.isEmpty) return;
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (list.last.id != _latest?.id || list.last.body != _latest?.body) {
        setState(() => _latest = list.last);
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
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onOpen,
        child: SizedBox(
          height: 72,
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
                              Text(
                                chat.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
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
                          Icons.chevron_right_rounded,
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
