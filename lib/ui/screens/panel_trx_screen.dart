import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Panel Transaksi — paritas dengan `PanelTrxScreen` (`owner/panel-trx`) di Kotlin.
/// Khusus Developer Utama (`AppConfig.isOwner`) untuk verifikasi transaksi & kelola paket Premium.
class PanelTrxScreen extends StatefulWidget {
  const PanelTrxScreen({super.key});
  @override
  State<PanelTrxScreen> createState() => _PanelTrxScreenState();
}

class _PanelTrxScreenState extends State<PanelTrxScreen> {
  int _tab = 0; // 0 = Monitoring, 1 = Kelola
  String _status = 'pending';
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<PremiumHistory> _requests = const [];
  Json? _kelola;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final cloud = context.read<AppState>().cloud;
    try {
      final results = await Future.wait([
        cloud.premiumRequests(status: _status),
        cloud.kelolaPremium(),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = results[0] as List<PremiumHistory>;
        _kelola = results[1] as Json;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() aksi) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await aksi();
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _input({
    required String title,
    required String label,
    String initial = '',
    TextInputType? keyboard,
  }) async {
    final ctrl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(KyoraIcons.close, size: 20),
              onPressed: () => Navigator.pop(d, false),
            ),
          ],
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: keyboard,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    final val = ctrl.text.trim();
    ctrl.dispose();
    return ok == true ? val : null;
  }

  Future<void> _putuskan(PremiumHistory r, {required bool setuju}) async {
    var alasan = '';
    if (!setuju) {
      final res = await _input(
        title: 'Tolak transaksi',
        label: 'Alasan penolakan (opsional)',
      );
      if (res == null) return;
      alasan = res;
    }
    if (!mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() => cloud.premiumPutuskan(r.id, setuju: setuju, alasan: alasan));
  }

  Future<void> _cabutPremium() async {
    final userId = await _input(
      title: 'Cabut Premium',
      label: 'ID pengguna',
    );
    if (userId == null || userId.isEmpty || !mounted) return;
    final alasan = await _input(
      title: 'Alasan pencabutan',
      label: 'Opsional',
    );
    if (alasan == null || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() => cloud.premiumRevoke(userId, reason: alasan));
  }

  Future<void> _editPaket(Json p) async {
    final id = textOf(p['id']);
    final base = await _input(
      title: 'Harga normal ${textOf(p['name'])}',
      label: 'Harga normal (Rp)',
      initial: '${intOf(p['normal_price'], intOf(p['price']))}',
      keyboard: TextInputType.number,
    );
    if (base == null || !mounted) return;
    final diskon = await _input(
      title: 'Harga diskon ${textOf(p['name'])}',
      label: 'Kosongkan untuk tanpa diskon (Rp)',
      initial: p['discount_active'] == true ? '${intOf(p['price'])}' : '',
      keyboard: TextInputType.number,
    );
    if (diskon == null || !mounted) return;
    final normalInt = int.tryParse(base) ?? intOf(p['price']);
    final diskonInt = diskon.isEmpty ? null : int.tryParse(diskon);
    final cloud = context.read<AppState>().cloud;
    await _run(
      () => cloud.simpanKelolaPremium({
        'package_id': id,
        'normal_price': normalInt,
        'discount_price': diskonInt,
        'discount_active': diskonInt != null && diskonInt > 0 && diskonInt < normalInt,
      }),
    );
  }

  Future<void> _editReward() async {
    final saatIni = intOf(_kelola?['premium_daily_kyrstal'], 50);
    final nilai = await _input(
      title: 'Kyrstal harian Premium',
      label: 'Jumlah Kyrstal per hari',
      initial: '$saatIni',
      keyboard: TextInputType.number,
    );
    final parsed = nilai == null ? null : int.tryParse(nilai);
    if (parsed == null || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() => cloud.simpanKelolaPremium({'premium_daily_kyrstal': parsed}));
  }

