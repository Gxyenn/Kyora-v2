import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../screens/chat_manager_screen.dart';
import '../theme.dart';

/// Popup chat mengambang — port `FloatingChatPopupOverlay` Kotlin.
/// Hanya aktif bila pengguna mengaktifkan sakelar "Popup chat" di Pengaturan
/// Chat Manager (khusus Premium/admin/Developer). Gelembung bisa digeser,
/// tekan lama untuk menyembunyikan ke tab tepi, dan membuka jendela chat
/// tertanam (Chat Manager → Global/DM) tanpa keluar dari layar.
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
  Offset _drag = Offset.zero;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading || !mounted) return;
    final app = context.read<AppState>();
    if (app.user == null || !app.chatPopupAktif) {
      if (mounted && _unread != 0) setState(() => _unread = 0);
      return;
    }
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

  Future<void> _bukaPopup() async {
    // §9.1: lencana bersih segera saat panel dibuka, bukan setelah ditutup.
    if (_unread != 0) setState(() => _unread = 0);
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .6),
      builder: (dialogContext) => Dialog(
        backgroundColor: K.sheetSurface,
        surfaceTintColor: Colors.transparent,
        insetPadding: EdgeInsets.fromLTRB(12, 56, 12, widget.bottom + 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(K.radiusPopup),
        ),
        clipBehavior: Clip.antiAlias,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(K.radiusPopup),
          child: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => ChatManagerScreen(
                embedded: true,
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.user == null || !app.chatPopupAktif) {
      return const SizedBox.shrink();
    }
    if (app.chatIkonDisembunyikan) {
      return Positioned(
        right: 0,
        bottom: widget.bottom + 30,
        child: Semantics(
          button: true,
          label: 'Tampilkan popup chat',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => app.setChatIkonDisembunyikan(false),
            child: SizedBox(
              width: 36,
              height: 54,
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 26,
                  height: 54,
                  decoration: BoxDecoration(
                    color: K.sheetSurface,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(16),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .30),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        KyoraIcons.arrowBack,
                        color: K.accent,
                        size: K.ikonKecil,
                      ),
                      if (_unread > 0)
                        Positioned(
                          top: 6,
                          right: 4,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: K.rose,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final size = MediaQuery.sizeOf(context);
    final right = (16 - _drag.dx).clamp(4.0, size.width - 60);
    final bottom = (widget.bottom - _drag.dy).clamp(
      8.0,
      (size.height - 120).clamp(8.0, double.infinity),
    );
    return Positioned(
      right: right,
      bottom: bottom,
      child: Semantics(
        button: true,
        label: _unread > 0 ? 'Popup chat, $_unread belum dibaca' : 'Popup chat',
        child: GestureDetector(
          onTap: _bukaPopup,
          onLongPress: () => app.setChatIkonDisembunyikan(true),
          onPanUpdate: (d) => setState(() => _drag += d.delta),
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
                child: Icon(
                  KyoraIcons.chatBubble,
                  color: K.accent,
                  size: K.ikonAksi,
                ),
              ),
              if (_unread > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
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
                        fontSize: 10,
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
