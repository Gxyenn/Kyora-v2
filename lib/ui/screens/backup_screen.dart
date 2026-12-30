import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../data/cloud_api.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Panel Backup — khusus Developer/Admin (pola staf yang sama dengan
/// Masukan pengguna di Pengaturan). Backup dibuat & direstore di server;
/// salinannya disimpan di Google Drive yang dihubungkan lewat consent
/// browser, jadi token Drive tidak pernah singgah di aplikasi.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen>
    with WidgetsBindingObserver {
  StatusBackup? _status;
  List<ItemBackup> _daftar = const [];
  bool _memuat = true;
  String? _galat;
  String? _galatDaftar;

  /// Aksi yang sedang berjalan: `login`/`buat`/`putus`/`restore:<id>`.
  /// Selama terisi semua tombol mati supaya aksi tidak dobel.
  String? _sibuk;

  bool get _staf {
    final user = context.read<AppState>().user;
    return user != null &&
        (user.isAdmin ||
            user.isDeveloper ||
            user.isOwner ||
            AppConfig.isOwner(user.email));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kembali dari browser consent Google: status Drive mungkin berubah.
    if (state == AppLifecycleState.resumed && !_memuat && _sibuk == null) {
      _muat(senyap: true);
    }
  }

  Future<void> _muat({bool senyap = false}) async {
    if (!_staf) {
      if (mounted) setState(() => _memuat = false);
      return;
    }
    if (!senyap && mounted) {
      setState(() {
        _memuat = true;
        _galat = null;
      });
    }
    final cloud = context.read<AppState>().cloud;
    try {
      final status = await cloud.backupStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _galat = null;
      });
      if (status.terhubung) {
        try {
          final daftar = await cloud.backupDriveDaftar();
          if (!mounted) return;
          setState(() {
            _daftar = daftar;
            _galatDaftar = null;
          });
        } catch (e) {
          if (mounted) setState(() => _galatDaftar = friendlyError(e));
        }
      } else if (mounted) {
        setState(() {
          _daftar = const [];
          _galatDaftar = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      // Muat ulang yang gagal tidak membuang tampilan yang sudah ada.
      if (_status == null) {
        setState(() => _galat = friendlyError(e));
      } else if (!senyap) {
        message(context, e);
      }
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  Future<void> _jalankan(String kunci, Future<void> Function() aksi) async {
    if (_sibuk != null) return;
    setState(() => _sibuk = kunci);
    try {
      await aksi();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sibuk = null);
    }
  }

  Future<void> _loginDrive() => _jalankan('login', () async {
    final url = await context.read<AppState>().cloud.backupDriveLoginUrl();
    final terbuka = await SystemControls.openUrl(url);
    if (!mounted) return;
    message(
      context,
      terbuka
          ? 'Selesaikan login Google Drive di browser, lalu kembali ke Kyora.'
          : 'Browser tidak bisa dibuka. Coba lagi dari HP ini.',
    );
  });

  Future<void> _buatBackup() => _jalankan('buat', () async {
    final hasil = await context.read<AppState>().cloud.backupBuat();
    if (!mounted) return;
    message(
      context,
      hasil.teruploadDrive
          ? 'Backup ${hasil.nama} dibuat dan terupload ke Google Drive '
                '(${_ukuranTeks(hasil.ukuran)}).'
          : 'Backup ${hasil.nama} dibuat di server, tapi belum terupload '
                'ke Google Drive. Hubungkan Drive lalu buat backup lagi.',
    );
    await _muat(senyap: true);
  });

  Future<void> _putusDrive() async {
    final ok = await showDialogHalus<bool>(
      context: context,
      builder: (_) => const KyoraAlertDialog(
        judul: 'Putuskan Google Drive?',
        isi:
            'Backup yang sudah ada di Drive tetap tersimpan di sana. '
            'Backup berikutnya tidak akan terupload sampai Drive '
            'dihubungkan lagi.',
        labelKonfirmasi: 'Putuskan',
        bahaya: true,
      ),
    );
    if (ok != true || !mounted) return;
    await _jalankan('putus', () async {
      await context.read<AppState>().cloud.backupDrivePutus();
      if (!mounted) return;
      message(context, 'Google Drive sudah diputuskan.');
      await _muat(senyap: true);
    });
  }

  Future<void> _restore(ItemBackup item) async {
    final ok = await showDialogHalus<bool>(
      context: context,
      builder: (_) => KyoraAlertDialog(
        judul: 'Restore backup ini?',
        isi:
            '"${item.nama}" (${_waktuTeks(item.waktu)} · '
            '${_ukuranTeks(item.ukuran)}) akan menimpa seluruh data '
            'server saat ini — akun, VIP, koleksi, clan, dan chat '
            'kembali seperti saat backup dibuat. Data yang berubah '
            'setelah backup itu akan hilang dan restore tidak bisa '
            'dibatalkan.',
        labelKonfirmasi: 'Ya, restore',
        bahaya: true,
      ),
    );
    if (ok != true || !mounted) return;
    await _jalankan('restore:${item.id}', () async {
      await context.read<AppState>().cloud.backupDriveRestore(item.id);
      if (!mounted) return;
      message(
        context,
        'Restore selesai. Data server sudah kembali seperti backup '
        '${item.nama}.',
      );
      await _muat(senyap: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user;
    final staf =
        user != null &&
        (user.isAdmin ||
            user.isDeveloper ||
            user.isOwner ||
            AppConfig.isOwner(user.email));
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final status = _status;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup'),
        actions: [
          IconButton(
            icon: const Icon(KyoraIcons.refresh),
            tooltip: 'Muat ulang',
            onPressed: _memuat || _sibuk != null ? null : () => _muat(),
          ),
        ],
      ),
      body: SafeArea(
        child: !staf
            ? const StatusPanel(
                title: 'Khusus Developer & Admin',
                subtitle:
                    'Panel Backup hanya dapat diakses oleh pengelola Kyora.',
                icon: KyoraIcons.lock,
              )
            : _memuat && status == null
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Memuat status backup…',
                      style: TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                ),
              )
            : status == null
            ? StatusPanel(
                title: _galat ?? 'Status backup belum bisa dimuat.',
                subtitle: 'Periksa koneksi lalu coba lagi.',
                onRetry: () => _muat(),
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(pad, 12, pad, 40),
                children: [
                  MasukHalus(child: _kartuStatus(status)),
                  const SizedBox(height: 14),
                  MasukHalus(urutan: 1, child: _aksiBuat(status)),
                  const SizedBox(height: 22),
                  MasukHalus(urutan: 2, child: _daftarBackup(status)),
                ],
              ),
      ),
    );
  }

  Widget _kartuStatus(StatusBackup status) {
    final (labelPil, warnaPil) = status.terhubung
        ? ('Terhubung', K.success)
        : !status.konfigurasiSiap
        ? ('Konfigurasi belum lengkap', K.rose)
        : ('Belum terhubung', K.gold);
    final keterangan = status.terhubung
        ? (status.email.isEmpty ? 'Terhubung' : status.email)
        : !status.konfigurasiSiap
        ? 'Konfigurasi belum lengkap di server'
        : 'Belum terhubung';
    final penjelasan = status.terhubung
        ? 'Backup baru akan diupload ke akun Drive ini.'
        : !status.konfigurasiSiap
        ? 'Login Drive belum bisa dimulai. Lengkapi konfigurasi Google '
              'Drive di server dulu, lalu muat ulang panel ini.'
        : 'Hubungkan akun Google Drive untuk menyimpan salinan backup '
              'di luar server.';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.accent.withValues(alpha: .16),
                ),
                child: Icon(
                  status.terhubung
                      ? KyoraIcons.checkCircle
                      : KyoraIcons.cloudOff,
                  color: status.terhubung ? K.success : K.accent,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Google Drive',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      keterangan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: warnaPil.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  labelPil,
                  style: TextStyle(
                    color: warnaPil,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            penjelasan,
            style: const TextStyle(
              color: K.muted,
              fontSize: 12,
              height: 17 / 12,
            ),
          ),
          const SizedBox(height: 14),
          if (status.terhubung)
            _Tombol(
              label: 'Putuskan Drive',
              warnaTeks: K.rose,
              sibuk: _sibuk == 'putus',
              onTap: _sibuk == null ? _putusDrive : null,
            )
          else
            _Tombol(
              label: 'Login Google Drive',
              ikon: KyoraIcons.openInNew,
              utama: true,
              sibuk: _sibuk == 'login',
              onTap: _sibuk == null && status.konfigurasiSiap
                  ? _loginDrive
                  : null,
            ),
        ],
      ),
    );
  }

  Widget _aksiBuat(StatusBackup status) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Tombol(
        label: _sibuk == 'buat'
            ? 'Membuat backup…'
            : 'Buat & Upload Backup ke Drive',
        ikon: KyoraIcons.download,
        utama: true,
        lebarPenuh: true,
        sibuk: _sibuk == 'buat',
        onTap: _sibuk == null ? _buatBackup : null,
      ),
      const SizedBox(height: 8),
      Text(
        status.terhubung
            ? 'Backup dibuat di server, lalu diupload ke Google Drive.'
            : 'Drive belum terhubung — backup hanya tersimpan di server '
                  'sampai Drive dihubungkan.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: K.muted, fontSize: 11.5),
      ),
    ],
  );

  Widget _daftarBackup(StatusBackup status) {
    final Widget isi;
    if (!status.terhubung) {
      isi = const _KotakKosong(
        'Belum ada daftar backup. Hubungkan Google Drive dulu untuk '
        'melihat backup yang tersimpan di sana.',
      );
    } else if (_galatDaftar != null) {
      isi = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _galatDaftar!,
              style: const TextStyle(color: K.rose, fontSize: 12),
            ),
            const SizedBox(height: 12),
            _Tombol(
              label: 'Coba lagi',
              onTap: _sibuk == null && !_memuat ? () => _muat() : null,
            ),
          ],
        ),
      );
    } else if (_daftar.isEmpty) {
      isi = const _KotakKosong(
        'Belum ada backup di Google Drive. Buat backup pertama lewat '
        'tombol di atas.',
      );
    } else {
      isi = Column(
        children: [
          for (final item in _daftar)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.nama,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_waktuTeks(item.waktu)} · '
                          '${_ukuranTeks(item.ukuran)}',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _Tombol(
                    label: 'Restore',
                    warnaTeks: K.rose,
                    tinggi: 38,
                    sibuk: _sibuk == 'restore:${item.id}',
                    onTap: _sibuk == null && item.id.isNotEmpty
                        ? () => _restore(item)
                        : null,
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Backup di Drive',
                style: TextStyle(
                  color: K.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (status.terhubung && _galatDaftar == null)
              Text(
                '${_daftar.length} backup',
                style: const TextStyle(color: K.muted, fontSize: 11.5),
              ),
          ],
        ),
        const SizedBox(height: 10),
        isi,
      ],
    );
  }
}

