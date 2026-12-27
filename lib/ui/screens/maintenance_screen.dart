import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/profile_backdrop.dart';

/// Layar mode perawatan dari remote config (`maintenance`).
class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});
  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  bool _checking = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Hitung mundur diperbarui tiap detik selama layar tampil.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _sisa(int untilMs) {
    final ms = untilMs - DateTime.now().millisecondsSinceEpoch;
    if (ms <= 0) return 'Sebentar lagi selesai';
    final d = Duration(milliseconds: ms);
    final bagian = <String>[
      if (d.inDays > 0) '${d.inDays} hari',
      if (d.inHours % 24 > 0) '${d.inHours % 24} jam',
      if (d.inMinutes % 60 > 0) '${d.inMinutes % 60} menit',
      '${d.inSeconds % 60} detik',
    ];
    return 'Sisa ${bagian.join(' ')}';
  }

  String _waktu(int untilMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(untilMs);
    String dua(int v) => v.toString().padLeft(2, '0');
    return '${dua(t.day)}/${dua(t.month)}/${t.year} ${dua(t.hour)}:${dua(t.minute)}';
  }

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
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: KartuFoto(
              bintang: true,
              padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: K.accent.withValues(alpha: .18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(KyoraIcons.settings, color: K.accent, size: 42),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    m?.title.isNotEmpty == true
                        ? m!.title
                        : 'Kyora sedang dirawat',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 29,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    m?.message.isNotEmpty == true
                        ? m!.message
                        : 'Kami sedang meningkatkan layanan. Coba lagi sebentar lagi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: mutedFoto,
                      fontSize: 14.5,
                      height: 1.5,
                    ),
                  ),
                  if (m != null && m.untilMs > 0) ...[
                    const SizedBox(height: 10),
                    Text(
                      '${_sisa(m.untilMs)} · perkiraan selesai ${_waktu(m.untilMs)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(220, 56),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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
    final app = context.read<AppState>();
    await Future.wait([app.refreshBanStatus(), app.loadRemoteConfig()]);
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
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: KartuFoto(
              bintang: true,
              padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: K.rose.withValues(alpha: .18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(KyoraIcons.lock, color: K.rose, size: 42),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Akun diblokir',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 29,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    info?.reason.isNotEmpty == true
                        ? info!.reason
                        : 'Akunmu diblokir sementara karena pelanggaran aturan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: mutedFoto,
                      fontSize: 14.5,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    until == 0
                        ? 'Durasi: permanen'
                        : sisa != null && !sisa.isNegative
                        ? 'Berakhir dalam ${sisa.inDays} hari ${sisa.inHours % 24} jam ${sisa.inMinutes % 60} menit'
                        : 'Masa blokir sudah berakhir',
                    style: const TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                  if (info != null && info.bannedBy.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Diblokir oleh ${info.bannedBy}',
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(220, 56),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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
      ),
    );
  }
}

/// Layar sesi tidak bisa dipulihkan: coba pulih senyap tiap 3 detik,
/// atau keluar untuk masuk lagi dari awal (cermin Kotlin).
class PerluMasukUlangScreen extends StatefulWidget {
  const PerluMasukUlangScreen({super.key});
  @override
  State<PerluMasukUlangScreen> createState() => _PerluMasukUlangScreenState();
}

class _PerluMasukUlangScreenState extends State<PerluMasukUlangScreen> {
  Timer? _timer;
  bool _mencoba = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _coba());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _coba() async {
    if (_mencoba || !mounted) return;
    _mencoba = true;
    try {
      await context.read<AppState>().cobaPulihkanSesi();
    } finally {
      _mencoba = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: KartuFoto(
              bintang: true,
              padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: K.accent.withValues(alpha: .18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(KyoraIcons.lock, color: K.accent, size: 42),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Perlu masuk ulang',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 29,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Sesi kamu belum bisa dipulihkan. Kami terus mencoba di latar; bila tetap gagal, keluar lalu masuk lagi dengan Google.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: K.muted, fontSize: 13, height: 1.5),
                  ),
                  if (app.authError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      app.authError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.rose, fontSize: 11.5),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(220, 56),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: app.busy ? null : () => app.signOut(),
                    icon: const Icon(KyoraIcons.logout, size: 18),
                    label: const Text('Keluar dan masuk lagi'),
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
