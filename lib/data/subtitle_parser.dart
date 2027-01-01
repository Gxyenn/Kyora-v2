/// Parser subtitle WebVTT / SRT / ASS-SSA sederhana untuk overlay pemutar
/// Flutter. ASS hanya diambil dialogue + timing-nya (override tags dibuang),
/// meniru track TEXT_SSA ExoPlayer di Kotlin sebatas teks tampil.
class SubtitleCue {
  const SubtitleCue(this.start, this.end, this.text);
  final Duration start, end;
  final String text;
}

Duration? _parseTime(String raw) {
  final s = raw.trim().replaceAll(',', '.');
  final parts = s.split(':');
  if (parts.length < 2) return null;
  try {
    final secParts = parts.last.split('.');
    final seconds = int.parse(secParts.first);
    // Pecahan ASS adalah centidetik (2 digit); padRight membuat ".50" = 500ms,
    // sama seperti milidetik VTT/SRT yang memang 3 digit.
    final millis = secParts.length > 1
        ? int.parse(secParts.last.padRight(3, '0').substring(0, 3))
        : 0;
    final minutes = int.parse(parts[parts.length - 2]);
    final hours = parts.length > 2 ? int.parse(parts[parts.length - 3]) : 0;
    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: millis,
    );
  } catch (_) {
    return null;
  }
}

String _cleanCueText(String raw) => raw
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll(RegExp(r'\{\\[^}]*\}'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('\r', '')
    .trim();

List<SubtitleCue> parseSubtitle(String raw) {
  final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (_terlihatAss(text)) return _parseAss(text);
  final cues = <SubtitleCue>[];
  final lines = text.split('\n');
  var i = 0;
  while (i < lines.length) {
    final line = lines[i].trim();
    final arrow = line.indexOf('-->');
    if (arrow == -1) {
      i++;
      continue;
    }
    final start = _parseTime(line.substring(0, arrow));
    final endRaw = line.substring(arrow + 3).trim().split(RegExp(r'\s+')).first;
    final end = _parseTime(endRaw);
    i++;
    final textLines = <String>[];
    while (i < lines.length && lines[i].trim().isNotEmpty) {
      final clean = _cleanCueText(lines[i]);
      if (clean.isNotEmpty) textLines.add(clean);
      i++;
    }
    if (start != null && end != null && end > start && textLines.isNotEmpty) {
      cues.add(SubtitleCue(start, end, textLines.join('\n')));
    }
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

bool _terlihatAss(String text) {
  final awal = text.length > 4096 ? text.substring(0, 4096) : text;
  return awal.contains('[Script Info]') ||
      awal.contains('[Events]') ||
      RegExp(r'^Dialogue:', multiLine: true).hasMatch(awal);
}

/// Bersihkan teks dialogue ASS: buang override tags `{...}` (termasuk blok
/// gambar `\p`), ubah `\N`/`\n` jadi baris baru dan `\h` jadi spasi keras.
String _cleanAssText(String raw) {
  var s = raw.replaceAll(RegExp(r'\{[^}]*\}'), '');
  s = s
      .replaceAll(r'\N', '\n')
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\h', '\u00A0');
  return s
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .join('\n')
      .trim();
}

List<SubtitleCue> _parseAss(String text) {
  // Urutan field bawaan SSA/ASS bila baris Format tidak ada.
  var format = const [
    'Layer',
    'Start',
    'End',
    'Style',
    'Name',
    'MarginL',
    'MarginR',
    'MarginV',
    'Effect',
    'Text',
  ];
  var diEvents = false;
  final cues = <SubtitleCue>[];
  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.startsWith('[')) {
      diEvents = line.toLowerCase() == '[events]';
      continue;
    }
    if (!diEvents && !line.startsWith('Dialogue:')) continue;
    if (line.startsWith('Format:')) {
      final fields = line
          .substring('Format:'.length)
          .split(',')
          .map((f) => f.trim())
          .toList();
      if (fields.length >= 3) format = fields;
      continue;
    }
    if (!line.startsWith('Dialogue:')) continue;
    final body = line.substring('Dialogue:'.length).trimLeft();
    // Text adalah field terakhir dan boleh mengandung koma: belah hanya
    // sebanyak format-1 koma pertama.
    final parts = <String>[];
    var sisa = body;
    for (var i = 0; i < format.length - 1; i++) {
      final koma = sisa.indexOf(',');
      if (koma == -1) break;
      parts.add(sisa.substring(0, koma));
      sisa = sisa.substring(koma + 1);
    }
    parts.add(sisa);
    if (parts.length < format.length) continue;
    String? field(String nama) {
      final idx = format.indexWhere(
        (f) => f.toLowerCase() == nama.toLowerCase(),
      );
      return idx == -1 ? null : parts[idx];
    }

    final start = _parseTime(field('Start') ?? '');
    final end = _parseTime(field('End') ?? '');
    final teks = _cleanAssText(field('Text') ?? '');
    if (start != null && end != null && end > start && teks.isNotEmpty) {
      cues.add(SubtitleCue(start, end, teks));
    }
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

String cueAt(List<SubtitleCue> cues, Duration position) {
  if (cues.isEmpty) return '';
  // Cues sorted; linear scan is cheap for typical subtitle sizes.
  for (final cue in cues) {
    if (position < cue.start) break;
    if (position >= cue.start && position <= cue.end) return cue.text;
  }
  return '';
}

/// URL segmen subtitle dari playlist .m3u8 (alt subtitle VelyDocs):
/// baris bukan komentar yang menunjuk .vtt/.srt/.ass, di-resolve relatif
/// terhadap URL playlist. Murni, tanpa jaringan.
List<String> segmenSubtitleM3u8(String playlist, String urlPlaylist) {
  final dasar = Uri.tryParse(urlPlaylist);
  if (dasar == null) return const [];
  final out = <String>[];
  for (final baris in playlist.split('\n')) {
    final b = baris.trim();
    if (b.isEmpty || b.startsWith('#')) continue;
    final path = b.split('?').first.toLowerCase();
    if (!path.endsWith('.vtt') &&
        !path.endsWith('.srt') &&
        !path.endsWith('.ass') &&
        !path.endsWith('.ssa')) {
      continue;
    }
    out.add(dasar.resolve(b).toString());
  }
  return out;
}
