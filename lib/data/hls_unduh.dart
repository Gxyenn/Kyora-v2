/// Pembacaan playlist HLS untuk unduhan — port `HlsUnduh.kt` Kotlin,
/// diperluas sesuai kebutuhan ketahanan tahap platform:
///
/// - `#EXT-X-MAP` (bagian awal fMP4, termasuk byte-range-nya),
/// - `#EXT-X-BYTERANGE` per segmen (offset eksplisit maupun lanjutan),
/// - audio terpisah `#EXT-X-MEDIA:TYPE=AUDIO` (diunduh sebagai trek
///   sendiri, bukan ditolak seperti Kotlin),
/// - wajib `#EXT-X-ENDLIST` (playlist live/belum lengkap ditolak),
/// - tolak `#EXT-X-KEY`/`#EXT-X-SESSION-KEY` dengan METHOD selain NONE.
///
/// Murni Dart tanpa IO supaya bisa diuji unit.
library;

/// Satu varian video di playlist induk.
class VarianHls {
  const VarianHls({
    required this.url,
    required this.tinggi,
    required this.bandwidth,
    this.grupAudio,
  });
  final String url;

  /// Tinggi dari `RESOLUTION=WxH`; 0 bila tidak dinyatakan.
  final int tinggi;
  final int bandwidth;

  /// Nilai atribut `AUDIO="..."` — grup audio terpisah, bila ada.
  final String? grupAudio;

  /// Label kualitas dari varian yang dipilih (mis. `720p`).
  String get label => tinggi > 0 ? '${tinggi}p' : '';
}

/// Satu rendisi audio terpisah di playlist induk.
class AudioHls {
  const AudioHls({
    required this.grup,
    required this.url,
    required this.nama,
    required this.bawaan,
  });
  final String grup;
  final String url;
  final String nama;
  final bool bawaan;
}

/// Hasil baca playlist induk.
class IndukHls {
  const IndukHls({required this.varian, required this.audio});
  final List<VarianHls> varian;
  final List<AudioHls> audio;
  bool get kosong => varian.isEmpty;

  /// Audio untuk grup varian terpilih: yang `DEFAULT=YES` lebih dulu.
  AudioHls? audioUntuk(String? grup) {
    if (grup == null || grup.isEmpty) return null;
    final cocok = audio.where((a) => a.grup == grup).toList();
    if (cocok.isEmpty) return null;
    return cocok.where((a) => a.bawaan).firstOrNull ?? cocok.first;
  }
}

/// Rentang byte satu bagian: [panjang] byte mulai [offset].
class RentangByte {
  const RentangByte(this.panjang, this.offset);
  final int panjang;
  final int offset;
  int get akhir => offset + panjang - 1;
}

/// Satu bagian berkas yang disambung berurutan (init MAP atau segmen).
class BagianHls {
  const BagianHls({required this.url, this.rentang, this.durasi = 0});
  final String url;
  final RentangByte? rentang;
  final double durasi;
}

/// Hasil baca playlist media: bagian-bagian siap unduh berurutan.
class MediaHls {
  const MediaHls({required this.bagian, required this.durasiTotal});
  final List<BagianHls> bagian;
  final double durasiTotal;
}

class GalatHls implements Exception {
  const GalatHls(this.pesan);
  final String pesan;
  @override
  String toString() => pesan;
}

/// Atribut `KUNCI=nilai,KUNCI="nilai, berkoma"` sesudah tanda `:`.
Map<String, String> atributHls(String baris) {
  final i = baris.indexOf(':');
  if (i < 0) return const {};
  final isi = baris.substring(i + 1);
  final hasil = <String, String>{};
  final pola = RegExp(r'([A-Z0-9-]+)=("[^"]*"|[^,]*)');
  for (final m in pola.allMatches(isi)) {
    var v = m.group(2) ?? '';
    if (v.length >= 2 && v.startsWith('"') && v.endsWith('"')) {
      v = v.substring(1, v.length - 1);
    }
    hasil[m.group(1)!] = v.trim();
  }
  return hasil;
}

