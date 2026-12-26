import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

String _rupiah(int value) {
  final s = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return 'Rp$out';
}

String _tanggal(int ms) {
  if (ms <= 0) return '-';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

/// Premium: status, paket, QRIS manual (unggah bukti), Midtrans, dan riwayat.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  PremiumInfo? _info;
  MidtransOrder? _order;
  bool _loading = true, _busy = false;
  String? _error, _selected;
  Timer? _pollOrder;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pollOrder?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await context.read<AppState>().cloud.premiumInfo();
      if (!mounted) return;
      setState(() {
        _info = info;
        _selected ??= info.packages.isNotEmpty ? info.packages.first.id : null;
        _order = info.midtransPending;
        _loading = false;
      });
      if (_order != null && _order!.status == 'pending') _startPoll();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  void _startPoll() {
    _pollOrder?.cancel();
    _pollOrder = Timer.periodic(const Duration(seconds: 5), (_) async {
      final order = _order;
      if (order == null || !mounted) return;
      try {
        final next = await context.read<AppState>().cloud.premiumMidtransStatus(
          order.orderId,
        );
        if (!mounted) return;
        setState(() => _order = next);
        if (next.status != 'pending') {
          _pollOrder?.cancel();
          await _load();
        }
      } catch (_) {}
    });
  }

  Future<void> _bayar(PremiumPackage p) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final order = await context
          .read<AppState>()
          .cloud
          .premiumMidtransCheckout(p.id);
      if (!mounted) return;
      setState(() => _order = order);
      if (order.status == 'pending') _startPoll();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unggahBukti(PremiumPackage p) async {
    if (_busy) return;
    final pick = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (pick == null || !mounted) return;
    final bytes = await pick.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      message(context, const AppFailure('Ukuran bukti maksimal 5 MB.'));
      return;
    }
    setState(() => _busy = true);
    try {
      final cloud = context.read<AppState>().cloud;
      final name = pick.name.toLowerCase();
      final mime = name.endsWith('.png') ? 'image/png' : 'image/jpeg';
      final url = await cloud.uploadMedia(
        Uint8List.fromList(bytes),
        mime,
        'bukti',
      );
      await cloud.premiumKirimBukti(packageId: p.id, proofUrl: url);
      if (!mounted) return;
      message(
        context,
        const AppFailure('Bukti pembayaran terkirim. Menunggu persetujuan.'),
      );
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cekOrder() async {
    final order = _order;
    if (order == null) return;
    try {
      final next = await context.read<AppState>().cloud.premiumMidtransStatus(
        order.orderId,
      );
      if (!mounted) return;
      setState(() => _order = next);
      if (next.status != 'pending') await _load();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Kyora Premium')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (_loading)
              const AnimeListSkeleton(count: 4)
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
                          Text(
                            info.active ? 'Premium aktif' : 'Belum Premium',
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            info.active
                                ? 'Berlaku sampai ${_tanggal(info.until)}${info.packageName.isEmpty ? '' : ' · ${info.packageName}'}'
                                : 'Nikmati pengalaman tanpa batas dan dukung Kyora.',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (info.pendingRequest != null) ...[
                const SizedBox(height: 10),
                _infoBox(
                  'Menunggu persetujuan',
                  '${info.pendingRequest!.packageName} · ${_rupiah(info.pendingRequest!.amount)} · dikirim ${_tanggal(info.pendingRequest!.createdAt)}',
                  KyoraIcons.history,
                ),
              ],
              if (info.lastRejected != null) ...[
                const SizedBox(height: 10),
                _infoBox(
                  'Pembayaran ditolak',
                  '${info.lastRejected!.packageName}: ${info.lastRejected!.rejectionReason.isEmpty ? 'Bukti tidak valid' : info.lastRejected!.rejectionReason}',
                  KyoraIcons.info,
                ),
              ],
              const SizedBox(height: 18),
              const Text(
                'Pilih paket',
                style: TextStyle(
                  color: K.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (final p in info.packages)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selected = p.id),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _selected == p.id
                          ? K.accent.withValues(alpha: .18)
                          : K.surface,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _selected == p.id
                              ? KyoraIcons.checkCircle
                              : KyoraIcons.playCircle,
                          color: _selected == p.id ? K.accent : K.muted,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${p.durationLabel}${p.bonusKyrstal >= 0 ? ' · bonus ${p.bonusKyrstal} Kyrstal' : ''}',
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (p.normalPrice > p.price)
                              Text(
                                _rupiah(p.normalPrice),
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 10,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            Text(
                              _rupiah(p.price),
                              style: TextStyle(
                                color: K.accent,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              if (_order != null) _orderCard(_order!),
              if (info.midtransSiap) ...[
                FilledButton(
                  onPressed: _busy || _selected == null
                      ? null
                      : () {
                          final p = info.packages.firstWhere(
                            (e) => e.id == _selected,
                            orElse: () => info.packages.first,
                          );
                          _bayar(p);
                        },
                  child: Text(
                    _busy ? 'Memproses…' : 'Bayar dengan QRIS Midtrans',
                  ),
                ),
              ] else ...[
                if (info.qris.isNotEmpty ||
                    info.packages.any((p) => p.qris.isNotEmpty)) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Pindai QRIS berikut lalu unggah bukti pembayaran.',
                    style: TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton.icon(
                  onPressed: _busy || _selected == null
                      ? null
                      : () {
                          final p = info.packages.firstWhere(
                            (e) => e.id == _selected,
                            orElse: () => info.packages.first,
                          );
                          _unggahBukti(p);
                        },
                  icon: Icon(KyoraIcons.image, size: 18),
                  label: Text(
                    _busy ? 'Mengunggah…' : 'Unggah bukti pembayaran',
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (info.history.isNotEmpty) ...[
                const Text(
                  'Riwayat transaksi',
                  style: TextStyle(
                    color: K.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (final h in info.history.take(20))
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: K.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                h.packageName,
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${_rupiah(h.amount)} · ${_tanggal(h.createdAt)}',
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          h.status,
                          style: TextStyle(
                            color: h.status == 'approved' || h.status == 'paid'
                                ? K.success
                                : h.status == 'rejected'
                                ? K.rose
                                : K.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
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

  Widget _infoBox(String title, String body, IconData icon) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(icon, color: K.accent, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                body,
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 10.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _orderCard(MidtransOrder order) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Pesanan ${order.packageName}',
                style: const TextStyle(
                  color: K.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              order.status,
              style: TextStyle(
                color: K.accent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${_rupiah(order.amount)} · ${order.orderId}',
          style: const TextStyle(color: K.muted, fontSize: 10.5),
        ),
        if (order.qrString.isNotEmpty) ...[
          const SizedBox(height: 8),
          SelectableText(
            order.qrString,
            style: const TextStyle(color: K.muted, fontSize: 10),
          ),
        ],
        if (order.qrUrl.isNotEmpty) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Poster(
              order.qrUrl,
              height: 220,
              fit: BoxFit.contain,
              label: 'QRIS pembayaran',
            ),
          ),
        ],
        if (order.status == 'pending')
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _cekOrder,
              child: const Text('Cek status pembayaran'),
            ),
          ),
      ],
    ),
  );
}
