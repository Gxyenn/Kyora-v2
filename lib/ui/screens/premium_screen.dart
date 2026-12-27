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
import '../widgets/clan_ui.dart' show Foto, FotoLabel, FotoTekan;
import '../widgets/common.dart';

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
/// `QrInputTooLongException` di painter (layar error di tab Paket).
/// Coba bangun painter-nya sekalian (cermin `bitmapQr` Kotlin -> null).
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
BoxDecoration _kartu({double radius = Foto.radiusKartu, Color? warna}) =>
    BoxDecoration(
      color: warna ?? Foto.kartu,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Foto.garis),
    );

enum _TabPremium {
  paket('Paket'),
  benefit('Benefit'),
  riwayat('Riwayat');

  const _TabPremium(this.label);
  final String label;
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

/// Premium: tab pil kaca Paket/Benefit/Riwayat (Riwayat hanya bila ada
/// riwayat, persis `PremiumScreen` Kotlin), QRIS manual berlangkah,
/// Midtrans otomatis, dan status Premium aktif.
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
  _TabPremium _tab = _TabPremium.paket;
  int _langkahManual = 0;
  int _kini = DateTime.now().millisecondsSinceEpoch;
  Timer? _pollOrder;
  Timer? _ticker;
  String? _kedaluwarsaDitangani;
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

  List<_TabPremium> _tabsUntuk(PremiumInfo info) => [
    _TabPremium.paket,
    _TabPremium.benefit,
    if (info.history.isNotEmpty) _TabPremium.riwayat,
  ];

  PremiumPackage? _paketTerpilih(PremiumInfo info) {
    for (final p in info.packages) {
      if (p.id == _selected) return p;
    }
    return info.packages.isEmpty ? null : info.packages.first;
  }

