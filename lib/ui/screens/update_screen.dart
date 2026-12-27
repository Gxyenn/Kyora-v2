import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/apk_updater.dart';
import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Layar pembaruan — port `ui/screens/UpdateScreen.kt`.
///
/// Alurnya: unduh otomatis → begitu selesai, langsung minta Android
/// memasangnya. Dialog "Pasang aplikasi ini?" milik sistem dan tidak bisa
/// dilewati; kalau izin "sumber tidak dikenal" belum aktif, layar izinnya
/// dibuka sendiri dan pemasang menyusul begitu pengguna kembali.
///
/// Gerbang wajib ([mandatory]) tidak menyediakan tombol tunda. Dibuka manual
/// (tidak wajib) boleh ditutup lewat "Nanti saja"/tombol kembali, dan bila
/// belum ada info rilis layar ini memeriksa dulu ke server.
class UpdateScreen extends StatefulWidget {
  const UpdateScreen({
    super.key,
    this.mandatory = false,
    this.update,
    this.downloader,
    this.installer,
  });
  final bool mandatory;
  final AppUpdate? update;

  /// Suntikan untuk pengujian; bawaan memakai implementasi asli.
  final ApkDownloader? downloader;
  final ApkInstaller? installer;
  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen>
    with WidgetsBindingObserver {
  late final ApkDownloader _downloader = widget.downloader ?? ApkDownloader();
  late final ApkInstaller _installer =
      widget.installer ?? const MethodChannelApkInstaller();

  AppUpdate? _update;
  ApkUpdatePhase _phase = ApkUpdatePhase.menyiapkan;
  double? _progress;
  int _receivedBytes = 0;
  String? _error;
  File? _apk;
  bool? _canInstall;
  bool _checking = false;

  /// Nomor percobaan unduhan; hasil percobaan lama diabaikan.
  int _attempt = 0;

  /// Layar izin pemasangan sudah dibuka otomatis (jangan berulang).
  bool _izinOtomatis = false;

  /// Penyerahan ke pemasang sedang berjalan (jangan dobel).
  bool _menyerahkan = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _update = widget.update ?? context.read<AppState>().availableUpdate;
    unawaited(_refreshCanInstall());
    // Layar gerbang sudah membawa hasil cek startup/berkala; jangan
    // memanggil /update/check lagi tiap layar ini tampil.
    if (_update != null) {
      // Unduh otomatis: pengguna tidak perlu menekan apa pun untuk mulai.
      WidgetsBinding.instance.addPostFrameCallback((_) => _mulaiUnduh());
    } else {
      unawaited(_check());
    }
  }

