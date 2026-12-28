import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

/// Katalog Warna Nama gacha, disalin dari WarnaNama.kt Kyora Kotlin.
const katalogWarnaNama = <String, (String, List<Color>)>{
  'vb001': ('Kapas', [Color(0xFFF4F1EA)]),
  'vb002': ('Arang', [Color(0xFF8D93A5)]),
  'vb003': ('Ceri', [Color(0xFFFF4F6D)]),
  'vb004': ('Persik', [Color(0xFFFFB38A)]),
  'vb005': ('Mangga', [Color(0xFFFFC247)]),
  'vb006': ('Pisang', [Color(0xFFFFF08A)]),
  'vb007': ('Pandan', [Color(0xFF9BE15D)]),
  'vb008': ('Melon', [Color(0xFFB8F2B0)]),
  'vb009': ('Zamrud', [Color(0xFF34D399)]),
  'vb010': ('Pirus', [Color(0xFF2DD4BF)]),
  'vb011': ('Laguna', [Color(0xFF38BDF8)]),
  'vb012': ('Safir', [Color(0xFF4F7BFF)]),
  'vb013': ('Kobalt', [Color(0xFF7C9CFF)]),
  'vb014': ('Lilac', [Color(0xFFD8B4FE)]),
  'vb015': ('Plum', [Color(0xFFC084FC)]),
  'vb016': ('Fanta', [Color(0xFFFF8A3D)]),
  'vb017': ('Mawar', [Color(0xFFFB7185)]),
  'vb018': ('Stroberi', [Color(0xFFFF5C8A)]),
  'vb019': ('Karamel', [Color(0xFFD9A066)]),
  'vb020': ('Mocha', [Color(0xFFC4A484)]),
  've001': (
    'Senja Bali',
    [Color(0xFFFF7E5F), Color(0xFFFEB47B), Color(0xFFFF5F9E)],
  ),
  've002': (
    'Laut Banda',
    [Color(0xFF0093E9), Color(0xFF80D0C7), Color(0xFF4F7BFF)],
  ),
  've003': (
    'Kebun Teh',
    [Color(0xFF56AB2F), Color(0xFFA8E063), Color(0xFF3FD6A0)],
  ),
  've004': (
    'Gulali',
    [Color(0xFFFF9A9E), Color(0xFFFAD0C4), Color(0xFFA18CD1)],
  ),
  've005': (
    'Listrik Kota',
    [Color(0xFF00F2FE), Color(0xFF4FACFE), Color(0xFFB06BFF)],
  ),
  've006': (
    'Jeruk Nipis',
    [Color(0xFFF9F871), Color(0xFFA8FF78), Color(0xFF3FD6A0)],
  ),
  've007': (
    'Anggur Beku',
    [Color(0xFFC471F5), Color(0xFFA5E8FF), Color(0xFFFA71CD)],
  ),
  've008': (
    'Kopi Susu',
    [Color(0xFFC79A6B), Color(0xFFF5E0C3), Color(0xFFA9754F)],
  ),
  've009': (
    'Terumbu Karang',
    [Color(0xFFFF758C), Color(0xFFFFB199), Color(0xFF2DD4BF)],
  ),
  've010': (
    'Malam Jakarta',
    [Color(0xFF5B86E5), Color(0xFFB06BFF), Color(0xFFFF6FB1)],
  ),
  've011': (
    'Embun Pagi',
    [Color(0xFFD4FC79), Color(0xFF96E6A1), Color(0xFFA5E8FF)],
  ),
  've012': (
    'Sirup Merah',
    [Color(0xFFFF416C), Color(0xFFFF9068), Color(0xFFFFD1DC)],
  ),
  've013': (
    'Kristal Ungu',
    [Color(0xFF8E7CFF), Color(0xFFE0C3FC), Color(0xFF8EC5FC)],
  ),
  've014': (
    'Sunset Pantai',
    [Color(0xFFF7971E), Color(0xFFFFD200), Color(0xFFFF6A88)],
  ),
  've015': (
    'Daun Gugur',
    [Color(0xFFD1913C), Color(0xFFFFD194), Color(0xFFE5533D)],
  ),
  've016': (
    'Ombak Mint',
    [Color(0xFF43E97B), Color(0xFF38F9D7), Color(0xFF4FACFE)],
  ),
  've017': (
    'Kembang Api',
    [Color(0xFFFF0844), Color(0xFFFFB199), Color(0xFFFFE259)],
  ),
  've018': (
    'Salju Biru',
    [Color(0xFFE6F0FF), Color(0xFF9EC5FF), Color(0xFFC2E9FB)],
  ),
  've019': (
    'Neon Arcade',
    [Color(0xFFFF00CC), Color(0xFF00E5FF), Color(0xFFF9F871)],
  ),
  've020': (
    'Buah Naga',
    [Color(0xFFEC008C), Color(0xFFFC6767), Color(0xFFFF9EE5)],
  ),
  'vl001': (
    'Tahta Surya',
    [
      Color(0xFFFFF6B7),
      Color(0xFFFFC300),
      Color(0xFFFF7A00),
      Color(0xFFFFE259),
    ],
  ),
  'vl002': (
    'Lautan Abadi',
    [
      Color(0xFF00C6FF),
      Color(0xFF0072FF),
      Color(0xFF7CF0FF),
      Color(0xFFFFFFFF),
    ],
  ),
  'vl003': (
    'Api Leluhur',
    [
      Color(0xFFFF0000),
      Color(0xFFFF7300),
      Color(0xFFFFD500),
      Color(0xFFFF2E63),
    ],
  ),
  'vl004': (
    'Rimba Keramat',
    [
      Color(0xFF00FFA3),
      Color(0xFF03E1FF),
      Color(0xFFDCFF5C),
      Color(0xFF00C853),
    ],
  ),
  'vl005': (
    'Ratu Malam',
    [
      Color(0xFF8A2BE2),
      Color(0xFFFF00E5),
      Color(0xFF6A5BFF),
      Color(0xFFE9D5FF),
    ],
  ),
  'vl006': (
    'Berlian',
    [
      Color(0xFFFFFFFF),
      Color(0xFFB9F2FF),
      Color(0xFFE0C3FC),
      Color(0xFFFFF1F9),
    ],
  ),
  'vl007': (
    'Merah Kencana',
    [
      Color(0xFFFF1744),
      Color(0xFFFFD700),
      Color(0xFFFF6F61),
      Color(0xFFFFF3B0),
    ],
  ),
  'vl008': (
    'Kosmos',
    [
      Color(0xFF12C2E9),
      Color(0xFFC471ED),
      Color(0xFFF64F59),
      Color(0xFFFFE259),
    ],
  ),
  'vl009': (
    'Perak Rembulan',
    [
      Color(0xFFF5F7FA),
      Color(0xFFA8C0FF),
      Color(0xFFC3CFE2),
      Color(0xFFFFFFFF),
    ],
  ),
  'vl010': (
    'Sakura Abadi',
    [
      Color(0xFFFF77A9),
      Color(0xFFFFE0EC),
      Color(0xFFFF4D8D),
      Color(0xFFD8B4FE),
    ],
  ),
};

