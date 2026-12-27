import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/gacha_banner.dart';
import '../widgets/gacha_ui.dart';
import '../widgets/warna_nama.dart';

/// Toko Kyrstal — gacha Border & Warna Nama, cermin `KyrstalScreen.kt`:
/// tab jenis, kartu saldo, banner beranimasi, tombol summon, popup hasil
/// reveal bertahap, daftar hadiah layar penuh, dan koleksi yang bisa
/// dipasang/dilepas (di Kotlin koleksi ada di Edit Profil; di Flutter belum
/// ada jalur pasang di sana, jadi dipertahankan di layar ini).
class KyrstalScreen extends StatefulWidget {
  const KyrstalScreen({super.key});
  @override
  State<KyrstalScreen> createState() => _KyrstalScreenState();
}

class _KyrstalScreenState extends State<KyrstalScreen> {
  KyrstalInfo? _info;
  String? _galat, _pesan;
  bool _sibuk = false, _mengisi = false, _meledak = false;
  int _tab = 0;
  Color _warnaLedak = const Color(0xFFDAD6FF);

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final info = await context.read<AppState>().cloud.kyrstalInfo();
      if (!mounted) return;
      setState(() {
        _info = info;
        _galat = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _galat = friendlyError(e));
    }
  }

  /// Aksen halaman mengikuti yang sedang dipakai (warna nama / border
  /// terpasang), berpindah halus 500ms seperti `animateColorAsState` Kotlin.
  Color get _aksenTujuan {
    final data = _info;
    if (data == null) return K.accent;
    if (_tab == 1) {
      return katalogWarnaNama[data.warna.terpasang]?.$2.first ??
          const Color(0xFFB07CFF);
    }
    final kode = raritasBorderGacha(data.terpasang.split(',').first);
    return kode == 'basic' || data.terpasang.isEmpty
        ? K.accent
        : warnaRaritasKode(kode);
  }

  Future<void> _tarik(int jumlah) async {
    if (_sibuk) return;
    final untukWarna = _tab == 1;
    setState(() {
      _sibuk = true;
      _pesan = null;
      _mengisi = true;
    });
    // Server dipanggil bersamaan dengan animasi; ledakan menunggu keduanya.
    final permintaan = context.read<AppState>().cloud.kyrstalGacha(
      jumlah,
      warna: untukWarna,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1750));
    try {
      final hasil = await permintaan;
      if (!mounted) return;
      var teratas = 'basic';
      for (final h in hasil.hasil) {
        if (urutanRaritasKode(h.raritas.code) > urutanRaritasKode(teratas)) {
          teratas = h.raritas.code;
        }
      }
      setState(() {
        _warnaLedak = warnaRaritasKode(teratas);
        _meledak = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      setState(() {
        _mengisi = false;
        _meledak = false;
      });
      await _tampilHasil(hasil, warnaNama: untukWarna);
      await _muat();
    } catch (e) {
      if (mounted) {
        setState(() {
          _pesan = friendlyError(e);
          _mengisi = false;
          _meledak = false;
        });
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _tampilHasil(HasilGacha hasil, {required bool warnaNama}) =>
      showDialog<void>(
        context: context,
        builder: (_) => _PopupHasilPersonal(
          hasil: hasil,
          warnaNama: warnaNama,
          aksen: _aksenTujuan,
          nama: _namaSaya,
          avatar: _avatarSaya,
        ),
      );

  String get _namaSaya {
    final nama = context.read<AppState>().user?.name.trim() ?? '';
    return nama.isEmpty ? 'Namamu' : nama;
  }

  String get _avatarSaya => context.read<AppState>().user?.avatar ?? '';

  Future<void> _pasang(String id, {bool warna = false}) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    try {
      final cloud = context.read<AppState>().cloud;
      final terpasang = warna
          ? _info?.warna.terpasang == id
          : _info?.terpasang.split(',').first == id;
      if (warna) {
        await cloud.kyrstalPasangWarna(terpasang ? '' : id);
      } else {
        await cloud.kyrstalPasang(terpasang ? '' : id);
      }
      await _muat();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _sibuk = false);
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
      if (id.isNotEmpty && n > 0) {
        try {
          final (nama, saldo) = await context
              .read<AppState>()
              .cloud
              .kyrstalGift(id, n);
          if (mounted) {
            await _muat();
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
    }
    target.dispose();
    jumlah.dispose();
  }

  void _bukaHadiah() {
    final data = _info;
    if (data == null) return;
    showDialog<void>(
      context: context,
      builder: (_) => _tab == 1
          ? _DaftarHadiahWarna(info: data.warna, nama: _namaSaya)
          : _DaftarHadiahBorder(
              info: data,
              nama: _namaSaya,
              avatar: _avatarSaya,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _info;
    final owner = AppConfig.isOwner(
      context.watch<AppState>().user?.email ?? '',
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(_tab == 1 ? 'Gacha Warna Nama' : 'Gacha Border'),
        actions: [
          if (owner)
            IconButton(
              tooltip: 'Kirim Kyrstal',
              onPressed: _kirimKyrstal,
              icon: const Icon(KyoraIcons.gift, color: K.gold),
            ),
        ],
      ),
      body: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: _aksenTujuan),
        duration: const Duration(milliseconds: 500),
        builder: (context, aksenAnim, _) {
          final aksen = aksenAnim ?? _aksenTujuan;
          return RefreshIndicator(
            onRefresh: _muat,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 120),
              children: [
                TabJenisGacha(
                  pilih: _tab,
                  onPilih: (i) {
                    if (!_sibuk) setState(() => _tab = i);
                  },
                ),
                const SizedBox(height: 12),
                if (data == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      _galat ?? 'Memuat…',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 13),
                    ),
                  )
                else ...[
                  KartuSaldoKyr(
                    saldo: data.saldo,
                    takTerbatas: data.takTerbatas,
                    aksen: aksen,
                    onHadiah: _bukaHadiah,
                  ),
                  const SizedBox(height: 12),
                  if (_tab == 1)
                    BannerGachaWarna(
                      mengisi: _mengisi,
                      meledak: _meledak,
                      warnaLedak: _warnaLedak,
                      nama: _namaSaya,
                    )
                  else
                    BannerGacha(
                      mengisi: _mengisi,
                      meledak: _meledak,
                      warnaLedak: _warnaLedak,
                      aksen: aksen,
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TombolSummon(
                          label: 'Summon 1x',
                          utama: false,
                          harga: data.hargaTarik,
                          bebas: data.takTerbatas,
                          aktif: bisaSummon(
                            saldo: data.saldo,
                            harga: data.hargaTarik,
                            takTerbatas: data.takTerbatas,
                            sibuk: _sibuk,
                          ),
                          aksen: aksen,
                          onClick: () => _tarik(1),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TombolSummon(
                          label: 'Summon 10x',
                          utama: true,
                          harga: data.hargaTarik10,
                          bebas: data.takTerbatas,
                          aktif: bisaSummon(
                            saldo: data.saldo,
                            harga: data.hargaTarik10,
                            takTerbatas: data.takTerbatas,
                            sibuk: _sibuk,
                          ),
                          aksen: aksen,
                          onClick: () => _tarik(10),
                        ),
                      ),
                    ],
                  ),
                  if (!data.takTerbatas && data.saldo < data.hargaTarik)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Kyrstal belum cukup · minimal ${data.hargaTarik}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFFFD98A),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (_pesan != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _pesan!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: aksen,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (_tab == 0)
                    _KoleksiBorder(
                      info: data,
                      aksen: aksen,
                      avatar: _avatarSaya,
                      sibuk: _sibuk,
                      onRefresh: _muat,
                      onPasang: (id) => _pasang(id),
                    )
                  else
                    _KoleksiWarna(
                      info: data.warna,
                      aksen: aksen,
                      nama: _namaSaya,
                      sibuk: _sibuk,
                      onRefresh: _muat,
                      onPasang: (id) => _pasang(id, warna: true),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Popup hasil summon: kartu terbuka satu-satu, jeda per raritas.
// ---------------------------------------------------------------------------

class _PopupHasilPersonal extends StatefulWidget {
  const _PopupHasilPersonal({
    required this.hasil,
    required this.warnaNama,
    required this.aksen,
    required this.nama,
    required this.avatar,
  });
  final HasilGacha hasil;
  final bool warnaNama;
  final Color aksen;
  final String nama, avatar;

  @override
  State<_PopupHasilPersonal> createState() => _PopupHasilPersonalState();
}

class _PopupHasilPersonalState extends State<_PopupHasilPersonal> {
  int _terbuka = 0;

  @override
  void initState() {
    super.initState();
    _bukaBertahap();
  }

  Future<void> _bukaBertahap() async {
    for (var i = 0; i < widget.hasil.hasil.length; i++) {
      if (!mounted) return;
      setState(() => _terbuka = i + 1);
      await Future<void>.delayed(
        jedaRevealPersonal(widget.hasil.hasil[i].raritas.code),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final kolom = widget.hasil.hasil.length == 1 ? 1 : 3;
    final tampil = widget.hasil.hasil.take(_terbuka).toList();
    return PopupGacha(
      judul: 'Hasil Summon',
      aksen: widget.aksen,
      ikon: const IkonKyrstal(ukuran: 46),
      onTutup: () => Navigator.pop(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var awal = 0; awal < tampil.length; awal += kolom)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = awal; i < awal + kolom; i++) ...[
                    if (i > awal) const SizedBox(width: 8),
                    Expanded(
                      child: i < tampil.length
                          ? _KartuHasilPersonal(
                              h: tampil[i],
                              besar: kolom == 1,
                              warnaNama: widget.warnaNama,
                              nama: widget.nama,
                              avatar: widget.avatar,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              widget.warnaNama
                  ? 'Warna tersimpan di koleksi'
                  : 'Border tersimpan di koleksi',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFC9C4F0), fontSize: 11),
            ),
          ),
          TombolPopupGacha(
            label: 'Oke',
            aksen: widget.aksen,
            onClick: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _KartuHasilPersonal extends StatelessWidget {
  const _KartuHasilPersonal({
    required this.h,
    required this.besar,
    required this.warnaNama,
    required this.nama,
    required this.avatar,
  });
  final HasilTarik h;
  final bool besar, warnaNama;
  final String nama, avatar;

  @override
  Widget build(BuildContext context) {
    final warna = warnaRaritasKode(h.raritas.code);
    final gaya = katalogWarnaNama[h.id];
    return KartuHasilGacha(
      warna: warna,
      child: Column(
        children: [
          SizedBox(
            height: besar ? 150 : 62,
            child: Center(
              child: warnaNama
                  ? (gaya == null
                        ? const SizedBox.shrink()
                        : NamaWarna(
                            nama,
                            id: h.id,
                            ukuran: besar ? 28 : 12,
                            berat: FontWeight.w800,
                          ))
                  : FramedAvatar(
                      url: avatar,
                      size: besar ? 92 : 38,
                      frameId: h.id,
                      userId: context.read<AppState>().user?.id ?? '',
                    ),
            ),
          ),
          Text(
            warnaNama ? (gaya?.$1 ?? h.id) : (frameById(h.id)?.name ?? h.id),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: besar ? 18 : 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            h.raritas.label,
            maxLines: 1,
            style: TextStyle(
              color: warna,
              fontSize: besar ? 12 : 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  h.baru
                      ? 'BARU'
                      : h.kembali > 0
                      ? '+${h.kembali}'
                      : 'Kembar',
                  style: TextStyle(
                    color: h.baru ? Colors.white : const Color(0xFFC9C4F0),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (!h.baru && h.kembali > 0) const IkonKyrstal(ukuran: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Koleksi border (IsiKoleksiBorder) & warna nama (IsiKoleksiWarna).
// ---------------------------------------------------------------------------

class _KoleksiBorder extends StatefulWidget {
  const _KoleksiBorder({
    required this.info,
    required this.aksen,
    required this.avatar,
    required this.sibuk,
    required this.onRefresh,
    required this.onPasang,
  });
  final KyrstalInfo info;
  final Color aksen;
  final String avatar;
  final bool sibuk;
  final VoidCallback onRefresh;
  final ValueChanged<String> onPasang;

  @override
  State<_KoleksiBorder> createState() => _KoleksiBorderState();
}

class _KoleksiBorderState extends State<_KoleksiBorder> {
  int _tampil = 30;

  @override
  Widget build(BuildContext context) {
    final punya =
        widget.info.kolam
            .where((b) => b.dimiliki && frameById(b.id) != null)
            .toList()
          ..sort(
            (a, b) => urutanRaritasKode(
              b.raritas.code,
            ).compareTo(urutanRaritasKode(a.raritas.code)),
          );
    final total = gachaFrames.where((f) => !f.id.startsWith('gm')).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeaderKoleksi(
          judul: 'Koleksi Border',
          jumlah: punya.length,
          total: total,
          aksen: widget.aksen,
          onRefresh: widget.onRefresh,
        ),
        if (punya.isEmpty)
          const Text(
            'Belum ada border. Summon untuk mengoleksi border.',
            style: TextStyle(color: K.muted, fontSize: 12),
          )
        else ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Ketuk border untuk memakainya. Ketuk lagi untuk melepas.',
              style: TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ),
          for (var awal = 0; awal < punya.take(_tampil).length; awal += 3)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = awal; i < awal + 3; i++) ...[
                    if (i > awal) const SizedBox(width: 8),
                    Expanded(
                      child: i < punya.take(_tampil).length
                          ? _ubinBorder(punya[i])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          if (punya.length > _tampil)
            GestureDetector(
              onTap: () => setState(() => _tampil += 30),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    'Tampilkan lebih banyak (${punya.length - _tampil})',
                    style: TextStyle(
                      color: widget.aksen,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _ubinBorder(BorderKoleksi b) {
    final dipakai = widget.info.terpasang.split(',').first == b.id;
    return GestureDetector(
      onTap: widget.sibuk ? null : () => widget.onPasang(b.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: dipakai
              ? K.accent.withValues(alpha: .16)
              : const Color(0x0FFFFFFF),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 76,
              child: Center(
                child: FramedAvatar(
                  url: widget.avatar,
                  size: 48,
                  frameId: b.id,
                  userId: context.read<AppState>().user?.id ?? '',
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              frameById(b.id)?.name ?? b.id,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: K.text, fontSize: 11.5),
            ),
            Text(
              b.raritas.label,
              maxLines: 1,
              style: TextStyle(
                color: warnaRaritasKode(b.raritas.code).withValues(alpha: .75),
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KoleksiWarna extends StatefulWidget {
  const _KoleksiWarna({
    required this.info,
    required this.aksen,
    required this.nama,
    required this.sibuk,
    required this.onRefresh,
    required this.onPasang,
  });
  final InfoWarna info;
  final Color aksen;
  final String nama;
  final bool sibuk;
  final VoidCallback onRefresh;
  final ValueChanged<String> onPasang;

  @override
  State<_KoleksiWarna> createState() => _KoleksiWarnaState();
}

class _KoleksiWarnaState extends State<_KoleksiWarna> {
  String? _filter;
  int _tampil = 30;

  @override
  Widget build(BuildContext context) {
    final punya = widget.info.kolam.where((w) => w.dimiliki).toList()
      ..sort(
        (a, b) => urutanRaritasKode(
          b.raritas.code,
        ).compareTo(urutanRaritasKode(a.raritas.code)),
      );
    final tingkat = <String>[];
    for (final w in punya) {
      if (!tingkat.contains(w.raritas.code)) tingkat.add(w.raritas.code);
    }
    final tersaring = punya
        .where((w) => _filter == null || w.raritas.code == _filter)
        .toList();
    final aktif = katalogWarnaNama[widget.info.terpasang];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeaderKoleksi(
          judul: 'Koleksi Warna Nama',
          jumlah: punya.length,
          total: katalogWarnaNama.length,
          aksen: widget.aksen,
          onRefresh: widget.onRefresh,
        ),
        // Pratinjau nama sendiri dengan warna terpasang (kacaWarna Kotlin).
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0x1AFFFFFF),
            gradient: aktif == null
                ? null
                : RadialGradient(
                    colors: [
                      aktif.$2.first.withValues(alpha: .12),
                      Colors.transparent,
                    ],
                    radius: 1.2,
                  ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              if (aktif != null) ...[
                NamaWarna(
                  widget.nama,
                  id: widget.info.terpasang,
                  ukuran: 18,
                  berat: FontWeight.w800,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${aktif.$1} · '
                    '${labelRaritasKode(raritasWarnaNama(widget.info.terpasang))}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .65),
                      fontSize: 11,
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  widget.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Tanpa warna khusus',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .55),
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (punya.isEmpty)
          const Text(
            'Belum ada warna. Summon untuk mengoleksi warna nama.',
            style: TextStyle(color: K.muted, fontSize: 12),
          )
        else ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Ketuk warna untuk memakainya di namamu (komentar, chat, '
              'profil, dan lainnya). Ketuk lagi untuk melepas.',
              style: TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ),
          if (tingkat.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  _chipFilter('Semua ${punya.length}', null),
                  for (final kode in tingkat) ...[
                    const SizedBox(width: 8),
                    _chipFilter(
                      '${labelRaritasKode(kode)} '
                      '${punya.where((w) => w.raritas.code == kode).length}',
                      kode,
                    ),
                  ],
                ],
              ),
            ),
          for (final w in tersaring.take(_tampil)) _barisWarna(w),
          if (tersaring.length > _tampil)
            GestureDetector(
              onTap: () => setState(() => _tampil += 30),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    'Tampilkan lebih banyak (${tersaring.length - _tampil})',
                    style: TextStyle(
                      color: K.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _chipFilter(String label, String? kode) {
    final pilih = _filter == kode;
    return GestureDetector(
      onTap: () => setState(() {
        _filter = kode;
        _tampil = 30;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: pilih
              ? K.accent.withValues(alpha: .24)
              : const Color(0x0FFFFFFF),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: pilih ? Colors.white : K.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _barisWarna(WarnaKoleksi w) {
    final gaya = katalogWarnaNama[w.id];
    final dipakai = widget.info.terpasang == w.id;
    final tint = warnaRaritasKode(w.raritas.code);
    return GestureDetector(
      onTap: widget.sibuk ? null : () => widget.onPasang(w.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: dipakai
              ? K.accent.withValues(alpha: .16)
              : Colors.white.withValues(alpha: .04),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .06),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: gaya?.$2.first ?? tint,
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: gaya == null
                  ? Text(
                      w.id,
                      maxLines: 1,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: NamaWarna(
                        gaya.$1,
                        id: w.id,
                        ukuran: 13.5,
                        berat: FontWeight.w800,
                      ),
                    ),
            ),
            Text(
              w.raritas.label,
              maxLines: 1,
              style: const TextStyle(color: K.muted, fontSize: 9.5),
            ),
            if (dipakai) ...[
              const SizedBox(width: 8),
              const Text(
                '✓',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Daftar hadiah Border & Warna Nama layar penuh.
// ---------------------------------------------------------------------------

class _DaftarHadiahBorder extends StatefulWidget {
  const _DaftarHadiahBorder({
    required this.info,
    required this.nama,
    required this.avatar,
  });
  final KyrstalInfo info;
  final String nama, avatar;

  @override
  State<_DaftarHadiahBorder> createState() => _DaftarHadiahBorderState();
}

class _DaftarHadiahBorderState extends State<_DaftarHadiahBorder> {
  // Hanya tingkat yang benar-benar punya border; Mythic lama (gm) tidak ikut.
  late final List<String> _tingkatAda = [
    for (final kode in labelRaritasGacha.keys.toList().reversed)
      if (kode != 'imortal' && _hadiah(kode).isNotEmpty) kode,
  ];
  late String _tingkat = _tingkatAda.firstOrNull ?? 'imortal';

  List<AvatarFrameStyle> _hadiah(String kode) => gachaFrames
      .where(
        (f) =>
            raritasBorderGacha(f.id) == kode &&
            (kode != 'mythic' || f.id.startsWith('mh')),
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    final daftar = _hadiah(_tingkat);
    final punya = widget.info.kolam
        .where((b) => b.dimiliki)
        .map((b) => b.id)
        .toSet();
    return LayarHadiahGacha(
      judul: 'Hadiah Gacha',
      latar: const Color(0xFF100F18),
      warnaTutup: const Color(0xFFADA6FF),
      onTutup: () => Navigator.pop(context),
      chips: [
        for (final kode in _tingkatAda)
          ChipTingkatHadiah(
            label: labelRaritasKode(kode),
            warna: warnaRaritasKode(kode),
            pilih: kode == _tingkat,
            onClick: () => setState(() => _tingkat = kode),
          ),
      ],
      subjudul: '${daftar.length} Border · ketuk untuk pratinjau',
      isi: GridView.builder(
        key: ValueKey(_tingkat),
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: .78,
        ),
        itemCount: daftar.length,
        itemBuilder: (_, i) {
          final b = daftar[i];
          final warna = warnaRaritasKode(_tingkat);
          final efek = _tingkat == 'mythic' || _tingkat == 'imortal';
          return GestureDetector(
            onTap: () => _pratinjau(b),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              decoration: BoxDecoration(
                color: warna.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: efek ? 112 : 68,
                    child: Center(
                      child: FramedAvatar(
                        url: widget.avatar,
                        size: 40,
                        frameId: b.id,
                        userId: context.read<AppState>().user?.id ?? '',
                      ),
                    ),
                  ),
                  Text(
                    b.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                  if (punya.contains(b.id))
                    Text(
                      'Dimiliki',
                      style: TextStyle(color: warna, fontSize: 9.5),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _pratinjau(AvatarFrameStyle b) {
    showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: GestureDetector(
          onTap: () => Navigator.pop(d),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: K.sheetSurface,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 300,
                  child: Center(
                    child: FramedAvatar(
                      url: widget.avatar,
                      size: 110,
                      frameId: b.id,
                      userId: context.read<AppState>().user?.id ?? '',
                    ),
                  ),
                ),
                Text(
                  b.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  labelRaritasKode(raritasBorderGacha(b.id)),
                  style: TextStyle(
                    color: warnaRaritasKode(raritasBorderGacha(b.id)),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Ketuk untuk menutup',
                    style: TextStyle(color: K.muted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DaftarHadiahWarna extends StatefulWidget {
  const _DaftarHadiahWarna({required this.info, required this.nama});
  final InfoWarna info;
  final String nama;

  @override
  State<_DaftarHadiahWarna> createState() => _DaftarHadiahWarnaState();
}

class _DaftarHadiahWarnaState extends State<_DaftarHadiahWarna> {
  late final List<String> _tingkatAda = [
    for (final kode in labelRaritasGacha.keys.toList().reversed)
      if (katalogWarnaNama.keys.any((id) => raritasWarnaNama(id) == kode)) kode,
  ];
  late String _tingkat = _tingkatAda.firstOrNull ?? 'basic';

  @override
  Widget build(BuildContext context) {
    final daftar = katalogWarnaNama.entries
        .where((e) => raritasWarnaNama(e.key) == _tingkat)
        .toList();
    final punya = widget.info.kolam
        .where((w) => w.dimiliki)
        .map((w) => w.id)
        .toSet();
    return LayarHadiahGacha(
      judul: 'Hadiah Warna Nama',
      latar: const Color(0xFF100F18),
      warnaTutup: const Color(0xFFADA6FF),
      onTutup: () => Navigator.pop(context),
      chips: [
        for (final kode in _tingkatAda)
          ChipTingkatHadiah(
            label: labelRaritasKode(kode),
            warna: warnaRaritasKode(kode),
            pilih: kode == _tingkat,
            onClick: () => setState(() => _tingkat = kode),
          ),
      ],
      subjudul: '${daftar.length} warna · ketuk untuk pratinjau',
      isi: GridView.builder(
        key: ValueKey(_tingkat),
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: .92,
        ),
        itemCount: daftar.length,
        itemBuilder: (_, i) {
          final g = daftar[i];
          final warna = warnaRaritasKode(_tingkat);
          return GestureDetector(
            onTap: () => _pratinjau(g),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              decoration: BoxDecoration(
                color: warna.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 68,
                    child: Center(
                      child: NamaWarna(
                        widget.nama,
                        id: g.key,
                        ukuran: 13,
                        berat: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    g.value.$1,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                  if (punya.contains(g.key))
                    Text(
                      'Dimiliki',
                      style: TextStyle(color: warna, fontSize: 9.5),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _pratinjau(MapEntry<String, (String, List<Color>)> g) {
    showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: GestureDetector(
          onTap: () => Navigator.pop(d),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: K.sheetSurface,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 160,
                  child: Center(
                    child: NamaWarna(
                      widget.nama,
                      id: g.key,
                      ukuran: 34,
                      berat: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  g.value.$1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  labelRaritasKode(raritasWarnaNama(g.key)),
                  style: TextStyle(
                    color: warnaRaritasKode(raritasWarnaNama(g.key)),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'Ketuk untuk menutup',
                    style: TextStyle(color: K.muted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
