import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

Color _rarityColor(String code) => switch (code) {
  'langka' => const Color(0xFF38BDF8),
  'super' => const Color(0xFF22C55E),
  'epik' => const Color(0xFFA855F7),
  'legendaris' => const Color(0xFFF59E0B),
  'mythic' => const Color(0xFFF43F5E),
  'imortal' => const Color(0xFFE879F9),
  _ => K.muted,
};

/// Toko Kyrstal & gacha border / warna nama.
class KyrstalScreen extends StatefulWidget {
  const KyrstalScreen({super.key});
  @override
  State<KyrstalScreen> createState() => _KyrstalScreenState();
}

class _KyrstalScreenState extends State<KyrstalScreen> {
  KyrstalInfo? _info;
  bool _loading = true, _busy = false;
  String? _error;
  int _tab = 0;
  HasilGacha? _hasil;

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
    try {
      final info = await context.read<AppState>().cloud.kyrstalInfo();
      if (!mounted) return;
      setState(() {
        _info = info;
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

  Future<void> _gacha(int jumlah) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final hasil = await context.read<AppState>().cloud.kyrstalGacha(
        jumlah,
        warna: _tab == 1,
      );
      if (!mounted) return;
      setState(() => _hasil = hasil);
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _equip(String id, {bool warna = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final cloud = context.read<AppState>().cloud;
      final terpasang = warna
          ? _info?.warna.terpasang == id
          : _info?.terpasang == id;
      if (warna) {
        await cloud.kyrstalPasangWarna(terpasang ? '' : id);
      } else {
        await cloud.kyrstalPasang(terpasang ? '' : id);
      }
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _kirimKyrstal() async {
    final target = TextEditingController();
    final jumlah = TextEditingController(text: '100');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Kirim Kyrstal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: target,
              decoration: const InputDecoration(
                labelText: 'ID publik penerima',
                prefixIcon: Icon(KyoraIcons.person, size: 18),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: jumlah,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Jumlah Kyrstal',
                prefixIcon: Icon(KyoraIcons.star, size: 18),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      final id = target.text.trim();
      final n = int.tryParse(jumlah.text.trim()) ?? 0;
      if (id.isEmpty || n <= 0) return;
      try {
        final (nama, saldo) = await context.read<AppState>().cloud.kyrstalGift(
          id,
          n,
        );
        if (mounted) {
          await _load();
          if (mounted) {
            message(
              context,
              AppFailure(
                '$n Kyrstal terkirim ke $nama. Saldo penerima: $saldo.',
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) message(context, e);
      }
    }
    target.dispose();
    jumlah.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final owner = AppConfig.isOwner(
      context.watch<AppState>().user?.email ?? '',
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Kyrstal & Gacha'),
        actions: [
          if (owner)
            IconButton(
              tooltip: 'Kirim Kyrstal',
              onPressed: _kirimKyrstal,
              icon: const Icon(KyoraIcons.gift, color: K.gold),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (_loading)
              const AnimeListSkeleton(count: 3)
            else if (_error != null)
              StatusPanel(title: _error!, onRetry: _load)
            else if (info != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [K.accent.withValues(alpha: .35), K.surface],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .25),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        KyoraIcons.star,
                        color: K.gold,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Saldo Kyrstal',
                            style: TextStyle(color: K.muted, fontSize: 11),
                          ),
                          Text(
                            info.takTerbatas ? 'Tak terbatas' : '${info.saldo}',
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Pity ${info.pitySisa}/${info.pityMaks}',
                          style: const TextStyle(color: K.muted, fontSize: 11),
                        ),
                        Text(
                          'Tarikan 1x ${info.hargaTarik}',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: K.surface,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < 2; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() {
                            _tab = i;
                            _hasil = null;
                          }),
                          child: Container(
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient: _tab == i ? K.primaryBrush : null,
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              i == 0 ? 'Border' : 'Warna Nama',
                              style: TextStyle(
                                color: _tab == i ? Colors.white : K.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : () => _gacha(1),
                      child: Text('Tarik 1x · ${info.hargaTarik}'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : () => _gacha(10),
                      child: Text('Tarik 10x · ${info.hargaTarik10}'),
                    ),
                  ),
                ],
              ),
              if (_hasil != null) ...[
                const SizedBox(height: 14),
                const Text(
                  'Hasil tarikan',
                  style: TextStyle(
                    color: K.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in _hasil!.hasil)
                      Container(
                        width: 94,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _rarityColor(
                            h.raritas.code,
                          ).withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(16),
                          border: null,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              KyoraIcons.star,
                              color: _rarityColor(h.raritas.code),
                              size: 22,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              h.id,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              h.baru
                                  ? 'Baru · ${h.raritas.label}'
                                  : '${h.raritas.label}${h.kembali > 0 ? ' · +${h.kembali}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 9.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              Text(
                _tab == 0 ? 'Koleksi border' : 'Koleksi warna nama',
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (_tab == 0)
                for (final b in info.kolam)
                  _item(
                    id: b.id,
                    rarity: b.raritas,
                    dimiliki: b.dimiliki,
                    jumlah: b.jumlah,
                    terpasang: info.terpasang.contains(b.id),
                    onEquip: () => _equip(b.id),
                  )
              else
                for (final w in info.warna.kolam)
                  _item(
                    id: w.id,
                    rarity: w.raritas,
                    dimiliki: w.dimiliki,
                    jumlah: w.jumlah,
                    terpasang: info.warna.terpasang == w.id,
                    onEquip: () => _equip(w.id, warna: true),
                  ),
              if (info.peluang.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Peluang',
                  style: TextStyle(
                    color: K.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                for (final p in info.peluang)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Icon(
                          KyoraIcons.star,
                          size: 12,
                          color: _rarityColor(p.raritas.code),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            p.raritas.label,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        Text(
                          '${p.persen.toStringAsFixed(1)}% · kembali ${p.kembali}',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _item({
    required String id,
    required RarityInfo rarity,
    required bool dimiliki,
    required int jumlah,
    required bool terpasang,
    required VoidCallback onEquip,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _rarityColor(rarity.code).withValues(alpha: .2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            KyoraIcons.star,
            color: _rarityColor(rarity.code),
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                id,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                dimiliki
                    ? '${rarity.label} · dimiliki ${jumlah}x'
                    : '${rarity.label} · belum dimiliki',
                style: const TextStyle(color: K.muted, fontSize: 10.5),
              ),
            ],
          ),
        ),
        if (dimiliki)
          TextButton(
            onPressed: terpasang ? null : onEquip,
            child: Text(terpasang ? 'Dipakai' : 'Pasang'),
          )
        else
          const Icon(KyoraIcons.lock, size: 15, color: K.muted),
      ],
    ),
  );
}
