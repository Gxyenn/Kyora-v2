import 'package:flutter/material.dart';

import '../theme.dart';

/// Renderer markdown ringan untuk balasan Chat AI: judul kecil,
/// **tebal**, *miring*, `kode`, blok kode, daftar, kutipan, tautan.
/// HTML tidak dieksekusi; teks mentah selalu aman ditampilkan.
class MarkdownAi extends StatelessWidget {
  const MarkdownAi(this.teks, {super.key, this.warna = K.text});

  final String teks;
  final Color warna;

  static const _dasar = TextStyle(fontSize: 14.5, height: 1.45);

  @override
  Widget build(BuildContext context) {
    final blok = <Widget>[];
    final baris = teks.split('\n');
    var i = 0;
    while (i < baris.length) {
      final b = baris[i];
      final trim = b.trim();
      if (trim.isEmpty) {
        i++;
        continue;
      }
      // Blok kode ``` … ```
      if (trim.startsWith('```')) {
        final isi = <String>[];
        i++;
        while (i < baris.length && !baris[i].trim().startsWith('```')) {
          isi.add(baris[i]);
          i++;
        }
        i++;
        blok.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF14121C),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              isi.join('\n'),
              style: const TextStyle(
                color: K.secondaryText,
                fontSize: 12.5,
                height: 1.4,
                fontFamily: 'monospace',
              ),
            ),
          ),
        );
        continue;
      }
      // Judul # / ## / ###
      final judul = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(trim);
      if (judul != null) {
        blok.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Text.rich(
              TextSpan(
                children: _inline(judul.group(2)!),
                style: _dasar.copyWith(
                  color: warna,
                  fontSize: judul.group(1)!.length == 1 ? 17 : 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        );
        i++;
        continue;
      }
      // Daftar - / * / 1.
      final item = RegExp(r'^(?:[-*•]|\d+[.)])\s+(.+)$').firstMatch(trim);
      if (item != null) {
        final nomor = RegExp(r'^(\d+)').firstMatch(trim)?.group(1);
        blok.add(
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 1, bottom: 1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 20,
                  child: Text(
                    nomor == null ? '•' : '$nomor.',
                    style: _dasar.copyWith(color: K.accent),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: _inline(item.group(1)!),
                      style: _dasar.copyWith(color: warna),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        i++;
        continue;
      }
      // Kutipan >
      if (trim.startsWith('> ')) {
        blok.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: K.accent, width: 3),
              ),
            ),
            child: Text.rich(
              TextSpan(
                children: _inline(trim.substring(2)),
                style: _dasar.copyWith(
                  color: K.secondaryText,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ),
        );
        i++;
        continue;
      }
      // Paragraf: gabung baris berurutan.
      final para = <String>[trim];
      i++;
      while (i < baris.length) {
        final t = baris[i].trim();
        if (t.isEmpty ||
            t.startsWith('```') ||
            t.startsWith('#') ||
            t.startsWith('> ') ||
            RegExp(r'^(?:[-*•]|\d+[.)])\s+').hasMatch(t)) {
          break;
        }
        para.add(t);
        i++;
      }
      blok.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Text.rich(
            TextSpan(
              children: _inline(para.join('\n')),
              style: _dasar.copyWith(color: warna),
            ),
          ),
        ),
      );
    }
    if (blok.isEmpty) {
      return Text(teks, style: _dasar.copyWith(color: warna));
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: blok,
      ),
    );
  }

  /// Inline: **tebal**, *miring*, `kode`, [teks](url), ~~coret~~.
  List<TextSpan> _inline(String s) {
    final pola = RegExp(
      r'(\*\*[^*]+\*\*|\*[^*\n]+\*|`[^`\n]+`|~~[^~]+~~'
      r'|\[[^\]]+\]\([^)\s]+\))',
    );
    final hasil = <TextSpan>[];
    var pos = 0;
    for (final m in pola.allMatches(s)) {
      if (m.start > pos) hasil.add(TextSpan(text: s.substring(pos, m.start)));
      final token = m.group(0)!;
      if (token.startsWith('**')) {
        hasil.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        );
      } else if (token.startsWith('`')) {
        hasil.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              color: K.secondaryText,
              backgroundColor: Color(0xFF14121C),
            ),
          ),
        );
      } else if (token.startsWith('~~')) {
        hasil.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(
              decoration: TextDecoration.lineThrough,
            ),
          ),
        );
      } else if (token.startsWith('[')) {
        final tautan = RegExp(r'\[([^\]]+)\]\(([^)]+)\)').firstMatch(token)!;
        hasil.add(
          TextSpan(
            text: tautan.group(1),
            style: TextStyle(
              color: K.accent,
              decoration: TextDecoration.underline,
              decorationColor: K.accent,
            ),
          ),
        );
      } else {
        hasil.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      pos = m.end;
    }
    if (pos < s.length) hasil.add(TextSpan(text: s.substring(pos)));
    return hasil;
  }
}
