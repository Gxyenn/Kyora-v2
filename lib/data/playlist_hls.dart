import 'package:http/http.dart' as http;

import 'hls_unduh.dart';
import 'models.dart';

/// Hasil baca satu playlist HLS untuk player.
class InfoPlaylistHls {
  const InfoPlaylistHls({required this.terenkripsi, required this.varian});
  final bool terenkripsi;

  /// Varian master (`#EXT-X-STREAM-INF`); kosong untuk playlist media
  /// atau playlist yang tidak terbaca.
  final List<VarianHls> varian;
}

/// Cache playlist HLS per URL stream, hidup di state player (watch /
/// panel nobar): playlist master diambil SEKALI per episode/stream,
/// lalu dipakai ulang untuk cek enkripsi dan daftar kualitas asli.
/// Kegagalan ambil juga di-cache (kualitas tetap `Auto`) supaya menu
/// kualitas tidak menembak jaringan berulang-ulang.
class CachePlaylistHls {
  final Map<String, InfoPlaylistHls> _hasil = {};
  final Map<String, Future<InfoPlaylistHls>> _berjalan = {};

  /// Varian terbukti per URL master, untuk `opsiKualitasPlayer`.
  Map<String, List<VarianHls>> get varianPerUrl => {
    for (final e in _hasil.entries)
      if (e.value.varian.isNotEmpty) e.key: e.value.varian,
  };

  Future<InfoPlaylistHls> info(String url, Map<String, String> headers) {
    final ada = _hasil[url];
    if (ada != null) return Future.value(ada);
    return _berjalan.putIfAbsent(url, () async {
      try {
        final hasil = await _ambil(url, headers);
        _hasil[url] = hasil;
        return hasil;
      } finally {
        _berjalan.remove(url);
      }
    });
  }

  /// Pastikan varian semua stream HLS ini sudah dicoba dibaca
  /// (paralel, yang sudah di-cache tidak diambil lagi).
  Future<void> pastikan(
    EpisodeVideo video,
    Iterable<VideoStream> streams,
  ) async {
    await Future.wait([
      for (final st in streams)
        if (st.isHls) info(st.url, video.headersFor(st)),
    ]);
  }

  Future<InfoPlaylistHls> _ambil(
    String url,
    Map<String, String> headers,
  ) async {
    String? isi;
    try {
      final res = await http
          .get(Uri.parse(url), headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) isi = res.body;
    } catch (_) {
      isi = null;
    }
    // Playlist tak terbaca tidak memblokir pemutaran (biar ExoPlayer
    // yang memutuskan) dan kualitasnya tetap Auto.
    if (isi == null) {
      return const InfoPlaylistHls(terenkripsi: false, varian: []);
    }
    if (hlsTerenkripsi(isi)) {
      return const InfoPlaylistHls(terenkripsi: true, varian: []);
    }
    List<VarianHls> varian;
    try {
      varian = bacaIndukHls(isi, Uri.parse(url)).varian;
    } catch (_) {
      varian = const [];
    }
    if (varian.isEmpty || varian.first.url == url) {
      return InfoPlaylistHls(terenkripsi: false, varian: varian);
    }
    // Master bersih belum tentu variannya bersih: ikuti varian pertama
    // satu tingkat untuk cek enkripsi (hasilnya ikut ter-cache, jadi
    // memilih varian itu nanti tidak mengambil playlist lagi).
    final pertama = await info(varian.first.url, headers);
    return InfoPlaylistHls(terenkripsi: pertama.terenkripsi, varian: varian);
  }
}