List<String> _baris(String teks) => teks
    .split(RegExp(r'\r?\n'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList();

String _gabung(Uri dasar, String ref) => dasar.resolve(ref.trim()).toString();

void _tolakTerenkripsi(List<String> baris) {
  for (final b in baris) {
    if (b.startsWith('#EXT-X-KEY') || b.startsWith('#EXT-X-SESSION-KEY')) {
      final metode = (atributHls(b)['METHOD'] ?? '').toUpperCase();
      if (metode != 'NONE') {
        throw const GalatHls('Video ini terenkripsi, tidak bisa diunduh');
      }
    }
  }
}

/// Baca playlist induk. [IndukHls.kosong] benar bila ini playlist media.
IndukHls bacaIndukHls(String teks, Uri dasar) {
  final baris = _baris(teks);
  _tolakTerenkripsi(baris);
  final varian = <VarianHls>[];
  final audio = <AudioHls>[];
  for (var i = 0; i < baris.length; i++) {
    final b = baris[i];
    if (b.startsWith('#EXT-X-MEDIA:')) {
      final a = atributHls(b);
      if ((a['TYPE'] ?? '').toUpperCase() == 'AUDIO' &&
          (a['URI'] ?? '').isNotEmpty) {
        audio.add(
          AudioHls(
            grup: a['GROUP-ID'] ?? '',
            url: _gabung(dasar, a['URI']!),
            nama: a['NAME'] ?? '',
            bawaan: (a['DEFAULT'] ?? '').toUpperCase() == 'YES',
          ),
        );
      }
    } else if (b.startsWith('#EXT-X-STREAM-INF')) {
      String? url;
      for (var j = i + 1; j < baris.length; j++) {
        if (!baris[j].startsWith('#')) {
          url = baris[j];
          break;
        }
      }
      if (url == null) continue;
      final a = atributHls(b);
      final resolusi = RegExp(r'(\d+)x(\d+)').firstMatch(a['RESOLUTION'] ?? '');
      varian.add(
        VarianHls(
          url: _gabung(dasar, url),
          tinggi: int.tryParse(resolusi?.group(2) ?? '') ?? 0,
          bandwidth:
              int.tryParse(a['BANDWIDTH'] ?? '') ??
              int.tryParse(a['AVERAGE-BANDWIDTH'] ?? '') ??
              0,
          grupAudio: a['AUDIO'],
        ),
      );
    }
  }
  return IndukHls(varian: varian, audio: audio);
}

/// True bila playlist menyatakan enkripsi: `#EXT-X-KEY` (atau
/// `#EXT-X-SESSION-KEY`) dengan METHOD selain NONE.
bool hlsTerenkripsi(String teks) {
  for (final b in _baris(teks)) {
    if (!b.startsWith('#EXT-X-KEY') && !b.startsWith('#EXT-X-SESSION-KEY')) {
      continue;
    }
    final metode = (atributHls(b)['METHOD'] ?? '').trim().toUpperCase();
    if (metode.isNotEmpty && metode != 'NONE') return true;
  }
  return false;
}

/// Varian yang layak jadi pilihan kualitas player: hanya yang
/// RESOLUTION-nya terbukti (tinggi > 0), satu per tinggi (bandwidth
/// terbesar menang), urut tinggi menurun. Varian tanpa RESOLUTION
/// tidak dilabeli angka karangan — player tetap `Auto` untuknya.
List<VarianHls> varianKualitasHls(List<VarianHls> daftar) {
  final perTinggi = <int, VarianHls>{};
  for (final v in daftar) {
    if (v.tinggi <= 0 || v.url.isEmpty) continue;
    final lama = perTinggi[v.tinggi];
    if (lama == null || v.bandwidth > lama.bandwidth) perTinggi[v.tinggi] = v;
  }
  return perTinggi.values.toList()
    ..sort((a, b) => b.tinggi.compareTo(a.tinggi));
}

/// Varian tertinggi yang tidak melebihi [target]; kalau semua lebih
/// tinggi, yang terendah — persis `HlsUnduh.pilih` Kotlin. Seri tinggi
/// dimenangkan bandwidth terbesar. Tanpa RESOLUTION sama sekali,
/// bandwidth yang dibandingkan.
VarianHls pilihVarianHls(List<VarianHls> daftar, int target) {
  int banding(VarianHls a, VarianHls b) {
    final t = a.tinggi.compareTo(b.tinggi);
    return t != 0 ? t : a.bandwidth.compareTo(b.bandwidth);
  }

  final adaTinggi = daftar.any((v) => v.tinggi > 0);
  if (!adaTinggi) {
    return daftar.reduce((a, b) => a.bandwidth >= b.bandwidth ? a : b);
  }
  final diBawah = daftar.where((v) => v.tinggi >= 1 && v.tinggi <= target);
  if (diBawah.isNotEmpty) {
    return diBawah.reduce((a, b) => banding(a, b) >= 0 ? a : b);
  }
  return daftar.reduce((a, b) => banding(a, b) <= 0 ? a : b);
}

RentangByte? _rentang(String? nilai, int offsetLanjutan) {
  if (nilai == null || nilai.isEmpty) return null;
  final p = nilai.split('@');
  final panjang = int.tryParse(p.first.trim()) ?? 0;
  if (panjang <= 0) return null;
  final offset = p.length > 1
      ? int.tryParse(p[1].trim()) ?? offsetLanjutan
      : offsetLanjutan;
  return RentangByte(panjang, offset);
}

/// Baca playlist media menjadi bagian-bagian berurutan: init
/// `#EXT-X-MAP` (bila ada, dan setiap kali berganti) lebih dulu sebelum
/// segmen yang memakainya, lalu segmen dengan byte-range-nya.
///
/// Offset byte-range tanpa `@offset` adalah lanjutan akhir segmen
/// sebelumnya pada URI yang sama (aturan RFC 8216 §4.3.2.2).
MediaHls bacaMediaHls(String teks, Uri dasar) {
  final baris = _baris(teks);
  _tolakTerenkripsi(baris);
  if (!baris.contains('#EXT-X-ENDLIST')) {
    throw const GalatHls('Video ini belum lengkap di server');
  }
  final bagian = <BagianHls>[];
  BagianHls? initTerakhir;
  RentangByte? rentangBerikut;
  var durasiBerikut = 0.0;
  var durasiTotal = 0.0;
  // Akhir rentang terakhir per URI untuk offset lanjutan.
  final akhirPerUri = <String, int>{};

  for (final b in baris) {
    if (b.startsWith('#EXT-X-MAP:')) {
      final a = atributHls(b);
      final uri = a['URI'] ?? '';
      if (uri.isEmpty) continue;
      final url = _gabung(dasar, uri);
      final rentang = _rentang(a['BYTERANGE'], akhirPerUri[url] ?? 0);
      if (rentang != null) akhirPerUri[url] = rentang.offset + rentang.panjang;
      initTerakhir = BagianHls(url: url, rentang: rentang);
    } else if (b.startsWith('#EXT-X-BYTERANGE:')) {
      // Offset lanjutan ditentukan saat URI segmen diketahui.
      rentangBerikut = _rentang(b.substring('#EXT-X-BYTERANGE:'.length), -1);
    } else if (b.startsWith('#EXTINF:')) {
      durasiBerikut =
          double.tryParse(b.substring(8).split(',').first.trim()) ?? 0;
    } else if (!b.startsWith('#')) {
      final url = _gabung(dasar, b);
      if (initTerakhir != null) {
        bagian.add(initTerakhir);
        initTerakhir = null;
      }
      RentangByte? rentang;
      final r = rentangBerikut;
      if (r != null) {
        final offset = r.offset >= 0 ? r.offset : (akhirPerUri[url] ?? 0);
        rentang = RentangByte(r.panjang, offset);
        akhirPerUri[url] = offset + r.panjang;
      }
      bagian.add(BagianHls(url: url, rentang: rentang, durasi: durasiBerikut));
      durasiTotal += durasiBerikut;
      durasiBerikut = 0;
      rentangBerikut = null;
    }
  }
  if (bagian.isEmpty) {
    throw const GalatHls('Daftar potongan video kosong');
  }
  return MediaHls(bagian: bagian, durasiTotal: durasiTotal);
}
