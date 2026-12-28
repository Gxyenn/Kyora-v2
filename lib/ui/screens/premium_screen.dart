import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/config.dart';
import '../../core/qris.dart';
import '../../data/cache_swr.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/premium_etalase.dart';

String _angka(int value) {
  final s = value.abs().toString();
  final out = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return '$out';
}

String _rupiah(int value) => 'Rp${_angka(value)}';

String _tanggal(int ms) {
  if (ms <= 0) return '-';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

/// Cermin `sisaWaktuPremium` Kotlin.
String? _sisaPremium(int sampai, int kini) {
  final detik = (sampai - kini) ~/ 1000;
  if (detik <= 0) return null;
  String dua(int v) => v.toString().padLeft(2, '0');
  return '${detik ~/ 86400} hari ${dua(detik % 86400 ~/ 3600)} jam '
      '${dua(detik % 3600 ~/ 60)} mnt ${dua(detik % 60)} dtk';
}

String _menitDetik(int detik) =>
    '${(detik ~/ 60).toString().padLeft(2, '0')}:'
    '${(detik % 60).toString().padLeft(2, '0')}';

/// Payload QRIS yang tidak muat di QR tidak boleh meledak saat build:
/// `QrValidator` qr_flutter hanya `addData` tanpa cek kapasitas, jadi
/// payload kepanjangan lolos validasi lalu `QrImageView` melempar
/// `QrInputTooLongException` di painter. Coba bangun painter-nya sekalian.
final Map<String, bool> _qrValidCache = {};

/// Payload QRIS bersifat sensitif: cache validasinya hanya memori,
/// dibatasi 16 entri, dan dibuang saat logout/ganti akun.
void _bersihkanCacheQr() => _qrValidCache.clear();

bool _qrValid(String payload) {
  if (payload.trim().isEmpty) return false;
  CacheStatisAkun.daftarkan(_bersihkanCacheQr);
  final hasil = _qrValidCache.putIfAbsent(payload, () {
    try {
      QrPainter(data: payload, version: QrVersions.auto);
      return true;
    } catch (_) {
      return false;
    }
  });
  while (_qrValidCache.length > 16) {
    _qrValidCache.remove(_qrValidCache.keys.first);
  }
  return hasil;
}

/// Kartu datar hairline bahasa visual Kyora (KyoraKartuTipis + garis tipis).
BoxDecoration _kartu({double radius = K.radiusKartu, Color? warna}) =>
    BoxDecoration(
      color: warna ?? K.kartuTipis,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: K.hairlineSoft),
    );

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