class _KotakKosong extends StatelessWidget {
  const _KotakKosong(this.teks);
  final String teks;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Text(
      teks,
      style: const TextStyle(color: K.muted, fontSize: 12, height: 17 / 12),
    ),
  );
}

/// Tombol pil Kyora tanpa border: gradasi aksen untuk aksi utama,
/// permukaan sekunder untuk aksi lain.
class _Tombol extends StatelessWidget {
  const _Tombol({
    required this.label,
    required this.onTap,
    this.ikon,
    this.utama = false,
    this.lebarPenuh = false,
    this.sibuk = false,
    this.warnaTeks = Colors.white,
    this.tinggi = 50,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? ikon;
  final bool utama, lebarPenuh, sibuk;
  final Color warnaTeks;
  final double tinggi;

  @override
  Widget build(BuildContext context) {
    final isi = Container(
      constraints: BoxConstraints(minHeight: tinggi),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: utama ? null : K.secondary,
        gradient: utama ? K.primaryBrush : null,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: lebarPenuh ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (sibuk)
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: warnaTeks,
              ),
            )
          else if (ikon != null)
            Icon(ikon, size: 17, color: warnaTeks),
          if (sibuk || ikon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: warnaTeks,
                fontSize: tinggi < 44 ? 12.5 : 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    return Opacity(
      opacity: onTap == null && !sibuk ? .45 : 1,
      child: KyoraClickable(
        tight: true,
        borderRadius: BorderRadius.circular(50),
        onTap: onTap,
        child: lebarPenuh ? SizedBox(width: double.infinity, child: isi) : isi,
      ),
    );
  }
}

/// Ukuran berkas ringkas: `512 B`, `1,4 MB`, `320 MB`.
String _ukuranTeks(int byte) {
  if (byte <= 0) return '—';
  const satuan = ['B', 'KB', 'MB', 'GB', 'TB'];
  var nilai = byte.toDouble();
  var i = 0;
  while (nilai >= 1024 && i < satuan.length - 1) {
    nilai /= 1024;
    i++;
  }
  if (i == 0) return '$byte B';
  final teks = nilai >= 100
      ? nilai.toStringAsFixed(0)
      : nilai.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');
  return '$teks ${satuan[i]}';
}

/// Waktu backup dari server (ISO atau epoch detik/milidetik) jadi
/// `31 Des 2026 · 00.40` waktu setempat. Bentuk tak dikenal ditampilkan
/// apa adanya, bukan ditebak.
String _waktuTeks(String mentah) {
  if (mentah.isEmpty) return 'Waktu tidak diketahui';
  final epoch = int.tryParse(mentah);
  final DateTime? waktu = epoch != null
      ? DateTime.fromMillisecondsSinceEpoch(
          epoch < 100000000000 ? epoch * 1000 : epoch,
        )
      : DateTime.tryParse(mentah)?.toLocal();
  if (waktu == null) return mentah;
  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  String dua(int n) => n.toString().padLeft(2, '0');
  return '${waktu.day} ${bulan[waktu.month - 1]} ${waktu.year} · '
      '${dua(waktu.hour)}.${dua(waktu.minute)}';
}
