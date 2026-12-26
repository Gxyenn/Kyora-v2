import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../core/config.dart';
import 'extra_models.dart';
import 'models.dart';

/// Mesin unduh chapter komik — port `unduhChapter`/`chapterLokal`
/// `KyoraDownloads.kt` Kotlin.
///
/// Satu chapter = folder berisi berkas halaman `001.img`, `002.img`, …
/// plus `chapter.json` (judul, nomor, navigasi, urutan halaman, daftar
/// chapter) supaya reader bisa jalan tanpa internet. Halaman yang sudah
/// ada dan valid dilewati, jadi unduhan yang dijeda/terputus diteruskan
/// dari halaman terakhir (resume parsial), bukan mengulang dari nol.
///
/// Mesin ini sengaja tidak tahu soal antrean/store: [DownloadManager]
/// yang memanggilnya dari antrean unduhan yang sama dengan video
/// (maks 3, per-akun, notifikasi FGS); tugas komik memakai
/// status/progres yang sama (received/total = halaman selesai/total
/// halaman).

/// Pilihan kualitas unduh komik — persis `PILIHAN_KOMIK` Kotlin.
const pilihanKualitasKomik = <String>['Tajam', 'Sedang', 'Hemat'];

/// Keterangan di bawah pil kualitas — persis `DownloadPickerSheet` Kotlin.
String keteranganKualitasKomik(String kualitas) => switch (kualitas) {
  'Sedang' => 'Gambar dikecilkan, lebih hemat ruang.',
  'Hemat' => 'Ukuran paling kecil, teks bisa kurang tajam.',
  _ => 'Gambar asli, ukuran paling besar.',
};

/// Lebar maks + mutu JPEG per kualitas — persis `kecilkanHalaman`
/// Kotlin: Sedang 720/82, Hemat 480/72, Tajam = asli (null).
(int, int)? batasKecilkanKomik(String kualitas) => switch (kualitas) {
  'Sedang' => (720, 82),
  'Hemat' => (480, 72),
  _ => null,
};

/// Kecilkan satu halaman ke JPEG selebar maks [lebarMaks] mutu
/// [mutu] — port `kecilkanHalaman` Kotlin. Mengembalikan null (pakai
/// asli) bila gambar tak terbaca, GIF, sudah cukup kecil, atau hasil
/// tidak lebih kecil dari aslinya.
Uint8List? kecilkanHalamanKomik(List<int> asli, int lebarMaks, int mutu) {
  try {
    if (asli.length >= 4 && String.fromCharCodes(asli.take(4)) == 'GIF8') {
      return null;
    }
    final gambar = img.decodeImage(Uint8List.fromList(asli));
    if (gambar == null || gambar.width <= lebarMaks || gambar.height <= 0) {
      return null;
    }
    final tinggi = (gambar.height * lebarMaks ~/ gambar.width).clamp(
      1,
      1 << 30,
    );
    final kecil = img.copyResize(
      gambar,
      width: lebarMaks,
      height: tinggi,
      interpolation: img.Interpolation.linear,
    );
    final jadi = img.encodeJpg(kecil, quality: mutu);
    return jadi.isNotEmpty && jadi.length < asli.length ? jadi : null;
  } catch (_) {
    // Gambar sangat panjang/rusak: simpan aslinya (cermin OOM Kotlin).
    return null;
  }
}

/// Slug chapter komik dikenali dari awalan modenya (mg--/mw--/mh--),
/// sama seperti `ModeKonten.slugKomik` Kotlin.
bool slugKomikUnduh(String slug) =>
    slug.startsWith('mg--') ||
    slug.startsWith('mw--') ||
    slug.startsWith('mh--');

/// Nama berkas halaman ke-[i] (0-based) di folder chapter: `001.img`.
String namaBerkasHalaman(int i) => '${(i + 1).toString().padLeft(3, '0')}.img';

