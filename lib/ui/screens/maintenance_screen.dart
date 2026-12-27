import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/kyora_komponen.dart';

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
    return _LayarStatus(
      ikon: KyoraIcons.settings,
      makna: K.warning,
      judul: m?.title.isNotEmpty == true ? m!.title : 'Kyora sedang dirawat',
      isi: m?.message.isNotEmpty == true
          ? m!.message
          : 'Kami sedang meningkatkan layanan. Coba lagi sebentar lagi.',
      detail: [
        if (m != null && m.untilMs > 0) ...[
          KyoraListRow(
            judul: 'Sisa waktu',
            subjudul: _sisa(m.untilMs).replaceFirst('Sisa ', ''),
            ikon: KyoraIcons.history,
            warnaIkon: K.warningText,
            jenis: KyoraJenisBaris.info,
          ),
          KyoraListRow(
            judul: 'Perkiraan selesai',
            ikon: KyoraIcons.calendarMonth,
            jenis: KyoraJenisBaris.info,
            nilai: _waktu(m.untilMs),
          ),
        ],
      ],
      aksi: [
        KyoraTombol(
          label: _checking ? 'Memeriksa…' : 'Coba lagi',
          ikon: KyoraIcons.refresh,
          memuat: _checking,
          lebarPenuh: true,
          onTap: _checking ? null : _cek,
        ),
      ],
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
    return _LayarStatus(
      ikon: KyoraIcons.lock,
      makna: K.danger,
      judul: 'Akun diblokir',
      isi: info?.reason.isNotEmpty == true
          ? info!.reason
          : 'Akunmu diblokir sementara karena pelanggaran aturan.',
      detail: [
        KyoraListRow(
          judul: 'Durasi',
          subjudul: until == 0
              ? 'Permanen'
              : sisa != null && !sisa.isNegative
              ? '${sisa.inDays} hari ${sisa.inHours % 24} jam ${sisa.inMinutes % 60} menit'
              : 'Sudah berakhir',
          ikon: KyoraIcons.history,
          warnaIkon: K.dangerText,
          jenis: KyoraJenisBaris.info,
        ),
        if (info != null && info.bannedBy.isNotEmpty)
          KyoraListRow(
            judul: 'Diblokir oleh',
            ikon: KyoraIcons.adminPanelSettings,
            jenis: KyoraJenisBaris.info,
            nilai: info.bannedBy,
          ),
      ],
      aksi: [
        KyoraTombol(
          label: _checking ? 'Memeriksa…' : 'Periksa status',
          ikon: KyoraIcons.refresh,
          memuat: _checking,
          lebarPenuh: true,
          onTap: _checking ? null : _cek,
        ),
        Center(
          child: KyoraTombol(
            label: 'Keluar akun',
            jenis: KyoraJenisTombol.teks,
            onTap: () async {
              await context.read<AppState>().signOut();
            },
          ),
        ),
      ],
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
    return _LayarStatus(
      ikon: KyoraIcons.lock,
      makna: K.info,
      judul: 'Perlu masuk ulang',
      isi:
          'Sesi kamu belum bisa dipulihkan. Kami terus mencoba di latar; bila tetap gagal, keluar lalu masuk lagi dengan Google.',
      banner: app.authError == null
          ? null
          : KyoraBannerRingkas(
              ikon: KyoraIcons.info,
              judul: app.authError!,
              warna: K.danger,
            ),
      aksi: [
        KyoraTombol(
          label: 'Keluar dan masuk lagi',
          ikon: KyoraIcons.logout,
          lebarPenuh: true,
          onTap: app.busy ? null : () => app.signOut(),
        ),
      ],
    );
  }
}

/// Layout layar status (perawatan/blokir/masuk ulang): lencana ikon
/// makna, judul headline, isi, detail daftar §8 opsional, tombol
/// utama fondasi. Gulir supaya aman di 320dp + font 200%.
class _LayarStatus extends StatelessWidget {
  const _LayarStatus({
    required this.ikon,
    required this.makna,
    required this.judul,
    required this.isi,
    this.detail = const [],
    this.banner,
    required this.aksi,
  });

  final IconData ikon;
  final Color makna;
  final String judul;
  final String isi;
  final List<KyoraListRow> detail;
  final Widget? banner;
  final List<Widget> aksi;

  @override
  Widget build(BuildContext context) {
    final pad = K.paddingLayar(MediaQuery.sizeOf(context).width);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: pad + 8, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: makna.withValues(alpha: .16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(ikon, color: K.teksMakna(makna), size: 34),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    judul,
                    textAlign: TextAlign.center,
                    style: KyoraTeks.headline.copyWith(fontSize: 21),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isi,
                    textAlign: TextAlign.center,
                    style: KyoraTeks.bodyKecil.copyWith(
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    KyoraListGroup(jarakBawah: 0, baris: detail),
                  ],
                  if (banner != null) ...[const SizedBox(height: 16), banner!],
                  const SizedBox(height: 22),
                  for (var i = 0; i < aksi.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    aksi[i],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
