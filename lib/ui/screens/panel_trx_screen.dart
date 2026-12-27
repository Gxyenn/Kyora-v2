import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/qris.dart';
import '../../core/system_controls.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Panel Transaksi — paritas `PanelTrxScreen` (`owner/panel-trx`) di Kotlin:
/// monitoring pelanggan & transaksi Premium (Midtrans/manual), cabut/kurangi Premium,
/// sinkron Midtrans, hapus riwayat, serta kelola paket, hadiah level, dan mode pembayaran.
class PanelTrxScreen extends StatefulWidget {
  const PanelTrxScreen({super.key});
  @override
  State<PanelTrxScreen> createState() => _PanelTrxScreenState();
}

class _PanelTrxScreenState extends State<PanelTrxScreen>
    with WidgetsBindingObserver {
  int _tab = 0; // 0 = Monitoring, 1 = Kelola
  int _sub = 0; // 0 = Pelanggan, 1 = Transaksi, 2 = Review manual
  String _status = 'all';
  final _cariTrx = TextEditingController();
  final _cariSub = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<PremiumHistory> _requests = const [];
  List<PremiumSubscriber> _subs = const [];
  Json? _kelola;
  bool _modeManual = false;
  bool _modeDiketahui = false;
  final Set<String> _terpilih = {};
  Timer? _autoRefresh;
  Timer? _reviewRefresh;
  bool _refreshSenyap = false;
  List<PremiumHistory>? _review;
  String? _reviewError;
  bool _reviewBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    // Monitoring tetap hidup selama panel terbuka (paritas Kotlin: 15 detik).
    _autoRefresh = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _muatSenyap(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoRefresh?.cancel();
    _reviewRefresh?.cancel();
    _cariTrx.dispose();
    _cariSub.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Panel kembali dari latar belakang: muat ulang (ON_RESUME Kotlin).
    if (state == AppLifecycleState.resumed) _muatSenyap();
  }

  /// Muat ulang transaksi + pelanggan (+ antrean review bila tampil) tanpa
  /// spinner, untuk auto-refresh 15 detik dan saat resume.
  Future<void> _muatSenyap() async {
    if (!mounted || _loading || _busy || _refreshSenyap) return;
    _refreshSenyap = true;
    try {
      final cloud = context.read<AppState>().cloud;
      final hasil = await Future.wait([
        cloud.premiumRequests(status: _status, query: _cariTrx.text.trim()),
        cloud.premiumSubscribers(query: _cariSub.text.trim()),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = hasil[0] as List<PremiumHistory>;
        _subs = hasil[1] as List<PremiumSubscriber>;
        _terpilih.removeWhere((id) => !_requests.any((r) => r.id == id));
      });
      if (_sub == 2) await _muatReview();
    } catch (_) {
      // Auto-refresh senyap: kegagalan tidak mengganggu tampilan.
    } finally {
      _refreshSenyap = false;
    }
  }

  /// Antrean Review manual: bukti pending non-Midtrans (paritas ReviewManual).
  Future<void> _muatReview() async {
    try {
      final semua = await context.read<AppState>().cloud.premiumRequests(
        status: 'pending',
      );
      if (!mounted) return;
      setState(() {
        _review = semua
            .where((r) => r.source != 'midtrans' && r.proofUrl.isNotEmpty)
            .toList();
        _reviewError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _reviewError = friendlyError(e));
    }
  }

  void _aturTimerReview() {
    _reviewRefresh?.cancel();
    _reviewRefresh = null;
    if (_sub != 2) return;
    // ReviewManual Kotlin memuat ulang antrean tiap 10 detik.
    _muatReview();
    _reviewRefresh = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _muatReview(),
    );
  }

  void _pilihTab(int tab) {
    setState(() => _tab = tab);
    if (tab != 0) return;
    // Mode pembayaran dicek ulang tiap membuka Monitoring (Kotlin):
    // berubah ke manual -> langsung subtab Review, ke Midtrans -> Pelanggan.
    context
        .read<AppState>()
        .cloud
        .premiumMode()
        .then((manual) {
          if (!mounted || manual == _modeManual) return;
          setState(() {
            _modeManual = manual;
            _sub = manual ? 2 : 0;
          });
          _aturTimerReview();
        })
        .catchError((_) {});
  }

  void _pilihSub(int sub) {
    setState(() => _sub = sub);
    _aturTimerReview();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final cloud = context.read<AppState>().cloud;
    try {
      final hasil = await Future.wait([
        cloud.premiumRequests(status: _status, query: _cariTrx.text.trim()),
        cloud.premiumSubscribers(query: _cariSub.text.trim()),
        cloud.kelolaPremium(),
        cloud.premiumMode(),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = hasil[0] as List<PremiumHistory>;
        _subs = hasil[1] as List<PremiumSubscriber>;
        _kelola = hasil[2] as Json;
        final manual = hasil[3] as bool;
        if (!_modeDiketahui || manual != _modeManual) {
          _sub = manual ? 2 : 0;
        }
        _modeManual = manual;
        _modeDiketahui = true;
        _terpilih.removeWhere((id) => !_requests.any((r) => r.id == id));
        _loading = false;
      });
      _aturTimerReview();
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

  Future<void> _muatUlangMonitoring() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final cloud = context.read<AppState>().cloud;
      final hasil = await Future.wait([
        cloud.premiumRequests(status: _status, query: _cariTrx.text.trim()),
        cloud.premiumSubscribers(query: _cariSub.text.trim()),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = hasil[0] as List<PremiumHistory>;
        _subs = hasil[1] as List<PremiumSubscriber>;
        _terpilih.removeWhere((id) => !_requests.any((r) => r.id == id));
      });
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
        title: Text(
          title,
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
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
    await _run(
      () => cloud.premiumPutuskan(r.id, setuju: setuju, alasan: alasan),
    );
  }

  Future<void> _sinkronMidtrans(PremiumHistory r) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final cloud = context.read<AppState>().cloud;
      final st = await cloud.premiumMidtransSync(
        r.orderId.isEmpty ? r.id : r.orderId,
      );
      if (mounted) {
        message(context, 'Status Midtrans: $st');
        await _muatUlangMonitoring();
      }
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _hapusTerpilih() async {
    if (_terpilih.isEmpty || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Hapus riwayat?'),
        content: Text(
          '${_terpilih.length} riwayat akan dihapus dari Panel Transaksi. '
          'Premium pengguna tidak terpengaruh.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Hapus', style: TextStyle(color: K.rose)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final ids = _terpilih.toList();
    final cloud = context.read<AppState>().cloud;
    await _run(() async {
      await cloud.premiumHapusRiwayat(ids);
      _terpilih.clear();
    });
  }

  Future<void> _cabutPelanggan(PremiumSubscriber sub) async {
    final hari = TextEditingController();
    final alasan = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: Text(
          'Cabut Premium ${sub.name}?',
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Kosongkan hari untuk mencabut penuh. Isi angka untuk mengurangi masa aktif saja.',
              style: TextStyle(color: K.muted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: hari,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Kurangi hari (opsional)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: alasan,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Alasan (dikirim ke pengguna)',
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(hari.text.trim().isEmpty ? 'Cabut' : 'Kurangi'),
          ),
        ],
      ),
    );
    final days = int.tryParse(hari.text.trim()) ?? 0;
    final reason = alasan.text.trim();
    hari.dispose();
    alasan.dispose();
    if (ok != true || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() async {
      final penuh = await cloud.premiumRevoke(
        sub.userId,
        days: days,
        reason: reason,
      );
      if (mounted) {
        message(
          context,
          penuh
              ? 'Premium ${sub.name} dicabut'
              : 'Masa Premium ${sub.name} dikurangi $days hari',
        );
      }
    });
  }

  Future<void> _cabutPremium() async {
    final userId = await _input(title: 'Cabut Premium', label: 'ID pengguna');
    if (userId == null || userId.isEmpty || !mounted) return;
    final alasan = await _input(title: 'Alasan pencabutan', label: 'Opsional');
    if (alasan == null || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() async {
      await cloud.premiumRevoke(userId, reason: alasan);
    });
  }

  Future<void> _editPaket(Json p) async {
    final id = textOf(p['id']);
    final normal = TextEditingController(
      text: '${intOf(p['normal_price'], intOf(p['price']))}',
    );
    final diskon = TextEditingController(
      text: p['discount_active'] == true ? '${intOf(p['price'])}' : '',
    );
    final bonus = TextEditingController(
      text: intOf(p['bonus_kyrstal'], -1) >= 0
          ? '${intOf(p['bonus_kyrstal'])}'
          : '',
    );
    final hari = TextEditingController();
    final jam = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: Text(
          'Atur ${textOf(p['name'], 'Paket')}',
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: normal,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga normal (Rp)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: diskon,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga diskon (kosong = tanpa diskon)',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: hari,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Diskon hari',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: jam,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Jam'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Kosongkan hari & jam untuk mempertahankan batas diskon lama.',
                  style: TextStyle(color: K.muted, fontSize: 11),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: bonus,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Bonus Kyrstal (kosong = bawaan)',
                ),
              ),
            ],
          ),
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
    if (ok != true || !mounted) return;
    final normalInt = int.tryParse(normal.text.trim());
    final diskonInt = diskon.text.trim().isEmpty
        ? null
        : int.tryParse(diskon.text.trim());
    final bonusRaw = bonus.text.trim();
    final bonusInt = bonusRaw.isEmpty ? null : int.tryParse(bonusRaw);
    final hariInt = int.tryParse(hari.text.trim()) ?? 0;
    final jamInt = int.tryParse(jam.text.trim()) ?? 0;
    normal.dispose();
    diskon.dispose();
    bonus.dispose();
    hari.dispose();
    jam.dispose();
    if (normalInt == null || normalInt < 1000 || normalInt > 50000000) {
      if (mounted) message(context, 'Harga normal harus Rp1.000–Rp50.000.000.');
      return;
    }
    if (diskonInt != null && (diskonInt < 1000 || diskonInt >= normalInt)) {
      if (mounted) {
        message(context, 'Harga diskon harus di bawah harga normal.');
      }
      return;
    }
    if (bonusRaw.isNotEmpty && bonusInt == null) {
      if (mounted) message(context, 'Bonus Kyrstal tidak valid.');
      return;
    }
    final sekarang = DateTime.now().millisecondsSinceEpoch;
    var sampai = 0;
    if (diskonInt != null) {
      if (hariInt > 0 || jamInt > 0) {
        sampai = sekarang + (hariInt * 24 + jamInt) * 3600000;
      } else {
        final lama = intOf(p['discount_until']);
        sampai = lama > sekarang ? lama : 0;
      }
    }
    final cloud = context.read<AppState>().cloud;
    await _run(
      () => cloud.simpanKelolaPremium({
        'packages': {
          id: {
            'base_price': normalInt,
            'price': diskonInt,
            'until': sampai,
            'bonus_kyrstal': bonusInt,
          },
        },
      }),
    );
  }

  Future<void> _tambahPaket() async {
    final nama = TextEditingController();
    final hari = TextEditingController();
    final harga = TextEditingController();
    final bonus = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text(
          'Tambah paket',
          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nama,
                maxLength: 32,
                decoration: const InputDecoration(
                  labelText: 'Nama paket',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: hari,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Lama (hari)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: harga,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga (Rp)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: bonus,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Bonus Kyrstal (opsional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
    final namaVal = nama.text.trim();
    final hariVal = int.tryParse(hari.text.trim());
    final hargaVal = int.tryParse(harga.text.trim());
    final bonusRaw = bonus.text.trim();
    final bonusVal = bonusRaw.isEmpty ? null : int.tryParse(bonusRaw);
    nama.dispose();
    hari.dispose();
    harga.dispose();
    bonus.dispose();
    if (ok != true || !mounted) return;
    if (namaVal.isEmpty) {
      message(context, 'Nama paket wajib diisi.');
      return;
    }
    if (hariVal == null || hariVal < 1 || hariVal > 3650) {
      message(context, 'Lama paket harus 1–3650 hari.');
      return;
    }
    if (hargaVal == null || hargaVal < 1000 || hargaVal > 50000000) {
      message(context, 'Harga paket harus Rp1.000–Rp50.000.000.');
      return;
    }
    if (bonusRaw.isNotEmpty && bonusVal == null) {
      message(context, 'Bonus Kyrstal tidak valid.');
      return;
    }
    final cloud = context.read<AppState>().cloud;
    await _run(
      () => cloud.simpanKelolaPremium({
        'add_package': {
          'name': namaVal,
          'duration_days': hariVal,
          'price': hargaVal,
          'bonus_kyrstal': ?bonusVal,
        },
      }),
    );
  }

  Future<void> _hapusPaket(Json p) async {
    final id = textOf(p['id']);
    if (id.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: Text('Hapus ${textOf(p['name'], 'paket')}?'),
        content: const Text(
          'Paket tambahan akan dihapus dari halaman Premium.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Hapus', style: TextStyle(color: K.rose)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final cloud = context.read<AppState>().cloud;
    await _run(() => cloud.simpanKelolaPremium({'delete_package': id}));
  }

  Future<void> _editReward() async {
    final r = objectOf(_kelola?['reward']);
    final kLevel = TextEditingController(
      text: '${intOf(r['kyrstal_per_level'], 0)}',
    );
    final levelGift = TextEditingController(
      text: '${intOf(r['level_per_hari_gift'], 0)}',
    );
    final kGift = TextEditingController(
      text: '${intOf(r['kyrstal_per_level_gift'], 25)}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text(
          'Hadiah level',
          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: kLevel,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Kyrstal per level tonton',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: levelGift,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Level gift per hari',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: kGift,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Kyrstal per level gift',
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
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    final kl = int.tryParse(kLevel.text.trim());
    final lg = int.tryParse(levelGift.text.trim());
    final kg = int.tryParse(kGift.text.trim());
    kLevel.dispose();
    levelGift.dispose();
    kGift.dispose();
    if (ok != true || !mounted) return;
    if (kl == null || kl < 0 || kl > 100000) {
      message(context, 'Kyrstal per level harus 0–100.000.');
      return;
    }
    if (lg == null || lg < 0 || lg > 100) {
      message(context, 'Level gift per hari harus 0–100.');
      return;
    }
    if (kg == null || kg < 0 || kg > 100000) {
      message(context, 'Kyrstal per level gift harus 0–100.000.');
      return;
    }
    final cloud = context.read<AppState>().cloud;
    await _run(
      () => cloud.simpanKelolaPremium({
        'reward': {
          'kyrstal_per_level': kl,
          'level_per_hari_gift': lg,
          'kyrstal_per_level_gift': kg,
        },
      }),
    );
  }

  Future<void> _gantiMode(bool manual) async {
    final cloud = context.read<AppState>().cloud;
    await _run(() async {
      await cloud.premiumMode(baru: manual);
    });
  }

  /// Upload foto QRIS DANA Business dari galeri: decode QR dari gambar
  /// terpilih lalu simpan payload-nya (paritas KartuModeBayar Kotlin).
  Future<void> _uploadFotoQris() async {
    if (_busy) return;
    final pick = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pick == null || !mounted) return;
    final bytes = await pick.readAsBytes();
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final kode = await bacaQrDiLatar(bytes);
      if (!mounted) return;
      if (kode == null) {
        message(
          context,
          const AppFailure(
            'QR tidak terbaca. Pakai foto yang jelas atau crop ke QR-nya.',
          ),
        );
        return;
      }
      final merchant = await context.read<AppState>().cloud.premiumSimpanQris(
        kode,
      );
      if (!mounted) return;
      message(
        context,
        AppFailure(
          'QRIS $merchant tersimpan, nominal dikonversi otomatis per paket.',
        ),
      );
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Putuskan satu bukti di subtab Review, lalu muat ulang antreannya
  /// (paritas ReviewManual.putuskan Kotlin).
  Future<void> _putuskanReview(PremiumHistory r, {required bool setuju}) async {
    var alasan = '';
    if (!setuju) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          backgroundColor: K.sheetSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          title: const Text(
            'Tolak pembayaran?',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          content: TextField(
            controller: ctrl,
            maxLength: 200,
            decoration: const InputDecoration(
              hintText: 'Alasan (opsional)',
              counterText: '',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Tolak'),
            ),
          ],
        ),
      );
      alasan = ctrl.text.trim();
      ctrl.dispose();
      if (ok != true || !mounted) return;
    }
    setState(() => _reviewBusy = true);
    try {
      await context.read<AppState>().cloud.premiumPutuskan(
        r.id,
        setuju: setuju,
        alasan: alasan,
      );
    } catch (e) {
      if (mounted) setState(() => _reviewError = friendlyError(e));
    }
    await _muatReview();
    if (mounted) setState(() => _reviewBusy = false);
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

  String _tanggal(int millis) {
    if (millis <= 0) return '-';
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    String dua(int n) => n.toString().padLeft(2, '0');
    return '${dua(d.day)}/${dua(d.month)}/${d.year}';
  }

  Color _warnaStatus(String s) => switch (s) {
    'approved' || 'paid' || 'settlement' || 'capture' => K.success,
    'rejected' || 'deny' || 'cancel' || 'expire' || 'refund' => K.rose,
    _ => K.gold,
  };

  String _labelStatus(String s) => switch (s) {
    'approved' => 'Disetujui',
    'rejected' => 'Ditolak',
    'pending' => 'Menunggu',
    'paid' || 'settlement' || 'capture' => 'Lunas',
    'expire' => 'Kedaluwarsa',
    'cancel' => 'Dibatalkan',
    'deny' => 'Ditolak',
    'refund' => 'Refund',
    _ => s.isEmpty ? '-' : s,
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
          subtitle:
              'Panel Transaksi hanya dapat diakses oleh pemilik aplikasi.',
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
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 10),
              child: _pil(
                items: const ['Monitoring', 'Kelola'],
                aktif: _tab,
                onPilih: _pilihTab,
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

  Widget _pil({
    required List<String> items,
    required int aktif,
    required ValueChanged<int> onPilih,
  }) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: K.kacaTipis,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      children: [
        for (var i = 0; i < items.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPilih(i),
              child: AnimatedContainer(
                duration: K.motion,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(50),
                  color: aktif == i ? K.kacaKuat : null,
                ),
                child: Text(
                  items[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: aktif == i ? K.text : K.muted,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _kartu({required Widget child}) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: K.kacaTipis,
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );

  Widget _buildMonitoring(double pad) {
    final aktifCount = _subs.where((s) => s.active).length;
    // Sub-tab Monitoring Kotlin: mode manual menaruh Review paling depan.
    final items = _modeManual
        ? const ['Review', 'Pelanggan', 'Transaksi']
        : const ['Pelanggan', 'Transaksi'];
    final aktif = _modeManual ? (_sub + 1) % 3 : _sub;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
          child: Row(
            children: [
              Expanded(child: _stat('Total', '${_subs.length}', K.text)),
              const SizedBox(width: 8),
              Expanded(child: _stat('Aktif', '$aktifCount', K.success)),
              const SizedBox(width: 8),
              Expanded(
                child: _stat(
                  'Kedaluwarsa',
                  '${_subs.length - aktifCount}',
                  K.rose,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
          child: _pil(
            items: items,
            aktif: aktif,
            onPilih: (i) => _pilihSub(_modeManual ? (i + 2) % 3 : i),
          ),
        ),
        Expanded(
          child: switch (_sub) {
            2 => _daftarReview(pad),
            1 => _daftarTransaksi(pad),
            _ => _daftarPelanggan(pad),
          },
        ),
      ],
    );
  }

  /// Subtab Review manual terpisah (paritas ReviewManual Kotlin): kartu
  /// datar radius 20, isi rata tengah, bukti h300, Setujui/Tolak pil.
  Widget _daftarReview(double pad) {
    final list = _review;
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
      children: [
        if (_reviewError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _reviewError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: K.rose, fontSize: 12),
            ),
          ),
        if (list == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Icon(KyoraIcons.verified, color: K.muted, size: 32),
                SizedBox(height: 8),
                Text(
                  'Tidak ada bukti yang menunggu review.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: K.muted, fontSize: 12),
                ),
              ],
            ),
          )
        else
          for (final r in list)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: K.kacaTipis,
                borderRadius: BorderRadius.circular(K.radiusKartu),
              ),
              child: Column(
                children: [
                  Text(
                    r.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${r.packageName} · ${_rupiah(r.amount)} · ${r.durationDays} hari',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                  if (r.note.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      r.note,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Poster(
                    r.proofUrl,
                    height: 300,
                    fit: BoxFit.contain,
                    label: 'Bukti bayar',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _tombolManual(
                          'Setujui',
                          pilih: true,
                          aktif: !_reviewBusy,
                          onTap: () => _putuskanReview(r, setuju: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _tombolManual(
                          'Tolak',
                          pilih: false,
                          aktif: !_reviewBusy,
                          onTap: () => _putuskanReview(r, setuju: false),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
      ],
    );
  }

  /// Tombol pil TombolManual Kotlin: radius 50, padding 16×12, teks putih
  /// 12.5 bold; terpilih = isian aksi, tidak = permukaan kartu.
  Widget _tombolManual(
    String teks, {
    required bool pilih,
    bool aktif = true,
    required VoidCallback onTap,
  }) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: aktif ? onTap : null,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: pilih ? K.aksiIsi.withValues(alpha: aktif ? 1 : .4) : K.surface,
        borderRadius: BorderRadius.circular(50),
      ),
      alignment: Alignment.center,
      child: Text(
        teks,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  Widget _stat(String label, String nilai, Color warna) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
    decoration: BoxDecoration(
      color: K.kacaTipis,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: K.muted, fontSize: 10.5)),
        const SizedBox(height: 2),
        Text(
          nilai,
          style: TextStyle(
            color: warna,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  Widget _daftarPelanggan(double pad) {
    return RefreshIndicator(
      onRefresh: _muatUlangMonitoring,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cariSub,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _muatUlangMonitoring(),
                  decoration: const InputDecoration(
                    hintText: 'Cari pengguna Premium',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _muatUlangMonitoring,
                child: const Text('Cari'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _busy ? null : _cabutPremium,
              icon: const Icon(KyoraIcons.close, size: 16, color: K.rose),
              label: const Text(
                'Cabut lewat ID',
                style: TextStyle(color: K.rose, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (_subs.isEmpty)
            const StatusPanel(
              title: 'Belum ada pelanggan',
              subtitle: 'Pengguna Premium aktif maupun kedaluwarsa belum ada.',
              icon: KyoraIcons.verified,
            )
          else
            for (final s in _subs)
              _kartu(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              if (s.username.isNotEmpty)
                                Text(
                                  '@${s.username}',
                                  style: const TextStyle(
                                    color: K.muted,
                                    fontSize: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (s.active ? K.success : K.rose).withValues(
                              alpha: .16,
                            ),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            s.active ? 'Aktif' : 'Kedaluwarsa',
                            style: TextStyle(
                              color: s.active ? K.success : K.rose,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${s.packageName} · sisa ${s.remainingDays} hari',
                      style: const TextStyle(fontSize: 12, color: K.text),
                    ),
                    Text(
                      'Mulai ${_tanggal(s.startedAt)} · sampai ${_tanggal(s.until)}',
                      style: const TextStyle(fontSize: 11.5, color: K.muted),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _cabutPelanggan(s),
                        child: const Text(
                          'Cabut / kurangi',
                          style: TextStyle(color: K.rose, fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _daftarTransaksi(double pad) {
    return RefreshIndicator(
      onRefresh: _muatUlangMonitoring,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cariTrx,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _muatUlangMonitoring(),
                  decoration: const InputDecoration(
                    hintText: 'Cari nama, paket, atau order',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _muatUlangMonitoring,
                child: const Text('Cari'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final st in const [
                  ('all', 'Semua'),
                  ('pending', 'Menunggu'),
                  ('approved', 'Disetujui'),
                  ('rejected', 'Ditolak'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(st.$2),
                      selected: _status == st.$1,
                      onSelected: (_) {
                        setState(() => _status = st.$1);
                        _muatUlangMonitoring();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (_terpilih.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_terpilih.length} transaksi dipilih',
                    style: const TextStyle(fontSize: 12, color: K.muted),
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : _hapusTerpilih,
                  child: const Text(
                    'Hapus terpilih',
                    style: TextStyle(
                      color: K.rose,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          if (_requests.isEmpty)
            const StatusPanel(
              title: 'Tidak ada transaksi',
              subtitle: 'Belum ada transaksi pada filter ini.',
              icon: KyoraIcons.verified,
            )
          else
            for (final r in _requests)
              _kartu(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Checkbox(
                          value: _terpilih.contains(r.id),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _terpilih.add(r.id);
                            } else {
                              _terpilih.remove(r.id);
                            }
                          }),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              if (r.username.isNotEmpty)
                                Text(
                                  '@${r.username}',
                                  style: const TextStyle(
                                    color: K.muted,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _warnaStatus(
                              r.status,
                            ).withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            _labelStatus(r.status),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _warnaStatus(r.status),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${r.packageName} · ${_rupiah(r.amount)} · ${r.durationDays} hari',
                      style: const TextStyle(fontSize: 12.5, color: K.text),
                    ),
                    Text(
                      '${r.isMidtrans ? 'Midtrans' : 'Manual'} · ${_tanggal(r.createdAt)}'
                      '${r.orderId.isEmpty ? '' : ' · ${r.orderId}'}',
                      style: const TextStyle(fontSize: 11.5, color: K.muted),
                    ),
                    if (r.midtransStatus.isNotEmpty)
                      Text(
                        'Midtrans: ${_labelStatus(r.midtransStatus)}',
                        style: const TextStyle(fontSize: 11.5, color: K.muted),
                      ),
                    if (r.note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Catatan: ${r.note}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: K.muted,
                          ),
                        ),
                      ),
                    if (r.rejectionReason.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Alasan: ${r.rejectionReason}',
                          style: const TextStyle(fontSize: 11.5, color: K.rose),
                        ),
                      ),
                    if (r.revokeNote.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Pencabutan: ${r.revokeNote}',
                          style: const TextStyle(fontSize: 11.5, color: K.rose),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (r.proofUrl.isNotEmpty)
                          OutlinedButton(
                            onPressed: () => SystemControls.openUrl(r.proofUrl),
                            child: const Text('Lihat bukti'),
                          ),
                        if (r.isMidtrans)
                          OutlinedButton(
                            onPressed: _busy ? null : () => _sinkronMidtrans(r),
                            child: const Text('Sinkron Midtrans'),
                          ),
                        if (r.isPending && !r.isMidtrans) ...[
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _putuskan(r, setuju: true),
                            child: const Text('Setujui'),
                          ),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _putuskan(r, setuju: false),
                            child: const Text(
                              'Tolak',
                              style: TextStyle(color: K.rose),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildKelola(double pad, List<Json> paketList) {
    final reward = objectOf(_kelola?['reward']);
    final kLevel = intOf(reward['kyrstal_per_level'], 0);
    final levelGift = intOf(reward['level_per_hari_gift'], 0);
    final kGift = intOf(reward['kyrstal_per_level_gift'], 25);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
        children: [
          // KartuModeBayar Kotlin: pil Midtrans/DANA Business + upload
          // foto QRIS dari galeri saat mode manual.
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: K.kacaTipis,
              borderRadius: BorderRadius.circular(K.radiusKartu),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mode Pembayaran',
                  style: TextStyle(
                    color: K.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _tombolManual(
                        'Midtrans',
                        pilih: !_modeManual,
                        aktif: !_busy,
                        onTap: () => _gantiMode(false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _tombolManual(
                        'DANA Business',
                        pilih: _modeManual,
                        aktif: !_busy,
                        onTap: () => _gantiMode(true),
                      ),
                    ),
                  ],
                ),
                if (_modeManual) ...[
                  const SizedBox(height: 10),
                  _tombolManual(
                    _busy ? 'Memproses…' : 'Upload Foto QRIS DANA Business',
                    pilih: false,
                    aktif: !_busy,
                    onTap: _uploadFotoQris,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Pembayaran manual: setujui bukti di tab Monitoring, bagian Review.',
                    style: TextStyle(color: K.muted, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          _kartu(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(KyoraIcons.star, color: K.gold),
              title: const Text(
                'Hadiah level',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                '$kLevel Kyrstal/level tonton · $levelGift level gift/hari · '
                '$kGift Kyrstal/level gift',
                style: const TextStyle(color: K.muted, fontSize: 12),
              ),
              trailing: const Icon(KyoraIcons.edit, size: 18),
              onTap: _busy ? null : _editReward,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Paket Premium',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: K.text,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _busy ? null : _tambahPaket,
                icon: const Icon(KyoraIcons.plus, size: 18),
                label: const Text('Tambah'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final p in paketList)
            _kartu(
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _busy ? null : () => _editPaket(p),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            textOf(p['name'], 'Paket'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p['discount_active'] == true
                                ? '${_rupiah(intOf(p['price']))} (normal ${_rupiah(intOf(p['normal_price']))})'
                                : _rupiah(intOf(p['price'])),
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            '${intOf(p['duration_days'])} hari'
                            '${intOf(p['bonus_kyrstal'], -1) >= 0 ? ' · bonus ${intOf(p['bonus_kyrstal'])} Kyrstal' : ''}'
                            '${p['custom'] == true ? ' · tambahan' : ''}',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Atur paket',
                    onPressed: _busy ? null : () => _editPaket(p),
                    icon: const Icon(KyoraIcons.edit, size: 18),
                  ),
                  if (p['custom'] == true)
                    IconButton(
                      tooltip: 'Hapus paket',
                      onPressed: _busy ? null : () => _hapusPaket(p),
                      icon: const Icon(
                        KyoraIcons.deleteSweep,
                        size: 18,
                        color: K.rose,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
