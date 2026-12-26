import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../screens/chat_manager_screen.dart';
import '../theme.dart';
import 'common.dart';

/// Tombol chat mengambang — pengganti floating chat bubble Kotlin.
/// Menampilkan jumlah pesan belum dibaca dan membuka Chat Manager.
class FloatingChatButton extends StatefulWidget {
  const FloatingChatButton({super.key, required this.bottom});
  final double bottom;

  @override
  State<FloatingChatButton> createState() => _FloatingChatButtonState();
}

class _FloatingChatButtonState extends State<FloatingChatButton> {
  Timer? _timer;
  int _unread = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 25), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading || !mounted) return;
    final app = context.read<AppState>();
    if (app.user == null) return;
    _loading = true;
    try {
      final n = await app.cloud.chatUnread();
      if (mounted) setState(() => _unread = n);
    } catch (_) {
      // Lencana hanya pelengkap; jangan ganggu layar.
    } finally {
      _loading = false;
    }
  }

  Future<void> _open() async {
    await openPage(context, const ChatManagerScreen());
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 16,
      bottom: widget.bottom,
      child: Semantics(
        button: true,
        label: _unread > 0 ? 'Chat, $_unread belum dibaca' : 'Chat',
        child: GestureDetector(
          onTap: _open,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.sheetSurface,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Icon(KyoraIcons.chatBubble, color: K.text, size: 23),
              ),
              if (_unread > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 19),
                    height: 19,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: K.rose,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      _unread > 99 ? '99+' : '$_unread',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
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
}
