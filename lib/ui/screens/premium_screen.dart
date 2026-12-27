import 'dart:async';
import 'dart:math' as math;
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

bool _qrValid(String payload) {
  if (payload.trim().isEmpty) return false;
  return _qrValidCache.putIfAbsent(payload, () {
    try {
      QrPainter(data: payload, version: QrVersions.auto);
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// Ujung terang gradien emas banner/reward (skill §2.3 contoh reward:
/// `#F5B301` → `#FBBF24`, teks onPremium lolos di kedua ujung).
const Color _emasTerang = Color(0xFFFBBF24);

/// Chip status makna: tint + ikon + kata (tidak warna saja, skill §2.2).
Widget _chipStatus(String label, IconData ikon, Color makna) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  decoration: BoxDecoration(
    color: makna.withValues(alpha: .16),
    borderRadius: BorderRadius.circular(K.radiusPil),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(ikon, size: 13, color: K.teksMakna(makna)),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: K.teksMakna(makna),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  ),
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
      if (order.status == 'paid') {
        setState(() => _lunas = order);
        await _load();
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
        appBar: AppBar(title: const Text('Kyora Premium')),
        // Latar + glow fondasi (KyoraBackdrop di main); paywall §11
        // menonjol lewat banner emas, daftar tetap tenang.
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              K.paddingLayar(MediaQuery.sizeOf(context).width),
              4,
              K.paddingLayar(MediaQuery.sizeOf(context).width),
              K.ruangBawahAman,
            ),
            children: [
              if (_loading && info == null)
                // Skeleton segeometri konten: banner + tab + grup paket.
                Column(
                  children: [
                    KyoraSkeleton(height: 88, radius: K.radiusKartu),
                    const SizedBox(height: 12),
                    KyoraSkeleton(height: 48, radius: K.radiusPil),
                    const SizedBox(height: 12),
                    for (var i = 0; i < 3; i++) ...[
                      KyoraSkeleton(height: 56, radius: K.radiusBaris),
                      const SizedBox(height: 8),
                    ],
                  ],
                )
              else if (_error != null && info == null)
                StatusPanel(title: _error!, onRetry: _load)
              else if (info != null) ...[
                _bannerPremium(info),
                const SizedBox(height: 14),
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

  /// Banner reward color block gradien emas (skill §2.3/§11): teks
  /// onPremium di kedua ujung gradien. Aktif = status + sisa waktu,
  /// belum aktif = satu pesan promo pendek; daftar di bawahnya tenang.
  Widget _bannerPremium(PremiumInfo info) {
    final sisa = info.active ? _sisaPremium(info.until, _kini) : null;
    final paket = info.packageName.isEmpty ? 'Premium' : info.packageName;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [K.premium, _emasTerang]),
        borderRadius: BorderRadius.circular(K.radiusKartu),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: K.onPremium.withValues(alpha: .14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              info.active ? KyoraIcons.checkCircle : KyoraIcons.star,
              color: K.onPremium,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.active
                      ? 'Premium Aktif · ${sisa ?? 'habis'}'
                      : 'Kyora Premium',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.onPremium,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  info.active
                      ? 'Paket $paket · berlaku hingga ${_tanggal(info.until)}. '
                            'Beli lagi, durasi ditambah tanpa menghapus sisa.'
                      : '3× XP, centang biru, dan bonus Kyrstal di tiap paket.',
                  style: const TextStyle(
                    color: K.onPremium,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tab dalam fondasi (skill §9): trek surface1, terpilih surface3.
  Widget _tabBar(PremiumInfo info) {
    final tabs = _tabsUntuk(info);
    return KyoraTabDalam(
      label: [for (final t in tabs) t.label],
      terpilih: math.max(0, tabs.indexOf(_tab)),
      onPilih: (i) => setState(() => _tab = tabs[i]),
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
                    color: i <= posisi ? K.accent : K.divider,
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
                      color: i <= posisi ? K.accent : K.surface2,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: i < posisi
                        ? Icon(
                            KyoraIcons.checkCircle,
                            color: K.onAccent,
                            size: 16,
                          )
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: i <= posisi ? K.onAccent : K.textMuted,
                              fontSize: 12.5,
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
                      color: i == posisi ? K.textPrimary : K.textMuted,
                      fontSize: 11,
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

  /// Tombol utama fondasi: accent/onAccent solid, min 48, spinner saat
  /// memuat tanpa mengubah lebar (skill §7.1).
  Widget _tombolUtama(
    String teks, {
    required VoidCallback? onTap,
    bool loading = false,
  }) =>
      KyoraTombol(label: teks, onTap: onTap, memuat: loading, lebarPenuh: true);

  /// Tombol sekunder fondasi: surface2/textPrimary (Download/Kembali).
  Widget _tombolKaca(
    String teks, {
    IconData? icon,
    required VoidCallback? onTap,
    bool loading = false,
  }) => KyoraTombol(
    label: teks,
    ikon: icon,
    jenis: KyoraJenisTombol.sekunder,
    onTap: onTap,
    memuat: loading,
    lebarPenuh: true,
  );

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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'QRIS belum tersedia. Coba lagi nanti.',
          textAlign: TextAlign.center,
          style: TextStyle(color: K.dangerText, fontSize: 11.5),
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
            errorStateBuilder: (context, error) => SizedBox(
              width: 230,
              height: 230,
              child: Center(
                child: Text(
                  'QRIS belum tersedia. Coba lagi nanti.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: K.dangerText, fontSize: 11.5),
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
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: KyoraTeks.judulSeksi,
  );

  Widget _isiPaket(PremiumInfo info) {
    // Manual hanya bila server memang mode manual / ada bukti menunggu
    // review. Dulu `!midtransSiap` ikut masuk manual, jadi saat Midtrans
    // belum siap pengguna disodori QRIS manual + unggah bukti yang salah.
    if (info.modeManual || info.pending) return _alurManual(info);
    return _alurMidtrans(info);
  }

  /// Rencana paywall = card list rows §8 (skill §11): satu grup,
  /// divider antarbaris, terpilih accentTint + centang, harga tabular.
  Widget _daftarPaket(PremiumInfo info) {
    final terpilih = _paketTerpilih(info);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KyoraListGroup(
          jarakBawah: 8,
          baris: [for (final p in info.packages) _barisPaket(p)],
        ),
        if (terpilih != null)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Setara ${_rupiah(terpilih.durationDays > 0 ? (terpilih.price * 30 / terpilih.durationDays).round() : terpilih.price)}/bln · '
                'durasi ditumpuk jika perpanjang',
                style: KyoraTeks.caption.copyWith(
                  fontFeatures: KyoraTeks.fiturAngkaTabular,
                ),
              ),
              KyoraTombol(
                label: 'Detail benefit',
                jenis: KyoraJenisTombol.teks,
                onTap: () => setState(() => _tab = _TabPremium.benefit),
              ),
            ],
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  KyoraListRow _barisPaket(PremiumPackage p) {
    final terpilih = _selected == p.id;
    final hemat = p.durationDays >= 360;
    final bonus = p.bonusKyrstal >= 0 ? p.bonusKyrstal : 0;
    return KyoraListRow(
      judul: p.name,
      subjudul:
          '${p.durationDays} hari · 3× EXP · +${_angka(bonus)} Kyrstal'
          '${hemat ? ' · Paling hemat' : ''}',
      ikon: KyoraIcons.star,
      warnaIkon: terpilih ? K.premiumText : K.textSecondary,
      jenis: KyoraJenisBaris.aksi,
      terpilih: terpilih,
      onTap: () => setState(() => _selected = p.id),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 128),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (p.discountPercent > 0 && p.normalPrice > p.price)
                  Text(
                    '-${p.discountPercent}% · ${_rupiah(p.normalPrice)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: K.successText,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.lineThrough,
                      fontFeatures: KyoraTeks.fiturAngkaTabular,
                    ),
                  ),
                Text(
                  _rupiah(p.price),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: KyoraTeks.angka.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (terpilih) ...[
            const SizedBox(width: 8),
            Icon(KyoraIcons.checkCircle, size: 20, color: K.accentText),
          ],
        ],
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
            KyoraBannerRingkas(
              ikon: KyoraIcons.info,
              judul: _midtransError!,
              warna: K.danger,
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
    return KyoraSurface(
      level: KyoraSurfaceLevel.surface1,
      borderRadius: BorderRadius.circular(K.radiusKartu),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: K.success,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              KyoraIcons.checkCircle,
              color: K.onSuccess,
              size: 30,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Pembayaran berhasil!',
            textAlign: TextAlign.center,
            style: KyoraTeks.judulSeksi,
          ),
          const SizedBox(height: 8),
          Text(
            'Premium ${order.packageName} (${_rupiah(order.amount)}) sudah aktif otomatis.',
            textAlign: TextAlign.center,
            style: KyoraTeks.caption.copyWith(
              fontSize: 12,
              fontFeatures: KyoraTeks.fiturAngkaTabular,
            ),
          ),
          if (sampai > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Berlaku sampai ${_tanggal(sampai)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: K.successText,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFeatures: KyoraTeks.fiturAngkaTabular,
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
    final warnaWaktu = habis
        ? K.danger
        : mendesak
        ? K.warning
        : K.info;
    return KyoraSurface(
      level: KyoraSurfaceLevel.surface1,
      borderRadius: BorderRadius.circular(K.radiusKartu),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Paket ${order.packageName} (${order.durationDays} hari)',
                    style: KyoraTeks.judulBaris.copyWith(fontSize: 13),
                  ),
                  Text(
                    _rupiah(order.amount),
                    style: KyoraTeks.angka.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              _chipStatus(
                habis ? 'Kedaluwarsa' : 'Berlaku ${_menitDetik(sisaDetik)}',
                KyoraIcons.info,
                warnaWaktu,
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(50),
            child: LinearProgressIndicator(
              value: (sisaDetik / totalDetik).clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: K.surface3,
              color: warnaWaktu,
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
            const KyoraBannerRingkas(
              ikon: KyoraIcons.info,
              judul: 'QRIS kedaluwarsa',
              pesan: 'QRIS ini tidak bisa dibayar lagi.',
              warna: K.danger,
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
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Menunggu pembayaran… Premium aktif otomatis begitu masuk.',
                    style: TextStyle(color: K.textMuted, fontSize: 11.5),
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
            Text(
              'Cara bayar:',
              style: KyoraTeks.judulBaris.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              '1. Buka e-wallet atau mobile banking yang mendukung QRIS.',
              style: TextStyle(color: K.textMuted, fontSize: 11),
            ),
            Text(
              '2. Scan QR di atas (atau unggah dari galeri setelah Download QRIS). Nominal ${_rupiah(order.amount)} terisi otomatis.',
              style: TextStyle(color: K.textMuted, fontSize: 11),
            ),
            Text(
              '3. Selesai bayar, halaman ini berubah sendiri — tidak perlu unggah bukti.',
              style: TextStyle(color: K.textMuted, fontSize: 11),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: KyoraTombol(
                label: 'Cek status pembayaran',
                jenis: KyoraJenisTombol.teks,
                onTap: _periksaOrder,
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
                KyoraBannerRingkas(
                  ikon: KyoraIcons.close,
                  judul: 'Pembayaran terakhir ditolak',
                  pesan:
                      'Paket ${info.lastRejected!.packageName} · ${_rupiah(info.lastRejected!.amount)}'
                      '${info.lastRejected!.rejectionReason.isEmpty ? '' : ' · ${info.lastRejected!.rejectionReason}'}',
                  warna: K.danger,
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

  Widget _kartuDatarManual(List<Widget> isi) => KyoraSurface(
    level: KyoraSurfaceLevel.surface1,
    borderRadius: BorderRadius.circular(K.radiusKartu),
    padding: const EdgeInsets.all(16),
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

  Widget _judulManual(String teks) =>
      Text(teks, textAlign: TextAlign.center, style: KyoraTeks.judulPopup);

  Widget _ketManual(String teks, {Color? warna}) => Text(
    teks,
    textAlign: TextAlign.center,
    style: TextStyle(color: warna ?? K.textMuted, fontSize: 12),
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
                errorBuilder: (context, error, stack) => SizedBox(
                  height: 120,
                  child: Center(
                    child: Text(
                      'Gambar bukti tidak bisa ditampilkan.',
                      style: TextStyle(color: K.dangerText, fontSize: 12),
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
          KyoraKolom(
            controller: _catatan,
            hint: 'Catatan (opsional): nama pengirim, jam transfer',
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
        const KyoraBannerRingkas(
          ikon: KyoraIcons.info,
          judul: 'Menunggu peninjauan',
          pesan: 'Premium aktif otomatis setelah bukti disetujui.',
          warna: K.info,
        ),
        const SizedBox(height: 10),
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

  /// Benefit = daftar §8 polos satu grup (skill §11 paywall): ikon 20,
  /// judul + ringkas, chevron berputar; ketuk membuka detail di dalam
  /// baris yang sama. Tanpa grid/kotak bertint per item.
  Widget _isiBenefit() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _judulBagian('Benefit Kyora Premium'),
        const SizedBox(height: 2),
        Text(
          'Ketuk setiap item untuk melihat detail keuntungannya.',
          style: TextStyle(color: K.textMuted, fontSize: 11.5),
        ),
        const SizedBox(height: 10),
        KyoraListGroup(
          jarakBawah: 8,
          baris: [for (final b in _daftarBenefit) _barisBenefit(b)],
        ),
        Text(
          'Semua paket punya benefit yang sama. Beda hanya di harga, durasi aktif, dan total EXP.',
          style: TextStyle(color: K.textMuted, fontSize: 11, height: 1.35),
        ),
        const SizedBox(height: 16),
        _tombolUtama(
          'Pilih Paket Sekarang',
          onTap: () => setState(() => _tab = _TabPremium.paket),
        ),
      ],
    );
  }

  KyoraListRow _barisBenefit(_BenefitItem b) {
    final terbuka = _expandedBenefit == b.id;
    return KyoraListRow(
      judul: b.judul,
      subjudul: b.ringkas,
      ikon: b.icon,
      warnaIkon: terbuka ? K.accentText : K.textSecondary,
      jenis: KyoraJenisBaris.aksi,
      onTap: () => setState(() => _expandedBenefit = terbuka ? null : b.id),
      trailing: AnimatedRotation(
        turns: terbuka ? .25 : 0,
        duration: K.motionStandar,
        child: Icon(
          KyoraIcons.chevronRight,
          size: 18,
          color: terbuka ? K.accentText : K.textMuted,
        ),
      ),
      anak: terbuka
          ? Text(b.detail, style: KyoraTeks.bodyKecil.copyWith(height: 1.45))
          : null,
    );
  }

  Widget _isiRiwayat(PremiumInfo info) {
    if (info.history.isEmpty) {
      return const StatusPanel(
        title: 'Belum ada riwayat transaksi.',
        icon: KyoraIcons.history,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _judulBagian('Riwayat Pembelianmu'),
        const SizedBox(height: 10),
        KyoraListGroup(
          jarakBawah: 0,
          baris: [for (final h in info.history) _barisRiwayat(h)],
        ),
      ],
    );
  }

  /// Satu transaksi riwayat = baris §8: ikon status makna, tanggal di
  /// subjudul, harga tabular + chip status berikon/kata di trailing.
  KyoraListRow _barisRiwayat(PremiumHistory h) {
    final (label, ikon, makna) = switch (h.status) {
      'approved' || 'paid' => ('Disetujui', KyoraIcons.checkCircle, K.success),
      'rejected' || 'failed' => ('Ditolak', KyoraIcons.close, K.danger),
      'expired' => ('Kedaluwarsa', KyoraIcons.info, K.warning),
      _ => ('Diproses', KyoraIcons.info, K.info),
    };
    return KyoraListRow(
      judul: h.packageName,
      subjudul:
          'Diajukan ${_tanggal(h.createdAt)}'
          '${h.decidedAt > 0 ? ' · diputuskan ${_tanggal(h.decidedAt)}' : ''}'
          '${h.status == 'rejected' && h.rejectionReason.isNotEmpty ? ' · ${h.rejectionReason}' : ''}',
      ikon: ikon,
      warnaIkon: K.teksMakna(makna),
      jenis: KyoraJenisBaris.info,
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 124),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              _rupiah(h.amount),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KyoraTeks.angka,
            ),
            const SizedBox(height: 4),
            _chipStatus(label, ikon, makna),
          ],
        ),
      ),
    );
  }
}
