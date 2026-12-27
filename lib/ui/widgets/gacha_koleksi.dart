import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/extra_models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import 'avatar_frame.dart';
import 'clan_ui.dart' show Foto, FotoTekan, warnaHexClan;
import 'gacha_ui.dart';
import 'warna_nama.dart';

/// Koleksi hasil gacha personal untuk **Edit Profil** — satu-satunya tempat
/// border/warna nama dipasang/dilepas, persis Kotlin (`IsiKoleksiBorder` di
/// `KoleksiBorder.kt`, `IsiKoleksiWarnaProfil`/`IsiKoleksiWarna` di
/// `GachaWarnaNama.kt`). Layar gacha sendiri tidak menampilkan koleksi.
/// Perubahan berlaku seketika tanpa tombol Simpan.

const _idImortal = 'gi001';

/// Ketuk kenyal (`ketukKenyal` Kotlin): mengecil ke 0.92 saat ditekan lalu
/// memantul kembali (spring MediumBouncy/Medium).
class KetukKenyal extends StatefulWidget {
  const KetukKenyal({
    super.key,
    this.aktif = true,
    required this.onKetuk,
    required this.child,
  });
  final bool aktif;
  final VoidCallback onKetuk;
  final Widget child;

  @override
  State<KetukKenyal> createState() => _KetukKenyalState();
}

class _KetukKenyalState extends State<KetukKenyal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  bool _ditekan = false;

  void _animasi(double tujuan) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = tujuan;
      return;
    }
    _c.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: 900, ratio: .85),
        _c.value,
        tujuan,
        0,
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: widget.aktif
        ? (_) {
            _ditekan = true;
            _animasi(.97);
          }
        : null,
    onTapUp: widget.aktif
        ? (_) {
            _ditekan = false;
            _animasi(1);
            widget.onKetuk();
          }
        : null,
    onTapCancel: widget.aktif
        ? () {
            if (_ditekan) {
              _ditekan = false;
              _animasi(1);
            }
          }
        : null,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.scale(scale: _c.value, child: child),
      child: widget.child,
    ),
  );
}

// ---------------------------------------------------------------------------
// Koleksi Border (IsiKoleksiBorder) + editor warna Imortal.
// ---------------------------------------------------------------------------

class KoleksiBorderGacha extends StatefulWidget {
  const KoleksiBorderGacha({
    super.key,
    this.infoAwal,
    this.kodeAktif,
    this.onDipasang,
  });

  /// Info yang sudah dimuat pemanggil (test/pratinjau); `null` = muat sendiri
  /// dari `/kyrstal` seperti Kotlin.
  final KyrstalInfo? infoAwal;

  /// Bingkai terpasang menurut pemanggil; `null` = pakai jawaban server.
  final String? kodeAktif;
  final ValueChanged<String>? onDipasang;

  @override
  State<KoleksiBorderGacha> createState() => _KoleksiBorderGachaState();
}

class _KoleksiBorderGachaState extends State<KoleksiBorderGacha> {
  KyrstalInfo? _info;
  String _terpasang = '';
  String? _pesan = 'Memuat…';
  bool _sibuk = false;
  int _tampil = 30;
  late List<Color> _warnaImortal = _bawaanImortal;

  List<Color> get _bawaanImortal => frameById(_idImortal)?.colors ?? const [];

  @override
  void initState() {
    super.initState();
    _terpasang = widget.kodeAktif ?? '';
    final awal = widget.infoAwal;
    if (awal != null) {
      _terapkan(awal);
    } else {
      _muat();
    }
  }

  @override
  void didUpdateWidget(KoleksiBorderGacha old) {
    super.didUpdateWidget(old);
    if (widget.kodeAktif != null && widget.kodeAktif != old.kodeAktif) {
      _terpasang = widget.kodeAktif!;
    }
  }

  void _terapkan(KyrstalInfo info) {
    _info = info;
    if (widget.kodeAktif == null) _terpasang = info.terpasang;
    _pesan = null;
    final kustom = warnaKustomImortal(_terpasang);
    if (kustom != null) _warnaImortal = kustom;
  }

