import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';

/// Layar mode perawatan dari remote config (`maintenance`).
class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});
  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  bool _checking = false;

  Future<void> _cek() async {
    if (_checking) return;
    setState(() => _checking = true);
    await context.read<AppState>().loadRemoteConfig();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.watch<AppState>().remoteConfig?.maintenance;
    return Scaffold(
      backgroundColor: K.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: K.accent.withValues(alpha: .18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(KyoraIcons.settings, color: K.accent, size: 34),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Kyora sedang dalam perawatan',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: K.text,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  m?.message.isNotEmpty == true
                      ? m!.message
                      : 'Kami sedang meningkatkan layanan. Coba lagi sebentar lagi.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: K.muted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                if (m != null && m.untilMs > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Perkiraan selesai: ${DateTime.fromMillisecondsSinceEpoch(m.untilMs)}',
                    style: const TextStyle(color: K.muted, fontSize: 11),
                  ),
                ],
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: _checking ? null : _cek,
                  icon: _checking
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(KyoraIcons.refresh, size: 18),
                  label: Text(_checking ? 'Memeriksa…' : 'Coba lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Layar akun diblokir (ban) dengan alasan dan sisa waktu.
class BanScreen extends StatefulWidget {
  const BanScreen({super.key, this.info});
  final BanInfo? info;
  @override
  State<BanScreen> createState() => _BanScreenState();
}

class _BanScreenState extends State<BanScreen> {
  bool _checking = false;

  Future<void> _cek() async {
    setState(() => _checking = true);
    await context.read<AppState>().refreshBanStatus();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final info = context.watch<AppState>().banInfo ?? widget.info;
    final until = info?.untilMs ?? 0;
    final sisa = until > 0
        ? DateTime.fromMillisecondsSinceEpoch(until).difference(DateTime.now())
        : null;
    return Scaffold(
      backgroundColor: K.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: K.rose.withValues(alpha: .18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(KyoraIcons.lock, color: K.rose, size: 34),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Akun diblokir',
                  style: TextStyle(
                    color: K.text,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  info?.reason.isNotEmpty == true
                      ? info!.reason
                      : 'Akunmu diblokir sementara karena pelanggaran aturan.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: K.muted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  until == 0
                      ? 'Durasi: permanen'
                      : sisa != null && !sisa.isNegative
                      ? 'Berakhir dalam ${sisa.inDays} hari ${sisa.inHours % 24} jam'
                      : 'Masa blokir sudah berakhir',
                  style: const TextStyle(color: K.muted, fontSize: 11.5),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: _checking ? null : _cek,
                  icon: const Icon(KyoraIcons.refresh, size: 18),
                  label: Text(_checking ? 'Memeriksa…' : 'Periksa status'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () async {
                    await context.read<AppState>().signOut();
                  },
                  child: const Text('Keluar akun'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
