import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart' show friendlyError;
import '../../data/extra_models.dart';
import '../../data/suara_gacha.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/gacha_panggung.dart';
import '../widgets/gacha_ui.dart';
import '../widgets/warna_nama.dart';
import '../widgets/kyora_komponen.dart' show showDialogHalus;

/// Toko Kyrstal — gacha Border & Warna Nama, cermin `KyrstalScreen.kt`:
/// tab jenis, kartu saldo, banner beranimasi, tombol summon, popup hasil
/// reveal bertahap + suara, dan daftar hadiah layar penuh. Koleksi TIDAK
/// ditampilkan di sini; memasang/melepas border & warna nama hanya di
/// Edit Profil (`gacha_koleksi.dart`), persis Kotlin.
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
  final _suara = SuaraGacha();

  @override
  void dispose() {
    _suara.lepas();
    super.dispose();
  }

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
      return wakilWarnaNama(data.warna.terpasang) ?? K.accent;
    }
    // Kotlin mencari kode terpasang APA ADANYA di katalog border gacha:
    // kode gabungan (mis. `kb001,nc=vb001` / `gi001,w=...`) tidak ketemu,
    // jadi aksen kembali ke warna utama.
    final cocok = gachaFrames.where((f) => f.id == data.terpasang);
    if (cocok.isEmpty) return K.accent;
    final kode = raritasBorderGacha(cocok.first.id);
    return kode == 'basic' ? K.accent : warnaRaritasKode(kode);
  }

  Future<void> _tarik(int jumlah) async {
    if (_sibuk) return;
    final untukWarna = _tab == 1;
    setState(() {
      _sibuk = true;
      _pesan = null;
      _mengisi = true;
    });
    _suara.mulaiIsi();
    // Server dipanggil bersamaan dengan animasi; ledakan menunggu keduanya.
    final permintaan = context.read<AppState>().cloud.kyrstalGacha(
      jumlah,
      warna: untukWarna,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1750));
    try {
      final hasil = await permintaan;
      _suara.hentikanIsi();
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
      _suara.ledakan();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      setState(() {
        _mengisi = false;
        _meledak = false;
      });
      // Saldo/koleksi dimuat ulang sejajar popup, seperti `muatUlang++`
      // Kotlin; popup tidak menunggu jaringan.
      unawaited(_muat());
      await _tampilHasil(hasil, warnaNama: untukWarna);
    } catch (e) {
      _suara.hentikanIsi();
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
      showDialogHalus<void>(
        context: context,
        builder: (_) => _PopupHasilPersonal(
          hasil: hasil,
          warnaNama: warnaNama,
          aksen: _aksenTujuan,
          nama: _namaSaya,
          avatar: _avatarSaya,
          suara: _suara,
        ),
      );

  String get _namaSaya {
    final nama = context.read<AppState>().user?.name.trim() ?? '';
    return nama.isEmpty ? 'Namamu' : nama;
  }

  String get _avatarSaya => context.read<AppState>().user?.avatar ?? '';

  void _bukaHadiah() {
    final data = _info;
    if (data == null) return;
    showDialogHalus<void>(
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

  /// Satu border per tingkat (tertinggi dulu) sebagai pajangan peti.
  List<PajanganGacha> _pajanganBorder() {
    final perTingkat = <String, AvatarFrameStyle>{};
    for (final f in gachaFrames) {
      perTingkat.putIfAbsent(raritasBorderGacha(f.id), () => f);
    }
    final urut = perTingkat.keys.toList()
      ..sort((a, b) => urutanRaritasKode(b).compareTo(urutanRaritasKode(a)));
    final userId = context.read<AppState>().user?.id ?? '';
    return [
      for (final kode in urut.take(3))
        PajanganGacha(
          warna: warnaRaritasKode(kode),
          child: FramedAvatar(
            url: _avatarSaya,
            size: 40,
            frameId: perTingkat[kode]!.id,
            userId: userId,
          ),
        ),
    ];
  }

  /// Bola warna dari tiap tingkat warna nama (tertinggi dulu).
  List<PajanganGacha> _pajanganWarna(InfoWarna info) {
    final perTingkat = <String, String>{};
    for (final id in katalogWarnaNama.keys) {
      perTingkat.putIfAbsent(raritasWarnaNama(id), () => id);
    }
    final urut = perTingkat.keys.toList()
      ..sort((a, b) => urutanRaritasKode(b).compareTo(urutanRaritasKode(a)));
    return [
      for (final kode in urut.take(5))
        PajanganGacha(
          warna: warnaRaritasKode(kode),
          child: OrbWarnaClan(
            warna:
                wakilWarnaNama(perTingkat[kode]) ?? warnaRaritasKode(kode),
            hex: '',
            ukuran: 34,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final data = _info;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(_tab == 1 ? 'Gacha Warna Nama' : 'Gacha Border'),
      ),
      body: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: _aksenTujuan),
        duration: const Duration(milliseconds: 500),
        builder: (context, aksenAnim, _) {
          final aksen = aksenAnim ?? _aksenTujuan;
          return ListView(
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
                BarisSaldoGacha(
                  label: 'Kyrstal',
                  nilai: data.takTerbatas ? '∞' : formatAngkaGacha(data.saldo),
                  aksen: aksen,
                  onHadiah: _bukaHadiah,
                ),
                const SizedBox(height: 10),
                PanggungGacha(
                  mengisi: _mengisi,
                  meledak: _meledak,
                  warnaLedak: _warnaLedak,
                  pajangan: _tab == 1
                      ? _pajanganWarna(data.warna)
                      : _pajanganBorder(),
                  atas: _tab == 1
                      ? Center(
                          child: NamaWarna(
                            _namaSaya,
                            id: data.warna.terpasang,
                            ukuran: 20,
                          ),
                        )
                      : null,
                ),
                if (_tab == 0 && data.peluang.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  PanelPeluang(
                    kolom: [
                      for (final p in data.peluang)
                        (
                          label: p.raritas.label,
                          persen: persenGacha(p.persen),
                          warna: warnaRaritasKode(p.raritas.code),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                BarTarik(
                  satu: (
                    label: 'Summon 1x',
                    harga: labelHargaSummon(
                      data.hargaTarik,
                      bebas: data.takTerbatas,
                    ),
                    aktif: bisaSummon(
                      saldo: data.saldo,
                      harga: data.hargaTarik,
                      takTerbatas: data.takTerbatas,
                      sibuk: _sibuk,
                    ),
                    onClick: () => _tarik(1),
                  ),
                  sepuluh: (
                    label: 'Summon 10x',
                    harga: labelHargaSummon(
                      data.hargaTarik10,
                      bebas: data.takTerbatas,
                    ),
                    aktif: bisaSummon(
                      saldo: data.saldo,
                      harga: data.hargaTarik10,
                      takTerbatas: data.takTerbatas,
                      sibuk: _sibuk,
                    ),
                    onClick: () => _tarik(10),
                  ),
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
              ],
            ],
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
    required this.suara,
  });
  final HasilGacha hasil;
  final bool warnaNama;
  final Color aksen;
  final String nama, avatar;
  final SuaraGacha suara;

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
      putarBunyiKartuPersonal(widget.suara, widget.hasil.hasil[i].raritas.code);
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
      onTutup: () {
        widget.suara.hentikanAngin();
        Navigator.pop(context);
      },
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
            onClick: () {
              widget.suara.hentikanAngin();
              Navigator.pop(context);
            },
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
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          // Tinggi baris mengikuti isi Kotlin: kotak pratinjau 112 (efek)
          // / 68 + nama + label Dimiliki + padding vertikal 20.
          mainAxisExtent: _tingkat == 'mythic' ? 162 : 118,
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
    showDialogHalus<void>(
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
          mainAxisExtent: 118,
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
    showDialogHalus<void>(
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
