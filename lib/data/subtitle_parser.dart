/// Parser subtitle WebVTT / SRT sederhana untuk overlay pemutar Flutter.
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
  final cues = <SubtitleCue>[];
  final lines = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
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

String cueAt(List<SubtitleCue> cues, Duration position) {
  if (cues.isEmpty) return '';
  // Cues sorted; linear scan is cheap for typical subtitle sizes.
  for (final cue in cues) {
    if (position < cue.start) break;
    if (position >= cue.start && position <= cue.end) return cue.text;
  }
  return '';
}
