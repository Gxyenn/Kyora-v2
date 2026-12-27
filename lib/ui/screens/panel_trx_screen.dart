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

  /// Popup form fondasi (skill §7.3): permukaan modal, dua tombol
  /// sekunder/utama, isi bisa digulir untuk font besar + keyboard.
  Future<bool?> _dialogForm({
    required String judul,
    required Widget anak,
    String labelKonfirmasi = 'Simpan',
    bool bahaya = false,
    IconData? ikon,
  }) => showKyoraDialog<bool>(
    context,
    judul: judul,
    anak: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 380),
      child: SingleChildScrollView(child: anak),
    ),
    labelKonfirmasi: labelKonfirmasi,
    bahaya: bahaya,
    ikon: ikon,
  );

  Future<String?> _input({
    required String title,
    required String label,
    String initial = '',
    TextInputType? keyboard,
  }) async {
    final ctrl = TextEditingController(text: initial);
    final ok = await _dialogForm(
      judul: title,
      ikon: KyoraIcons.edit,
      anak: KyoraKolom(
        controller: ctrl,
        label: label,
        autofocus: true,
        keyboardType: keyboard,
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
    final ok = await showKyoraDialog<bool>(
      context,
      judul: 'Hapus riwayat?',
      isi:
          '${_terpilih.length} riwayat akan dihapus dari Panel Transaksi. '
          'Premium pengguna tidak terpengaruh.',
      labelKonfirmasi: 'Hapus',
      bahaya: true,
      ikon: KyoraIcons.deleteSweep,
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
    final ok = await _dialogForm(
      judul: 'Cabut Premium ${sub.name}?',
      labelKonfirmasi: 'Cabut',
      bahaya: true,
      ikon: KyoraIcons.lock,
      anak: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kosongkan hari untuk mencabut penuh. Isi angka untuk mengurangi masa aktif saja.',
            style: KyoraTeks.caption.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 12),
          KyoraKolom(
            controller: hari,
            label: 'Kurangi hari (opsional)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: alasan,
            label: 'Alasan (dikirim ke pengguna)',
            maxLength: 200,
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
    final ok = await _dialogForm(
      judul: 'Atur ${textOf(p['name'], 'Paket')}',
      ikon: KyoraIcons.star,
      anak: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KyoraKolom(
            controller: normal,
            label: 'Harga normal (Rp)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: diskon,
            label: 'Harga diskon (kosong = tanpa diskon)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: KyoraKolom(
                  controller: hari,
                  label: 'Diskon hari',
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KyoraKolom(
                  controller: jam,
                  label: 'Jam',
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Kosongkan hari & jam untuk mempertahankan batas diskon lama.',
              style: KyoraTeks.caption.copyWith(fontSize: 11),
            ),
          ),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: bonus,
            label: 'Bonus Kyrstal (kosong = bawaan)',
            keyboardType: TextInputType.number,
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
    final ok = await _dialogForm(
      judul: 'Tambah paket',
      labelKonfirmasi: 'Tambah',
      ikon: KyoraIcons.plus,
      anak: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KyoraKolom(controller: nama, label: 'Nama paket', maxLength: 32),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: hari,
            label: 'Lama (hari)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: harga,
            label: 'Harga (Rp)',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: bonus,
            label: 'Bonus Kyrstal (opsional)',
            keyboardType: TextInputType.number,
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
    final ok = await showKyoraDialog<bool>(
      context,
      judul: 'Hapus ${textOf(p['name'], 'paket')}?',
      isi: 'Paket tambahan akan dihapus dari halaman Premium.',
      labelKonfirmasi: 'Hapus',
      bahaya: true,
      ikon: KyoraIcons.deleteSweep,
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
    final ok = await _dialogForm(
      judul: 'Hadiah level',
      ikon: KyoraIcons.gift,
      anak: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KyoraKolom(
            controller: kLevel,
            label: 'Kyrstal per level tonton',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: levelGift,
            label: 'Level gift per hari',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          KyoraKolom(
            controller: kGift,
            label: 'Kyrstal per level gift',
            keyboardType: TextInputType.number,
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
      final ok = await _dialogForm(
        judul: 'Tolak pembayaran?',
        labelKonfirmasi: 'Tolak',
        bahaya: true,
        ikon: KyoraIcons.close,
        anak: KyoraKolom(
          controller: ctrl,
          hint: 'Alasan (opsional)',
          maxLength: 200,
          autofocus: true,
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
    'rejected' || 'deny' || 'cancel' || 'refund' => K.danger,
    'expire' => K.warning,
    _ => K.warning,
  };

  IconData _ikonStatus(String s) => switch (s) {
    'approved' || 'paid' || 'settlement' || 'capture' => KyoraIcons.checkCircle,
    'rejected' || 'deny' || 'cancel' || 'refund' => KyoraIcons.close,
    _ => KyoraIcons.info,
  };

  /// Chip status makna: tint + ikon + kata (skill §2.2).
  Widget _chipStatus(String label, Color makna, IconData ikon) {
    return Container(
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
  }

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
    final pad = K.paddingLayar(MediaQuery.sizeOf(context).width);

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
          KyoraTombolIkon(
            ikon: KyoraIcons.refresh,
            label: 'Muat ulang',
            ukuran: 40,
            terisi: false,
            onTap: _loading ? null : _load,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 10),
              child: KyoraTabDalam(
                label: const ['Monitoring', 'Kelola'],
                terpilih: _tab,
                onPilih: _pilihTab,
              ),
            ),
            Expanded(
              child: _loading
                  ? ListView(
                      padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
                      children: [
                        for (var i = 0; i < 5; i++) ...[
                          KyoraSkeleton(height: 56, radius: K.radiusBaris),
                          const SizedBox(height: 8),
                        ],
                      ],
                    )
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
              Expanded(child: _stat('Total', '${_subs.length}', null)),
              const SizedBox(width: 8),
              Expanded(child: _stat('Aktif', '$aktifCount', K.success)),
              const SizedBox(width: 8),
              Expanded(
                child: _stat(
                  'Kedaluwarsa',
                  '${_subs.length - aktifCount}',
                  K.warning,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
          child: KyoraTabDalam(
            label: items,
            terpilih: aktif,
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

  /// Statistik ringkas permukaan surface1; angka tabular, warna makna
  /// sebagai teks (kata label tetap ada, tidak warna saja).
  Widget _stat(String label, String nilai, Color? makna) => KyoraSurface(
    level: KyoraSurfaceLevel.surface1,
    borderRadius: BorderRadius.circular(K.radiusBaris),
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KyoraTeks.caption.copyWith(fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          nilai,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KyoraTeks.angka.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: makna == null ? K.textPrimary : K.teksMakna(makna),
          ),
        ),
      ],
    ),
  );

  /// Subtab Review manual: bukti besar di kartu fitur surface1,
  /// Setujui utama / Tolak sekunder (keputusan jelas, skill §7.3).
  Widget _daftarReview(double pad) {
    final list = _review;
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, K.ruangBawahAman),
      children: [
        if (_reviewError != null) ...[
          KyoraBannerRingkas(
            ikon: KyoraIcons.info,
            judul: _reviewError!,
            warna: K.danger,
          ),
          const SizedBox(height: 10),
        ],
        if (list == null)
          Column(
            children: [
              for (var i = 0; i < 3; i++) ...[
                KyoraSkeleton(height: 120, radius: K.radiusKartu),
                const SizedBox(height: 10),
              ],
            ],
          )
        else if (list.isEmpty)
          const StatusPanel(
            title: 'Tidak ada bukti yang menunggu review.',
            icon: KyoraIcons.verified,
          )
        else
          for (final r in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: KyoraSurface(
                level: KyoraSurfaceLevel.surface1,
                borderRadius: BorderRadius.circular(K.radiusKartu),
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      r.name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KyoraTeks.judulPopup,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${r.packageName} · ${_rupiah(r.amount)} · ${r.durationDays} hari',
                      textAlign: TextAlign.center,
                      style: KyoraTeks.caption.copyWith(
                        fontSize: 12,
                        fontFeatures: KyoraTeks.fiturAngkaTabular,
                      ),
                    ),
                    if (r.note.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        r.note,
                        textAlign: TextAlign.center,
                        style: KyoraTeks.bodyKecil,
                      ),
                    ],
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(K.radiusPoster),
                      child: Poster(
                        r.proofUrl,
                        height: 300,
                        fit: BoxFit.contain,
                        label: 'Bukti bayar',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: KyoraTombol(
                            label: 'Setujui',
                            ikon: KyoraIcons.checkCircle,
                            lebarPenuh: true,
                            onTap: _reviewBusy
                                ? null
                                : () => _putuskanReview(r, setuju: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: KyoraTombol(
                            label: 'Tolak',
                            ikon: KyoraIcons.close,
                            jenis: KyoraJenisTombol.sekunder,
                            lebarPenuh: true,
                            onTap: _reviewBusy
                                ? null
                                : () => _putuskanReview(r, setuju: false),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _barisCari(TextEditingController ctrl, String hint) => Row(
    children: [
      Expanded(
        child: KyoraKolom(
          controller: ctrl,
          hint: hint,
          ikonAwal: KyoraIcons.search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _muatUlangMonitoring(),
        ),
      ),
      const SizedBox(width: 8),
      KyoraTombol(label: 'Cari', onTap: _busy ? null : _muatUlangMonitoring),
    ],
  );

  Widget _daftarPelanggan(double pad) {
    return RefreshIndicator(
      onRefresh: _muatUlangMonitoring,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, K.ruangBawahAman),
        children: [
          _barisCari(_cariSub, 'Cari pengguna Premium'),
          const SizedBox(height: 12),
          KyoraListGroup(
            jarakBawah: 12,
            baris: [
              KyoraListRow(
                judul: 'Cabut lewat ID',
                ikon: KyoraIcons.close,
                jenis: KyoraJenisBaris.merusak,
                onTap: _busy ? null : _cabutPremium,
              ),
            ],
          ),
          if (_subs.isEmpty)
            const StatusPanel(
              title: 'Belum ada pelanggan',
              subtitle: 'Pengguna Premium aktif maupun kedaluwarsa belum ada.',
              icon: KyoraIcons.verified,
            )
          else
            KyoraListGroup(
              label: 'Pelanggan Premium',
              jarakBawah: 0,
              baris: [
                for (final s in _subs)
                  KyoraListRow(
                    judul: s.name,
                    subjudul:
                        '${s.username.isEmpty ? '' : '@${s.username} · '}'
                        '${s.packageName} · sisa ${s.remainingDays} hari\n'
                        'Mulai ${_tanggal(s.startedAt)} · sampai ${_tanggal(s.until)}',
                    ikon: s.active ? KyoraIcons.checkCircle : KyoraIcons.info,
                    warnaIkon: s.active ? K.successText : K.warningText,
                    jenis: KyoraJenisBaris.info,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 110),
                          child: _chipStatus(
                            s.active ? 'Aktif' : 'Kedaluwarsa',
                            s.active ? K.success : K.warning,
                            s.active ? KyoraIcons.checkCircle : KyoraIcons.info,
                          ),
                        ),
                        KyoraTombolIkon(
                          ikon: KyoraIcons.close,
                          label: 'Cabut / kurangi ${s.name}',
                          ukuran: 40,
                          ukuranIkon: 18,
                          terisi: false,
                          warnaIkon: K.dangerText,
                          onTap: _busy ? null : () => _cabutPelanggan(s),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _daftarTransaksi(double pad) {
    return RefreshIndicator(
      onRefresh: _muatUlangMonitoring,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, K.ruangBawahAman),
        children: [
          _barisCari(_cariTrx, 'Cari nama, paket, atau order'),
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
                    child: KyoraChip(
                      label: st.$2,
                      terpilih: _status == st.$1,
                      onTap: () {
                        setState(() => _status = st.$1);
                        _muatUlangMonitoring();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (_terpilih.isNotEmpty) ...[
            const SizedBox(height: 10),
            KyoraBannerRingkas(
              ikon: KyoraIcons.checkCircle,
              judul: '${_terpilih.length} transaksi dipilih',
              warna: K.info,
              aksi: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: KyoraTombol(
                  label: 'Hapus terpilih',
                  jenis: KyoraJenisTombol.bahaya,
                  onTap: _busy ? null : _hapusTerpilih,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_requests.isEmpty)
            const StatusPanel(
              title: 'Tidak ada transaksi',
              subtitle: 'Belum ada transaksi pada filter ini.',
              icon: KyoraIcons.verified,
            )
          else
            KyoraListGroup(
              label: 'Transaksi',
              jarakBawah: 0,
              baris: [
                for (final r in _requests)
                  KyoraListRow(
                    judul: r.name,
                    subjudul:
                        '${r.packageName} · ${_rupiah(r.amount)} · ${r.durationDays} hari\n'
                        '${r.isMidtrans ? 'Midtrans' : 'Manual'} · ${_tanggal(r.createdAt)}',
                    leading: Checkbox(
                      value: _terpilih.contains(r.id),
                      activeColor: K.accent,
                      checkColor: K.onAccent,
                      visualDensity: VisualDensity.compact,
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _terpilih.add(r.id);
                        } else {
                          _terpilih.remove(r.id);
                        }
                      }),
                    ),
                    leadingLebar: 40,
                    jenis: KyoraJenisBaris.aksi,
                    terpilih: _terpilih.contains(r.id),
                    onTap: () => _detailTransaksi(r),
                    trailing: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 118),
                      child: _chipStatus(
                        _labelStatus(r.status),
                        _warnaStatus(r.status),
                        _ikonStatus(r.status),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Detail transaksi: sheet modal fondasi, info §8, aksi di bawah.
  void _detailTransaksi(PremiumHistory r) {
    KyoraListRow info(String judul, String nilai, IconData ikon) =>
        KyoraListRow(
          judul: judul,
          ikon: ikon,
          jenis: KyoraJenisBaris.info,
          nilai: nilai,
        );
    showKyoraSheet<void>(
      context,
      tinggiMaks: 0.75,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KyoraSheetHeader(
            judul: r.name,
            subjudul: r.username.isEmpty ? null : '@${r.username}',
            ikon: KyoraIcons.verified,
            onClose: () => Navigator.pop(sheet),
          ),
          KyoraListGroup(
            jarakBawah: 12,
            baris: [
              KyoraListRow(
                judul: 'Status',
                ikon: _ikonStatus(r.status),
                warnaIkon: K.teksMakna(_warnaStatus(r.status)),
                jenis: KyoraJenisBaris.info,
                trailing: _chipStatus(
                  _labelStatus(r.status),
                  _warnaStatus(r.status),
                  _ikonStatus(r.status),
                ),
              ),
              info('Paket', r.packageName, KyoraIcons.star),
              info('Nominal', _rupiah(r.amount), KyoraIcons.shop),
              info('Durasi', '${r.durationDays} hari', KyoraIcons.history),
              info(
                'Sumber',
                r.isMidtrans ? 'Midtrans' : 'Manual',
                KyoraIcons.info,
              ),
              info('Tanggal', _tanggal(r.createdAt), KyoraIcons.calendarMonth),
              if (r.orderId.isNotEmpty)
                KyoraListRow(
                  judul: 'Order',
                  subjudul: r.orderId,
                  ikon: KyoraIcons.info,
                  jenis: KyoraJenisBaris.info,
                ),
              if (r.midtransStatus.isNotEmpty)
                info(
                  'Midtrans',
                  _labelStatus(r.midtransStatus),
                  KyoraIcons.refresh,
                ),
              if (r.note.isNotEmpty)
                KyoraListRow(
                  judul: 'Catatan',
                  subjudul: r.note,
                  ikon: KyoraIcons.comment,
                  jenis: KyoraJenisBaris.info,
                ),
              if (r.rejectionReason.isNotEmpty)
                KyoraListRow(
                  judul: 'Alasan penolakan',
                  subjudul: r.rejectionReason,
                  ikon: KyoraIcons.close,
                  warnaIkon: K.dangerText,
                  jenis: KyoraJenisBaris.info,
                ),
              if (r.revokeNote.isNotEmpty)
                KyoraListRow(
                  judul: 'Pencabutan',
                  subjudul: r.revokeNote,
                  ikon: KyoraIcons.lock,
                  warnaIkon: K.dangerText,
                  jenis: KyoraJenisBaris.info,
                ),
            ],
          ),
          if (r.proofUrl.isNotEmpty) ...[
            KyoraTombol(
              label: 'Lihat bukti',
              ikon: KyoraIcons.image,
              jenis: KyoraJenisTombol.sekunder,
              lebarPenuh: true,
              onTap: () => SystemControls.openUrl(r.proofUrl),
            ),
            const SizedBox(height: 8),
          ],
          if (r.isMidtrans) ...[
            KyoraTombol(
              label: 'Sinkron Midtrans',
              ikon: KyoraIcons.refresh,
              jenis: KyoraJenisTombol.sekunder,
              lebarPenuh: true,
              onTap: _busy
                  ? null
                  : () {
                      Navigator.pop(sheet);
                      _sinkronMidtrans(r);
                    },
            ),
            const SizedBox(height: 8),
          ],
          if (r.isPending && !r.isMidtrans)
            Row(
              children: [
                Expanded(
                  child: KyoraTombol(
                    label: 'Setujui',
                    ikon: KyoraIcons.checkCircle,
                    lebarPenuh: true,
                    onTap: _busy
                        ? null
                        : () {
                            Navigator.pop(sheet);
                            _putuskan(r, setuju: true);
                          },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: KyoraTombol(
                    label: 'Tolak',
                    ikon: KyoraIcons.close,
                    jenis: KyoraJenisTombol.sekunder,
                    lebarPenuh: true,
                    onTap: _busy
                        ? null
                        : () {
                            Navigator.pop(sheet);
                            _putuskan(r, setuju: false);
                          },
                  ),
                ),
              ],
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
        padding: EdgeInsets.fromLTRB(pad, 0, pad, K.ruangBawahAman),
        children: [
          // Mode pembayaran = pilihan §8: terpilih accentTint + centang.
          KyoraListGroup(
            label: 'Mode Pembayaran',
            jarakBawah: 8,
            baris: [
              KyoraListRow(
                judul: 'Midtrans',
                subjudul: 'Otomatis, Premium aktif begitu pembayaran masuk',
                ikon: KyoraIcons.shop,
                jenis: KyoraJenisBaris.aksi,
                terpilih: !_modeManual,
                onTap: _busy ? null : () => _gantiMode(false),
                trailing: !_modeManual
                    ? Icon(
                        KyoraIcons.checkCircle,
                        size: 20,
                        color: K.accentText,
                      )
                    : null,
              ),
              KyoraListRow(
                judul: 'DANA Business',
                subjudul: 'Manual, bukti pembayaran ditinjau admin',
                ikon: KyoraIcons.image,
                jenis: KyoraJenisBaris.aksi,
                terpilih: _modeManual,
                onTap: _busy ? null : () => _gantiMode(true),
                trailing: _modeManual
                    ? Icon(
                        KyoraIcons.checkCircle,
                        size: 20,
                        color: K.accentText,
                      )
                    : null,
              ),
              if (_modeManual)
                KyoraListRow(
                  judul: _busy
                      ? 'Memproses…'
                      : 'Upload Foto QRIS DANA Business',
                  ikon: KyoraIcons.image,
                  jenis: KyoraJenisBaris.aksi,
                  onTap: _busy ? null : _uploadFotoQris,
                ),
            ],
          ),
          if (_modeManual) ...[
            Text(
              'Pembayaran manual: setujui bukti di tab Monitoring, bagian Review.',
              style: KyoraTeks.caption.copyWith(fontSize: 11),
            ),
            const SizedBox(height: 16),
          ],
          KyoraListGroup(
            label: 'Hadiah',
            baris: [
              KyoraListRow(
                judul: 'Hadiah level',
                subjudul:
                    '$kLevel Kyrstal/level tonton · $levelGift level gift/hari · '
                    '$kGift Kyrstal/level gift',
                ikon: KyoraIcons.gift,
                warnaIkon: K.premiumText,
                jenis: KyoraJenisBaris.navigasi,
                onTap: _busy ? null : _editReward,
              ),
            ],
          ),
          KyoraListGroup(
            label: 'Paket Premium',
            jarakBawah: 0,
            baris: [
              for (final p in paketList)
                KyoraListRow(
                  judul: textOf(p['name'], 'Paket'),
                  subjudul:
                      '${p['discount_active'] == true ? '${_rupiah(intOf(p['price']))} (normal ${_rupiah(intOf(p['normal_price']))})' : _rupiah(intOf(p['price']))}'
                      ' · ${intOf(p['duration_days'])} hari'
                      '${intOf(p['bonus_kyrstal'], -1) >= 0 ? ' · bonus ${intOf(p['bonus_kyrstal'])} Kyrstal' : ''}'
                      '${p['custom'] == true ? ' · tambahan' : ''}',
                  ikon: KyoraIcons.star,
                  warnaIkon: K.premiumText,
                  jenis: KyoraJenisBaris.aksi,
                  onTap: _busy ? null : () => _editPaket(p),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KyoraTombolIkon(
                        ikon: KyoraIcons.edit,
                        label: 'Atur paket',
                        ukuran: 40,
                        ukuranIkon: 18,
                        terisi: false,
                        onTap: _busy ? null : () => _editPaket(p),
                      ),
                      if (p['custom'] == true)
                        KyoraTombolIkon(
                          ikon: KyoraIcons.deleteSweep,
                          label: 'Hapus paket',
                          ukuran: 40,
                          ukuranIkon: 18,
                          terisi: false,
                          warnaIkon: K.dangerText,
                          onTap: _busy ? null : () => _hapusPaket(p),
                        ),
                    ],
                  ),
                ),
              KyoraListRow(
                judul: 'Tambah paket',
                ikon: KyoraIcons.plus,
                jenis: KyoraJenisBaris.aksi,
                onTap: _busy ? null : _tambahPaket,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
