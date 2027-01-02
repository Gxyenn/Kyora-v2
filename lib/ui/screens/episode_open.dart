import 'film_player.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/title_pref.dart';
import '../../data/catalog_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'reader_screen.dart';
import 'watch_screen.dart';

/// Buka pemutar dari slug episode. Bila `animeSlug` diketahui, langsung dipakai;
/// jika tidak, slug anime ditebak dari pola slug episode (`...-episode-12`).
Future<void> openEpisodeSlug(
  BuildContext context,
  String episodeSlug, {
  String? animeSlug,
  String? animeTitle,
  String? poster,
  String? komentarId,
}) async {
  final clean = episodeSlug.trim();
  if (clean.isEmpty) {
    message(context, 'Episode tidak diketahui.');
    return;
  }
  // Riwayat/bookmark film: langsung ke pemutar film.
  if (clean.startsWith('fm--')) {
    await putarFilm(context, clean, animeTitle ?? '');
    return;
  }
  final api = context.read<AppState>().catalog;
  final kandidat = <String>[];
  void tambah(String s) {
    final v = s.trim();
    if (v.isNotEmpty && !kandidat.contains(v)) kandidat.add(v);
  }

  if (animeSlug != null && animeSlug.trim().isNotEmpty) {
    tambah(animeSlug.trim());
  } else {
    for (final pola in [
      RegExp(r'^(.*?)-chapter-.*$', caseSensitive: false),
      RegExp(r'^(.*?)-episode-.*$', caseSensitive: false),
      RegExp(r'^(.*?)-eps?-?\d+.*$', caseSensitive: false),
      RegExp(r'^(.*?)-ep-?\d+.*$', caseSensitive: false),
    ]) {
      final m = pola.firstMatch(clean);
      if (m != null) tambah(m.group(1)!);
    }
    tambah(clean);
  }

  try {
    for (var i = 0; i < kandidat.length; i++) {
      final slug = kandidat[i];
      AnimeDetail detail;
      try {
        detail = await api.detail(slug);
      } catch (_) {
        continue;
      }
      if (!context.mounted) return;
      Episode? episode;
      for (final e in detail.episodes) {
        if (e.slug == clean) {
          episode = e;
          break;
        }
      }
      // Slug lama (format API Kotlin) tidak cocok persis: cocokkan nomor
      // episodenya bila detail berhasil dimuat.
      if (episode == null) {
        final nomor = episodeNumberFromSlug(clean);
        if (nomor > 0) {
          for (final e in detail.episodes) {
            if (episodeNumberFromSlug(e.slug) == nomor ||
                int.tryParse(e.number) == nomor) {
              episode = e;
              break;
            }
          }
        }
      }
      // Kandidat pertama bisa saja berupa slug anime (mis. dibuka dari riwayat).
      if (episode == null &&
          i == 0 &&
          slug == clean &&
          detail.episodes.isNotEmpty) {
        episode = detail.episodes.first;
      }
      if (episode == null) continue;
      await openPage(
        context,
        // Donghua juga Watch; hanya manga/manhwa/manhua yang Reader.
        !CatalogApi.slugKomik(episode.slug)
            ? WatchScreen(
                detail: detail,
                initialEpisode: episode,
                komentarAwal: komentarId,
              )
            : ReaderScreen(
                slug: episode.slug,
                title: judul(detail.anime),
                detail: detail,
              ),
      );
      return;
    }
    if (!context.mounted) return;
    // Fallback seperti Kotlin: buka langsung dari slug episode tersimpan
    // tanpa gerbang detail, selama endpoint episode/chapter masih
    // menjawab slug lama itu.
    if (CatalogApi.slugKomik(clean)) {
      await openPage(
        context,
        ReaderScreen(slug: clean, title: animeTitle ?? ''),
      );
      return;
    }
    try {
      final video = await api.episode(clean);
      if (!context.mounted) return;
      final slugAnime = video.animeSlug.isNotEmpty
          ? video.animeSlug
          : (animeSlug ?? clean);
      final judulAnime = video.animeTitle.isNotEmpty
          ? video.animeTitle
          : (animeTitle ?? video.title);
      final detail = AnimeDetail.fromJson({
        'slug': slugAnime,
        'title': judulAnime,
        'poster': poster ?? '',
        'episodes': [
          if (video.prevEpisode.isNotEmpty)
            {'slug': video.prevEpisode, 'title': 'Episode sebelumnya'},
          {
            'slug': clean,
            'title': video.title.isEmpty ? 'Episode' : video.title,
            'episode_number': video.episode,
          },
          if (video.nextEpisode.isNotEmpty)
            {'slug': video.nextEpisode, 'title': 'Episode berikutnya'},
        ],
      });
      await openPage(
        context,
        WatchScreen(
          detail: detail,
          initialEpisode: Episode(clean, video.title, video.episode),
          komentarAwal: komentarId,
        ),
      );
      return;
    } catch (_) {
      // Endpoint episode pun tidak menjawab: baru dinyatakan tidak ada.
    }
    if (context.mounted) {
      message(
        context,
        animeTitle == null || animeTitle.isEmpty
            ? 'Episode ini sudah tidak tersedia.'
            : 'Episode “$animeTitle” sudah tidak tersedia.',
      );
    }
  } catch (e) {
    if (context.mounted) message(context, e);
  }
}
