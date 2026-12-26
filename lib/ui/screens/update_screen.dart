import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Layar wajib/perbarui aplikasi dari rilis GitHub (via `/update/check`).
class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key, this.mandatory = false, this.update});
  final bool mandatory;
  final AppUpdate? update;
  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  AppUpdate? _update;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _update = widget.update ?? context.read<AppState>().availableUpdate;
    if (_update != null) _loading = false;
    // Layar gerbang sudah membawa hasil cek startup/berkala; jangan
    // memanggil /update/check lagi tiap layar ini tampil.
    if (!widget.mandatory || _update == null) _check();
  }

  Future<void> _check() async {
    setState(() {
      _loading = _update == null;
      _error = null;
    });
    try {
      final u = await context.read<AppState>().cloud.refreshUpdate();
      if (!mounted) return;
      setState(() {
        if (u.url.isNotEmpty && u.newerThan(AppConfig.appVersionCode)) {
          _update = u;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _update == null ? friendlyError(e) : null;
        _loading = false;
      });
    }
  }

  Future<void> _buka() async {
    final u = _update;
    if (u == null || u.url.isEmpty) return;
    setState(() => _busy = true);
    final ok = await SystemControls.openUrl(u.url);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      message(
        context,
        const AppFailure('Tautan unduhan belum bisa dibuka di perangkat ini.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _update;
    return PopScope(
      // Gerbang update tidak bisa ditunda dengan tombol kembali.
      canPop: !widget.mandatory,
      child: Scaffold(
        backgroundColor: K.background,
        appBar: AppBar(
          automaticallyImplyLeading: !widget.mandatory,
          title: const Text('Perbarui Kyora'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: K.accent.withValues(alpha: .2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(KyoraIcons.download, color: K.accent, size: 28),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    u == null
                        ? 'Kyora sudah versi terbaru'
                        : 'Versi ${u.version} tersedia',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Versi terpasang: ${AppConfig.appVersion} (${AppConfig.appVersionCode})',
                    style: const TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                  if (_loading) ...[
                    const SizedBox(height: 16),
                    const CircularProgressIndicator(),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.rose, fontSize: 11.5),
                    ),
                  ],
                  if (u != null && u.notes.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: K.elevated,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        u.notes,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (u != null)
              FilledButton.icon(
                onPressed: _busy ? null : _buka,
                icon: const Icon(KyoraIcons.openInNew, size: 18),
                label: Text(
                  _busy
                      ? 'Membuka…'
                      : widget.mandatory
                      ? 'Perbarui sekarang'
                      : 'Unduh pembaruan',
                ),
              )
            else
              OutlinedButton.icon(
                onPressed: _loading ? null : _check,
                icon: const Icon(KyoraIcons.refresh, size: 18),
                label: const Text('Periksa ulang'),
              ),
            if (!widget.mandatory) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Nanti saja'),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Pembaruan diunduh dari rilis resmi GitHub Kyora. Setelah terunduh, buka berkas APK untuk memasangnya.',
              textAlign: TextAlign.center,
              style: TextStyle(color: K.muted, fontSize: 11, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
