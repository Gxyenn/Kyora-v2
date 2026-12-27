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

  @override
  Widget build(BuildContext context) {
    final u = _update;
    return PopScope(
      // Gerbang update tidak bisa ditunda dengan tombol kembali.
      canPop: !widget.mandatory,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: KyoraDimensScope.of(context).paddingLayar + 8,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const KyoraFaceAvatar(size: 84),
                    const SizedBox(height: 16),
                    const Text(
                      'Kyora update',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: K.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      u == null
                          ? 'Kyora is up to date · you have '
                                '${AppConfig.appVersion}'
                          : 'Version ${u.version} is ready · you have '
                                '${AppConfig.appVersion}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: K.kacaTipis,
                        borderRadius: BorderRadius.circular(K.radiusKartu),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'What’s new',
                            style: TextStyle(
                              color: K.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            (u == null || u.notes.trim().isEmpty)
                                ? 'Fixes and improvements.'
                                : u.notes,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12,
                              height: 18 / 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (u == null) _bagianCek() else _bagianFase(),
                    const SizedBox(height: 14),
                    if (widget.mandatory)
                      const Text(
                        'This update is required. You can use the app again '
                        'after installing it.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: K.muted, fontSize: 10.5),
                      )
                    else
                      TextButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: const Text('Later'),
                      ),
                    const SizedBox(height: 24),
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
    return Column(
      children: [
        if (_checking) ...[
          SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(color: K.accent, strokeWidth: 2),
          ),
          const SizedBox(height: 10),
          const Text(
            'Checking…',
            style: TextStyle(color: K.muted, fontSize: 11.5),
          ),
        ] else ...[
          if (_error != null) ...[
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: K.rose, fontSize: 11.5),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: K.kacaSedang,
              foregroundColor: K.text,
              minimumSize: const Size(48, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(50),
              ),
            ),
            onPressed: _check,
            icon: const Icon(KyoraIcons.refresh, size: 18),
            label: const Text('Check again'),
          ),
        ],
      ],
    );
  }

  Widget _bagianFase() {
    switch (_phase) {
      case ApkUpdatePhase.menyiapkan:
      case ApkUpdatePhase.mengunduh:
        final persen = _progress;
        return Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(50),
              child: LinearProgressIndicator(
                value: persen,
                minHeight: 6,
                color: K.accent,
                backgroundColor: K.kacaKuat,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              persen != null
                  ? 'Downloading… ${(persen * 100).floor()}%'
                  : 'Downloading… '
                        '${(_receivedBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
          ],
        );
      case ApkUpdatePhase.siapDipasang:
        if (!(_canInstall ?? false)) {
          return Column(
            children: [
              const Text(
                'Android needs install permission first. Kyora opened the '
                'permission screen for you. Turn it on there and the '
                'installer will open.',
                textAlign: TextAlign.center,
                style: TextStyle(color: K.muted, fontSize: 11, height: 17 / 11),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _installer.openInstallPermission(),
                style: _gayaTombol,
                icon: const Icon(KyoraIcons.settings, size: 18),
                label: const Text('Open install permission'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _sudahDiizinkan,
                child: Text(
                  'I have allowed it',
                  style: TextStyle(color: K.accent, fontSize: 12),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: K.rose, fontSize: 11.5),
                ),
              ],
            ],
          );
        }
        return Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(KyoraIcons.checkCircle, color: K.success, size: 16),
                const SizedBox(width: 8),
                const Text(
                  'Download done. Opening installer…',
                  style: TextStyle(color: K.success, fontSize: 11.5),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _pasangManual,
              style: _gayaTombol,
              child: const Text('Install now'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: K.rose, fontSize: 11.5),
              ),
            ],
          ],
        );
      case ApkUpdatePhase.memasang:
        return Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    color: K.accent,
                    strokeWidth: 2,
                  ),
                ),
                const SizedBox(width: 9),
                const Text(
                  'Waiting for install confirmation…',
                  style: TextStyle(color: K.muted, fontSize: 11.5),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _pasangManual,
              child: Text(
                'Open the install dialog again',
                style: TextStyle(color: K.accent, fontSize: 11.5),
              ),
            ),
          ],
        );
      case ApkUpdatePhase.gagal:
        return Column(
          children: [
            Text(
              _error ?? 'Download failed',
              textAlign: TextAlign.center,
              style: const TextStyle(color: K.rose, fontSize: 11.5),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _mulaiUnduh,
              style: _gayaTombol,
              icon: const Icon(KyoraIcons.download, size: 18),
              label: const Text('Try downloading again'),
            ),
          ],
        );
    }
  }

  ButtonStyle get _gayaTombol => FilledButton.styleFrom(
    backgroundColor: K.action,
    minimumSize: const Size(48, 48),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
  );
}
