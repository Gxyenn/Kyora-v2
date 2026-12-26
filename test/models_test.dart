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

  test('comment tree keeps pinned, edited, parent and nested reply counts', () {
    final roots = [
      CommentItem.fromJson({
        'id': 'c1',
        'body': 'Induk',
        'created_at': 100,
        'updated_at': 200,
        'pinned': true,
        'author': {'id': 'u1', 'name': 'Admin', 'role': 'admin'},
        'likes': 3,
        'liked': true,
        'replies': [
          {
            'id': 'c2',
            'parent_id': 'c1',
            'body': 'Balasan',
            'created_at': 150,
            'author': {'id': 'u2', 'name': 'Member'},
            'replies': [
              {
                'id': 'c3',
                'parent_id': 'c2',
                'body': 'Balasan bertingkat',
                'created_at': 180,
                'author': {'id': 'u3', 'name': 'Member 2'},
              },
            ],
          },
        ],
      }),
    ];
    final c1 = roots.single;
    expect(c1.pinned, true);
    expect(c1.edited, true);
    expect(c1.liked, true);
    expect(c1.userId, 'u1');
    expect(c1.replyCount, 2);
    expect(c1.latestActivity, 180);
    expect(c1.replies.single.parentId, 'c1');
    expect(c1.replies.single.replies.single.parentId, 'c2');
  });
  test('leaderboard entries parse defensive values and defaults', () {
    final level = LeaderLevelEntry.fromJson({
      'rank': 1,
      'user_id': 'u1',
      'username': 'Penonton',
      'xp': '2500',
      'level': 3,
      'tier': 'Silver',
    });
    expect(level.rank, 1);
    expect(level.xp, 2500);
    expect(level.level, 3);
    expect(level.tier, 'Silver');
    final giveaway = GiveawayLeaderEntry.fromJson({
      'rank': 2,
      'username': '',
      'total_days': 30,
      'recipients': 4,
    });
    expect(giveaway.username, 'Penonton');
    expect(giveaway.totalDays, 30);
    final clan = ClanLeaderEntry.fromJson({
      'rank': 3,
      'clan_id': 'c1',
      'name': 'Squad',
      'level': 0,
      'total_xp': '1200',
    });
    expect(clan.level, 1);
    expect(clan.totalXp, 1200);
  });

  test('english title, public profile, activity, inbox and xp gain parse', () {
    final anime = Anime.fromJson({
      'anime_slug': 'a',
      'title': 'Judul',
      'title_english': 'English Title',
    });
    expect(anime.titleEnglish, 'English Title');
    expect(anime.toJson()['title_english'], 'English Title');

    final profile = PublicProfile.fromJson({
      'id': 'u1',
      'name': 'Nakama',
      'username': 'nakama',
      'avatar_url': 'https://img.test/a.png',
      'role': 'admin',
      'xp': 2500,
    });
    expect(profile.id, 'u1');
    expect(profile.name, 'Nakama');
    expect(profile.displayName, 'nakama');
    expect(profile.isAdmin, true);
    expect(profile.roleLabel, isNotEmpty);

    final activity = ProfileActivity.fromJson({
      'visible': false,
      'comments': [
        {'id': 'c1', 'episode_slug': 'ep', 'body': 'Halo'},
      ],
      'history': [
        {'anime_slug': 'a', 'episode_slug': 'a-1'},
      ],
    });
    expect(activity.visible, false);
    expect(activity.comments.single.body, 'Halo');
    expect(activity.history.single.episodeSlug, 'a-1');

    final inbox = InboxState.fromJson({
      'unread': 2,
      'items': [
        {
          'id': 'i1',
          'kind': 'reply',
          'title': 'Balasan',
          'from_name': 'Sari',
          'is_read': false,
        },
        {'id': ''},
      ],
    });
    expect(inbox.unread, 2);
    expect(inbox.items.single.isReply, true);

    final gain = XpGain.fromJson({'gained': 120, 'total': 2100, 'kyrstal': 25});
    expect(gain.naikLevel, true);
    expect(gain.level, 3);
    expect(gain.kyrstal, 25);
  });
}