/// Halaman Kyora Premium satu alur bersih (tanpa tab Paket/Benefit atau
/// stepper langkah): kartu status aktif, paket terpilih, diskon, pilihan
/// durasi, daftar benefit yang bisa dibuka di bagian bawah, dan bilah bayar
/// mengikuti warna style di Pengaturan.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  PremiumInfo? _info;
  MidtransOrder? _order;
  MidtransOrder? _lunas;
  bool _loading = true, _busy = false;
  String? _error, _selected, _midtransError;
  String? _expandedBenefit = _daftarBenefit.first.id;
  int _langkahManual = 0;
  int _kini = DateTime.now().millisecondsSinceEpoch;
  Timer? _pollOrder;
  Timer? _ticker;
  String? _kedaluwarsaDitangani;
  int _diskonDitangani = 0;
  Uint8List? _buktiBytes;
  final _catatan = TextEditingController();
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
    _ticker?.cancel();
    _catatan.dispose();
    super.dispose();
  }

  PremiumPackage? _paketTerpilih(PremiumInfo info) {
    for (final p in info.packages) {
      if (p.id == _selected) return p;
    }
    return info.packages.isEmpty ? null : info.packages.first;
  }

  Future<void> _load() async {
    if (_info == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final info = await context.read<AppState>().cloud.premiumInfo();
      if (!mounted) return;
      setState(() {
        _kini = DateTime.now().millisecondsSinceEpoch;
        _info = info;
        _loading = false;
        _error = null;
        if (!info.packages.any((p) => p.id == _selected)) {
          _selected = info.packages.isEmpty ? null : info.packages.first.id;
        }
        if (info.pending) _langkahManual = 0;
        final dariServer = info.midtransPending;
        if (dariServer != null) {
          _order = dariServer;
        } else if (_order != null && _order!.status != 'pending') {
          _order = null;
        }
      });
      _sinkronTimer();
    } catch (e) {
      if (!mounted) return;
      if (_info == null) {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
        });
      } else {
        message(context, e);
      }
    }
  }

  /// Poll status Midtrans + detak 1 detik untuk sisa Premium/kedaluwarsa QR.
  void _sinkronTimer() {
    final order = _order;
    final perluPoll = order != null && order.status == 'pending';
    if (perluPoll && _pollOrder == null) {
      _pollOrder = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _periksaOrder(),
      );
    } else if (!perluPoll) {
      _pollOrder?.cancel();
      _pollOrder = null;
    }
    final perluDetak =
        (_info?.active ?? false) ||
        (perluPoll && (order.expiresAt) > 0) ||
        (_info?.packages.any((p) => p.discountUntil > _kini) ?? false);
    if (perluDetak && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _kini = DateTime.now().millisecondsSinceEpoch);
        for (final p in _info?.packages ?? const <PremiumPackage>[]) {
          if (p.discountUntil > _diskonDitangani && p.discountUntil <= _kini) {
            _diskonDitangani = p.discountUntil;
            unawaited(_load());
          }
        }
        final o = _order;
        if (o != null &&
            o.status == 'pending' &&
            o.expiresAt > 0 &&
            _kini >= o.expiresAt &&
            _kedaluwarsaDitangani != o.orderId) {
          _kedaluwarsaDitangani = o.orderId;
          setState(
            () => _midtransError =
                'QRIS kedaluwarsa. Pilih paket untuk membuat QRIS baru.',
          );
          _periksaOrder();
        }
        _sinkronTimer();
      });
    } else if (!perluDetak) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  Future<void> _periksaOrder() async {
    final order = _order;
    if (order == null || !mounted) return;
    try {
      final next = await context.read<AppState>().cloud.premiumMidtransStatus(
        order.orderId,
      );
      if (!mounted) return;
      if (next.status == 'paid') {
        setState(() {
          _lunas = next;
          _order = null;
          _midtransError = null;
        });
        _sinkronTimer();
        await _load();
        if (mounted) {
          unawaited(context.read<AppState>().periksaPopupPremium());
        }
      } else if (next.status != 'pending') {
        setState(() {
          _order = null;
          _midtransError = switch (next.status) {
            'expired' =>
              'QRIS kedaluwarsa. Pilih paket untuk membuat QRIS baru.',
            'failed' => 'Pembayaran gagal atau dibatalkan. Silakan coba lagi.',
            _ => _midtransError,
          };
        });
        _sinkronTimer();
        await _load();
      } else {
        setState(() => _order = next);
        _sinkronTimer();
      }
    } catch (_) {}
  }

  Future<void> _bayar(PremiumPackage p) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _midtransError = null;
      _lunas = null;
    });
    try {
      final order = await context
          .read<AppState>()
          .cloud
          .premiumMidtransCheckout(p.id);
      if (!mounted) return;
      setState(() => _order = order.status == 'pending' ? order : null);
      context.read<AppState>().tandaiPremiumMenunggu();
      if (order.status == 'paid') {
        setState(() => _lunas = order);
        await _load();
        if (mounted) {
          unawaited(context.read<AppState>().periksaPopupPremium());
        }
      }
      _sinkronTimer();
    } catch (e) {
      if (!mounted) return;
      final m = friendlyError(e);
      final maintenance =
          m.trim().isEmpty ||
          m.toLowerCase().contains('midtrans') ||
          m.toLowerCase().contains('qris') ||
          m.toLowerCase().contains('pembayaran');
      setState(
        () => _midtransError = maintenance ? 'Payment sedang maintenance!' : m,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pilihBukti() async {
    if (_busy) return;
    final pick = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (pick == null || !mounted) return;
    final bytes = await pick.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 4 * 1024 * 1024) {
      message(context, const AppFailure('Ukuran bukti maksimal 4 MB.'));
      return;
    }
    setState(() {
      _buktiBytes = Uint8List.fromList(bytes);
    });
  }

  Future<void> _kirimBukti(PremiumPackage p) async {
    final bytes = _buktiBytes;
    if (_busy || bytes == null) return;
    setState(() => _busy = true);
    try {
      final cloud = context.read<AppState>().cloud;
      final mime = bytes.length > 12 && bytes[0] == 0x89 && bytes[1] == 0x50
          ? 'image/png'
          : bytes.length > 12 && bytes[0] == 0x52 && bytes[8] == 0x57
          ? 'image/webp'
          : 'image/jpeg';
      final url = await cloud.uploadMedia(bytes, mime, 'bukti');
      try {
        await cloud.premiumKirimBukti(
          packageId: p.id,
          proofUrl: url,
          catatan: _catatan.text.trim(),
        );
      } catch (_) {
        cloud.hapusDiLatar(url);
        rethrow;
      }
      if (!mounted) return;
      setState(() {
        _buktiBytes = null;
        _catatan.clear();
        _langkahManual = 0;
      });
      message(
        context,
        const AppFailure('Bukti pembayaran terkirim. Menunggu persetujuan.'),
      );
      context.read<AppState>().tandaiPremiumMenunggu();
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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

  void _bukaRiwayat(PremiumInfo info) {
    showSheetHalus<void>(
      context: context,
      backgroundColor: K.sheetSurface,
      showDragHandle: false,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .55,
        minChildSize: .35,
        maxChildSize: .88,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .20),
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _judulBagian('Riwayat Pembelianmu'),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  controller: controller,
                  itemCount: info.history.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _kartuRiwayat(info.history[i]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final nama = context.select<AppState, String>((a) => a.user?.name ?? '');
    final mundurManual = _langkahManual > 0 && !(info?.pending ?? false);
    return ValueListenableBuilder<Aksen>(
      valueListenable: ThemeController.instance,
      builder: (context, _, _) => PopScope(
        canPop: !mundurManual,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && mundurManual) {
            setState(() => _langkahManual -= 1);
          }
        },
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: _kepala(nama),
            actions: [
              if (info != null && info.history.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: 'Riwayat Pembelian',
                    onPressed: () => _bukaRiwayat(info),
                    icon: const Icon(Icons.history_rounded, color: K.text),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: info == null ? null : _bilahBayar(info),
          body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
              children: [
                if (_loading && info == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 56),
                    child: Column(
                      children: [
                        SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: K.accent,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Memuat informasi Premium…',
                          style: TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                else if (_error != null && info == null)
                  StatusPanel(title: _error!, onRetry: _load)
                else if (info != null) ...[
                  if (info.active) ...[
                    _kartuAktif(info),
                    const SizedBox(height: 16),
                  ],
                  _isiUtama(info),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _kepala(String nama) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Kyora Premium'),
          if (nama.isNotEmpty)
            Text(
              'Halo $nama, pilih paket yang pas buatmu',
              style: const TextStyle(color: K.muted, fontSize: 12),
            ),
        ],
      ),
    );
  }

  /// Bilah bayar hanya saat memilih paket.
  Widget? _bilahBayar(PremiumInfo info) {
    final paket = _paketTerpilih(info);
    final manual = info.modeManual || info.pending;
    final memilih = manual
        ? !info.pending && _langkahManual == 0
        : _lunas == null && !_menungguQris;
    if (!memilih || paket == null) return null;
    return BilahBayarPremium(
      paket: paket,
      loading: _busy,
      galat: manual ? null : _midtransError,
      onBayar: () {
        if (manual) {
          setState(() => _langkahManual = 1);
        } else if (info.midtransSiap) {
          _bayar(paket);
        } else {
          setState(
            () => _midtransError =
                'Pembayaran Premium belum aktif. Coba lagi nanti.',
          );
        }
      },
    );
  }

  bool get _menungguQris {
    final o = _order;
    return o != null &&
        o.status == 'pending' &&
        (o.qrString.isNotEmpty || o.qrUrl.isNotEmpty);
  }

  Widget _kartuAktif(PremiumInfo info) {
    final aksen = Color.lerp(K.accent, Colors.white, .24)!;
    final sisa = _sisaPremium(info.until, _kini);
    final paket = info.packageName.isEmpty ? 'Premium' : info.packageName;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: K.accent.withValues(alpha: .35)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(K.action.withValues(alpha: .20), K.sheetSurface),
            Color.alphaBlend(K.accent.withValues(alpha: .08), K.sheetSurface),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(KyoraIcons.verified, color: aksen, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Premium Aktif · ${sisa ?? 'habis'}',
                  style: TextStyle(
                    color: aksen,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Paket: $paket · Berlaku hingga ${_tanggal(info.until)}. '
            'Jika membeli lagi, durasi akan ditambahkan tanpa menghapus sisa waktu.',
            style: TextStyle(
              color: K.text.withValues(alpha: .86),
              fontSize: 11.5,
              height: 1.42,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tombolUtama(
    String teks, {
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    final aktif = onTap != null && !loading;
    final warnaTeks = K.action.computeLuminance() > .56
        ? const Color(0xFF14161C)
        : Colors.white;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: aktif ? K.primaryBrush : null,
          color: aktif ? null : Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(50),
        ),
        child: InkWell(
          onTap: aktif ? onTap : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading) ...[
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: warnaTeks,
                      strokeWidth: 2,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    teks,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: aktif || loading ? warnaTeks : K.muted,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tombolKaca(
    String teks, {
    IconData? icon,
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    final aksen = Color.lerp(K.accent, Colors.white, .16)!;
    return Material(
      color: K.accent.withValues(alpha: .14),
      shape: StadiumBorder(
        side: BorderSide(color: K.accent.withValues(alpha: .32)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: loading ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    color: aksen,
                    strokeWidth: 2,
                  ),
                )
              else if (icon != null)
                Icon(icon, size: 18, color: aksen),
              if (loading || icon != null) const SizedBox(width: 8),
              Flexible(
                child: Text(
                  teks,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: aksen,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tombolDownloadQris(
    String payload,
    String nama, {
    bool toastSukses = false,
  }) {
    final tersimpan = _qrisTersimpan.contains(payload);
    return _tombolKaca(
      tersimpan ? 'QRIS Tersimpan di Galeri' : 'Download QRIS',
      icon: KyoraIcons.download,
      loading: _qrisMenyimpan.contains(payload),
      onTap: () => _simpanQris(payload, nama, toastSukses: toastSukses),
    );
  }

  Widget _kotakQr(String payload, {bool redup = false}) {
    if (!_qrValid(payload)) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'QRIS belum tersedia. Coba lagi nanti.',
          textAlign: TextAlign.center,
          style: TextStyle(color: K.rose, fontSize: 11.5),
        ),
      );
    }
    return Center(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Opacity(
          opacity: redup ? .15 : 1,
          child: QrImageView(
            data: payload,
            version: QrVersions.auto,
            size: 230,
            backgroundColor: Colors.white,
            errorStateBuilder: (context, error) => const SizedBox(
              width: 230,
              height: 230,
              child: Center(
                child: Text(
                  'QRIS belum tersedia. Coba lagi nanti.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: K.rose, fontSize: 11.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _judulBagian(String teks) => Text(
    teks,
    style: const TextStyle(
      color: K.text,
      fontSize: 15.5,
      fontWeight: FontWeight.w800,
    ),
  );

  Widget _isiUtama(PremiumInfo info) {
    if (info.modeManual || info.pending) return _alurManual(info);
    return _alurMidtrans(info);
  }

  void _pilihPaket(String id) => setState(() => _selected = id);

  Widget _etalase(PremiumInfo info) {
    final paket = _paketTerpilih(info);
    final diskon = [
      for (final p in info.packages)
        if (p.discountPercent > 0 &&
            p.normalPrice > p.price &&
            (p.discountUntil == 0 || p.discountUntil > _kini))
          p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (paket != null) ...[
          KartuPaketDipilih(paket: paket),
          const SizedBox(height: 16),
        ],
        if (diskon.isNotEmpty) ...[
          KartuDiskonPremium(
            paket: diskon,
            kini: _kini,
            terpilih: paket?.id,
            onPilih: _pilihPaket,
          ),
          const SizedBox(height: 18),
        ],
        _judulBagian('Pilih Durasi'),
        const SizedBox(height: 10),
        GridDurasiPremium(
          paket: info.packages,
          terpilih: paket?.id,
          onPilih: _pilihPaket,
        ),
        const SizedBox(height: 24),
        _bagianBenefitBawah(),
      ],
    );
  }

  /// Daftar lengkap Benefit di bagian bawah etalase.
  Widget _bagianBenefitBawah() {
    final aksen = Color.lerp(K.accent, Colors.white, .16)!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: K.accent.withValues(alpha: .22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.accent.withValues(alpha: .18),
                ),
                child: Icon(KyoraIcons.star, color: aksen, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _judulBagian('Benefit Kyora Premium'),
                    const Text(
                      'Ketuk setiap fitur untuk melihat detail keuntungannya.',
                      style: TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: K.accent.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  '${_daftarBenefit.length} fitur',
                  style: TextStyle(
                    color: aksen,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _daftarBenefit.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _barisBenefit(_daftarBenefit[i]),
          ],
          const SizedBox(height: 12),
          const Text(
            'Semua paket punya benefit yang sama. Beda hanya di harga, durasi aktif, dan bonus Kyrstal.',
            style: TextStyle(color: K.muted, fontSize: 11, height: 1.38),
          ),
        ],
      ),
    );
  }

  /// Alur otomatis Midtrans tanpa stepper di atas.
  Widget _alurMidtrans(PremiumInfo info) {
    final order = _order;
    final menunggu =
        order != null &&
            order.status == 'pending' &&
            (order.qrString.isNotEmpty || order.qrUrl.isNotEmpty)
        ? order
        : null;
    if (_lunas != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _judulBagian('Premium Aktif'),
          const SizedBox(height: 10),
          _kartuLunas(_lunas!, info.until),
          const SizedBox(height: 10),
          _tombolUtama('Selesai', onTap: () => setState(() => _lunas = null)),
        ],
      );
    }
    if (menunggu != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _judulBagian('Scan & Bayar'),
          const SizedBox(height: 10),
          _panelQrisMidtrans(info, menunggu),
        ],
      );
    }
    return _etalase(info);
  }

  Widget _kartuLunas(MidtransOrder order, int until) {
    final sampai = order.until > 0 ? order.until : until;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _kartu(radius: 24),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Text(
              '✓',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pembayaran berhasil!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: K.text,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Premium ${order.packageName} (${_rupiah(order.amount)}) sudah aktif otomatis.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: K.muted, fontSize: 12),
          ),
          if (sampai > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Berlaku sampai ${_tanggal(sampai)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: K.accent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _panelQrisMidtrans(PremiumInfo info, MidtransOrder order) {
    final totalDetik = order.expiresAt > order.createdAt
        ? ((order.expiresAt - order.createdAt) ~/ 1000).clamp(60, 3600)
        : 900;
    final sisaDetik = order.expiresAt > 0
        ? math.max(0, (order.expiresAt - _kini) ~/ 1000)
        : totalDetik;
    final habis = order.expiresAt > 0 && sisaDetik <= 0;
    final mendesak = !habis && sisaDetik <= 120;
    final warnaWaktu = habis || mendesak ? const Color(0xFFF87171) : K.accent;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _kartu(radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Paket ${order.packageName} (${order.durationDays} hari)',
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _rupiah(order.amount),
                      style: TextStyle(
                        color: K.accent,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: warnaWaktu.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      habis
                          ? 'Kedaluwarsa'
                          : 'Berlaku ${_menitDetik(sisaDetik)}',
                      maxLines: 1,
                      style: TextStyle(
                        color: warnaWaktu,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(50),
            child: LinearProgressIndicator(
              value: (sisaDetik / totalDetik).clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: .08),
              color: warnaWaktu.withValues(alpha: .75),
            ),
          ),
          const SizedBox(height: 12),
          if (order.qrString.isNotEmpty)
            _kotakQr(order.qrString, redup: habis)
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Poster(
                order.qrUrl,
                height: 230,
                fit: BoxFit.contain,
                label: 'QRIS pembayaran',
              ),
            ),
          const SizedBox(height: 12),
          if (habis) ...[
            const Text(
              'QRIS ini sudah kedaluwarsa dan tidak bisa dibayar lagi.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFF87171), fontSize: 12),
            ),
            const SizedBox(height: 10),
            _tombolUtama(
              'Buat QRIS Baru',
              loading: _busy,
              onTap: () {
                PremiumPackage? paket;
                for (final p in info.packages) {
                  if (p.id == order.packageId) paket = p;
                }
                paket ??= _paketTerpilih(info);
                if (paket != null) _bayar(paket);
              },
            ),
          ] else ...[
            Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: K.accent,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Menunggu pembayaran… Premium aktif otomatis begitu masuk.',
                    style: TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                ),
              ],
            ),
            if (_qrValid(order.qrString)) ...[
              const SizedBox(height: 12),
              _tombolDownloadQris(
                order.qrString,
                'Kyora-QRIS-${order.packageId}-${order.amount}',
                toastSukses: true,
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Cara bayar:',
              style: TextStyle(
                color: K.text,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '1. Buka e-wallet atau mobile banking yang mendukung QRIS.',
              style: TextStyle(color: K.muted, fontSize: 11),
            ),
            Text(
              '2. Scan QR di atas (atau unggah dari galeri setelah Download QRIS). Nominal ${_rupiah(order.amount)} terisi otomatis.',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
            const Text(
              '3. Selesai bayar, halaman ini berubah sendiri — tidak perlu unggah bukti.',
              style: TextStyle(color: K.muted, fontSize: 11),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _periksaOrder,
                child: const Text('Cek status pembayaran'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Alur manual DANA Business tanpa stepper di atas.
  Widget _alurManual(PremiumInfo info) {
    final paket = _paketTerpilih(info);
    final posisi = info.pending ? 3 : (paket == null ? 0 : _langkahManual);
    return switch (posisi) {
      3 => _kartuReview(info),
      1 => _langkahBayarManual(info, paket!),
      2 => _langkahBuktiManual(paket!),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (info.lastRejected != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _kartu(),
              child: Column(
                children: [
                  const Text(
                    'Pembayaran terakhir ditolak',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Paket ${info.lastRejected!.packageName} · ${_rupiah(info.lastRejected!.amount)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                  if (info.lastRejected!.rejectionReason.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      info.lastRejected!.rejectionReason,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.rose, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          _etalase(info),
        ],
      ),
    };
  }

  Widget _kartuDatarManual(List<Widget> isi) => Container(
    padding: const EdgeInsets.all(16),
    decoration: _kartu(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < isi.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          isi[i],
        ],
      ],
    ),
  );

  Widget _judulManual(String teks) => Text(
    teks,
    textAlign: TextAlign.center,
    style: const TextStyle(
      color: K.text,
      fontSize: 15,
      fontWeight: FontWeight.w800,
    ),
  );

  Widget _ketManual(String teks, {Color warna = K.muted}) => Text(
    teks,
    textAlign: TextAlign.center,
    style: TextStyle(color: warna, fontSize: 12),
  );

  Widget _langkahBayarManual(PremiumInfo info, PremiumPackage p) {
    final qr = p.qris.isNotEmpty ? p.qris : info.qris;
    final valid = _qrValid(qr);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kartuDatarManual([
          _judulManual('Scan & Bayar'),
          _ketManual('Paket ${p.name} · ${_rupiah(p.price)}'),
          _kotakQr(qr),
          _ketManual(
            'QRIS DANA Business, tanpa batas waktu. Nominal terisi otomatis.',
          ),
          if (valid) _tombolDownloadQris(qr, 'Kyora-QRIS-${p.id}-${p.price}'),
        ]),
        const SizedBox(height: 10),
        _tombolUtama(
          'Sudah Bayar · Lanjut Upload Bukti',
          onTap: valid ? () => setState(() => _langkahManual = 2) : null,
        ),
        const SizedBox(height: 10),
        _tombolKaca('Kembali', onTap: () => setState(() => _langkahManual = 0)),
      ],
    );
  }

  Widget _langkahBuktiManual(PremiumPackage p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kartuDatarManual([
          _judulManual('Upload Bukti Pembayaran'),
          _ketManual('Wajib diisi. Paket ${p.name} · ${_rupiah(p.price)}'),
          if (_buktiBytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(
                _buktiBytes!,
                height: 280,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) => const SizedBox(
                  height: 120,
                  child: Center(
                    child: Text(
                      'Gambar bukti tidak bisa ditampilkan.',
                      style: TextStyle(color: K.rose, fontSize: 12),
                    ),
                  ),
                ),
              ),
            ),
          _tombolKaca(
            _buktiBytes == null ? 'Pilih Gambar Bukti' : 'Ganti Gambar',
            icon: KyoraIcons.image,
            onTap: _busy ? null : _pilihBukti,
          ),
          TextField(
            controller: _catatan,
            maxLength: 200,
            style: const TextStyle(color: K.text, fontSize: 12.5),
            decoration: InputDecoration(
              hintText: 'Catatan (opsional): nama pengirim, jam transfer',
              hintStyle: const TextStyle(color: K.muted, fontSize: 12),
              counterText: '',
              filled: true,
              fillColor: K.input,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(K.radiusInput),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(K.radiusInput),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(K.radiusInput),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        _tombolUtama(
          _busy ? 'Mengirim bukti…' : 'Kirim Bukti Bayar',
          loading: _busy,
          onTap: _buktiBytes == null ? null : () => _kirimBukti(p),
        ),
        const SizedBox(height: 10),
        _tombolKaca(
          'Kembali',
          onTap: _busy ? null : () => setState(() => _langkahManual = 1),
        ),
      ],
    );
  }

  Widget _kartuReview(PremiumInfo info) {
    final p = info.pendingRequest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kartuDatarManual([
          _judulManual('Sedang ditinjau admin'),
          if (p != null)
            _ketManual('Paket ${p.packageName} · ${_rupiah(p.amount)}'),
          _ketManual('Premium aktif otomatis setelah bukti disetujui.'),
          if (p != null && p.proofUrl.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Poster(
                p.proofUrl,
                height: 220,
                fit: BoxFit.contain,
                label: 'Bukti bayar',
              ),
            ),
        ]),
        const SizedBox(height: 10),
        _tombolKaca('Cek Status', onTap: _load),
      ],
    );
  }

  Widget _barisBenefit(_BenefitItem b) {
    final terbuka = _expandedBenefit == b.id;
    final aksen = Color.lerp(K.accent, Colors.white, .16)!;
    return Semantics(
      button: true,
      expanded: terbuka,
      label: b.judul,
      child: Material(
        color: terbuka
            ? Color.alphaBlend(K.action.withValues(alpha: .16), K.sheetSurface)
            : const Color(0x0AFFFFFF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: terbuka
                ? K.accent.withValues(alpha: .45)
                : const Color(0x14FFFFFF),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _expandedBenefit = terbuka ? null : b.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(b.icon, color: aksen, size: 17),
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
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            b.ringkas,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: terbuka ? .25 : 0,
                      duration: K.motion,
                      child: Icon(
                        KyoraIcons.chevronRight,
                        color: terbuka ? aksen : K.muted,
                        size: 18,
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: K.motion,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !terbuka
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 10, left: 48),
                          child: Text(
                            b.detail,
                            style: TextStyle(
                              color: K.text.withValues(alpha: .90),
                              fontSize: 11.5,
                              height: 1.45,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _kartuRiwayat(PremiumHistory h) {
    final (label, warna) = switch (h.status) {
      'approved' || 'paid' => ('Disetujui', const Color(0xFF4ADE80)),
      'rejected' || 'failed' => ('Ditolak', const Color(0xFFF87171)),
      'expired' => ('Kedaluwarsa', const Color(0xFFF87171)),
      _ => ('Diproses', K.accent),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _kartu(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${h.packageName} · ${_rupiah(h.amount)}',
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: warna.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: warna,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Diajukan: ${_tanggal(h.createdAt)}',
            style: const TextStyle(color: K.muted, fontSize: 11),
          ),
          if (h.decidedAt > 0)
            Text(
              'Diputuskan: ${_tanggal(h.decidedAt)}',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
          if (h.status == 'rejected' && h.rejectionReason.isNotEmpty)
            Text(
              'Alasan: ${h.rejectionReason}',
              style: const TextStyle(color: Color(0xFFF87171), fontSize: 11),
            ),
        ],
      ),
    );
  }
}