/// Ukuran ringkas yang dibaca manusia — port `AnimeUnduhan.ukuranTeks`
/// Kotlin ("1,4 GB" / "320 MB" / "12 KB", "—" bila belum diketahui).
String ukuranUnduhanTeks(int bytes) {
  if (bytes <= 0) return '—';
  final kb = bytes / 1024;
  final mb = kb / 1024;
  final gb = mb / 1024;
  if (gb >= 1) return '${gb.toStringAsFixed(1).replaceAll('.', ',')} GB';
  if (mb >= 1) return '${mb.toStringAsFixed(0)} MB';
  return '${kb.toStringAsFixed(0)} KB';
}

/// Kepala berkas ini benar-benar gambar? Magic bytes JPEG/PNG/GIF/
/// WebP/AVIF/BMP. Kotlin hanya memeriksa Content-Type; di sini lebih
/// ketat supaya halaman galat HTML yang menyamar tidak tersimpan
/// sebagai halaman chapter yang rusak saat dibaca offline.
bool kepalaGambarValid(List<int> kepala) {
  bool awalan(List<int> pola, [int offset = 0]) {
    if (kepala.length < offset + pola.length) return false;
    for (var i = 0; i < pola.length; i++) {
      if (kepala[offset + i] != pola[i]) return false;
    }
    return true;
  }

  if (awalan(const [0xFF, 0xD8, 0xFF])) return true; // JPEG
  if (awalan(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return true; // PNG
  }
  if (awalan('GIF8'.codeUnits)) return true; // GIF
  if (awalan('RIFF'.codeUnits) && awalan('WEBP'.codeUnits, 8)) return true;
  if (awalan('ftyp'.codeUnits, 4) &&
      (awalan('avif'.codeUnits, 8) || awalan('avis'.codeUnits, 8))) {
    return true; // AVIF
  }
  if (awalan(const [0x42, 0x4D])) return true; // BMP
  return false;
}

/// Unduhan dijeda/dibatalkan pengguna — bukan kegagalan.
class DijedaUnduh implements Exception {
  const DijedaUnduh();
  @override
  String toString() => 'Dijeda';
}

/// Kegagalan unduh chapter dengan pesan yang bisa dibaca pengguna.
class GalatUnduhChapter implements Exception {
  const GalatUnduhChapter(this.pesan);
  final String pesan;
  @override
  String toString() => pesan;
}

/// Isi `chapter.json` di folder chapter terunduh.
class ManifesChapter {
  const ManifesChapter({
    required this.judul,
    required this.nomor,
    required this.sebelum,
    required this.sesudah,
    required this.halaman,
    required this.daftar,
  });

  factory ManifesChapter.fromJson(Map<String, dynamic> j) => ManifesChapter(
    judul: '${j['judul'] ?? ''}',
    nomor: '${j['nomor'] ?? ''}',
    sebelum: '${j['sebelum'] ?? ''}',
    sesudah: '${j['sesudah'] ?? ''}',
    halaman: (j['halaman'] is List ? j['halaman'] as List : const [])
        .map((e) => '$e')
        .where((e) => e.isNotEmpty)
        .toList(),
    daftar: (j['daftar'] is List ? j['daftar'] as List : const [])
        .whereType<Map>()
        .map(
          (e) => Episode(
            '${e['slug'] ?? ''}',
            '${e['title'] ?? ''}',
            '${e['number'] ?? ''}',
          ),
        )
        .where((e) => e.slug.isNotEmpty)
        .toList(),
  );

  final String judul, nomor, sebelum, sesudah;

  /// Nama berkas halaman berurutan (`001.img`, …).
  final List<String> halaman;

  /// Daftar chapter seri saat diunduh (untuk sheet daftar offline).
  final List<Episode> daftar;

  Map<String, dynamic> toJson() => {
    'judul': judul,
    'nomor': nomor,
    'sebelum': sebelum,
    'sesudah': sesudah,
    'halaman': halaman,
    'daftar': [
      for (final e in daftar)
        {'slug': e.slug, 'title': e.title, 'number': e.number},
    ],
  };
}

/// Baca manifes chapter dari berkas `chapter.json`; null bila rusak/hilang.
ManifesChapter? bacaManifesChapter(File berkas) {
  try {
    if (!berkas.existsSync()) return null;
    final json = jsonDecode(berkas.readAsStringSync());
    if (json is! Map) return null;
    final manifes = ManifesChapter.fromJson(Map<String, dynamic>.from(json));
    return manifes.halaman.isEmpty ? null : manifes;
  } catch (_) {
    return null;
  }
}

/// Chapter terunduh yang siap dibaca offline.
class ChapterLokal {
  const ChapterLokal({
    required this.slug,
    required this.judul,
    required this.seriSlug,
    required this.seriJudul,
    required this.poster,
    required this.halaman,
    required this.sebelum,
    required this.sesudah,
    required this.daftar,
  });

  final String slug, judul, seriSlug, seriJudul, poster;

  /// Jalur berkas halaman di perangkat, berurutan.
  final List<String> halaman;
  final String sebelum, sesudah;

  /// Daftar chapter untuk sheet daftar; saat hanya-unduhan berisi
  /// chapter yang memang ada di perangkat.
  final List<Episode> daftar;
}

/// Hasil unduh satu chapter: manifes + total ukuran halaman di disk.
class HasilUnduhChapter {
  const HasilUnduhChapter({
    required this.manifes,
    required this.jumlahHalaman,
    required this.ukuranBytes,
  });
  final File manifes;
  final int jumlahHalaman;
  final int ukuranBytes;
}

Future<bool> _halamanSudahValid(File berkas) async {
  try {
    if (!await berkas.exists() || await berkas.length() == 0) return false;
    final kepala = await berkas
        .openRead(0, 16)
        .fold(<int>[], (a, b) => a..addAll(b));
    return kepalaGambarValid(kepala);
  } catch (_) {
    return false;
  }
}

/// Unduh semua halaman satu chapter ke [folder] lalu tulis manifesnya.
///
/// [ambilChapter] dipanggil segar saat unduhan benar-benar jalan (URL
/// gambar bisa kedaluwarsa), dengan ulangan khusus pembatas laju server
/// persis Kotlin (pesan mengandung "Terlalu": tunggu [jedaUlang],
/// maks [maksUlang] kali). [berhenti] diperiksa sebelum tiap halaman
/// dan di tengah aliran halaman; bila benar, [DijedaUnduh] dilempar
/// dan halaman yang sudah selesai tetap di folder untuk resume.
/// [onProgres] menerima (halamanSelesai, totalHalaman, ukuranBytes).
/// [kualitas] Sedang/Hemat mengecilkan halaman yang baru diunduh
/// (720/480 JPEG, lihat [kecilkanHalamanKomik]); halaman lama yang
/// sudah ada dilewati apa adanya, persis Kotlin.
Future<HasilUnduhChapter> unduhChapterKeFolder({
  required Directory folder,
  required Future<ChapterPage> Function() ambilChapter,
  required String nomorCadangan,
  String kualitas = 'Tajam',
  http.Client? client,
  bool Function()? berhenti,
  void Function(int selesai, int total, int ukuranBytes)? onProgres,
  Duration jedaUlang = const Duration(seconds: 15),
  int maksUlang = 6,
}) async {
  bool harusBerhenti() => berhenti?.call() ?? false;

  ChapterPage? isi;
  var percobaan = 0;
  while (isi == null) {
    try {
      isi = await ambilChapter();
    } catch (e) {
      // Antrean panjang bisa kena pembatas laju server: tunggu lalu ulangi.
      if (++percobaan > maksUlang || !'$e'.toLowerCase().contains('terlalu')) {
        rethrow;
      }
      await Future<void>.delayed(jedaUlang);
      if (harusBerhenti()) throw const DijedaUnduh();
    }
  }
  if (isi.images.isEmpty) {
    throw const GalatUnduhChapter('Chapter ini tidak punya halaman');
  }

  await folder.create(recursive: true);
  final klien = client ?? http.Client();
  final milikSendiri = client == null;
  var jumlahByte = 0;
  final nama = <String>[];
  try {
    for (var i = 0; i < isi.images.length; i++) {
      if (harusBerhenti()) throw const DijedaUnduh();
      final berkas = File('${folder.path}/${namaBerkasHalaman(i)}');
      if (!await _halamanSudahValid(berkas)) {
        await _unduhHalaman(
          klien,
          isi.images[i],
          isi.headers,
          berkas,
          i,
          harusBerhenti,
        );
        final batas = batasKecilkanKomik(kualitas);
        if (batas != null) {
          // Decode/resize di isolate terpisah supaya UI tidak macet
          // di halaman manhwa yang sangat panjang.
          final asli = await berkas.readAsBytes();
          final kecil = await Isolate.run(
            () => kecilkanHalamanKomik(asli, batas.$1, batas.$2),
          );
          if (kecil != null) await berkas.writeAsBytes(kecil, flush: true);
        }
      }
      jumlahByte += await berkas.length();
      nama.add(berkas.uri.pathSegments.last);
      // Progres chapter dihitung per halaman (persis Kotlin).
      onProgres?.call(i + 1, isi.images.length, jumlahByte);
    }
  } finally {
    if (milikSendiri) klien.close();
  }
  if (harusBerhenti()) throw const DijedaUnduh();

  final manifes = File('${folder.path}/chapter.json');
  await manifes.writeAsString(
    jsonEncode(
      ManifesChapter(
        judul: isi.title,
        nomor: isi.nomor.isNotEmpty ? isi.nomor : nomorCadangan,
        sebelum: isi.prev,
        sesudah: isi.next,
        halaman: nama,
        daftar: isi.daftar,
      ).toJson(),
    ),
    flush: true,
  );
  return HasilUnduhChapter(
    manifes: manifes,
    jumlahHalaman: nama.length,
    ukuranBytes: jumlahByte,
  );
}

Future<void> _unduhHalaman(
  http.Client klien,
  String url,
  Map<String, String> headers,
  File berkas,
  int indeks,
  bool Function() harusBerhenti,
) async {
  final req = http.Request('GET', Uri.parse(url))
    ..headers.addAll({
      'Accept': 'image/*,*/*',
      'User-Agent': AppConfig.streamAgent,
      ...headers,
    });
  final res = await klien.send(req).timeout(const Duration(seconds: 40));
  if (res.statusCode != 200) {
    await res.stream.drain<void>().catchError((_) {});
    throw GalatUnduhChapter('Server gambar menolak (HTTP ${res.statusCode})');
  }
  final tipe = (res.headers['content-type'] ?? '').toLowerCase();
  if (tipe.contains('text/html')) {
    await res.stream.drain<void>().catchError((_) {});
    throw const GalatUnduhChapter('Server mengirim halaman web, bukan gambar');
  }
  final sementara = File('${berkas.path}.part');
  final sink = sementara.openWrite();
  final kepala = <int>[];
  try {
    await for (final potong in res.stream) {
      if (harusBerhenti()) {
        await sink.flush();
        await sink.close();
        // .part parsial tidak pernah dipakai ulang (halaman diunduh
        // utuh per berkas); buang supaya tidak dikira halaman valid.
        try {
          await sementara.delete();
        } catch (_) {}
        throw const DijedaUnduh();
      }
      if (kepala.length < 16) kepala.addAll(potong.take(16 - kepala.length));
      sink.add(potong);
    }
    await sink.flush();
    await sink.close();
  } catch (e) {
    try {
      await sink.close();
    } catch (_) {}
    if (e is! DijedaUnduh) {
      try {
        await sementara.delete();
      } catch (_) {}
    }
    rethrow;
  }
  if (!kepalaGambarValid(kepala)) {
    try {
      await sementara.delete();
    } catch (_) {}
    throw GalatUnduhChapter(
      'Halaman ${indeks + 1} bukan gambar yang bisa dibaca',
    );
  }
  if (await sementara.length() == 0) {
    throw GalatUnduhChapter('Halaman ${indeks + 1} gagal disimpan');
  }
  if (await berkas.exists()) await berkas.delete();
  await sementara.rename(berkas.path);
}
