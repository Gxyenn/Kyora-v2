import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/kyora_logo.dart';
import '../widgets/profile_backdrop.dart';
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
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SizedBox(height: 24),
                        MasukHalus(
                          naik: 20,
                          child: KartuFoto(
                            bintang: true,
                            padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Mengambang(
                                  jarak: 8,
                                  child: KyoraMascotCard(size: 112),
                                ),
                                const SizedBox(height: 24),
                                const LabelKapitalFoto('Selamat datang'),
                                const SizedBox(height: 10),
                                const Text(
                                  'Masuk ke Kyora',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: K.text,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.8,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Simpan bookmark, riwayat tontonan, dan '
                                  'profilmu di semua perangkat.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: mutedFoto,
                                    fontSize: 14.5,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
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
                                TextButton(
                                  onPressed: () =>
                                      _masuk(context, forcePicker: true),
                                  child: Text(
                                    'Pilih akun Google',
                                    style: TextStyle(
                                      color: K.accent,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    app.authError!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: K.rose,
                                      fontSize: 12,
                                      height: 17 / 12,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    'Dengan masuk, kamu menyetujui ',
                                    style: TextStyle(
                                      color: K.muted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => showPrivacySheet(context),
                                    child: Text(
                                      'Kebijakan Privasi',
                                      style: TextStyle(
                                        color: K.accent,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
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
  bool _tekan = false;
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
      child: GestureDetector(
        onTapDown: widget.busy ? null : (_) => setState(() => _tekan = true),
        onTapCancel: () => setState(() => _tekan = false),
        onTapUp: (_) => setState(() => _tekan = false),
        onTap: widget.busy ? null : widget.onTap,
        child: AnimatedScale(
          scale: _tekan && !MediaQuery.disableAnimationsOf(context) ? 0.97 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: Container(
            width: double.infinity,
            height: 62,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.all(Radius.circular(60)),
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
                            fontSize: 16,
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
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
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
