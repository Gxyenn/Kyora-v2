import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';

void main() {
  test('defensive strings do not display null, N/A or unknown markers', () {
    expect(textOf(null), '');
    expect(textOf('?'), '');
    expect(textOf('N/A', 'Auto'), 'Auto');
    expect(textOf(8.7), '8.7');
    expect(objectOf(null), isEmpty);
    expect(
      objectsOf([
        null,
        2,
        {'a': 1},
      ]).length,
      1,
    );
  });
  test(
    'anime_slug fallback and numeric score are compatible with VelyDocs',
    () {
      final anime = Anime.fromJson({
        'anime_slug': 'a',
        'title': 'Anime',
        'score': 9.2,
      });
      expect(anime.slug, 'a');
      expect(anime.score, '9.2');
      expect(Anime.fromJson(anime.toJson()).title, 'Anime');
    },
  );
  test(
    'episodes are unique and numerically sorted, including decimal specials',
    () {
      final detail = AnimeDetail.fromJson({
        'title': 'Anime',
        'slug': 'a',
        'episodes': [
          {'slug': 'a-episode-12', 'episode': '12'},
          {'slug': 'a-episode-2', 'episode_number': '2'},
          {'slug': 'a-episode-1'},
          {'slug': 'a-episode-2', 'episode': '2'},
          {'slug': ''},
          {'slug': 'a-episode-1-5', 'episode': '1.5'},
        ],
      });
      expect(detail.episodes.map((e) => e.label), ['1', '1.5', '2', '12']);
    },
  );
  test('unknown explicit value must not block the complete catalogue', () {
    expect(
      AnimeDetail.fromJson({'explicit': '?', 'title': 'Safe'}).isExplicit,
      false,
    );
    expect(AnimeDetail.fromJson({'explicit': 'false'}).isExplicit, false);
    expect(AnimeDetail.fromJson({'explicit': true}).isExplicit, true);
    expect(AnimeDetail.fromJson({'age_rating': 'Rx: Hentai'}).isExplicit, true);
    expect(AnimeDetail.fromJson({'title': '[18+] blocked'}).isExplicit, true);
    expect(
      AnimeDetail.fromJson({
        'genres': [
          {'name': 'Hentai', 'slug': 'hentai'},
        ],
      }).isExplicit,
      true,
    );
  });
  test(
    'stream-specific headers override episode and fallback case-insensitively',
    () {
      final video = EpisodeVideo.fromJson({
        'stream_headers': {
          'Referer': 'https://source.test/',
          'User-Agent': 'episode',
        },
        'streams': [
          {
            'url': 'https://video.test/a.mp4',
            'quality': '720p',
            'headers': {'referer': 'https://specific.test/'},
          },
        ],
      });
      final headers = video.headersFor(video.streams.single);
      expect(headers['referer'], 'https://specific.test/');
      expect(headers['User-Agent'], 'episode');
      expect(headers.keys.where((k) => k.toLowerCase() == 'referer').length, 1);
    },
  );
  test('empty headers preserve neutral User-Agent and HLS host Referer', () {
    final video = EpisodeVideo.fromJson({
      'stream_headers': {'Referer': ''},
      'streams': [
        {
          'url': 'https://video.test/x',
          'headers': {'User-Agent': ''},
        },
        {
          'url': 'https://video.test/master.m3u8',
          'headers': {'User-Agent': '', 'Referer': ''},
        },
      ],
    });
    final neutral = video.headersFor(video.streams.first);
    expect(neutral.containsKey('Referer'), false);
    expect(neutral['User-Agent'], isNotEmpty);
    final hls = video.headersFor(video.streams.last);
    expect(hls['Referer'], 'https://play.xtwap.top/');
    expect(hls['User-Agent'], isNotEmpty);
  });
  test('non-http streams are not passed to native video player', () {
    final video = EpisodeVideo.fromJson({
      'streams': [
        {'url': 'javascript:alert(1)'},
        {'url': ''},
        {'url': 'https://video.test/good'},
      ],
    });
    expect(video.streams.length, 1);
  });
  test(
    'pagination preserves next page even if content filtering empties a page',
    () {
      final page = CatalogPage.fromJson({
        'data': [],
        'pagination': {'next_page': 2},
      }, requestedPage: 1);
      expect(page.hasNext, true);
      expect(page.page, 1);
    },
  );
  test(
    'legacy camelCase history round-trips to the same backend wire format',
    () {
      final history = WatchEntry.fromJson({
        'animeSlug': 'a',
        'animeTitle': 'Anime',
        'episodeSlug': 'e',
        'positionMs': 500,
        'durationMs': 1000,
        'updatedAt': 20,
      });
      expect(history.progress, .5);
      expect(history.completed, false);
      expect(history.toJson()['position_ms'], 500);
      expect(WatchEntry.fromJson(history.toJson()).episodeSlug, 'e');
    },
  );
  test('progress clamps corrupt values and recognizes finished episodes', () {
    expect(
      WatchEntry.fromJson({'position_ms': 200, 'duration_ms': 100}).progress,
      1,
    );
    expect(
      WatchEntry.fromJson({'position_ms': -20, 'duration_ms': 100}).progress,
      0,
    );
    expect(
      WatchEntry.fromJson({'position_ms': 95, 'duration_ms': 100}).completed,
      true,
    );
  });
  test(
    'profile login payload cannot overwrite role, username or custom background',
    () {
      final user = UserProfile.fromJson({
        'id': 'a',
        'name': 'Google',
        'username': 'Custom',
        'role': 'admin',
        'background_url': 'https://images.test/x',
      });
      expect(user.name, 'Custom');
      expect(user.isAdmin, true);
      expect(user.loginPayload.containsKey('background_url'), false);
      expect(user.loginPayload.containsKey('role'), false);
      expect(user.loginPayload.containsKey('username'), false);
    },
  );
}