/// Warna wakil gaya warna nama untuk kartu/ikon/aksen: warna TENGAH palet
/// (`wakil` di `GayaWarnaNama` Kotlin = `warna[warna.size / 2]`), bukan
/// warna pertama. `null` bila id tidak dikenal.
Color? wakilWarnaNama(String? id) {
  final warna = katalogWarnaNama[id?.trim().toLowerCase()]?.$2;
  if (warna == null || warna.isEmpty) return null;
  return warna[warna.length ~/ 2];
}

/// Id warna dari kode bingkai: `kb001,nc=vb001` atau `nc=vb001`.
/// `null` bila tidak ada atau tidak dikenal (`idWarnaNamaDari` Kotlin).
String? idWarnaNama(String kode) {
  for (final token in kode.toLowerCase().split(',')) {
    final t = token.trim();
    if (t.startsWith('nc=')) {
      final id = t.substring(3);
      return katalogWarnaNama.containsKey(id) ? id : null;
    }
  }
  return null;
}

/// Timing animasi per raritas (`GayaWarnaNama` Kotlin): awalan id menentukan
/// raritas — vb=Basic, ve=Epik, vl=Legendaris.
({int alirMs, int kilapMs, double kilapAlpha}) timingWarnaNama(String? id) =>
    switch ((id ?? '').substring(0, math.min(2, (id ?? '').length))) {
      've' => (alirMs: 4000, kilapMs: 2100, kilapAlpha: .68),
      'vl' => (alirMs: 3200, kilapMs: 1700, kilapAlpha: .80),
      _ => (alirMs: 6000, kilapMs: 3400, kilapAlpha: .40),
    };

/// Langkah fase animasi warna nama: waktu monotonik (Stopwatch bersama,
/// bukan jam dinding) dikuantisasi ke 30fps — fase hanya berubah tiap
/// 1/30 detik, jadi rebuild tidak mengikuti refresh rate layar.
int langkahFaseWarnaNama(Duration berlalu) =>
    berlalu.inMicroseconds * 30 ~/ Duration.microsecondsPerSecond;

