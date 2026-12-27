import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'onboarding_screen.dart';
import 'splash_screen.dart';

/// Gerbang login Google — port `LoginScreen` di `AuthScreens.kt`.
///
/// Sengaja ringkas: logo mengambang, satu judul, satu kalimat, tombol Google
/// putih bulat, dan satu baris kebijakan privasi. Membuka Google Account Picker
/// asli milik sistem (bukan WebView).
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, this.onSignedIn});
  final VoidCallback? onSignedIn;

  Future<void> _masuk(BuildContext context, {bool forcePicker = false}) async {
    final app = context.read<AppState>();
    // Gerbang syarat tidak boleh dilewati diam-diam: tanpa persetujuan
    // eksplisit di onboarding, login tidak dijalankan.
    if (!app.termsAccepted) return;
    await app.signIn(forcePicker: forcePicker);
    if (app.user != null) onSignedIn?.call();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal:
                          KyoraDimensScope.of(context).paddingLayar + 12,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SizedBox(height: 24),
                        MasukHalus(
                          naik: 20,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Mengambang(
                                jarak: 8,
                                child: KyoraMascotCard(size: 104),
                              ),
                              const SizedBox(height: 26),
                              Text(
                                'Masuk ke Kyora',
                                textAlign: TextAlign.center,
                                style: KyoraTeks.headline,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Simpan bookmark dan riwayat tontonmu.',
                                textAlign: TextAlign.center,
                                style: KyoraTeks.body.copyWith(
                                  color: K.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 36),
                        MasukHalus(
                          delay: const Duration(milliseconds: 200),
                          naik: 24,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GoogleSignInButton(
                                busy: app.busy,
                                onTap: () => _masuk(context),
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: app.busy && app.statusMuat.isNotEmpty
                                    ? Padding(
                                        key: ValueKey(app.statusMuat),
                                        padding: const EdgeInsets.only(top: 12),
                                        child: AnimasiMemuatServer(
                                          teks: app.statusMuat,
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              if (app.authError != null && !app.busy) ...[
                                const SizedBox(height: 6),
                                KyoraTombol(
                                  label: 'Pilih akun Google',
                                  jenis: KyoraJenisTombol.teks,
                                  onTap: () =>
                                      _masuk(context, forcePicker: true),
                                ),
                                Semantics(
                                  liveRegion: true,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        KyoraIcons.info,
                                        size: 16,
                                        color: K.dangerText,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          app.authError!,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: K.dangerText,
                                            fontSize: 12,
                                            height: 17 / 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'Dengan masuk, kamu menyetujui ',
                                    style: KyoraTeks.caption,
                                  ),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => showPrivacySheet(context),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      child: Text(
                                        'Kebijakan privasi',
                                        style: TextStyle(
                                          color: K.accentText,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 26),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol Google putih bulat — port `GoogleButton` di `AuthScreens.kt`.
class GoogleSignInButton extends StatefulWidget {
  const GoogleSignInButton({
    super.key,
    required this.busy,
    required this.onTap,
  });
  final bool busy;
  final VoidCallback onTap;

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  int _titik = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _aturTimer();
  }

  @override
  void didUpdateWidget(GoogleSignInButton old) {
    super.didUpdateWidget(old);
    if (old.busy != widget.busy) _aturTimer();
  }

  void _aturTimer() {
    _timer?.cancel();
    if (widget.busy) {
      _timer = Timer.periodic(const Duration(milliseconds: 360), (_) {
        if (mounted) setState(() => _titik = (_titik % 3) + 1);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !widget.busy,
      label: widget.busy ? 'Memuat' : 'Lanjutkan dengan Google',
      child: KyoraClickable(
        onTap: widget.busy ? null : widget.onTap,
        borderRadius: BorderRadius.circular(K.radiusPil),
        child: Container(
          width: double.infinity,
          height: 56,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.all(Radius.circular(K.radiusPil)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: widget.busy
                  ? [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: K.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Memuat${'.' * _titik}',
                        style: const TextStyle(
                          color: Color(0xFF1F1F1F),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ]
                  : [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF1F5FF),
                          shape: BoxShape.circle,
                        ),
                        child: const Text(
                          'G',
                          style: TextStyle(
                            color: Color(0xFF4285F4),
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Flexible(
                        child: Text(
                          'Lanjutkan dengan Google',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFF1F1F1F),
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
            ),
          ),
        ),
      ),
    );
  }
}
