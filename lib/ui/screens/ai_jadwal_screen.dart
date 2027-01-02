import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/ai_kyora.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/kyoai_fx.dart';

/// Daftar tugas terjadwal Kyoai (khusus Developer utama). Jadwal dibuat
/// lewat chat; di sini dipantau, dijeda, atau dihapus.
class AiJadwalScreen extends StatefulWidget {
  const AiJadwalScreen({super.key});
  @override
  State<AiJadwalScreen> createState() => _AiJadwalScreenState();
}

class _AiJadwalScreenState extends State<AiJadwalScreen> {
  List<JadwalAi>? _daftar;
  String? _galat;
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    unawaited(_jalankan(() => context.read<AppState>().cloud.aiJadwal()));
  }

  Future<void> _jalankan(Future<List<JadwalAi>> Function() aksi) async {
    if (_sibuk) return;
    _sibuk = true;
    try {
      final hasil = await aksi();
      if (!mounted) return;
      setState(() {
        _daftar = hasil;
        _galat = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_daftar == null) {
        setState(() => _galat = friendlyError(e));
      } else {
        message(context, friendlyError(e));
      }
    } finally {
      _sibuk = false;
    }
  }

  Future<void> _hapus(JadwalAi j) async {
    final yakin = await showDialogHalus<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Hapus jadwal?'),
        content: Text(j.judul),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _jalankan(() => cloud.aiHapusJadwal(j.id));
  }

  @override
  Widget build(BuildContext context) {
    final cloud = context.read<AppState>().cloud;
    final daftar = _daftar;
    return Scaffold(
      appBar: AppBar(title: const Text('Jadwal Kyoai')),
      body: LatarKyoai(
        child: _galat != null
            ? StatusPanel(
                title: _galat!,
                onRetry: () => unawaited(_jalankan(cloud.aiJadwal)),
              )
            : daftar == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () => _jalankan(cloud.aiJadwal),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                      'Buat jadwal lewat chat, misalnya "backup tiap hari '
                      'jam 3 pagi" atau "ingatkan aku besok jam 8".',
                      style: TextStyle(color: K.muted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    if (daftar.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 60),
                        child: Text(
                          'Belum ada jadwal.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: K.secondaryText),
                        ),
                      ),
                    for (final j in daftar) _kartu(j),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _kartu(JadwalAi j) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
    decoration: BoxDecoration(
      color: permukaanKyoai,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                j.judul,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Switch(
              value: j.aktif,
              onChanged: (v) => unawaited(
                _jalankan(
                  () => context.read<AppState>().cloud.aiAturJadwal(
                    j.id,
                    aktif: v,
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                '${j.ulang} · ${j.waktu}',
                style: const TextStyle(color: K.secondaryText, fontSize: 12.5),
              ),
            ),
            IconButton(
              tooltip: 'Hapus jadwal',
              onPressed: () => unawaited(_hapus(j)),
              icon: const Icon(Icons.delete_outline, color: K.rose, size: 20),
            ),
          ],
        ),
        if (j.hasil.isNotEmpty)
          Text(
            'Terakhir: ${j.hasil}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: K.muted, fontSize: 12),
          ),
      ],
    ),
  );
}
