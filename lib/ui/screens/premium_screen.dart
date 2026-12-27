import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/config.dart';
import '../../core/qris.dart';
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

class _BenefitItem {
  const _BenefitItem(this.id, this.icon, this.judul, this.ringkas, this.detail);
  final String id, judul, ringkas, detail;
  final IconData icon;
}

const List<_BenefitItem> _daftarBenefit = [
  _BenefitItem(
    'kyrstal',
    KyoraIcons.gift,
    'Bonus Kyrstal',
    'Tiap pembelian paket memberi Kyrstal untuk gacha border.',
    'Bonus masuk otomatis saat pembayaranmu disetujui: 1 minggu 500, 1 bulan 1.000, 2 bulan 3.500, 4 bulan 6.500, 6 bulan 10.000, 1 tahun 20.000 Kyrstal. Premium dari gift atau giveaway tidak mendapat bonus ini. Kyrstal dipakai di Gacha Border (1x = 100, 10x = 1.000).',
  ),
  _BenefitItem(
    'xp',
    KyoraIcons.speed,
    '3x lipat XP per menit',
    'Naik level jauh lebih cepat setiap menonton anime.',
    'Normalnya kamu mendapat 100 XP per menit menonton. Dengan Premium, perolehan naik menjadi 300 XP per menit sehingga progres level dan peringkatmu melaju 3x lebih cepat.',
  ),
  _BenefitItem(
    'popup',
    KyoraIcons.chatBubble,
    'Popup chat kecil',
    'Chat melayang di atas aplikasi, lengkap dengan angka pesan baru.',
    'Khusus Premium. Aktifkan di Chat Manager -> Pengaturan Chat. Popup kecil bisa digeser, dibuka-tutup sendiri, dan tetap menampilkan jumlah pesan baru walau kamu sedang menonton anime.',
  ),
  _BenefitItem(
    'latar',
    KyoraIcons.image,
    'Background profil',
    'Pasang banner gambar, GIF, atau video di profilmu.',
    'Buka Pengaturan Profil -> ikon banner untuk mengunggah gambar, GIF, atau MP4 (di bawah 10 MB) sebagai background profil. Atur ukuran, posisi, dan efek blur; banner tampil di profilmu untuk semua orang.',
  ),
  _BenefitItem(
    'fotogif',
    KyoraIcons.image,
    'Foto profil GIF',
    'Pasang foto profil GIF beranimasi, termasuk GIF dari Google.',
    'Pengguna biasa hanya bisa memakai foto profil gambar statis. Dengan Premium kamu bisa memasang GIF sebagai foto profil di Pengaturan Profil (di bawah 10 MB) dan animasinya tampil di chat, komentar, dan profil publik.',
  ),
  _BenefitItem(
    'komentar',
    KyoraIcons.comment,
    'Komentar 15 per episode',
    'Batas komentar per episode naik dari 5 menjadi 15.',
    'Pengguna biasa dibatasi 5 komentar per episode; khusus Premium batasnya menjadi 15 komentar per episode, termasuk balasan.',
  ),
  _BenefitItem(
    'centang',
    KyoraIcons.checkCircle,
    'Centang biru',
    'Centang biru terverifikasi di samping namamu.',
    'Ikon centang biru terverifikasi tampil di samping username-mu di chat, komentar, profil, dan Leaderboard selama Premium aktif.',
  ),
  _BenefitItem(
    'tampil',
    KyoraIcons.star,
    'Tampil di semua tempat',
    'Centang ikut tampil di chat, komentar, dan Leaderboard.',
    'Identitas Premium-mu otomatis sinkron di Global Chat, kolom komentar episode, halaman profil publik, hingga papan peringkat Leaderboard.',
  ),
];

