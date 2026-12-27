import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../screens/public_profile_screen.dart';
import '../theme.dart';
import 'common.dart';

/// Ketuk @mention → profil orangnya (Kotlin `ChatCommon.kt`): resolusi
/// `GET /handle/id`, cadangan saran persis; tak ditemukan → pesan ringan.
Future<void> bukaProfilMention(BuildContext context, String handle) async {
  final cloud = context.read<AppState>().cloud;
  String? id;
  try {
    id =
        await cloud.handleId(handle) ??
        (await cloud.mentionSuggestions(handle))
            .where((s) => s.handle.toLowerCase() == handle.toLowerCase())
            .firstOrNull
            ?.id;
  } catch (_) {
    id = null;
  }
  if (!context.mounted) return;
  if (id == null || id.isEmpty) {
    message(context, 'Pengguna @$handle tidak ditemukan.');
    return;
  }
  openPage(context, PublicProfileScreen(userId: id));
}

/// Teks gelembung chat bersama: `@nama` disorot dan bisa diketuk.
///
/// Bubble chat global/DM tinggal di `global_chat_screen.dart`, chat clan di
/// `clan_subscreens.dart`, komentar di `comments_sheet.dart` — tidak ada
/// komponen bubble bersama, jadi bagian teksnya yang disatukan di sini
/// (cerminan `TagMention.sorot` Kotlin). Layar lain tinggal mengganti
/// `Text(isi)` menjadi `TeksMention(isi, onMention: ...)`.
class TeksMention extends StatefulWidget {
  const TeksMention(
    this.teks, {
    super.key,
    this.style,
    required this.onMention,
  });

  final String teks;
  final TextStyle? style;

  /// Dipanggil dengan nama tag tanpa `@` saat mention diketuk.
  final ValueChanged<String> onMention;

  @override
  State<TeksMention> createState() => _TeksMentionState();
}

class _TeksMentionState extends State<TeksMention> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final dasar =
        widget.style ??
        const TextStyle(color: K.text, fontSize: 13.5, height: 1.4);
    return Text.rich(
      TextSpan(
        style: dasar,
        children: spansMention(
          widget.teks,
          warna: K.accent,
          buatRecognizer: (handle) {
            final r = TapGestureRecognizer()
              ..onTap = () => widget.onMention(handle);
            _recognizers.add(r);
            return r;
          },
        ),
      ),
    );
  }
}

/// `@nama` di dalam teks — bukan bagian email/URL (tidak didahului huruf,
/// angka, `_ . @ / :`), sama seperti `POLA_TAG` Kotlin.
final polaMention = RegExp(
  r'(?<![A-Za-z0-9_.@/:])@([A-Za-z0-9][A-Za-z0-9_.]{2,19})',
);

/// Nama tag yang disebut di [teks], tanpa `@` dan tanpa titik akhir kalimat.
List<String> mentionDiTeks(String teks) => [
  for (final m in polaMention.allMatches(teks))
    if (m.group(1)!.replaceAll(RegExp(r'\.+$'), '') case final nama
        when nama.length >= 3)
      nama,
];

/// Potong [teks] menjadi span biasa + span `@nama` tebal berwarna [warna]
/// yang diketuk lewat recognizer dari [buatRecognizer].
List<InlineSpan> spansMention(
  String teks, {
  required Color warna,
  required GestureRecognizer Function(String handle) buatRecognizer,
}) {
  if (!teks.contains('@')) return [TextSpan(text: teks)];
  final spans = <InlineSpan>[];
  var akhir = 0;
  for (final m in polaMention.allMatches(teks)) {
    // Titik di ujung (akhir kalimat) bukan bagian nama.
    final nama = m.group(1)!.replaceAll(RegExp(r'\.+$'), '');
    if (nama.length < 3) continue;
    final awal = m.start;
    final selesai = awal + 1 + nama.length;
    if (awal > akhir) spans.add(TextSpan(text: teks.substring(akhir, awal)));
    spans.add(
      TextSpan(
        text: teks.substring(awal, selesai),
        style: TextStyle(color: warna, fontWeight: FontWeight.bold),
        recognizer: buatRecognizer(nama),
      ),
    );
    akhir = selesai;
  }
  if (akhir < teks.length) spans.add(TextSpan(text: teks.substring(akhir)));
  return spans;
}