/// Fase 0..1 untuk periode [periodeMs] dari waktu monotonik terkuantisasi
/// 30fps (lihat [langkahFaseWarnaNama]).
double faseWarnaNama(Duration berlalu, int periodeMs) {
  final ms = langkahFaseWarnaNama(berlalu) * 1000 / 30;
  return (ms % periodeMs) / periodeMs;
}


/// Apakah rune termasuk emote/emoji (termasuk ZWJ, variation selector,
/// skin tone, dan bendera) — segmen ini tidak boleh kena shader warna
/// nama, kalau tidak emote berubah jadi siluet berwarna.
bool _runeEmote(int r) =>
    (r >= 0x1F000 && r <= 0x1FAFF) ||
    (r >= 0x2600 && r <= 0x27BF) ||
    (r >= 0x2300 && r <= 0x23FF) ||
    (r >= 0x2B00 && r <= 0x2BFF) ||
    r == 0xFE0F ||
    r == 0x200D ||
    r == 0x20E3 ||
    r == 0x203C ||
    r == 0x2049 ||
    r == 0x3030 ||
    r == 0x303D ||
    r == 0x3297 ||
    r == 0x3299;

/// Pecah nama jadi segmen (teks, emote?): huruf biasa kena warna nama,
/// emote tampil apa adanya dengan warna aslinya.
List<(String, bool)> segmenEmoteNama(String teks) {
  final runes = teks.runes.toList();
  final hasil = <(String, bool)>[];
  var awal = 0;
  bool emoteDi(int i) {
    final r = runes[i];
    if (_runeEmote(r)) return true;
    // Keycap: digit/#/* diikuti variation selector + U+20E3.
    if ((r >= 0x30 && r <= 0x39) || r == 0x23 || r == 0x2A) {
      for (var j = i + 1; j < runes.length && j <= i + 2; j++) {
        if (runes[j] == 0x20E3) return true;
      }
    }
    return false;
  }

  for (var i = 1; i <= runes.length; i++) {
    if (i == runes.length || emoteDi(i) != emoteDi(awal)) {
      hasil.add((
        String.fromCharCodes(runes.sublist(awal, i)),
        emoteDi(awal),
      ));
      awal = i;
    }
  }
  return hasil;
}

/// Warna palet pada posisi [u] (0..1 selebar nama) dengan fase alir
/// [fase]: gradasi selalu pas selebar nama — semua warna palet terbagi
/// rata ke semua huruf — dan alirannya menggeser warna secara siklik,
/// bukan mengulang tile yang memotong warna di huruf terakhir.
Color sampelPaletNama(List<Color> warna, double u, double fase) {
  if (warna.length < 2) return warna.first;
  final n = warna.length;
  final indeks = (u * (n - 1) + fase * n) % n;
  final i = indeks.floor();
  final f = indeks - i;
  return Color.lerp(warna[i], warna[(i + 1) % n], f)!;
}

/// Nama pengguna dengan warna/gradasi hasil gacha (`NamaBerwarna` +
/// `Modifier.warnaNama` Kotlin): palet mengalir kiri→kanan (panjang 1.3×
/// lebar, tile ulang) ditambah sapuan kilau di atas huruf. Warna polos
/// (Basic) tetap dapat sapuan kilau. Tanpa warna gacha: [cadangan].
class NamaWarna extends StatefulWidget {
  const NamaWarna(
    this.teks, {
    super.key,
    this.id,
    this.cadangan = Colors.white,
    this.ukuran = 14,
    this.fontWeight = FontWeight.w800,
    this.berat,
    this.textAlign,
    this.animasi = true,
  });
  final String teks;
  final String? id;
  final Color cadangan;
  final double ukuran;
  final FontWeight fontWeight;
  final FontWeight? berat;
  final TextAlign? textAlign;
  final bool animasi;

  @override
  State<NamaWarna> createState() => _NamaWarnaState();
}