  Future<void> _muat() async {
    try {
      final info = await context.read<AppState>().cloud.kyrstalInfo();
      if (!mounted) return;
      setState(() => _terapkan(info));
    } catch (e) {
      if (!mounted) return;
      setState(() => _pesan = friendlyError(e));
    }
  }

  Future<void> _pasang(String tujuan, {List<String>? hex}) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    try {
      final kode = await context.read<AppState>().pasangBorderGacha(
        tujuan,
        warnaHex: hex,
      );
      if (!mounted) return;
      setState(() {
        _terpasang = kode;
        _pesan = null;
      });
      widget.onDipasang?.call(kode);
    } catch (e) {
      if (mounted) setState(() => _pesan = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    // Paling langka di atas; border lama tanpa gambar tidak ditampilkan.
    final punya =
        (info?.kolam
                  .where((b) => b.dimiliki && frameById(b.id) != null)
                  .toList() ??
              <BorderKoleksi>[])
          ..sort(
            (a, b) => urutanRaritasKode(
              b.raritas.code,
            ).compareTo(urutanRaritasKode(a.raritas.code)),
          );
    final tampil = punya.take(_tampil).toList();
    final imortalDipakai =
        _terpasang.split(',').first == _idImortal &&
        punya.any((b) => b.id == _idImortal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (info != null && punya.isEmpty)
          const Text(
            'Belum ada border. Summon untuk mengoleksi border.',
            style: TextStyle(color: K.muted, fontSize: 13),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: imortalDipakai
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _EditorWarnaImortal(
                    warna: _warnaImortal,
                    bawaan: _bawaanImortal,
                    tersimpan: warnaKustomImortal(_terpasang) ?? _bawaanImortal,
                    sibuk: _sibuk,
                    onUbah: (w) => setState(() => _warnaImortal = w),
                    onSimpan: (hex) => _pasang(_idImortal, hex: hex),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        for (var awal = 0; awal < tampil.length; awal += 3)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = awal; i < awal + 3; i++) ...[
                  if (i > awal) const SizedBox(width: 8),
                  Expanded(
                    child: i < tampil.length
                        ? _ubin(tampil[i])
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
                  style: const TextStyle(
                    color: Color(0xFF7052E8),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        if (_pesan != null)
          Text(_pesan!, style: const TextStyle(color: K.muted, fontSize: 13)),
      ],
    );
  }

  Widget _ubin(BorderKoleksi b) {
    final dipakai = _terpasang.split(',').first == b.id;
    final ubin = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: dipakai
            ? Color.alphaBlend(K.accent.withValues(alpha: .22), Foto.kartu)
            : Foto.kartu,
        borderRadius: BorderRadius.circular(Foto.radiusDalam),
        border: Border.all(
          color: dipakai
              ? K.accent.withValues(alpha: .65)
              : warnaRaritasKode(b.raritas.code).withValues(alpha: .35),
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 76,
            child: Center(
              child: FramedAvatar(
                url: context.read<AppState>().user?.avatar ?? '',
                size: 56,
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
            style: const TextStyle(
              color: K.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            b.raritas.label.toUpperCase(),
            maxLines: 1,
            style: TextStyle(
              color: warnaRaritasKode(b.raritas.code),
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
    return KetukKenyal(
      aktif: !_sibuk,
      onKetuk: () {
        final tujuan = dipakai ? '' : b.id;
        // Imortal dipasang bersama warna kustomnya bila diubah dari bawaan.
        final hex =
            tujuan == _idImortal && !_warnaSama(_warnaImortal, _bawaanImortal)
            ? [for (final c in _warnaImortal) hexWarnaGacha(c)]
            : null;
        _pasang(tujuan, hex: hex);
      },
      child: dipakai ? KilapAnime(sudut: 16, child: ubin) : ubin,
    );
  }
}

bool _warnaSama(List<Color> a, List<Color> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Hex 6 digit huruf besar tanpa `#` (`hexWarna` Kotlin).
String hexWarnaGacha(Color c) =>
    (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

/// Warna kustom Imortal dari kode `gi001,w=RRGGBB-...`; `null` bila tidak
/// ada/tidak valid (`warnaKustomDari` Kotlin).
List<Color>? warnaKustomImortal(String kode) {
  for (final token in kode.toLowerCase().split(',')) {
    final t = token.trim();
    if (!t.startsWith('w=')) continue;
    final hex = t.substring(2).split('-');
    if (hex.length != 4) return null;
    final nilai = [for (final h in hex) int.tryParse(h, radix: 16)];
    if (nilai.contains(null)) return null;
    return [for (final v in nilai) Color(0xFF000000 | v!)];
  }
  return null;
}

const _labelWarnaImortal = [
  'Inti cahaya',
  'Sayap tengah',
  'Sayap luar',
  'Kilau',
];
const _paletWarnaImortal = [
  Color(0xFFFFFFFF),
  Color(0xFFFDE68A),
  Color(0xFFFBBF24),
  Color(0xFFFB923C),
  Color(0xFFF87171),
  Color(0xFFF472B6),
  Color(0xFFE879F9),
  Color(0xFFA78BFA),
  Color(0xFF818CF8),
  Color(0xFF60A5FA),
  Color(0xFF7DD3FC),
  Color(0xFF22D3EE),
  Color(0xFF34D399),
  Color(0xFF86EFAC),
  Color(0xFFA3E635),
  Color(0xFF94A3B8),
];

/// Atur warna border Imortal: empat slot + pratinjau (`EditorWarnaImortal`
/// Kotlin). Hanya tampil saat Imortal dimiliki DAN sedang dipakai.
class _EditorWarnaImortal extends StatelessWidget {
  const _EditorWarnaImortal({
    required this.warna,
    required this.bawaan,
    required this.tersimpan,
    required this.sibuk,
    required this.onUbah,
    required this.onSimpan,
  });
  final List<Color> warna, bawaan, tersimpan;
  final bool sibuk;
  final ValueChanged<List<Color>> onUbah;
  final ValueChanged<List<String>?> onSimpan;

  @override
  Widget build(BuildContext context) {
    final status = sibuk
        ? 'menyimpan'
        : _warnaSama(warna, tersimpan)
        ? 'tersimpan'
        : 'belum';
    final kodePratinjau =
        '$_idImortal,w=${[for (final c in warna) hexWarnaGacha(c)].join('-')}';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: K.elevated,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Warna Dewa Angin Abadi',
            style: TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(
            height: 170,
            child: Center(
              child: FramedAvatar(
                url: context.read<AppState>().user?.avatar ?? '',
                size: 64,
                frameId: kodePratinjau,
                userId: context.read<AppState>().user?.id ?? '',
              ),
            ),
          ),
          for (var slot = 0; slot < warna.length; slot++) ...[
            Text(
              slot < _labelWarnaImortal.length
                  ? _labelWarnaImortal[slot]
                  : 'Warna ${slot + 1}',
              style: const TextStyle(color: K.muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in _paletWarnaImortal) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: KetukKenyal(
                        onKetuk: () => onUbah([
                          for (var i = 0; i < warna.length; i++)
                            i == slot ? c : warna[i],
                        ]),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: c == warna[slot]
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: KetukKenyal(
                  aktif: status == 'belum',
                  onKetuk: () => onSimpan(
                    _warnaSama(warna, bawaan)
                        ? null
                        : [for (final c in warna) hexWarnaGacha(c)],
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: status == 'tersimpan'
                          ? const Color(0xFF16A34A)
                          : K.accent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (status == 'menyimpan') ...[
                          const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          switch (status) {
                            'menyimpan' => 'Menyimpan…',
                            'tersimpan' => '✓ Tersimpan',
                            _ => 'Simpan warna',
                          },
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              KetukKenyal(
                aktif: !sibuk,
                onKetuk: () => onUbah(bawaan),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    color: K.accent.withValues(alpha: .22),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    'Setel ulang',
                    style: TextStyle(color: K.text, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Koleksi Warna Nama (IsiKoleksiWarnaProfil + IsiKoleksiWarna bisaAtur).
// ---------------------------------------------------------------------------

class KoleksiWarnaGacha extends StatefulWidget {
  const KoleksiWarnaGacha({super.key, this.infoAwal, this.onDipasang});

  /// Info warna yang sudah dimuat (test/pratinjau); `null` = muat sendiri.
  final InfoWarna? infoAwal;
  final ValueChanged<String>? onDipasang;

  @override
  State<KoleksiWarnaGacha> createState() => _KoleksiWarnaGachaState();
}

class _KoleksiWarnaGachaState extends State<KoleksiWarnaGacha> {
  InfoWarna? _info;
  String? _pesan = 'Memuat…';
  bool _sibuk = false;
  String? _filter;
  int _tampil = 30;

  @override
  void initState() {
    super.initState();
    if (widget.infoAwal != null) {
      _info = widget.infoAwal;
      _pesan = null;
    } else {
      _muat();
    }
  }

  Future<void> _muat() async {
    try {
      final info = await context.read<AppState>().cloud.kyrstalInfo();
      if (!mounted) return;
      setState(() {
        _info = info.warna;
        _pesan = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _pesan = friendlyError(e));
    }
  }

  Future<void> _pasang(WarnaKoleksi w, bool dipakai) async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    final tujuan = dipakai ? '' : w.id;
    try {
      await context.read<AppState>().pasangWarnaNamaGacha(tujuan);
      if (!mounted) return;
      setState(() {
        _pesan = null;
        // InfoWarna tanpa copyWith: bangun ulang dengan terpasang baru.
        final lama = _info!;
        _info = InfoWarna.fromJson({
          'kolam': [
            for (final k in lama.kolam)
              {'id': k.id, 'raritas': k.raritas.code, 'jumlah': k.jumlah},
          ],
          'terpasang': tujuan,
          'pity_sisa': lama.pitySisa,
          'kembali': lama.kembali,
        });
      });
      widget.onDipasang?.call(tujuan);
    } catch (e) {
      if (mounted) setState(() => _pesan = friendlyError(e));
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _info;
    if (data == null) {
      return Text(
        _pesan ?? '',
        style: const TextStyle(color: K.muted, fontSize: 13),
      );
    }
    final namaSaya = context.read<AppState>().user?.name.trim() ?? '';
    final nama = namaSaya.isEmpty ? 'Namamu' : namaSaya;
    final aktif = katalogWarnaNama[data.terpasang];
    final punya = data.kolam.where((w) => w.dimiliki).toList()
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                      (wakilWarnaNama(data.terpasang) ?? aktif.$2.first)
                          .withValues(alpha: .12),
                      Colors.transparent,
                    ],
                    radius: 1.2,
                  ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              if (aktif != null) ...[
                NamaWarna(
                  nama,
                  id: data.terpasang,
                  ukuran: 18,
                  berat: FontWeight.w800,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${aktif.$1} · '
                    '${labelRaritasKode(raritasWarnaNama(data.terpasang))}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .65),
                      fontSize: 12,
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Tanpa warna khusus',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .55),
                      fontSize: 12,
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
            style: TextStyle(color: K.muted, fontSize: 13),
          )
        else ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Ketuk warna untuk memakainya di namamu (komentar, chat, '
              'profil, dan lainnya). Ketuk lagi untuk melepas.',
              style: TextStyle(color: K.muted, fontSize: 12.5),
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
          for (final w in tersaring.take(_tampil)) _barisWarna(w, data),
          if (tersaring.length > _tampil)
            GestureDetector(
              onTap: () => setState(() => _tampil += 30),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    'Tampilkan lebih banyak (${tersaring.length - _tampil})',
                    style: const TextStyle(
                      color: Color(0xFF7052E8),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
        if (_pesan != null)
          Text(
            _pesan!,
            style: const TextStyle(color: Color(0xFF7052E8), fontSize: 13),
          ),
      ],
    );
  }

  Widget _chipFilter(String label, String? kode) {
    final pilih = _filter == kode;
    return FotoTekan(
      onTap: () => setState(() {
        _filter = kode;
        _tampil = 30;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: pilih ? K.action : Foto.kartu,
          borderRadius: BorderRadius.circular(50),
          border: Border.all(color: pilih ? Colors.transparent : Foto.garis),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: pilih ? Colors.white : K.secondaryText,
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _barisWarna(WarnaKoleksi w, InfoWarna data) {
    final gaya = katalogWarnaNama[w.id];
    final dipakai = data.terpasang == w.id;
    final tint = warnaRaritasKode(w.raritas.code);
    return FotoTekan(
      onTap: _sibuk ? null : () => _pasang(w, dipakai),
      aktif: !_sibuk,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: dipakai
              ? Color.alphaBlend(K.accent.withValues(alpha: .22), Foto.kartu)
              : Foto.kartu,
          borderRadius: BorderRadius.circular(Foto.radiusDalam),
          border: Border.all(
            color: dipakai ? K.accent.withValues(alpha: .65) : Foto.garis,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(wakilWarnaNama(w.id) ?? tint, Colors.white, .3)!,
                    wakilWarnaNama(w.id) ?? tint,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: (wakilWarnaNama(w.id) ?? tint).withValues(
                      alpha: .45,
                    ),
                    blurRadius: 16,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: gaya == null
                  ? Text(
                      w.id,
                      maxLines: 1,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: NamaWarna(
                        gaya.$1,
                        id: w.id,
                        ukuran: 16,
                        berat: FontWeight.w800,
                      ),
                    ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(50),
              ),
              child: Text(
                w.raritas.label.toUpperCase(),
                maxLines: 1,
                style: TextStyle(
                  color: tint,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ),
            if (dipakai) ...[
              const SizedBox(width: 8),
              const Text(
                '✓',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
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
// Kartu koleksi gacha clan (KartuKoleksiClan Kotlin) — dipasang di
// Kelola Clan, bukan di layar gacha.
// ---------------------------------------------------------------------------

/// Satu kartu emblem/warna dimiliki: visual 44, nama, raritas · jenis, dan
/// pil Dipakai/Pasang/Dimiliki. Ketuk memasang (hanya Leader/Vice, belum
/// dipakai, dan tidak sedang memasang).
class KartuKoleksiClan extends StatelessWidget {
  const KartuKoleksiClan({
    super.key,
    required this.item,
    required this.canManage,
    required this.memasang,
    required this.onPasang,
  });
  final ClanGachaItem item;
  final bool canManage, memasang;
  final VoidCallback onPasang;

  @override
  Widget build(BuildContext context) {
    final warnaR = warnaRarityClan(item.rarity);
    final warnaItem = warnaHexClan(item.colorHex, warnaR);
    final bisaPasang = canManage && !item.equipped && !memasang;
    return FotoTekan(
      onTap: bisaPasang ? onPasang : null,
      aktif: bisaPasang,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(
                warnaR.withValues(alpha: item.equipped ? .30 : .16),
                Foto.kartu,
              ),
              Foto.kartu,
            ],
          ),
          borderRadius: BorderRadius.circular(Foto.radiusDalam),
          border: Border.all(
            color: warnaR.withValues(alpha: item.equipped ? .65 : .35),
          ),
        ),
        child: Column(
          children: [
            VisualItemGachaClan(
              kind: item.kind,
              hex: item.colorHex,
              icon: item.icon.isNotEmpty ? item.icon : item.symbol,
              warnaItem: warnaItem,
              ukuran: 56,
            ),
            const SizedBox(height: 8),
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: K.text,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '${labelRarityClan(item.rarity)} · '
              '${item.kind == 'warna' ? 'Warna' : 'Emblem'}',
              maxLines: 1,
              style: TextStyle(
                color: warnaR,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            if (item.equipped)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: K.success.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Text(
                  'Dipakai',
                  style: TextStyle(
                    color: K.success,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            else if (canManage)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: K.accent,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  memasang ? '...' : 'Pasang',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              const Text(
                'Dimiliki',
                style: TextStyle(
                  color: K.muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
