import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  void _privacy(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Ketentuan & privasi',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 16),
              Text(
                'Login menggunakan Google untuk menghubungkan akun Kyora. '
                'Identitas profil, bookmark, dan riwayat tontonan disimpan di backend Kyora yang sudah ada. '
                'Token sesi disimpan pada penyimpanan aman perangkat.\n\n'
                'Katalog dan video disediakan pihak ketiga; ketersediaan dapat berubah. '
                'Gunakan aplikasi sesuai hukum dan hak distribusi yang berlaku di wilayahmu. '
                'Jangan menyalahgunakan layanan atau identitas pengguna lain.\n\n'
                'Keluar dari akun menghapus sesi lokal. Untuk permintaan terkait data akun, '
                'hubungi pengelola Kyora melalui gxyenndev@gmail.com.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 18),
                          const Brand(),
                          const SizedBox(height: 28),
                          Center(
                            child: Semantics(
                              image: true,
                              label: 'Maskot Kyora',
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: Image.asset(
                                  'assets/images/kyora_mascot.webp',
                                  height: (constraints.maxHeight * .22).clamp(
                                    120.0,
                                    200.0,
                                  ),
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'CERITA BARU, SETIAP HARI',
                            style: TextStyle(
                              color: K.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Satu tempat.\nSeribu dunia.',
                            style: Theme.of(context).textTheme.headlineLarge,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Temukan anime favoritmu. Lanjutkan ceritanya, tepat dari tempat kamu berhenti.',
                            style: TextStyle(
                              color: K.muted,
                              fontSize: 16,
                              height: 1.65,
                            ),
                          ),
                          const SizedBox(height: 24),
                          CheckboxListTile(
                            value: app.termsAccepted,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text(
                              'Saya menyetujui ketentuan & privasi Kyora',
                              style: TextStyle(fontSize: 13),
                            ),
                            onChanged: app.busy
                                ? null
                                : (v) => app.acceptTerms(v ?? false),
                          ),
                          TextButton(
                            onPressed: () => _privacy(context),
                            child: const Text('Baca ketentuan & privasi'),
                          ),
                          if (app.authError != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  app.authError!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                            ),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: app.busy || !app.termsAccepted
                                  ? null
                                  : app.signIn,
                              icon: app.busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.account_circle_outlined),
                              label: Text(
                                app.busy
                                    ? 'Menghubungkan akun…'
                                    : 'Lanjutkan dengan Google',
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Center(
                            child: Text(
                              'Akun yang sama. Koleksi yang sama. Kyora yang baru.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: K.muted, fontSize: 11),
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