class _NamaWarnaState extends State<NamaWarna>
    with SingleTickerProviderStateMixin {
  /// Jam monotonik bersama semua nama: fase tetap sinkron antar nama
  /// tanpa membaca jam dinding.
  static final Stopwatch _jamMonotonik = Stopwatch()..start();

  late final Ticker _ticker = createTicker(_detak);
  int _langkah = langkahFaseWarnaNama(_jamMonotonik.elapsed);

  bool get _bergerak =>
      widget.animasi &&
      katalogWarnaNama.containsKey(widget.id) &&
      !MediaQuery.disableAnimationsOf(context);

  /// Hanya rebuild saat langkah 30fps dari jam monotonik berubah.
  void _detak(Duration _) {
    final langkah = langkahFaseWarnaNama(_jamMonotonik.elapsed);
    if (langkah != _langkah && mounted) {
      setState(() => _langkah = langkah);
    }
  }

  void _sinkronTicker() {
    if (_bergerak && !_ticker.isActive) {
      _ticker.start();
    } else if (!_bergerak && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sinkronTicker();
  }

  @override
  void didUpdateWidget(NamaWarna old) {
    super.didUpdateWidget(old);
    _sinkronTicker();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Text _teks(Color warna) => Text(
    widget.teks,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: widget.textAlign,
    style: TextStyle(
      fontSize: widget.ukuran,
      fontWeight: widget.berat ?? widget.fontWeight,
      color: warna,
      height: 1.15,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final warna = katalogWarnaNama[widget.id]?.$2;
    if (warna == null) return _teks(widget.cadangan);
    final timing = timingWarnaNama(widget.id);
    final gaya = TextStyle(
      fontSize: widget.ukuran,
      fontWeight: widget.berat ?? widget.fontWeight,
      height: 1.15,
    );
    final segmen = segmenEmoteNama(widget.teks);

    Widget lapis(double faseAlir, double faseKilap, double lebar) {
      // Gradasi dasar: stops rata selebar nama persis, warna disampel
      // siklik menurut fase — pas di semua huruf termasuk descender
      // (y/g/j/p/q) karena shader-nya setinggi baris penuh.
      final n = math.max(warna.length, 2);
      final shaderDasar = LinearGradient(
        colors: [
          for (var i = 0; i < n; i++)
            sampelPaletNama(warna, i / (n - 1), faseAlir),
        ],
      ).createShader(Rect.fromLTWH(0, 0, lebar, widget.ukuran * 1.15));
      // Sapuan kilau setinggi baris penuh (dulu setengah, jadi ekor
      // huruf seperti y tidak kena kilau dan terlihat beda sendiri).
      final x = (faseKilap * 2.2 - .6) * lebar;
      final shaderKilap = LinearGradient(
        colors: [
          Colors.transparent,
          Colors.white.withValues(alpha: timing.kilapAlpha),
          Colors.transparent,
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        transform: _GeserNama(x, lebar * .45),
      ).createShader(Rect.fromLTWH(0, 0, lebar * .45, widget.ukuran * 1.15));

      RichText teksLapis(Shader shader, {required bool kilap}) => RichText(
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: widget.textAlign ?? TextAlign.start,
        text: TextSpan(
          style: gaya,
          children: [
            for (final (teks, emote) in segmen)
              TextSpan(
                text: teks,
                style: emote
                    ? TextStyle(
                        // Emote tampil dengan warna aslinya; di lapis
                        // kilau dibuat transparan supaya tidak dobel.
                        color: kilap ? Colors.transparent : widget.cadangan,
                      )
                    : TextStyle(foreground: Paint()..shader = shader),
              ),
          ],
        ),
      );
      return Stack(
        children: [
          teksLapis(shaderDasar, kilap: false),
          Positioned.fill(child: teksLapis(shaderKilap, kilap: true)),
        ],
      );
    }

    return LayoutBuilder(
      builder: (_, batas) {
        // Lebar teks sebenarnya (atau lebar ruang bila terpotong
        // ellipsis) supaya gradasi pas selebar nama yang tampil.
        final pengukur = TextPainter(
          text: TextSpan(text: widget.teks, style: gaya),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout();
        var lebar = pengukur.width;
        if (batas.maxWidth.isFinite) {
          lebar = math.min(lebar, batas.maxWidth);
        }
        lebar = math.max(lebar, 1);
        if (!_bergerak) return lapis(.08, .08, lebar);
        // Fase dari langkah monotonik terkuantisasi 30fps (_detak), bukan
        // jam dinding: tidak melompat saat jam sistem berubah dan rebuild
        // dibatasi 30x/detik berapa pun refresh rate layar.
        final berlalu = Duration(microseconds: _langkah * 1000000 ~/ 30);
        return lapis(
          faseWarnaNama(berlalu, timing.alirMs),
          faseWarnaNama(berlalu, timing.kilapMs),
          lebar,
        );
      },
    );
  }
}
class _GeserNama extends GradientTransform {
  const _GeserNama(this.dx, this.periode);
  final double dx, periode;
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, 0, 0);
}
