import 'package:http/http.dart' as http;

import 'models.dart';
import 'subtitle_parser.dart';

/// Muat cues satu track subtitle: URL utama dulu, lalu `alts` berurutan
/// (VelyDocs) bila gagal/non-200/cues kosong. Alt .m3u8 adalah playlist
/// subtitle: segmen .vtt di dalamnya diambil dan cues-nya digabung.
/// Header track dipakai di semua permintaan. Gagal semua = cues kosong,
/// video tetap berjalan tanpa overlay.
Future<List<SubtitleCue>> muatCuesSubtitle(
  SubtitleTrack track,
  Map<String, String> headers,
) async {
  for (final url in [track.url, ...track.alts]) {
    final cues = await _muatSatu(url, headers);
    if (cues.isNotEmpty) return cues;
  }
  return const [];
}

Future<List<SubtitleCue>> _muatSatu(
  String url,
  Map<String, String> headers,
) async {
  try {
    final res = await http
        .get(Uri.parse(url), headers: headers)
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) return const [];
    final cues = parseSubtitle(res.body);
    if (cues.isNotEmpty) return cues;
    // Bukan file subtitle langsung: mungkin playlist .m3u8 berisi segmen.
    final segmen = segmenSubtitleM3u8(res.body, url);
    if (segmen.isEmpty) return const [];
    final gabung = <SubtitleCue>[];
    for (final s in segmen) {
      try {
        final r = await http
            .get(Uri.parse(s), headers: headers)
            .timeout(const Duration(seconds: 20));
        if (r.statusCode >= 200 && r.statusCode < 300) {
          gabung.addAll(parseSubtitle(r.body));
        }
      } catch (_) {
        // Segmen gagal dilewati, segmen lain tetap dipakai.
      }
    }
    gabung.sort((a, b) => a.start.compareTo(b.start));
    return gabung;
  } catch (_) {
    return const [];
  }
}