/// Premium: status, paket, benefit, QRIS manual (unggah bukti), Midtrans, dan riwayat.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  PremiumInfo? _info;
  MidtransOrder? _order;
  bool _loading = true, _busy = false;
  String? _error, _selected, _expandedBenefit;
  int _tab = 0;
  Timer? _pollOrder;
  final Set<String> _qrisTersimpan = {};
  final Set<String> _qrisMenyimpan = {};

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
      try {
        await cloud.premiumKirimBukti(packageId: p.id, proofUrl: url);
      } catch (_) {
        // Bukti terunggah tapi pengiriman gagal: jangan jadi media yatim.
        cloud.hapusDiLatar(url);
        rethrow;
      }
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

  /// Download QRIS ke galeri (Pictures/Kyora), paritas TombolKaca Kotlin.
  Future<void> _simpanQris(
    String payload,
    String nama, {
    bool toastSukses = false,
  }) async {
    if (_qrisMenyimpan.contains(payload)) return;
    setState(() => _qrisMenyimpan.add(payload));
    final ok = await simpanQrisKeGaleri(payload, nama);
    if (!mounted) return;
    setState(() {
      _qrisMenyimpan.remove(payload);
      if (ok) _qrisTersimpan.add(payload);
    });
    if (!ok) {
      message(context, const AppFailure('Gagal menyimpan QRIS'));
    } else if (toastSukses) {
      message(
        context,
        const AppFailure('QRIS tersimpan di galeri (Pictures/Kyora)'),
      );
    }
  }

  /// Tombol sekunder kaca ungu lembut (TombolKaca Kotlin): h48, radius 50,
  /// latar aksen 14%, ikon+teks aksen terang 13 bold.
  Widget _tombolDownloadQris(
    String payload,
    String nama, {
    bool toastSukses = false,
  }) {
    final tersimpan = _qrisTersimpan.contains(payload);
    final menyimpan = _qrisMenyimpan.contains(payload);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: menyimpan
          ? null
          : () => _simpanQris(payload, nama, toastSukses: toastSukses),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: K.accent.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(50),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (menyimpan)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  color: K.accent,
                  strokeWidth: 2,
                ),
              )
            else
              Icon(KyoraIcons.download, size: 18, color: K.accent),
            const SizedBox(width: 8),
            Text(
              tersimpan ? 'QRIS Tersimpan di Galeri' : 'Download QRIS',
              style: TextStyle(
                color: K.accent,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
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
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: K.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    for (final (idx, label, icon) in const [
                      (0, 'Paket', KyoraIcons.star),
                      (1, 'Benefit', KyoraIcons.verified),
                      (2, 'Riwayat', KyoraIcons.history),
                    ])
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _tab = idx),
                          child: AnimatedContainer(
                            duration: K.motion,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _tab == idx
                                  ? K.accent.withValues(alpha: .26)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  icon,
                                  size: 14,
                                  color: _tab == idx ? K.text : K.muted,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  label,
                                  style: TextStyle(
                                    color: _tab == idx ? K.text : K.muted,
                                    fontSize: 12,
                                    fontWeight: _tab == idx
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_tab == 1) ...[
                for (final b in _daftarBenefit) _benefitCard(b),
              ] else if (_tab == 0) ...[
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
                if (info.packages.isNotEmpty &&
                    _selected != null &&
                    (info.modeManual ||
                        info.pending ||
                        !info.midtransSiap)) ...[
                  Builder(
                    builder: (_) {
                      final p = info.packages.firstWhere(
                        (e) => e.id == _selected,
                        orElse: () => info.packages.first,
                      );
                      final qr = p.qris.isNotEmpty ? p.qris : info.qris;
                      return Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: K.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Pembayaran QRIS manual',
                              style: TextStyle(
                                color: K.text,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${p.name} · ${_rupiah(p.price)}. Pindai QRIS DANA Business, lalu unggah bukti pembayaran.',
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (qr.isNotEmpty)
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: QrImageView(
                                    data: qr,
                                    version: QrVersions.auto,
                                    size: 210,
                                    backgroundColor: Colors.white,
                                  ),
                                ),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 18),
                                child: Text(
                                  'QRIS belum tersedia. Coba lagi nanti atau hubungi developer.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: K.rose,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            if (qr.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Nominal sudah termasuk di QRIS. Setelah membayar, unggah foto bukti agar pesanan diverifikasi.',
                                style: TextStyle(
                                  color: K.muted,
                                  fontSize: 10.5,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 10),
                              _tombolDownloadQris(
                                qr,
                                'Kyora-QRIS-${p.id}-${p.price}',
                              ),
                            ],
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _busy ? null : () => _unggahBukti(p),
                              icon: Icon(KyoraIcons.image, size: 18),
                              label: Text(
                                _busy
                                    ? 'Mengunggah…'
                                    : 'Unggah bukti pembayaran',
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ] else if (info.midtransSiap) ...[
                  if (_order != null) _orderCard(_order!),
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
                ],
              ] else ...[
                if (info.history.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'Belum ada riwayat transaksi.',
                        style: TextStyle(color: K.muted, fontSize: 12.5),
                      ),
                    ),
                  )
                else ...[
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
                              color:
                                  h.status == 'approved' || h.status == 'paid'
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
          ],
        ),
      ),
    );
  }

  Widget _benefitCard(_BenefitItem b) {
    final open = _expandedBenefit == b.id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expandedBenefit = open ? null : b.id),
      child: AnimatedContainer(
        duration: K.motion,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: open ? K.accent.withValues(alpha: .14) : K.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: K.accent.withValues(alpha: .20),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(b.icon, color: K.accent, size: 19),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.judul,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        b.ringkas,
                        style: const TextStyle(color: K.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  open ? KyoraIcons.keyboardArrowDown : KyoraIcons.chevronRight,
                  color: K.muted,
                  size: 18,
                ),
              ],
            ),
            if (open) ...[
              const SizedBox(height: 10),
              Text(
                b.detail,
                style: const TextStyle(
                  color: K.secondaryText,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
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
          const SizedBox(height: 10),
          Center(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: order.qrString,
                version: QrVersions.auto,
                size: 210,
                backgroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pindai QRIS di atas dengan e-wallet atau mobile banking. Premium aktif otomatis setelah pembayaran masuk.',
            style: TextStyle(color: K.muted, fontSize: 10.5, height: 1.4),
          ),
          const SizedBox(height: 10),
          _tombolDownloadQris(
            order.qrString,
            'Kyora-QRIS-${order.packageId}-${order.amount}',
            toastSukses: true,
          ),
        ] else if (order.qrUrl.isNotEmpty) ...[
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