  Future<void> _load() async {
    // Refresh tidak mengosongkan layar: tab/konten yang sedang dibuka tetap
    // tampil (dulu skeleton menggantikan semuanya, scroll & tab terasa reset).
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
        _info = info;
        _loading = false;
        _error = null;
        if (!info.packages.any((p) => p.id == _selected)) {
          _selected = info.packages.isEmpty ? null : info.packages.first.id;
        }
        if (!_tabsUntuk(info).contains(_tab)) _tab = _TabPremium.paket;
        if (info.pending) _langkahManual = 0;
        // Order dari server yang jadi acuan; order lokal yang baru dibuat
        // dipertahankan sampai server mengakuinya.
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
        (_info?.active ?? false) || (perluPoll && (order.expiresAt) > 0);
    if (perluDetak && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _kini = DateTime.now().millisecondsSinceEpoch);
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
          // Pembayaran lunas: popup Unlock Premium (dialog global).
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
    } catch (_) {
      // Poll berikutnya mencoba lagi; jangan ganggu pengguna tiap 5 detik.
    }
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
      // Pemeriksaan popup dipercepat selama pesanan menunggu bayar;
      // begitu lunas popup Unlock Premium tampil di atas layar ini.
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
      // Galat penyedia pembayaran tidak ditampilkan apa adanya (Kotlin).
      final m = friendlyError(e);
      final maintenance =
          m.trim().isEmpty ||
          m.toLowerCase().contains('midtrans') ||
          m.toLowerCase().contains('qris') ||
          m.toLowerCase().contains('pembayaran');
      setState(
        () => _midtransError = maintenance
            ? 'Pembayaran sedang dalam perawatan!'
            : m,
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
      // Jenis dibaca dari isi berkas: server menolak bila tidak cocok.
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
        // Bukti terunggah tapi pengiriman gagal: jangan jadi media yatim.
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
      // Persetujuan manual bisa datang kapan saja: pemeriksaan popup
      // Unlock Premium dipercepat selama bukti menunggu verifikasi.
      context.read<AppState>().tandaiPremiumMenunggu();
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

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final mundurManual =
        _tab == _TabPremium.paket &&
        _langkahManual > 0 &&
        !(info?.pending ?? false);
    return PopScope(
      canPop: !mundurManual,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && mundurManual) {
          setState(() => _langkahManual -= 1);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text('Kyora Premium', style: Foto.judul(26))),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            // Isi pendek (banner + tab + paket/benefit): bangun sekalian
            // supaya pindah tab tidak melompat dan font besar tetap utuh.
            cacheExtent: 1600,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (_loading && info == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 30,
                        height: 30,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Memuat informasi Premium…',
                        style: TextStyle(color: K.muted, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else if (_error != null && info == null)
                StatusPanel(title: _error!, onRetry: _load)
              else if (info != null) ...[
                // Sudah Premium: kartu aktif di bawah berperan sebagai
                // banner VIP, hero tidak diduplikat.
                if (!info.active) ...[
                  _heroPremium(info),
                  const SizedBox(height: 14),
                ],
                if (info.active) ...[
                  _kartuAktif(info),
                  const SizedBox(height: 14),
                ],
                _tabBar(info),
                const SizedBox(height: 14),
                switch (_tab) {
                  _TabPremium.paket => _isiPaket(info),
                  _TabPremium.benefit => _isiBenefit(),
                  _TabPremium.riwayat => _isiRiwayat(info),
                },
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Banner Premium: gradasi ungu elektrik ke emas, mahkota VIP bercahaya.
  Widget _heroPremium(PremiumInfo info) {
    // Font sistem sangat besar: banner menyusut supaya tab & paket tetap
    // terjangkau tanpa gulir jauh (isi banner ikut mengecil via FittedBox).
    final besar = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    return Container(
      padding: EdgeInsets.all(besar ? 6 : 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(K.action.withValues(alpha: .55), Foto.kartu),
            Color.alphaBlend(K.accent.withValues(alpha: .28), Foto.kartu),
            Color.alphaBlend(K.gold.withValues(alpha: .22), Foto.kartu),
          ],
        ),
        border: Border.all(color: K.gold.withValues(alpha: .45)),
        boxShadow: [
          BoxShadow(
            color: K.action.withValues(alpha: .35),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      // Tinggi tetap + FittedBox: font sistem besar mengecilkan isi banner,
      // bukan mendorong tab/paket keluar layar.
      child: SizedBox(
        height: besar ? 36 : 104,
        child: LayoutBuilder(
          builder: (_, c) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: c.maxWidth,
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFDE68A), K.gold],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: K.gold.withValues(alpha: .55),
                          blurRadius: 22,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.workspace_premium_rounded,
                      color: Color(0xFF1A1426),
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        const FotoLabel('VIP · Kyora Premium', warna: K.gold),
                        Text(
                          'Naik kelas, nonton tanpa batas',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Foto.judul(23),
                        ),
                        Text(
                          '3× EXP · centang biru · bonus Kyrstal',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Foto.meta(12.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _kartuAktif(PremiumInfo info) {
    const hijau = Color(0xFF4ADE80);
    final sisa = _sisaPremium(info.until, _kini);
    final paket = info.packageName.isEmpty ? 'Premium' : info.packageName;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(K.action.withValues(alpha: .30), Foto.kartu),
            Color.alphaBlend(K.gold.withValues(alpha: .18), Foto.kartu),
            Color.alphaBlend(K.success.withValues(alpha: .14), Foto.kartu),
          ],
        ),
        borderRadius: BorderRadius.circular(Foto.radiusKartu),
        border: Border.all(color: K.gold.withValues(alpha: .50)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(KyoraIcons.verified, color: hijau, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Premium Aktif · ${sisa ?? 'habis'}',
                  style: const TextStyle(
                    color: hijau,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Paket: $paket · Berlaku hingga ${_tanggal(info.until)}. '
            'Jika membeli lagi, durasi akan ditambahkan tanpa menghapus sisa waktu.',
            style: TextStyle(
              color: K.text.withValues(alpha: .85),
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  /// Tab berupa kartu terpisah: judul + keterangan, yang terpilih terisi
  /// warna aksen. Tinggi mengikuti isi sehingga aman di font besar.
  Widget _tabBar(PremiumInfo info) {
    final tabs = _tabsUntuk(info);
    String keterangan(_TabPremium tab) {
      switch (tab) {
        case _TabPremium.paket:
          final harga = info.packages.map((p) => p.price).where((h) => h > 0);
          return harga.isEmpty
              ? 'Pilih paket'
              : 'mulai ${_rupiah(harga.reduce(math.min))}';
        case _TabPremium.benefit:
          return '${_daftarBenefit.length} fitur';
        case _TabPremium.riwayat:
          return 'Transaksi';
      }
    }

    return Row(
      spacing: 8,
      children: [
        for (final tab in tabs)
          Expanded(
            child: Semantics(
              button: true,
              selected: tab == _tab,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _tab = tab),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : K.motion,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: tab == _tab ? null : Foto.kartu,
                    gradient: tab == _tab ? K.primaryBrush : null,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: tab == _tab
                          ? Colors.transparent
                          : Colors.white.withValues(alpha: .10),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tab.label,
                          style: TextStyle(
                            color: tab == _tab ? Colors.white : K.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          keterangan(tab),
                          style: TextStyle(
                            color: tab == _tab ? Colors.white70 : K.muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Indikator langkah Kotlin: bulatan nomor/centang + garis penghubung.
  Widget _indikatorLangkah(int posisi, List<String> judul) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < judul.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.only(top: 14, left: 8, right: 8),
                  decoration: BoxDecoration(
                    color: i <= posisi
                        ? K.action
                        : Colors.white.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ),
            Flexible(
              child: Column(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: i <= posisi
                          ? K.action
                          : Colors.white.withValues(alpha: .08),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      i < posisi ? '✓' : '${i + 1}',
                      style: TextStyle(
                        color: i <= posisi ? Colors.white : K.muted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    judul[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: i == posisi ? K.text : K.muted,
                      fontSize: 12,
                      fontWeight: i == posisi
                          ? FontWeight.w800
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Tombol utama pil solid Kotlin (`TombolGlow`): h52, radius 50.
  Widget _tombolUtama(
    String teks, {
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    final aktif = onTap != null && !loading;
    return FotoTekan(
      onTap: aktif ? onTap : null,
      aktif: aktif,
      child: Container(
        decoration: BoxDecoration(
          gradient: aktif ? K.primaryBrush : null,
          color: aktif ? null : Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(50),
          boxShadow: aktif
              ? [
                  BoxShadow(
                    color: K.action.withValues(alpha: .40),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading) ...[
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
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
                    color: aktif || loading ? Colors.white : K.muted,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tombol sekunder kaca aksen lembut (Download QRIS / Kembali).
  Widget _tombolKaca(
    String teks, {
    IconData? icon,
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    return Material(
      color: K.accent.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: loading ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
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
                    color: K.accent,
                    strokeWidth: 2,
                  ),
                )
              else if (icon != null)
                Icon(icon, size: 18, color: K.accent),
              if (loading || icon != null) const SizedBox(width: 8),
              Flexible(
                child: Text(
                  teks,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: K.accent,
                    fontSize: 14,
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

  /// Kotak QR putih; payload rusak/kosong tampil pesan, bukan kotak kosong.
  Widget _kotakQr(String payload, {bool redup = false}) {
    if (!_qrValid(payload)) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'QRIS belum tersedia. Coba lagi nanti.',
          textAlign: TextAlign.center,
          style: TextStyle(color: K.rose, fontSize: 12.5),
        ),
      );
    }
    return Center(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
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
                  style: TextStyle(color: K.rose, fontSize: 12.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _judulBagian(String teks) => Text(teks, style: Foto.nama(19));

  Widget _isiPaket(PremiumInfo info) {
    // Manual hanya bila server memang mode manual / ada bukti menunggu
    // review. Dulu `!midtransSiap` ikut masuk manual, jadi saat Midtrans
    // belum siap pengguna disodori QRIS manual + unggah bukti yang salah.
    if (info.modeManual || info.pending) return _alurManual(info);
    return _alurMidtrans(info);
  }

  Widget _daftarPaket(PremiumInfo info) => Column(
    children: [
      for (final p in info.packages) ...[
        _kartuPaket(p),
        const SizedBox(height: 10),
      ],
    ],
  );

  Widget _kartuPaket(PremiumPackage p) {
    final terpilih = _selected == p.id;
    final hemat = p.durationDays >= 360;
    final bonus = p.bonusKyrstal >= 0 ? p.bonusKyrstal : 0;
    return Semantics(
      button: true,
      selected: terpilih,
      label: 'Paket ${p.name} ${_rupiah(p.price)}',
      child: FotoTekan(
        onTap: () => setState(() => _selected = p.id),
        child: Container(
          decoration: BoxDecoration(
            color: terpilih
                ? Color.alphaBlend(K.action.withValues(alpha: .24), Foto.kartu)
                : Foto.kartu,
            borderRadius: BorderRadius.circular(Foto.radiusKartu),
            border: Border.all(
              color: terpilih
                  ? (hemat ? K.gold : K.accent).withValues(alpha: .70)
                  : Foto.garis,
              width: terpilih ? 1.5 : 1,
            ),
            boxShadow: terpilih
                ? [
                    BoxShadow(
                      color: K.action.withValues(alpha: .30),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: terpilih
                            ? K.action.withValues(alpha: .35)
                            : Colors.white.withValues(alpha: .12),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: AnimatedScale(
                        scale: terpilih ? 1 : 0,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : K.motion,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: K.action,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    p.name,
                                    maxLines: 1,
                                    style: Foto.nama(18),
                                  ),
                                ),
                              ),
                              if (hemat)
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: K.gold,
                                        borderRadius: BorderRadius.circular(50),
                                      ),
                                      child: const Text(
                                        'Paling Hemat',
                                        style: TextStyle(
                                          color: Color(0xFF1A1426),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${p.durationDays} hari · 3× EXP · +${_angka(bonus)} Kyrstal',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12.5,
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (p.discountPercent > 0 &&
                                p.normalPrice > p.price) ...[
                              Wrap(
                                spacing: 6,
                                runSpacing: 2,
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: K.success.withValues(alpha: .20),
                                      borderRadius: BorderRadius.circular(50),
                                    ),
                                    child: Text(
                                      '-${p.discountPercent}%',
                                      style: const TextStyle(
                                        color: Color(0xFF4ADE80),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _rupiah(p.normalPrice),
                                    style: const TextStyle(
                                      color: K.muted,
                                      fontSize: 12,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            Text(
                              _rupiah(p.price),
                              maxLines: 1,
                              style: Foto.angka(
                                22,
                                hemat
                                    ? K.gold
                                    : terpilih
                                    ? K.accent
                                    : K.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  // Bukan Duration.zero: AnimatedSize nol memicu assertion
                  // mutasi layout; 1ms terasa instan untuk reduced motion.
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? const Duration(milliseconds: 1)
                      : K.motion,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !terpilih
                      ? const SizedBox(width: double.infinity)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 12),
                            Container(
                              height: 1,
                              color: Colors.white.withValues(alpha: .10),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Yang kamu dapat di paket ${p.name}:',
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final chip in [
                                  '3× Lipat XP',
                                  'Centang Biru',
                                  'Aktif ${p.durationDays} Hari',
                                  '+${_angka(bonus)} Kyrstal',
                                ])
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: K.accent.withValues(alpha: .22),
                                      borderRadius: BorderRadius.circular(50),
                                    ),
                                    child: Text(
                                      chip,
                                      style: TextStyle(
                                        color: K.accent,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Setara ${_rupiah(p.durationDays > 0 ? (p.price * 30 / p.durationDays).round() : p.price)}/bln · Durasi ditumpuk jika perpanjang',
                                    style: const TextStyle(
                                      color: K.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Material(
                                    color: Colors.transparent,
                                    borderRadius: BorderRadius.circular(50),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => setState(
                                        () => _tab = _TabPremium.benefit,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          'Detail benefit →',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: K.accent,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Alur otomatis Midtrans: Paket → Bayar → Aktif (Kotlin).
  Widget _alurMidtrans(PremiumInfo info) {
    final order = _order;
    final menunggu =
        order != null &&
            order.status == 'pending' &&
            (order.qrString.isNotEmpty || order.qrUrl.isNotEmpty)
        ? order
        : null;
    final posisi = _lunas != null ? 3 : (menunggu != null ? 1 : 0);
    final terpilih = _paketTerpilih(info);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _indikatorLangkah(posisi, const ['Paket', 'Bayar', 'Aktif']),
        const SizedBox(height: 14),
        _judulBagian(
          _lunas != null
              ? 'Premium Aktif'
              : menunggu != null
              ? 'Scan & Bayar'
              : 'Pilih Paket Premium',
        ),
        const SizedBox(height: 10),
        if (_lunas != null) ...[
          _kartuLunas(_lunas!, info.until),
          const SizedBox(height: 10),
          _tombolUtama('Selesai', onTap: () => setState(() => _lunas = null)),
        ] else if (menunggu != null)
          _panelQrisMidtrans(info, menunggu)
        else ...[
          _daftarPaket(info),
          if (_midtransError != null) ...[
            Text(
              _midtransError!,
              style: const TextStyle(color: Color(0xFFF87171), fontSize: 13),
            ),
            const SizedBox(height: 10),
          ],
          _tombolUtama(
            terpilih != null
                ? 'Lanjut Bayar · ${_rupiah(terpilih.price)}'
                : 'Pilih paket terlebih dahulu',
            loading: _busy,
            onTap: terpilih == null
                ? null
                : () {
                    if (info.midtransSiap) {
                      _bayar(terpilih);
                    } else {
                      setState(
                        () => _midtransError =
                            'Pembayaran Premium belum aktif. Coba lagi nanti.',
                      );
                    }
                  },
          ),
        ],
      ],
    );
  }

  Widget _kartuLunas(MidtransOrder order, int until) {
    final sampai = order.until > 0 ? order.until : until;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _kartu(radius: 32),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: K.action, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const Text(
              '✓',
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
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
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Premium ${order.packageName} (${_rupiah(order.amount)}) sudah aktif otomatis.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: K.muted, fontSize: 13),
          ),
          if (sampai > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Berlaku sampai ${_tanggal(sampai)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: K.accent,
                fontSize: 13,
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
      decoration: _kartu(radius: 32),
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
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _rupiah(order.amount),
                      style: TextStyle(
                        color: K.accent,
                        fontSize: 20,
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
                        fontSize: 13,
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
              borderRadius: BorderRadius.circular(28),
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
              style: TextStyle(color: Color(0xFFF87171), fontSize: 13),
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
            const Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Menunggu pembayaran… Premium aktif otomatis begitu masuk.',
                    style: TextStyle(color: K.muted, fontSize: 12.5),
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
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '1. Buka e-wallet atau mobile banking yang mendukung QRIS.',
              style: TextStyle(color: K.muted, fontSize: 12),
            ),
            Text(
              '2. Scan QR di atas (atau unggah dari galeri setelah Download QRIS). Nominal ${_rupiah(order.amount)} terisi otomatis.',
              style: const TextStyle(color: K.muted, fontSize: 12),
            ),
            const Text(
              '3. Selesai bayar, halaman ini berubah sendiri — tidak perlu unggah bukti.',
              style: TextStyle(color: K.muted, fontSize: 12),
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

  /// Alur manual DANA Business: Paket → Bayar → Bukti → Review (Kotlin).
  Widget _alurManual(PremiumInfo info) {
    final paket = _paketTerpilih(info);
    final posisi = info.pending ? 3 : (paket == null ? 0 : _langkahManual);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _indikatorLangkah(posisi, const ['Paket', 'Bayar', 'Bukti', 'Review']),
        const SizedBox(height: 14),
        switch (posisi) {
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
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Paket ${info.lastRejected!.packageName} · ${_rupiah(info.lastRejected!.amount)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: K.muted, fontSize: 13),
                      ),
                      if (info.lastRejected!.rejectionReason.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          info.lastRejected!.rejectionReason,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: K.rose, fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              _daftarPaket(info),
              _tombolUtama(
                paket != null
                    ? 'Lanjut Bayar · ${_rupiah(paket.price)}'
                    : 'Pilih paket terlebih dahulu',
                onTap: paket == null
                    ? null
                    : () => setState(() => _langkahManual = 1),
              ),
            ],
          ),
        },
      ],
    );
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
      fontSize: 17,
      fontWeight: FontWeight.w800,
    ),
  );

  Widget _ketManual(String teks, {Color warna = K.muted}) => Text(
    teks,
    textAlign: TextAlign.center,
    style: TextStyle(color: warna, fontSize: 13),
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
              borderRadius: BorderRadius.circular(28),
              child: Image.memory(
                _buktiBytes!,
                height: 280,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) => const SizedBox(
                  height: 120,
                  child: Center(
                    child: Text(
                      'Gambar bukti tidak bisa ditampilkan.',
                      style: TextStyle(color: K.rose, fontSize: 13),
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
            style: const TextStyle(color: K.text, fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Catatan (opsional): nama pengirim, jam transfer',
              hintStyle: const TextStyle(color: K.muted, fontSize: 13),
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
              borderRadius: BorderRadius.circular(28),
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

  Widget _isiBenefit() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: _kartu(radius: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _judulBagian('Benefit Kyora Premium'),
              const SizedBox(height: 2),
              const Text(
                'Ketuk setiap item untuk melihat detail keuntungannya.',
                style: TextStyle(color: K.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              for (final b in _daftarBenefit) ...[
                _barisBenefit(b),
                const SizedBox(height: 10),
              ],
              const Text(
                'Semua paket punya benefit yang sama. Beda hanya di harga, durasi aktif, dan total EXP.',
                style: TextStyle(color: K.muted, fontSize: 12, height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _tombolUtama(
          'Pilih Paket Sekarang',
          onTap: () => setState(() => _tab = _TabPremium.paket),
        ),
      ],
    );
  }

  Widget _barisBenefit(_BenefitItem b) {
    final terbuka = _expandedBenefit == b.id;
    return Semantics(
      button: true,
      expanded: terbuka,
      label: b.judul,
      child: Material(
        color: Foto.kartu,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _expandedBenefit = terbuka ? null : b.id),
          child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(28)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: K.ikonBrush,
                        boxShadow: [
                          BoxShadow(
                            color: K.action.withValues(alpha: .40),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                      child: Icon(b.icon, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.judul, style: Foto.nama(16)),
                          const SizedBox(height: 1),
                          Text(
                            b.ringkas,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: terbuka ? .25 : 0,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : K.motion,
                      child: Icon(
                        KyoraIcons.chevronRight,
                        color: terbuka ? K.accent : K.muted,
                        size: 18,
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  // Bukan Duration.zero: AnimatedSize nol memicu assertion
                  // mutasi layout; 1ms terasa instan untuk reduced motion.
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? const Duration(milliseconds: 1)
                      : K.motion,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !terbuka
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 10, left: 58),
                          child: Text(
                            b.detail,
                            style: TextStyle(
                              color: K.text.withValues(alpha: .90),
                              fontSize: 12.5,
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

  Widget _isiRiwayat(PremiumInfo info) {
    if (info.history.isEmpty) {
      // Tab Riwayat disembunyikan saat kosong; ini hanya jaga-jaga bila
      // data berubah di tengah jalan.
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            'Belum ada riwayat transaksi.',
            style: TextStyle(color: K.muted, fontSize: 13.5),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _judulBagian('Riwayat Pembelianmu'),
        const SizedBox(height: 10),
        for (final h in info.history) ...[
          _kartuRiwayat(h),
          const SizedBox(height: 10),
        ],
      ],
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
      padding: const EdgeInsets.all(18),
      decoration: _kartu(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${h.packageName} · ${_rupiah(h.amount)}',
                  style: Foto.nama(16),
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
                      color: warna.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: warna,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Diajukan: ${_tanggal(h.createdAt)}',
            style: const TextStyle(color: K.muted, fontSize: 12),
          ),
          if (h.decidedAt > 0)
            Text(
              'Diputuskan: ${_tanggal(h.decidedAt)}',
              style: const TextStyle(color: K.muted, fontSize: 12),
            ),
          if (h.status == 'rejected' && h.rejectionReason.isNotEmpty)
            Text(
              'Alasan: ${h.rejectionReason}',
              style: const TextStyle(color: Color(0xFFF87171), fontSize: 12),
            ),
        ],
      ),
    );
  }
}
