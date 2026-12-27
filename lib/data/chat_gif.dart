import 'dart:convert';

import 'package:http/http.dart' as http;

import 'media_upload.dart' show maksDurasiGif, urlGif;

/// Pencarian GIF lewat Giphy. Kunci dapat diganti saat build dengan
/// `--dart-define=KYORA_GIPHY_KEY=...`; kunci beta publik dipakai sebagai fallback.
/// Bila jaringan/Giphy gagal, UI memakai GIF yang disimpan pengguna.
///
/// Keputusan owner: picker GIF chat bebas untuk semua pengguna (bukan
/// Premium) di global/DM/clan, durasi maksimal 30 detik, unggahan di
/// bawah 5 MB (validasi unggahan di `galatLampiranChat`).
class GifItem {
  const GifItem(
    this.id,
    this.url,
    this.preview,
    this.title, {
    this.width = 0,
    this.height = 0,
    this.durasi,
  });
  final String id, url, preview, title;
  final int width, height;

  /// Durasi dari metadata penyedia bila tersedia; `null` = tak diketahui
  /// (Giphy umumnya tidak mengirim durasi, hanya jumlah frame).
  final Duration? durasi;

  bool get melebihiBatasDurasi => durasi != null && durasi! > maksDurasiGif;

  /// Rasio lebar/tinggi untuk pratinjau; 1 bila tak diketahui.
  double get rasio => width > 0 && height > 0 ? width / height : 1;
}

/// Kategori cepat di picker GIF: label tampil → kata pencarian Giphy.
/// `null` = trending.
const List<(String, String?)> kategoriGif = [
  ('Trending', null),
  ('Anime', 'anime'),
  ('Reaksi', 'reaction'),
  ('Lucu', 'funny'),
  ('Kucing', 'cat'),
  ('Sedih', 'sad'),
  ('Senang', 'happy'),
  ('Cinta', 'love'),
  ('Gaming', 'gaming'),
  ('Tepuk tangan', 'clap'),
  ('Terima kasih', 'thank you'),
];

/// Tautan GIF yang sah untuk disimpan/dikirim manual: http(s) dan
/// berakhiran `.gif` (query/fragmen diabaikan, sama seperti `urlGif` Kotlin).
bool tautanGifSah(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || (u.scheme != 'https' && u.scheme != 'http')) return false;
  if (u.host.isEmpty) return false;
  return urlGif(url.trim());
}

abstract final class GifService {
  static const _key = String.fromEnvironment(
    'KYORA_GIPHY_KEY',
    defaultValue: 'dc6zaTOxFJmzC',
  );

  static const int ukuranHalaman = 24;

  /// Urai respons Giphy. Pratinjau grid memakai varian kecil beranimasi
  /// (`fixed_height_small`) supaya grid ringan tapi tetap bergerak; URL
  /// kirim memakai `downsized_medium`/`fixed_height` agar bubble jernih.
  static List<GifItem> uraiRespons(Object? body) {
    final data = body is Map && body['data'] is List
        ? body['data'] as List
        : const [];
    final out = <GifItem>[];
    final terlihat = <String>{};
    for (final raw in data) {
      if (raw is! Map) continue;
      final images = raw['images'] is Map ? raw['images'] as Map : const {};
      Map varian(String nama) =>
          images[nama] is Map ? images[nama] as Map : const {};
      final kirim = varian('downsized_medium').isNotEmpty
          ? varian('downsized_medium')
          : varian('fixed_height');
      final kecil = varian('fixed_height_small').isNotEmpty
          ? varian('fixed_height_small')
          : varian('fixed_height');
      final url = '${kirim['url'] ?? ''}';
      if (!url.startsWith('http') || !terlihat.add(url)) continue;
      // Saring durasi >30 detik bila metadata tersedia (field durasi di
      // item/varian, detik atau milidetik). Tanpa metadata: lolos,
      // karena durasi tidak bisa ditebak dari jumlah frame saja.
      final durasi =
          _durasiMetadata(raw) ??
          _durasiMetadata(kirim) ??
          _durasiMetadata(varian('original'));
      if (durasi != null && durasi > maksDurasiGif) continue;
      final preview = '${kecil['url'] ?? url}';
      out.add(
        GifItem(
          '${raw['id'] ?? url.hashCode}',
          url,
          preview.startsWith('http') ? preview : url,
          '${raw['title'] ?? ''}'.trim(),
          width: int.tryParse('${kirim['width'] ?? ''}') ?? 0,
          height: int.tryParse('${kirim['height'] ?? ''}') ?? 0,
          durasi: durasi,
        ),
      );
    }
    return out;
  }

  static Duration? _durasiMetadata(Map m) {
    for (final kunci in const ['duration', 'durasi', 'length']) {
      final v = num.tryParse('${m[kunci] ?? ''}');
      if (v != null && v > 0) {
        return Duration(milliseconds: (v * 1000).round());
      }
    }
    for (final kunci in const ['duration_ms', 'durasi_ms']) {
      final v = num.tryParse('${m[kunci] ?? ''}');
      if (v != null && v > 0) return Duration(milliseconds: v.round());
    }
    return null;
  }

  static Future<List<GifItem>> _fetch(
    String path,
    Map<String, String> q,
  ) async {
    final uri = Uri.parse('https://api.giphy.com/v1/gifs/$path').replace(
      queryParameters: {'api_key': _key, 'rating': 'pg-13', 'lang': 'id', ...q},
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('Giphy ${res.statusCode}');
    }
    return uraiRespons(jsonDecode(res.body));
  }

  static Future<List<GifItem>> search(String query, {int offset = 0}) => _fetch(
    'search',
    {'q': query.trim(), 'limit': '$ukuranHalaman', 'offset': '$offset'},
  );

  static Future<List<GifItem>> trending({int offset = 0}) =>
      _fetch('trending', {'limit': '$ukuranHalaman', 'offset': '$offset'});
}