  @override
  void dispose() {
    _attempt++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pengguna mungkin baru memberi izin di Setelan lalu kembali:
    // periksa ulang, dan pemasang langsung terbuka bila sudah boleh.
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshCanInstall(laluPasang: true));
    }
  }

  Future<void> _refreshCanInstall({bool laluPasang = false}) async {
    final boleh = await _installer.canInstall();
    if (!mounted) return;
    setState(() => _canInstall = boleh);
    if (laluPasang &&
        boleh &&
        _phase == ApkUpdatePhase.siapDipasang &&
        _apk != null) {
      unawaited(_pasangOtomatis(_attempt));
    }
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final u = await context.read<AppState>().cloud.refreshUpdate();
      if (!mounted) return;
      setState(() => _checking = false);
      if (u.url.isNotEmpty && u.newerThan(AppConfig.appVersionCode)) {
        setState(() => _update = u);
        unawaited(_mulaiUnduh());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        if (_update == null) _error = friendlyError(e);
      });
    }
  }

  Future<void> _mulaiUnduh() async {
    final u = _update;
    if (u == null || u.url.isEmpty || !mounted) return;
    final attempt = ++_attempt;
    setState(() {
      _phase = ApkUpdatePhase.mengunduh;
      _progress = 0;
      _receivedBytes = 0;
      _error = null;
      _apk = null;
      _izinOtomatis = false;
      _menyerahkan = false;
    });
    try {
      final file = await _downloader.download(
        url: u.url,
        version: u.version,
        onProgress: (p) {
          if (!mounted || attempt != _attempt) return;
          final fraction = p.fraction;
          // Cukup gambar ulang saat persen berubah (atau MB berubah
          // bila total tidak diketahui).
          final berubah = fraction != null
              ? (fraction * 100).floor() != ((_progress ?? 0) * 100).floor()
              : p.received ~/ (1024 * 1024) != _receivedBytes ~/ (1024 * 1024);
          if (!berubah && _phase == ApkUpdatePhase.mengunduh) return;
          setState(() {
            _progress = fraction;
            _receivedBytes = p.received;
          });
        },
      );
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _apk = file;
        _progress = 1;
        _phase = ApkUpdatePhase.siapDipasang;
      });
      await _lanjutSetelahUnduh(attempt);
    } catch (e) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _error = e is ApkUpdateException ? e.message : 'Download failed';
        _phase = ApkUpdatePhase.gagal;
      });
    }
  }

  /// Unduhan selesai: pasang langsung, atau buka layar izinnya dulu.
  Future<void> _lanjutSetelahUnduh(int attempt) async {
    if (_canInstall == null) await _refreshCanInstall();
    if (!mounted || attempt != _attempt) return;
    if (_canInstall ?? false) {
      await _pasangOtomatis(attempt);
    } else if (!_izinOtomatis) {
      // Kyora membuka layar izin itu SENDIRI — pengguna tidak perlu
      // menekan apa pun. Begitu izin diberikan dan aplikasi kembali,
      // pemasang langsung terbuka lewat didChangeAppLifecycleState.
      _izinOtomatis = true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted || attempt != _attempt) return;
      await _installer.openInstallPermission();
    }
  }

  Future<void> _pasangOtomatis(int attempt) async {
    if (_menyerahkan || _apk == null) return;
    _menyerahkan = true;
    setState(() => _phase = ApkUpdatePhase.memasang);
    // Jeda kecil supaya pesan "unduhan selesai" sempat terbaca sebelum
    // dialog sistem.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted || attempt != _attempt) return;
    try {
      await _installer.install(_apk!);
    } catch (e) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _error = e is ApkUpdateException
            ? e.message
            : 'Cannot open the package installer';
        _phase = ApkUpdatePhase.gagal;
      });
    } finally {
      _menyerahkan = false;
    }
  }

  /// Tombol manual "Pasang sekarang" / buka dialog lagi. Kegagalan di sini
  /// tidak membuang unduhan: tetap di fase siap dengan pesan galat.
  Future<void> _pasangManual() async {
    final apk = _apk;
    if (apk == null || _menyerahkan) return;
    _menyerahkan = true;
    setState(() {
      _phase = ApkUpdatePhase.memasang;
      _error = null;
    });
    try {
      await _installer.install(apk);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApkUpdateException
            ? e.message
            : 'Cannot open the package installer';
        _phase = ApkUpdatePhase.siapDipasang;
      });
    } finally {
      _menyerahkan = false;
    }
  }

  Future<void> _sudahDiizinkan() async {
    await _refreshCanInstall();
    if (!mounted) return;
    if (!(_canInstall ?? false)) {
      setState(() => _error = 'Install permission is still off');
    } else if (_phase == ApkUpdatePhase.siapDipasang && _apk != null) {
      setState(() => _error = null);
      unawaited(_pasangOtomatis(_attempt));
    }
  }

  /// Banner status permukaan bar: ikon makna + teks membungkus
  /// (pesan panjang tidak terpotong di font besar).
  Widget _bannerStatus(IconData ikon, Color makna, String teks) => KyoraSurface(
    level: KyoraSurfaceLevel.bar,
    borderRadius: BorderRadius.circular(K.radiusBannerStatus),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: makna,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(ikon, size: 15, color: onColor(makna)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            teks,
            style: TextStyle(color: K.textPrimary, fontSize: 12.5, height: 1.4),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final u = _update;
    final pad = K.paddingLayar(MediaQuery.sizeOf(context).width);
    return PopScope(
      // Gerbang update tidak bisa ditunda dengan tombol kembali.
      canPop: !widget.mandatory,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: pad + 8, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: KyoraFaceAvatar(size: 84)),
                    const SizedBox(height: 16),
                    Text(
                      'Kyora update',
                      textAlign: TextAlign.center,
                      style: KyoraTeks.headline.copyWith(fontSize: 20),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      u == null
                          ? 'Kyora is up to date · you have '
                                '${AppConfig.appVersion}'
                          : 'Version ${u.version} is ready · you have '
                                '${AppConfig.appVersion}',
                      textAlign: TextAlign.center,
                      style: KyoraTeks.caption.copyWith(
                        fontSize: 11.5,
                        fontFeatures: KyoraTeks.fiturAngkaTabular,
                      ),
                    ),
                    const SizedBox(height: 18),
                    KyoraListGroup(
                      jarakBawah: 12,
                      baris: [
                        KyoraListRow(
                          judul: 'New version',
                          ikon: KyoraIcons.download,
                          warnaIkon: K.accentText,
                          jenis: KyoraJenisBaris.info,
                          nilai: u?.version ?? AppConfig.appVersion,
                        ),
                        KyoraListRow(
                          judul: 'Installed',
                          ikon: KyoraIcons.checkCircle,
                          warnaIkon: K.successText,
                          jenis: KyoraJenisBaris.info,
                          nilai: AppConfig.appVersion,
                        ),
                      ],
                    ),
                    KyoraSurface(
                      level: KyoraSurfaceLevel.surface1,
                      borderRadius: BorderRadius.circular(K.radiusKartu),
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'What’s new',
                            style: KyoraTeks.judulBaris.copyWith(fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (u == null || u.notes.trim().isEmpty)
                                ? 'Fixes and improvements.'
                                : u.notes,
                            style: KyoraTeks.caption.copyWith(
                              fontSize: 12,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (u == null) _bagianCek() else _bagianFase(),
                    const SizedBox(height: 14),
                    if (widget.mandatory)
                      _bannerStatus(
                        KyoraIcons.info,
                        K.warning,
                        'This update is required. You can use the app again '
                        'after installing it.',
                      )
                    else
                      Center(
                        child: KyoraTombol(
                          label: 'Later',
                          jenis: KyoraJenisTombol.teks,
                          onTap: () => Navigator.of(context).maybePop(),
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

  /// Belum ada info rilis yang lebih baru: periksa/periksa ulang.
  Widget _bagianCek() {
    if (_checking) {
      return Column(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              color: K.accentText,
              strokeWidth: 2,
            ),
          ),
          const SizedBox(height: 10),
          Text('Checking…', style: KyoraTeks.caption.copyWith(fontSize: 11.5)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          _bannerStatus(KyoraIcons.info, K.danger, _error!),
          const SizedBox(height: 12),
        ],
        KyoraTombol(
          label: 'Check again',
          ikon: KyoraIcons.refresh,
          jenis: KyoraJenisTombol.sekunder,
          lebarPenuh: true,
          onTap: _check,
        ),
      ],
    );
  }

  Widget _bagianFase() {
    switch (_phase) {
      case ApkUpdatePhase.menyiapkan:
      case ApkUpdatePhase.mengunduh:
        final persen = _progress;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bannerStatus(
              KyoraIcons.download,
              K.info,
              persen != null
                  ? 'Downloading… ${(persen * 100).floor()}%'
                  : 'Downloading… '
                        '${(_receivedBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(K.radiusPil),
              child: LinearProgressIndicator(
                value: persen,
                minHeight: 6,
                color: K.accent,
                backgroundColor: K.surface3,
              ),
            ),
          ],
        );
      case ApkUpdatePhase.siapDipasang:
        if (!(_canInstall ?? false)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _bannerStatus(
                KyoraIcons.settings,
                K.warning,
                'Android needs install permission first. Kyora opened the '
                'permission screen for you. Turn it on there and the '
                'installer will open.',
              ),
              const SizedBox(height: 12),
              KyoraTombol(
                label: 'Open install permission',
                ikon: KyoraIcons.settings,
                lebarPenuh: true,
                onTap: () => _installer.openInstallPermission(),
              ),
              const SizedBox(height: 8),
              Center(
                child: KyoraTombol(
                  label: 'I have allowed it',
                  jenis: KyoraJenisTombol.teks,
                  onTap: _sudahDiizinkan,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                _bannerStatus(KyoraIcons.info, K.danger, _error!),
              ],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bannerStatus(
              KyoraIcons.checkCircle,
              K.success,
              'Download done. Opening installer…',
            ),
            const SizedBox(height: 12),
            KyoraTombol(
              label: 'Install now',
              ikon: KyoraIcons.download,
              lebarPenuh: true,
              onTap: _pasangManual,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              _bannerStatus(KyoraIcons.info, K.danger, _error!),
            ],
          ],
        );
      case ApkUpdatePhase.memasang:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bannerStatus(
              KyoraIcons.refresh,
              K.info,
              'Waiting for install confirmation…',
            ),
            const SizedBox(height: 8),
            Center(
              child: KyoraTombol(
                label: 'Open the install dialog again',
                jenis: KyoraJenisTombol.teks,
                onTap: _pasangManual,
              ),
            ),
          ],
        );
      case ApkUpdatePhase.gagal:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bannerStatus(
              KyoraIcons.info,
              K.danger,
              _error ?? 'Download failed',
            ),
            const SizedBox(height: 12),
            KyoraTombol(
              label: 'Try downloading again',
              ikon: KyoraIcons.download,
              lebarPenuh: true,
              onTap: _mulaiUnduh,
            ),
          ],
        );
    }
  }
}
