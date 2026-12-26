import 'dart:convert';

import 'package:http/http.dart' as http;

/// Pencarian GIF lewat Giphy. Kunci dapat diganti saat build dengan
/// `--dart-define=KYORA_GIPHY_KEY=...`; kunci beta publik dipakai sebagai fallback.
/// Bila jaringan/Giphy gagal, UI memakai GIF yang disimpan pengguna.
class GifItem {
  const GifItem(this.id, this.url, this.preview, this.title);
  final String id, url, preview, title;
}

abstract final class GifService {
  static const _key = String.fromEnvironment(
    'KYORA_GIPHY_KEY',
    defaultValue: 'dc6zaTOxFJmzC',
  );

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
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final data = body['data'] is List ? body['data'] as List : const [];
    final out = <GifItem>[];
    for (final raw in data) {
      if (raw is! Map) continue;
      final images = raw['images'] is Map ? raw['images'] as Map : const {};
      final fixed = images['fixed_height'] is Map
          ? images['fixed_height'] as Map
          : const {};
      final downsized = images['downsized_medium'] is Map
          ? images['downsized_medium'] as Map
          : const {};
      final url = '${fixed['url'] ?? downsized['url'] ?? ''}';
      final preview = '${fixed['url'] ?? downsized['url'] ?? ''}';
      if (url.isEmpty || !url.startsWith('http')) continue;
      out.add(
        GifItem(
          '${raw['id'] ?? url.hashCode}',
          url,
          preview,
          '${raw['title'] ?? ''}',
        ),
      );
    }
    return out;
  }

  static Future<List<GifItem>> search(String query) =>
      _fetch('search', {'q': query.trim(), 'limit': '24'});

  static Future<List<GifItem>> trending() =>
      _fetch('trending', {'limit': '24'});
}