  String _rupiah(int nominal) {
    final s = nominal.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final pos = s.length - i;
      if (i > 0 && pos % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return 'Rp$buf';
  }

  Color _warnaStatus(String s) => switch (s) {
    'approved' => K.success,
    'rejected' => K.rose,
    _ => K.gold,
  };

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user;
    final owner = user != null && AppConfig.isOwner(user.email);
    final pad = KyoraDimensScope.of(context).paddingLayar;

    if (!owner) {
      return Scaffold(
        appBar: AppBar(title: const Text('Panel Transaksi')),
        body: const StatusPanel(
          title: 'Khusus Developer Utama',
          subtitle: 'Halaman ini hanya tersedia untuk pemilik aplikasi.',
          icon: KyoraIcons.lock,
        ),
      );
    }

    final paketList = objectsOf(_kelola?['packages']);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel Transaksi'),
        actions: [
          IconButton(
            icon: const Icon(KyoraIcons.refresh),
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: K.surface,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Row(
                  children: [
                    for (final entry in const [(0, 'Monitoring'), (1, 'Kelola')])
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _tab = entry.$1),
                          child: AnimatedContainer(
                            duration: K.motion,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(50),
                              gradient: _tab == entry.$1 ? K.primaryBrush : null,
                            ),
                            child: Text(
                              entry.$2,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _tab == entry.$1 ? Colors.white : K.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const LoadingPage()
                  : _error != null
                  ? StatusPanel(title: _error!, onRetry: _load)
                  : _tab == 0
                  ? _buildMonitoring(pad)
                  : _buildKelola(pad, paketList),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonitoring(double pad) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final st in const [
                  ('pending', 'Menunggu'),
                  ('approved', 'Disetujui'),
                  ('rejected', 'Ditolak'),
                  ('all', 'Semua'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(st.$2),
                      selected: _status == st.$1,
                      onSelected: (_) {
                        setState(() => _status = st.$1);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _busy ? null : _cabutPremium,
              icon: const Icon(KyoraIcons.close, size: 16, color: K.rose),
              label: const Text(
                'Cabut Premium',
                style: TextStyle(color: K.rose, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (_requests.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: StatusPanel(
                title: 'Tidak ada transaksi',
                subtitle: 'Belum ada transaksi pada filter status ini.',
                icon: KyoraIcons.verified,
              ),
            )
          else
            for (final r in _requests) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: K.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.packageName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: K.text,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _warnaStatus(r.status).withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            r.status,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _warnaStatus(r.status),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_rupiah(r.amount)} · ID ${r.id}',
                      style: const TextStyle(fontSize: 12.5, color: K.muted),
                    ),
                    if (r.rejectionReason.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Alasan: ${r.rejectionReason}',
                        style: const TextStyle(fontSize: 12, color: K.rose),
                      ),
                    ],
                    if (r.status == 'pending') ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: _busy
                                  ? null
                                  : () => _putuskan(r, setuju: true),
                              child: const Text('Setujui'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _putuskan(r, setuju: false),
                              child: const Text(
                                'Tolak',
                                style: TextStyle(color: K.rose),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildKelola(double pad, List<Json> paketList) {
    final daily = intOf(_kelola?['premium_daily_kyrstal'], 50);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: K.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(KyoraIcons.star, color: K.gold),
              title: const Text(
                'Kyrstal harian Premium',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                '$daily Kyrstal / hari',
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
              trailing: const Icon(KyoraIcons.edit, size: 18),
              onTap: _busy ? null : _editReward,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Paket Premium',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: K.text,
            ),
          ),
          const SizedBox(height: 8),
          for (final p in paketList)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  textOf(p['name'], 'Paket'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  p['discount_active'] == true
                      ? '${_rupiah(intOf(p['price']))} (normal ${_rupiah(intOf(p['normal_price']))})'
                      : _rupiah(intOf(p['price'])),
                  style: const TextStyle(color: K.muted, fontSize: 12.5),
                ),
                trailing: const Icon(KyoraIcons.edit, size: 18),
                onTap: _busy ? null : () => _editPaket(p),
              ),
            ),
        ],
      ),
    );
  }
}
