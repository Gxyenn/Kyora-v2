import 'package:flutter/foundation.dart';

import '../data/models.dart';

/// Sakelar judul English (global, mengikuti preferensi perangkat).
final ValueNotifier<bool> englishTitles = ValueNotifier<bool>(false);

/// Judul yang ditampilkan: judul English bila sakelar aktif dan tersedia.
String judul(Anime anime) =>
    englishTitles.value && anime.titleEnglish.isNotEmpty
    ? anime.titleEnglish
    : anime.title;

String judulTeks(String title, String titleEnglish) =>
    englishTitles.value && titleEnglish.isNotEmpty ? titleEnglish : title;
