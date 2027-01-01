import 'dart:convert';
import '../core/config.dart';
import 'hls_unduh.dart';

typedef Json = Map<String, dynamic>;
Json objectOf(dynamic value) => value is Map
    ? value.map((key, value) => MapEntry(key.toString(), value))
    : <String, dynamic>{};
List<Json> objectsOf(dynamic value) =>
    value is List ? value.whereType<Map>().map(objectOf).toList() : <Json>[];
String textOf(dynamic value, [String fallback = '']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty || text == 'N/A' || text == '?' || text == 'null'
      ? fallback
      : text;
}

int intOf(dynamic value, [int fallback = 0]) =>
    num.tryParse('$value')?.toInt() ?? fallback;

/// Teks preview pesan/komentar untuk profil, notifikasi, daftar chat,
/// dan banner: stiker cukup tertulis "Mengirim stiker", bukan body
/// mentah `#stk <url>`.
String teksPreviewPesan(String body) {
  final t = body.trim();
  if (t.startsWith('#stk ')) return 'Mengirim stiker';
  if (t.startsWith('#gift ')) return 'Gift VIP';
  return body;
}

/// Kunci riwayat pencarian per mode konten — port SearchScreen Kotlin
/// (`recent` untuk anime, `recent_<mode>` untuk mode lain). Kunci anime
/// mempertahankan kunci lama Flutter supaya riwayat yang ada tidak hilang;
/// mode lain (donghua/komik) terpisah.
String kunciRiwayatCari(String mode) =>
    mode == 'anime' ? 'kyora_search_recent' : 'kyora_search_recent_$mode';

/// Tambah kata ke riwayat: terbaru dulu, tanpa duplikat (abaikan kapital),
/// maksimal 8, minimal 2 huruf — persis `simpanTerakhir` Kotlin.
List<String> tambahRiwayatCari(List<String> lama, String kata) {
  final bersih = kata.trim();
  if (bersih.length < 2) return lama;
  return [
    bersih,
    ...lama.where((s) => s.toLowerCase() != bersih.toLowerCase()),
  ].take(8).toList();
}

/// Header gambar persis `HeaderGambarInterceptor` Kotlin: UA browser seluler
/// + `Accept` tanpa AVIF (CDN yang mengirim AVIF membuat poster kosong di
/// Android lama). Tanpa `Referer`, sama seperti Kotlin.
const Map<String, String> headerGambarKyora = {
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
  'Accept': 'image/webp,image/png,image/jpeg,image/gif,image/*;q=0.8,*/*;q=0.5',
};

/// Port `normalisasiPoster` Kotlin: rapikan URL poster katalog yang tanpa
/// skema, terbungkus kutip, atau berisi spasi/karakter terlarang. URL yang
/// sudah benar dan path relatif murni dikembalikan apa adanya.
String normalisasiPoster(String? mentah) {
  var url = mentah?.trim() ?? '';
  while (url.length >= 2 &&
      ((url.startsWith('"') && url.endsWith('"')) ||
          (url.startsWith("'") && url.endsWith("'")))) {
    url = url.substring(1, url.length - 1).trim();
  }
  // Kotlin trim('"', '\'') membuang kutip di kedua ujung walau tak berpasangan.
  url = url.replaceAll(
    RegExp(
      r'^["'
      "'"
      r']+|["'
      "'"
      r']+$',
    ),
    '',
  );
  if (url.isEmpty) return '';
  if (url.startsWith('//')) {
    url = 'https:$url';
  } else if (!url.toLowerCase().startsWith('http://') &&
      !url.toLowerCase().startsWith('https://')) {
    final awal = url.split('/').first;
    final mirip =
        awal.contains('.') &&
        !awal.contains(' ') &&
        !url.startsWith('/') &&
        !url.contains('://');
    if (mirip) url = 'https://$url';
  }
  const ganti = {
    ' ': '%20',
    '|': '%7C',
    '[': '%5B',
    ']': '%5D',
    '{': '%7B',
    '}': '%7D',
  };
  if (ganti.keys.any(url.contains)) {
    url = url.split('').map((c) => ganti[c] ?? c).join();
  }
  return url;
}

/// Slug genre dari nama — port `slugGenre` Kotlin.
String slugGenre(String nama) => nama
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// Genre dari payload dalam bentuk apa pun (port `parseGenresFleksibel`
/// Kotlin): array objek `{name, slug}`, array string polos, atau satu string
/// dipisah koma/titik koma/garis miring.
List<Genre> parseGenreFleksibel(dynamic value) {
  Genre? dariNama(String mentah) {
    final nama = mentah.trim().replaceAll(RegExp(r',+$'), '');
    return nama.isEmpty ? null : Genre(nama, slugGenre(nama));
  }

  if (value is List) {
    return [
      for (final e in value)
        if (e is Map) Genre.fromJson(objectOf(e)) else ?dariNama('$e'),
    ].where((g) => g.slug.isNotEmpty).toList();
  }
  if (value is String) {
    return [for (final n in value.split(RegExp(r'[,;/]'))) ?dariNama(n)];
  }
  return const [];
}

/// Poster dari payload katalog: sebagian sumber daftar mengirim `poster`
/// kosong/relatif padahal field gambar lain berisi URL absolut yang sama
/// seperti yang dipakai detail — ambil yang pertama benar-benar bisa
/// dimuat (http/https), jangan berhenti di field pertama yang terisi.
String _posterDari(Json json) {
  var cadangan = '';
  for (final kunci in const [
    'poster',
    'poster_url',
    'image',
    'image_url',
    'cover',
    'cover_url',
    'thumbnail',
    'banner',
  ]) {
    final url = normalisasiPoster(textOf(json[kunci]));
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    if (cadangan.isEmpty) cadangan = url;
  }
  return cadangan;
}

class Anime {
  const Anime({
    required this.slug,
    required this.title,
    this.titleEnglish = '',
    this.poster = '',
    this.type = '',
    this.quality = '',
    this.score = '',
    this.episode = '',
    this.status = '',
    this.episodeSlug = '',
    this.source = '',
    this.relation = '',
    this.synopsis = '',
    this.studio = '',
    this.genres = const [],
    this.tanggal = '',
    this.tanggalTamat = '',
    this.totalEpisodes = '',
    this.ageRating = '',
    this.explicit = '',
    this.releaseDisplay = '',
    this.releaseDateTimeWib = '',
    this.countdownText = '',
    this.trailerUrl = '',
    this.banner = '',
    this.season = '',
    this.availableOnSource,
  });
  factory Anime.fromJson(Json json) => Anime(
    slug: textOf(json['slug'], textOf(json['anime_slug'])),
    title: textOf(json['title'], 'Tanpa judul'),
    titleEnglish: textOf(json['title_english']),
    poster: _posterDari(json),
    type: textOf(json['type']),
    // API baru memakai `format` (TV/Movie/ONA…) sebagai pengganti `quality`.
    quality: textOf(json['quality'], textOf(json['format'])),
    score: textOf(json['score']),
    episode: textOf(
      json['episode'],
      textOf(json['latest_chapter']).replaceFirst('Chapter', 'Ch.'),
    ),
    status: textOf(json['status']),
    episodeSlug: textOf(
      json['episode_slug'],
      textOf(json['latest_chapter_slug']),
    ),
    source: textOf(json['source']),
    relation: textOf(json['relation']),
    synopsis: textOf(json['synopsis']),
    // Kartu donghua membawa `network`, kartu komik `author`/`theme`
    // sebagai pengganti studio/genre (VelyDocs v3).
    studio: textOf(
      json['studio'],
      textOf(json['studios'], textOf(json['network'], textOf(json['author']))),
    ),
    genres: () {
      final g = parseGenreFleksibel(
        json['genres'] ?? json['genre'],
      ).map((g) => g.name).toList();
      final theme = textOf(json['theme']);
      return g.isNotEmpty || theme.isEmpty ? g : [theme];
    }(),
    // Kotlin `tanggal`: aired/released/.../updated, hanya tanggal mulai.
    // Kartu komik mengutamakan `updated` relatif ("3 jam lalu") sebagai
    // sumber jadwal rilis, bukan tanggal rilis pertamanya.
    tanggal: _tanggal(json),
    tanggalTamat: _tanggalTamat(json),
    totalEpisodes: textOf(
      json['total_episodes'],
      textOf(json['total_chapters']),
    ),
    ageRating: textOf(json['age_rating']),
    explicit: textOf(json['explicit']),
    releaseDisplay: textOf(
      json['release_date_display'],
      textOf(json['release_display']),
    ),
    releaseDateTimeWib: textOf(json['release_datetime_wib']),
    countdownText: textOf(json['countdown_text']),
    trailerUrl: textOf(json['trailer_url'], textOf(json['trailer'])),
    banner: textOf(json['banner'], textOf(json['banner_url'])),
    season: textOf(json['season']),
    availableOnSource: json['available_on_source'] is bool
        ? json['available_on_source'] as bool
        : null,
  );
  static String _tanggal(Json json) {
    // Komik VelyDocs: `updated` adalah waktu chapter terbaru; field
    // tanggal rilis (bila ikut) tidak boleh menutupinya, kalau tidak
    // sintesis jadwal komik membaca tanggal lama dan membuang judulnya.
    final komik =
        const {
          'manga',
          'manhwa',
          'manhua',
          'comic',
        }.contains(textOf(json['type']).toLowerCase()) ||
        textOf(json['latest_chapter_slug']).isNotEmpty;
    for (final k
        in komik
            ? const [
                'updated',
                'updated_at',
                'aired',
                'released',
                'release_date',
                'start_date',
              ]
            : const [
                'aired',
                'released',
                'release_date',
                'start_date',
                'updated',
                'updated_at',
              ]) {
      final v = textOf(json[k]);
      if (v.isNotEmpty) return v.split(' s/d').first.trim();
    }
    return '';
  }

  /// Tanggal tamat: bagian sesudah " s/d" pada `aired`
  /// ("20 Jun 2026 s/d 5 Sep 2026"), atau `end_date` bila dikirim terpisah.
  /// "?" (belum tamat) dibuang `textOf`.
  static String _tanggalTamat(Json json) {
    final aired = textOf(json['aired']);
    if (aired.contains(' s/d')) {
      final akhir = textOf(aired.split(' s/d').last);
      if (akhir.isNotEmpty) return akhir;
    }
    return textOf(json['end_date'], textOf(json['finished_date']));
  }

  final String slug, title, titleEnglish, poster, type, quality, score;
  final String episode, status, episodeSlug;

  /// Nama sumber dari API (Kotlin: `anime.source ?: ""`). Klien tidak lagi
  /// mengarang nama sumber; urusan server.
  final String source;

  /// Relasi ke judul lain (`relation`, mis. "Sequel") bila dikirim daftar.
  final String relation;

  /// Hanya untuk tampilan kartu daftar, tidak ikut disimpan di [toJson].
  final String synopsis, studio;
  final List<String> genres;

  /// Tanggal tayang / teks update relatif; hanya tampilan + jadwal komik.
  final String tanggal;

  /// Tanggal tamat tayang bila sudah selesai; kosong bila belum/diketahui.
  final String tanggalTamat;
  final String totalEpisodes;

  /// `age_rating` bila ikut dikirim di daftar ("Rx: Hentai" = dewasa).
  final String ageRating;

  /// `explicit` apa adanya dari payload daftar/detail ("" bila tidak dikirim).
  final String explicit;

  /// Info upcoming VelyDocs; kosong pada daftar biasa.
  final String releaseDisplay, releaseDateTimeWib, countdownText;
  final String trailerUrl, banner, season;

  /// `available_on_source` upcoming; null bila API tidak mengirimnya.
  final bool? availableOnSource;

  bool get isUpcoming =>
      status.toLowerCase().contains('upcoming') ||
      releaseDisplay.isNotEmpty ||
      countdownText.isNotEmpty;

  /// Label rilis paling informatif yang benar-benar dikirim API.
  String get labelRilis => releaseDateTimeWib.isNotEmpty
      ? releaseDateTimeWib
      : releaseDisplay.isNotEmpty
      ? releaseDisplay
      : season;

  /// Judul dewasa menurut field yang **sudah ada di payload ini** saja:
  /// awalan `[18+]`, genre hentai, `age_rating` Rx/hentai, atau `explicit`
  /// bernilai benar. Nilai tak dikenal ("?"/"false") tidak memblokir.
  /// Sengaja tanpa fetch detail per judul (biaya lama Flutter-only; Kotlin
  /// tidak menyaring daftar sama sekali).
  bool get isExplicit =>
      title.trimLeft().startsWith('[18+]') ||
      genres.any((g) => g.toLowerCase().contains('hentai')) ||
      ageRating.toLowerCase().startsWith('rx') ||
      ageRating.toLowerCase().contains('hentai') ||
      const {
        'true',
        '1',
        'yes',
        'ya',
        'eksplisit',
        'explicit',
      }.contains(explicit.toLowerCase());

  Anime copyWith({String? slug, String? episodeSlug, String? poster}) => Anime(
    slug: slug ?? this.slug,
    title: title,
    titleEnglish: titleEnglish,
    poster: poster ?? this.poster,
    type: type,
    quality: quality,
    score: score,
    episode: episode,
    status: status,
    episodeSlug: episodeSlug ?? this.episodeSlug,
    source: source,
    relation: relation,
    synopsis: synopsis,
    studio: studio,
    genres: genres,
    tanggal: tanggal,
    tanggalTamat: tanggalTamat,
    totalEpisodes: totalEpisodes,
    ageRating: ageRating,
    explicit: explicit,
    releaseDisplay: releaseDisplay,
    releaseDateTimeWib: releaseDateTimeWib,
    countdownText: countdownText,
    trailerUrl: trailerUrl,
    banner: banner,
    season: season,
    availableOnSource: availableOnSource,
  );

  Json toJson() => {
    'slug': slug,
    'title': title,
    'title_english': titleEnglish,
    'poster': poster,
    'type': type,
    'quality': quality,
    'score': score,
    'episode': episode,
    'status': status,
    'episode_slug': episodeSlug,
    'source': source,
    'relation': relation,
    'synopsis': synopsis,
    'studio': studio,
    'genres': genres,
    'season': season,
    'release_date_display': releaseDisplay,
    'release_datetime_wib': releaseDateTimeWib,
    'countdown_text': countdownText,
    'trailer_url': trailerUrl,
    'banner': banner,
    'available_on_source': availableOnSource,
    'total_episodes': totalEpisodes,
  };
}

/// Gabungkan halaman katalog tanpa duplikat slug; kemunculan pertama menang,
/// urutan sumber dipertahankan.
List<Anime> gabungUnikAnime(List<Anime> lama, List<Anime> baru) {
  final terlihat = <String>{};
  return [
    for (final a in [...lama, ...baru])
      if (a.slug.isEmpty || terlihat.add(a.slug)) a,
  ];
}

class Genre {
  const Genre(this.name, this.slug);
  factory Genre.fromJson(Json j) {
    final nama = textOf(
      j['name'],
      textOf(j['slug']),
    ).trim().replaceAll(RegExp(r',+$'), '');
    final slug = textOf(j['slug']);
    return Genre(
      nama.isEmpty ? slug : nama,
      slug.isEmpty ? slugGenre(nama) : slug,
    );
  }
  final String name, slug;
}

class Episode {
  const Episode(this.slug, this.title, this.number);
  factory Episode.fromJson(Json j) => Episode(
    textOf(j['slug']),
    textOf(j['title'], 'Episode'),
    textOf(
      j['episode_number'],
      textOf(j['chapter_number'], textOf(j['episode'])),
    ),
  );
  final String slug, title, number;
  double get order {
    final explicit = double.tryParse(number.replaceAll(RegExp(r'[^\d.]'), ''));
    final matches = RegExp(r'\d+(?:\.\d+)?').allMatches(slug);
    return explicit ??
        (matches.isEmpty
            ? double.infinity
            : double.tryParse(matches.last.group(0)!) ?? double.infinity);
  }

  String get label => number.isNotEmpty
      ? number
      : (order.isFinite
            ? order.toString().replaceAll(RegExp(r'\.0$'), '')
            : '—');
}

/// Detail judul — field lengkap port `AnimeDetail`/`parseDetail` Kotlin.
/// Field kosong = "" dan disembunyikan UI (persis Kotlin).
class AnimeDetail {
  AnimeDetail.fromJson(Json j)
    : anime = Anime.fromJson(j),
      synopsis = textOf(j['synopsis']),
      japaneseTitle = textOf(j['japanese_title'], textOf(j['title_alt'])),
      episodesTotal = textOf(
        j['episodes_total'],
        textOf(j['total_episodes'], textOf(j['total_chapters'])),
      ),
      duration = textOf(j['duration']),
      season = textOf(j['season']),
      studio = textOf(j['studio'], textOf(j['network'], textOf(j['author']))),
      aired = textOf(j['aired'], textOf(j['released'])),
      country = textOf(j['country']),
      adaptation = textOf(j['adaptation']),
      demographic = textOf(j['demographic']),
      theme = textOf(j['theme']),
      quality = textOf(j['quality'], textOf(j['format'])),
      fansCount = textOf(j['fans_count']),
      ageRating = textOf(j['age_rating']),
      credit = textOf(j['credit']),
      source = textOf(j['source']),
      animeId = textOf(j['anime_id']),
      batch = textOf(j['batch']),
      explicit = textOf(j['explicit']),
      genres = parseGenreFleksibel(j['genres'] ?? j['genre']),
      episodes = _episodes(j['episodes'] ?? j['chapters']),
      related = objectsOf(j['related_anime']).map(Anime.fromJson).toList(),
      recommendations = objectsOf(
        j['recommendations'],
      ).map(Anime.fromJson).toList(),
      metadata = j;
  final Anime anime;
  final String synopsis, japaneseTitle, episodesTotal, duration, season;
  final String studio, aired, country, adaptation, demographic, theme;
  final String quality, fansCount, ageRating, credit, source, animeId;
  final String batch, explicit;
  final List<Genre> genres;
  final List<Episode> episodes;
  final List<Anime> related, recommendations;
  final Json metadata;

  /// Gerbang detail: field eksplisit pada payload detail itu sendiri
  /// (tanpa request tambahan). Daftar hanya menyaring dari payload daftar.
  bool get isExplicit =>
      anime.isExplicit ||
      genres.any((g) => '${g.slug} ${g.name}'.toLowerCase().contains('hentai'));
  static List<Episode> _episodes(dynamic data) {
    final unique = <String, Episode>{};
    for (final j in objectsOf(data)) {
      final episode = Episode.fromJson(j);
      if (episode.slug.isNotEmpty) unique[episode.slug] = episode;
    }
    return unique.values.toList()..sort((a, b) => a.order.compareTo(b.order));
  }
}

/// 16 field lembar info persis `AnimeInfoSheet` Kotlin, urutan baris Kotlin;
/// field kosong disembunyikan.
List<(String, String)> barisInfoDetail(AnimeDetail d) {
  String rapikan(String v) => v.replaceAll(RegExp(r'\s+'), ' ').trim();
  return [
    if (d.studio.isNotEmpty) ('Studio', d.studio),
    if (d.season.isNotEmpty) ('Season', d.season),
    if (d.duration.isNotEmpty) ('Durasi', d.duration),
    if (d.country.isNotEmpty) ('Negara', d.country),
    if (d.episodesTotal.isNotEmpty) ('Total Episode', d.episodesTotal),
    if (rapikan(d.aired).isNotEmpty) ('Rilis', rapikan(d.aired)),
    if (d.adaptation.isNotEmpty) ('Adaptasi', d.adaptation),
    if (d.demographic.isNotEmpty) ('Demographic', d.demographic),
    if (d.theme.isNotEmpty) ('Theme', d.theme),
    if (d.fansCount.isNotEmpty) ('Fans', d.fansCount),
    if (d.ageRating.isNotEmpty) ('Rating Usia', d.ageRating),
    if (d.anime.type.isNotEmpty) ('Tipe', d.anime.type),
    if (d.anime.status.isNotEmpty) ('Status', d.anime.status),
    if (d.anime.score.isNotEmpty) ('Skor', d.anime.score),
    if (d.quality.isNotEmpty) ('Kualitas', d.quality),
    if (d.credit.isNotEmpty) ('Credit', d.credit),
  ];
}

class CatalogPage {
  const CatalogPage({
    required this.items,
    required this.page,
    required this.nextPage,
    this.totalPages = 0,
  });
  CatalogPage.fromJson(Json j, {int requestedPage = 1})
    : items = objectsOf(
        j['data'],
      ).map(Anime.fromJson).where((a) => a.slug.isNotEmpty).toList(),
      page = intOf(j['page']) == 0 ? requestedPage : intOf(j['page']),
      nextPage = intOf(objectOf(j['pagination'])['next_page']),
      totalPages = intOf(objectOf(j['pagination'])['total_pages']);
  final List<Anime> items;
  final int page, nextPage, totalPages;

  /// Masih ada halaman berikutnya. Tetap benar walau halaman ini kosong
  /// setelah saringan payload, supaya paging tidak berhenti prematur.
  bool get hasNext => nextPage > page;
}

class CommentItem {
  CommentItem.fromJson(Json j)
    : id = textOf(j['id']),
      body = textOf(j['body']),
      createdAt = intOf(j['created_at']),
      updatedAt = intOf(j['updated_at']),
      likes = intOf(j['likes']),
      liked = j['liked'] == true,
      pinned = j['pinned'] == true,
      parentId = textOf(j['parent_id']),
      authorName = textOf(objectOf(j['author'])['name'], 'Pengguna'),
      authorAvatar = textOf(objectOf(j['author'])['avatar_url']),
      authorAdmin = textOf(objectOf(j['author'])['role']) == 'admin',
      userId = textOf(objectOf(j['author'])['id'], textOf(j['user_id'])),
      authorRole = textOf(objectOf(j['author'])['role'], 'member'),
      authorTag = textOf(objectOf(j['author'])['tag']),
      authorOwner = objectOf(j['author'])['is_owner'] == true,
      authorPublicId = textOf(objectOf(j['author'])['public_id']),
      authorAvatarFrame = textOf(objectOf(j['author'])['avatar_frame']),
      authorDevTagStyle = textOf(objectOf(j['author'])['dev_tag_style']),
      authorAdminTagStyle = textOf(objectOf(j['author'])['admin_tag_style']),
      authorLevelRank = intOf(objectOf(j['author'])['leader_level_rank']),
      authorDonorRank = intOf(objectOf(j['author'])['leader_donor_rank']),
      authorGiveawayRank = intOf(objectOf(j['author'])['leader_giveaway_rank']),
      authorDeveloper =
          objectOf(j['author'])['is_developer'] == true ||
          objectOf(j['author'])['is_owner'] == true,
      replies = objectsOf(j['replies']).map(CommentItem.fromJson).toList();
  final String id, body, authorName, authorAvatar, parentId;
  final String userId, authorRole, authorTag, authorPublicId, authorAvatarFrame;
  final String authorDevTagStyle, authorAdminTagStyle;
  final bool liked, pinned, authorAdmin, authorDeveloper, authorOwner;
  final int createdAt, updatedAt, likes;
  final int authorLevelRank, authorDonorRank, authorGiveawayRank;
  final List<CommentItem> replies;
  bool get edited => updatedAt > createdAt && createdAt > 0;
  bool get isGift => body.trim().startsWith('#gift ');
  String get giftId => isGift ? body.trim().substring(6).trim() : '';

  /// Komentar stiker memakai pola yang sama dengan chat: body `#stk <url>`
  /// dari koleksi stiker milik pengirim.
  String get sticker {
    final t = body.trim();
    if (!t.startsWith('#stk ')) return '';
    final url = t.substring(5).trim();
    return url.startsWith('http') || url.startsWith('/media/') ? url : '';
  }

  bool get isSticker => sticker.isNotEmpty;
  int get replyCount => replies.fold(0, (total, r) => total + 1 + r.replyCount);
  int get latestActivity => replies.fold(
    createdAt,
    (latest, r) => r.latestActivity > latest ? r.latestActivity : latest,
  );
}

class GlobalRoom {
  GlobalRoom.fromJson(Json j)
    : id = textOf(j['id']),
      name = textOf(j['name'], 'Room'),
      slug = textOf(j['slug']),
      kind = textOf(j['kind'], 'room'),
      slowSeconds = intOf(j['slow_seconds']),
      unread = intOf(j['unread']);
  final String id, name, slug, kind;
  final int slowSeconds, unread;
  bool get isAnnouncement => kind == 'announcement';
}

/// Polling di channel Pengumuman: `#poll {"q":"...","o":["...","..."]}`.
class ChatPoll {
  const ChatPoll(this.question, this.options);
  factory ChatPoll.fromBody(String body) {
    final t = body.trim();
    if (!t.startsWith('#poll ')) return const ChatPoll('', []);
    try {
      final o = objectOf(jsonDecode(t.substring(6)));
      final opts = (o['o'] is List ? o['o'] as List : const [])
          .map((e) => textOf(e))
          .where((e) => e.isNotEmpty)
          .toList();
      final q = textOf(o['q']);
      if (q.isEmpty || opts.length < 2) return const ChatPoll('', []);
      return ChatPoll(q, opts);
    } catch (_) {
      return const ChatPoll('', []);
    }
  }
  final String question;
  final List<String> options;
  bool get valid => question.isNotEmpty && options.length >= 2;
  String toBody() =>
      '#poll ${jsonEncode({'q': question.trim(), 'o': options.map((e) => e.trim()).toList()})}';
}

/// Jumlah suara per pilihan + pilihan milikku (-1 = belum memilih).
class HasilPoll {
  const HasilPoll(this.counts, this.mine);
  factory HasilPoll.fromJson(Json j) => HasilPoll(
    (j['counts'] is List ? j['counts'] as List : const [])
        .map((e) => intOf(e))
        .toList(),
    j['mine'] == null ? -1 : intOf(j['mine'], -1),
  );
  final List<int> counts;
  final int mine;
}

class GlobalMessage {
  GlobalMessage.fromJson(Json j)
    : id = textOf(j['id']),
      userId = textOf(j['user_id']),
      body = textOf(j['body']),
      deleted = j['deleted'] == true,
      createdAt = intOf(j['created_at']),
      edited = j['edited'] == true,
      replyId = textOf(j['reply_id']),
      replyPreview = textOf(j['reply_preview']),
      replyIsPhoto = j['reply_is_foto'] == true,
      authorName = textOf(objectOf(j['author'])['name'], 'Pengguna'),
      authorAvatar = textOf(objectOf(j['author'])['avatar_url']),
      authorAdmin = textOf(objectOf(j['author'])['role']) == 'admin',
      authorAvatarFrame = textOf(objectOf(j['author'])['avatar_frame']),
      authorPublicId = textOf(objectOf(j['author'])['public_id']),
      authorTag = textOf(objectOf(j['author'])['tag']),
      authorDevTagStyle = textOf(objectOf(j['author'])['dev_tag_style']),
      authorAdminTagStyle = textOf(objectOf(j['author'])['admin_tag_style']),
      authorDeveloper =
          objectOf(j['author'])['is_developer'] == true ||
          objectOf(j['author'])['is_owner'] == true;
  final String id, userId, body, authorName, authorAvatar, authorTag;
  final String authorDevTagStyle, authorAdminTagStyle;
  final String authorAvatarFrame, authorPublicId;
  final String replyId, replyPreview;
  final bool deleted, edited, authorAdmin, authorDeveloper, replyIsPhoto;
  final int createdAt;

  String get sticker {
    final t = body.trim();
    if (!t.startsWith('#stk ')) return '';
    final url = t.substring(5).trim();
    return url.startsWith('http') || url.startsWith('/media/') ? url : '';
  }

  List<String> get images {
    final t = body.trim();
    if (t.startsWith('#imgs ') || t.startsWith('#img ')) {
      final head = t.split('\n').first;
      return head
          .substring(head.indexOf(' ') + 1)
          .split('|')
          .map((u) => u.trim())
          .where((u) => u.startsWith('http'))
          .toList();
    }
    return const [];
  }

  /// Teks yang ditampilkan di bawah gambar/stiker (atau isi pesan biasa).
  ChatPoll get poll => ChatPoll.fromBody(body);
  String get giftId {
    final t = body.trim();
    return t.startsWith('#gift ') ? t.substring(6).trim() : '';
  }

  List<String> get mentions => RegExp(
    r'@([a-zA-Z0-9_]{2,30})',
  ).allMatches(body).map((m) => m.group(1)!.toLowerCase()).toSet().toList();

  String get caption {
    final t = body.trim();
    if (t.startsWith('#imgs ') || t.startsWith('#img ')) {
      return t.split('\n').skip(1).join('\n').trim();
    }
    if (t.startsWith('#stk ')) return '';
    if (t.startsWith('#gift ')) return 'Gift VIP';
    if (t.startsWith('#poll ')) {
      final p = poll;
      if (p.valid) {
        return [
          'Polling: ${p.question}',
          for (final o in p.options) '• $o',
        ].join('\n');
      }
      return 'Polling';
    }
    return t;
  }

  /// Ringkasan satu baris untuk kutipan dan ticker beranda.
  String get preview {
    if (body.trim().startsWith('#stk ')) return 'Mengirim stiker';
    if (images.isNotEmpty) {
      return caption.isEmpty ? 'Foto' : 'Foto · $caption';
    }
    return caption;
  }
}

/// Orang di Chat Manager: hasil pencarian, teman, atau lawan bicara.
class ChatPerson {
  const ChatPerson({
    required this.id,
    required this.name,
    this.avatar = '',
    this.publicId = '',
    this.handle = '',
    this.requestId = '',
    this.last = '',
    this.lastAt = 0,
    this.unread = 0,
    this.isFriend = false,
    this.role = 'member',
    this.tag = '',
    this.avatarFrame = '',
    this.devTagStyle = '',
    this.adminTagStyle = '',
    this.isDeveloper = false,
    this.isOwner = false,
    this.email = '',
    this.premium = false,
  });

  /// Baris `/chat/search` dan `/chat/threads` memakai `id` sebagai id pengguna.
  factory ChatPerson.fromJson(Json j) => ChatPerson(
    id: textOf(j['id']),
    name: textOf(j['username'], textOf(j['name'], 'Pengguna')),
    avatar: textOf(j['avatar_url']),
    publicId: textOf(j['public_id']),
    handle: textOf(j['handle']),
    last: textOf(j['last']),
    lastAt: intOf(j['last_at']),
    unread: intOf(j['unread']),
    isFriend: j['is_friend'] == true,
    role: textOf(j['role'], 'member'),
    tag: textOf(j['tag']),
    avatarFrame: textOf(j['avatar_frame']),
    devTagStyle: textOf(j['dev_tag_style']),
    adminTagStyle: textOf(j['admin_tag_style']),
    isDeveloper: j['is_developer'] == true,
    isOwner: j['is_owner'] == true,
    email: textOf(j['email']),
    premium: j['premium_aktif'] == true,
  );

  /// Baris `/friends`: `id` adalah id permintaan, `user_id` id orangnya.
  factory ChatPerson.friend(Json j) => ChatPerson(
    id: textOf(j['user_id']),
    requestId: textOf(j['id']),
    name: textOf(j['username'], textOf(j['name'], 'Pengguna')),
    avatar: textOf(j['avatar_url']),
    publicId: textOf(j['public_id']),
    handle: textOf(j['handle']),
    role: textOf(j['role'], 'member'),
    tag: textOf(j['tag']),
    avatarFrame: textOf(j['avatar_frame']),
    devTagStyle: textOf(j['dev_tag_style']),
    adminTagStyle: textOf(j['admin_tag_style']),
    isDeveloper: j['is_developer'] == true,
    isOwner: j['is_owner'] == true,
    email: textOf(j['email']),
    premium: j['premium_aktif'] == true,
  );

  final String id, name, avatar, publicId, handle, requestId, last;
  final String role, tag, avatarFrame, devTagStyle, adminTagStyle, email;
  final int lastAt, unread;
  final bool isFriend, isDeveloper, isOwner, premium;
}

class FriendState {
  const FriendState({
    this.incoming = const [],
    this.outgoing = const [],
    this.friends = const [],
  });
  factory FriendState.fromJson(Json j) {
    List<ChatPerson> read(String key) => objectsOf(
      j[key],
    ).map(ChatPerson.friend).where((p) => p.id.isNotEmpty).toList();
    return FriendState(
      incoming: read('incoming'),
      outgoing: read('outgoing'),
      friends: read('friends'),
    );
  }
  final List<ChatPerson> incoming, outgoing, friends;
}

class ScheduleDay {
  const ScheduleDay({
    required this.day,
    required this.slug,
    required this.count,
    required this.items,
    this.isToday = false,
  });
  ScheduleDay.fromJson(Json j)
    : day = textOf(j['day']),
      slug = textOf(j['day_slug']),
      count = intOf(j['count']),
      isToday = j['is_today'] == true,
      items = objectsOf(
        j['items'],
      ).map(Anime.fromJson).where((a) => a.slug.isNotEmpty).toList();
  final String day, slug;
  final int count;
  final bool isToday;
  final List<Anime> items;
}

class SubtitleTrack {
  const SubtitleTrack({
    required this.url,
    required this.label,
    this.lang = 'id',
    this.isDefault = false,
    this.headers = const {},
    this.alts = const [],
  });
  final String url, label, lang;
  final bool isDefault;
  final Map<String, String> headers;

  /// URL cadangan subtitle (VelyDocs: `alts`, bisa .vtt atau playlist
  /// .m3u8) dicoba berurutan bila URL utama gagal dimuat.
  final List<String> alts;
}

const List<String> kunciSubtitle = [
  'subtitles',
  'subtitle_tracks',
  'subtitleTracks',
  'caption_tracks',
  'captionTracks',
  'captions',
  'tracks',
];

/// Kumpulkan semua field subtitle yang dikenal dari satu objek payload.
/// Dokumentasi episode v3 belum mencantumkan subtitle, jadi bentuk yang
/// masuk akal diterima semua dan digabung (bukan saling menimpa).
List<SubtitleTrack> parseSubtitleFields(Json j) => parseSubtitles([
  for (final k in kunciSubtitle)
    if (j[k] != null) j[k],
]);

List<SubtitleTrack> parseSubtitles(dynamic value) {
  final out = <SubtitleTrack>[];
  final seen = <String>{};

  void tambah(Json s, {String langPaksa = '', String labelPaksa = ''}) {
    final url = textOf(
      s['url'],
      textOf(s['file'], textOf(s['src'], textOf(s['link'], textOf(s['path'])))),
    );
    if (url.isEmpty || !seen.add(url)) return;
    final kind = textOf(s['kind'], textOf(s['type'])).toLowerCase();
    if (kind == 'thumbnails' || kind == 'chapters') return;
    final langRaw = langPaksa.isNotEmpty
        ? langPaksa
        : textOf(
            s['lang'],
            textOf(
              s['language'],
              textOf(
                s['language_code'],
                textOf(s['srclang'], textOf(s['code'])),
              ),
            ),
          );
    final labelRaw = labelPaksa.isNotEmpty
        ? labelPaksa
        : textOf(
            s['label'],
            textOf(
              s['title'],
              textOf(
                s['name'],
                textOf(
                  s['language_name'],
                  langRaw.isEmpty ? 'Subtitle' : langRaw,
                ),
              ),
            ),
          );
    final lowerLang = langRaw.toLowerCase();
    final lowerLabel = labelRaw.toLowerCase();
    final lang =
        lowerLang.startsWith('id') ||
            lowerLang.contains('ind') ||
            lowerLabel.contains('indo')
        ? 'id'
        : lowerLang.startsWith('en') || lowerLabel.contains('eng')
        ? 'en'
        : lowerLang.isNotEmpty
        ? lowerLang
        : 'und';
    out.add(
      SubtitleTrack(
        url: url,
        label: labelRaw,
        lang: lang,
        isDefault:
            s['default'] == true ||
            s['is_default'] == true ||
            s['isDefault'] == true,
        headers: parseHeaders(s['headers']),
        alts: [
          for (final a in (s['alts'] is List ? s['alts'] as List : const []))
            if (textOf(a).isNotEmpty && textOf(a) != url) textOf(a),
        ],
      ),
    );
  }

  void telusuri(dynamic v) {
    if (v is List) {
      for (final item in v) {
        telusuri(item);
      }
      return;
    }
    if (v is Map) {
      final j = objectOf(v);
      // Pembungkus {tracks: [...]}/{data: [...]}.
      final dalam =
          j['tracks'] ??
          j['data'] ??
          j['items'] ??
          j['subtitles'] ??
          j['subtitle_tracks'] ??
          j['subtitleTracks'] ??
          j['caption_tracks'] ??
          j['captionTracks'] ??
          j['captions'];
      if (dalam is List) {
        telusuri(dalam);
        return;
      }
      if (textOf(j['url']).isNotEmpty ||
          textOf(j['file']).isNotEmpty ||
          textOf(j['src']).isNotEmpty ||
          textOf(j['link']).isNotEmpty) {
        tambah(j);
        return;
      }
      // Peta bahasa -> url/objek, mis. {"id": "https://.../id.vtt"}.
      j.forEach((k, isi) {
        if (isi is String && isi.startsWith('http')) {
          tambah(
            {'url': isi},
            langPaksa: k.toString(),
            labelPaksa: k.toString(),
          );
        } else if (isi is Map) {
          tambah(objectOf(isi), langPaksa: k.toString());
        }
      });
    }
  }

  telusuri(value);
  // Indonesia dulu, lalu default, sisanya urutan sumber.
  final berindeks = out.asMap().entries.toList()
    ..sort((a, b) {
      int peringkat(SubtitleTrack t) =>
          t.lang == 'id' ? 0 : (t.isDefault ? 1 : 2);
      final r = peringkat(a.value).compareTo(peringkat(b.value));
      return r != 0 ? r : a.key.compareTo(b.key);
    });
  return [for (final e in berindeks) e.value];
}

Map<String, String> parseHeaders(dynamic value) {
  final out = <String, String>{};
  if (value is Map) {
    value.forEach((k, v) {
      final text = textOf(v);
      if (k.toString().trim().isNotEmpty && text.isNotEmpty) {
        out[k.toString()] = text;
      }
    });
  }
  return out;
}

/// Normalkan nilai audio VelyDocs (`servers[].audio`/`available_audio`)
/// menjadi `sub`/`dub`; nilai lain/kosong menjadi ''.
String audioNormal(dynamic value) {
  final s = textOf(value).toLowerCase();
  final adaDub = s.contains('dub');
  final adaSub = s.contains('sub');
  if (adaDub && !adaSub) return 'dub';
  if (adaSub && !adaDub) return 'sub';
  return '';
}

bool _jsonHls(Json j) {
  final t = textOf(j['type']).toLowerCase();
  final path = textOf(j['url']).toLowerCase().split('?').first;
  return t == 'hls' ||
      t == 'm3u8' ||
      t.contains('mpegurl') ||
      path.endsWith('.m3u8');
}

class VideoStream {
  VideoStream._({
    required this.url,
    required this.quality,
    required this.type,
    required this.resolution,
    required this.headers,
    required this.provider,
    required this.subtitles,
  });

  // Label kualitas HLS dari API (mis. `1080p` untuk master `.m3u8`
  // VelyDocs) TIDAK dipercaya: playlist master itu adaptif, jadi
  // labelnya `Auto` sampai varian playlist benar-benar terbaca
  // (lihat opsiKualitasPlayer). Berkas langsung (MP4) memakai label API.
  VideoStream.fromJson(Json j)
    : url = textOf(j['url']),
      quality = _jsonHls(j)
          ? 'Auto'
          : textOf(j['quality'], textOf(j['size'], 'Auto')),
      type = textOf(
        j['type'],
        textOf(j['url']).toLowerCase().contains('.m3u8') ? 'hls' : 'mp4',
      ),
      resolution = textOf(j['resolution']),
      headers = parseHeaders(j['headers']),
      provider = textOf(j['provider'], textOf(j['server'], textOf(j['host']))),
      subtitles = parseSubtitleFields(j);
  final String url, quality, type, resolution, provider;
  final Map<String, String> headers;
  final List<SubtitleTrack> subtitles;

  /// Salinan untuk URL varian HLS yang kualitasnya terbukti dari
  /// playlist, atau untuk mengganti header (header server).
  VideoStream salin({
    String? url,
    String? quality,
    Map<String, String>? headers,
  }) => VideoStream._(
    url: url ?? this.url,
    quality: quality ?? this.quality,
    type: type,
    resolution: resolution,
    headers: headers ?? this.headers,
    provider: provider,
    subtitles: subtitles,
  );

  bool get isHls {
    final lower = url.toLowerCase();
    final path = lower.split('?').first;
    final t = type.toLowerCase();
    // VelyDocs v3 memakai type `m3u8`/`mp4`, bukan `hls`.
    return t == 'hls' ||
        t == 'm3u8' ||
        t.contains('mpegurl') ||
        path.endsWith('.m3u8');
  }

  bool get needsHlsHint => isHls;
}

/// Nomor internal server Dub = nomor API + [offsetDub]. VelyDocs v3.4
/// menomori server per audio (Sub dan Dub sama-sama mulai dari 1).
const int offsetDub = 100;

/// Nomor server menurut API (yang tampil di layar dan dikirim `?server=`).
int nomorServerApi(int nomor) => nomor > offsetDub ? nomor - offsetDub : nomor;

/// Ubah response episode v3.4 (`selected_audio`, `servers_by_audio`,
/// `subtitles_by_audio`) menjadi satu daftar `servers[]` bernomor unik.
/// Response tanpa penanda itu (donghua, bentuk lama) apa adanya, dan
/// hasilnya aman dinormalkan ulang.
Json normalisasiEpisodeAudio(Json j) {
  final perAudio = objectOf(j['servers_by_audio']);
  final dikirim = audioNormal(j['selected_audio']);
  if (perAudio.isEmpty && dikirim.isEmpty) return j;
  final aktif = dikirim.isEmpty ? 'sub' : dikirim;
  final subPerAudio = objectOf(j['subtitles_by_audio']);
  final terpilih = intOf(j['selected_server']);
  final hasil = <Json>[];
  for (final audio in const ['sub', 'dub']) {
    final perNomor = <int, Json>{};
    void muat(dynamic daftar) {
      final isi = objectsOf(daftar);
      for (var i = 0; i < isi.length; i++) {
        final n = intOf(isi[i]['server']);
        final nomor = n == 0 ? i + 1 : n;
        perNomor[nomor] = {...?perNomor[nomor], ...isi[i]};
      }
    }

    muat(perAudio[audio]);
    // `servers[]` hanya milik audio yang sedang dipilih.
    if (audio == aktif) muat(j['servers']);
    for (final nomor in perNomor.keys.toList()..sort()) {
      final sv = <String, dynamic>{...perNomor[nomor]!};
      if (audio == aktif &&
          nomor == terpilih &&
          parseStreams(sv['streams']).isEmpty &&
          parseStreams(j['streams']).isNotEmpty) {
        sv['streams'] = j['streams'];
      }
      if (!kunciSubtitle.any(sv.containsKey)) {
        if (subPerAudio[audio] != null) {
          sv['subtitles'] = subPerAudio[audio];
        } else {
          final atas = <String, dynamic>{
            if (audio == aktif)
              for (final k in kunciSubtitle)
                if (j[k] != null) k: j[k],
          };
          sv.addAll(atas.isEmpty ? {'subtitles': <dynamic>[]} : atas);
        }
      }
      sv['server'] = audio == 'dub' ? offsetDub + nomor : nomor;
      sv['audio'] = audio;
      hasil.add(sv);
    }
  }
  if (hasil.isEmpty) return j;
  return {...j, 'servers': hasil}
    ..remove('selected_audio')
    ..remove('servers_by_audio')
    ..remove('subtitles_by_audio')
    ..['selected_server'] = terpilih != 0 && aktif == 'dub'
        ? offsetDub + terpilih
        : terpilih;
}

class VideoServer {
  const VideoServer({
    required this.nomor,
    required this.name,
    required this.provider,
    required this.available,
    required this.streams,
    required this.headers,
    required this.subtitles,
    this.audio = '',
    this.adaSubtitleSendiri = false,
  });
  final int nomor;
  final String name, provider;
  final bool available;
  final List<VideoStream> streams;
  final Map<String, String> headers;
  final List<SubtitleTrack> subtitles;

  /// `sub`/`dub` dari VelyDocs; '' bila API tidak menyatakannya.
  final String audio;

  /// True bila payload server ini membawa field subtitle sendiri
  /// (termasuk daftar kosong, mis. dub tanpa subtitle) — daftar itu
  /// yang dipakai, bukan subtitle tingkat episode.
  final bool adaSubtitleSendiri;

  String get labelAudio => audio == 'dub'
      ? 'Dub'
      : audio == 'sub'
      ? 'Sub'
      : '';

  int get nomorApi => nomorServerApi(nomor);

  /// Label jelas untuk menu server, mis. `Server 1 · Dub`.
  String get label => labelAudio.isEmpty
      ? 'Server $nomorApi'
      : 'Server $nomorApi · $labelAudio';
}

class DownloadLink {
  const DownloadLink(this.url, this.host);
  final String url, host;
}

class DownloadQuality {
  const DownloadQuality(this.quality, this.links);
  final String quality;
  final List<DownloadLink> links;
}

class RentangSkip {
  const RentangSkip(this.mulai, this.selesai);
  final double mulai, selesai;

  bool memuat(Duration posisi) {
    final detik = posisi.inMilliseconds / 1000;
    return detik >= mulai && detik < selesai;
  }
}

/// Timestamp intro/outro resmi VelyDocs (`intro`/`outro` {start,end} detik
/// + `duration`). Bentuk lama {op/ed:{mulai,selesai}} tetap diterima.
class SkipTimes {
  const SkipTimes({this.op, this.ed, this.duration = 0, this.source = ''});
  factory SkipTimes.fromJson(Json j) {
    RentangSkip? range(List<String> keys) {
      for (final key in keys) {
        final r = objectOf(j[key]);
        if (r.isEmpty) continue;
        final a = double.tryParse('${r['start'] ?? r['mulai']}') ?? -1;
        final b = double.tryParse('${r['end'] ?? r['selesai']}') ?? -1;
        if (a >= 0 && b > a) return RentangSkip(a, b);
      }
      return null;
    }

    final ep = objectOf(j['episode']);
    final durasi = double.tryParse('${j['duration'] ?? ep['duration']}') ?? 0;
    return SkipTimes(
      op: range(const ['intro', 'op']),
      ed: range(const ['outro', 'ed']),
      duration: durasi > 0 ? durasi : 0,
      source: textOf(j['sumber']),
    );
  }

  final RentangSkip? op, ed;

  /// Durasi episode detik dari API; 0 bila tidak dikirim.
  final double duration;
  final String source;
  bool get ada => op != null || ed != null;

  /// Rentang yang sedang dilewati posisi ini: ('intro'|'outro', rentang).
  (String, RentangSkip)? aktifPada(Duration posisi) {
    if (op != null && op!.memuat(posisi)) return ('intro', op!);
    if (ed != null && ed!.memuat(posisi)) return ('outro', ed!);
    return null;
  }
}

List<VideoStream> parseStreams(dynamic value) {
  final out = <VideoStream>[];
  final seen = <String>{};
  for (final item in objectsOf(value)) {
    final url = textOf(item['url']);
    if (url.isEmpty) continue;
    final type = textOf(item['type']).toLowerCase();
    if (type.contains('embed') || type.contains('iframe')) continue;
    final scheme = Uri.tryParse(url)?.scheme;
    if (scheme != 'http' && scheme != 'https') continue;
    final stream = VideoStream.fromJson(item);
    if (seen.add('${stream.quality}|${stream.url}')) out.add(stream);
  }
  return out;
}

List<DownloadQuality> _parseDownloadsDatar(dynamic value) {
  final groups = <String, List<DownloadLink>>{};
  for (final row in objectsOf(value)) {
    final q = textOf(row['quality']);
    final u = textOf(row['url']);
    if (q.isEmpty || u.isEmpty) continue;
    groups
        .putIfAbsent(q, () => [])
        .add(DownloadLink(u, textOf(row['host'], 'Host')));
  }
  return groups.entries
      .where((e) => e.value.isNotEmpty)
      .map((e) => DownloadQuality(e.key, e.value))
      .toList();
}

List<DownloadQuality> _parseDownloads(dynamic value) {
  final out = <DownloadQuality>[];
  for (final g in objectsOf(value)) {
    final q = textOf(g['quality']);
    if (q.isEmpty) continue;
    final links = <DownloadLink>[];
    for (final l in objectsOf(g['links'])) {
      final u = textOf(l['url']);
      if (u.isNotEmpty) links.add(DownloadLink(u, textOf(l['host'], 'Host')));
    }
    if (links.isNotEmpty) out.add(DownloadQuality(q, links));
  }
  return out;
}

class EpisodeVideo {
  EpisodeVideo._({
    required this.data,
    required this.title,
    required this.episode,
    required this.animeSlug,
    required this.animeTitle,
    required this.streams,
    required this.downloads,
    required this.prevEpisode,
    required this.nextEpisode,
    required this.headers,
    required this.servers,
    required this.selectedServer,
    required this.subtitles,
    required this.skip,
    required this.availableAudio,
  });

  factory EpisodeVideo.fromJson(Json mentah, {int? serverChoice}) {
    final j = normalisasiEpisodeAudio(mentah);
    final nav = objectOf(j['navigation']);
    final epObj = objectOf(j['episode']);
    final animeObj = objectOf(j['anime'] ?? j['donghua']);
    final title = textOf(j['title']);
    final animeTitle = textOf(animeObj['title']);
    final topSubtitles = parseSubtitleFields(j);
    final servers = <VideoServer>[];
    final rawServers = _serverNormal(j);
    for (var i = 0; i < rawServers.length; i++) {
      final sv = rawServers[i];
      final serverSubs = parseSubtitleFields(sv);
      final adaSubSendiri = kunciSubtitle.any(sv.containsKey);
      final provider = textOf(sv['provider'], textOf(sv['name']));
      servers.add(
        VideoServer(
          nomor: intOf(sv['server']),
          name: textOf(sv['name'], 'Server ${i + 1}'),
          provider: provider,
          available:
              sv['available'] != false &&
              textOf(sv['available']).toLowerCase() != 'false',
          streams: parseStreams(sv['streams']),
          headers: parseHeaders(sv['headers']),
          // Field subtitle sendiri (termasuk kosong, mis. dub tanpa
          // subtitle) dihormati; tanpa field itu warisi tingkat episode.
          subtitles: adaSubSendiri ? serverSubs : topSubtitles,
          audio: audioNormal(sv['audio']).isNotEmpty
              ? audioNormal(sv['audio'])
              : audioNormal(provider),
          adaSubtitleSendiri: adaSubSendiri,
        ),
      );
    }
    final audioDariApi = <String>[];
    final mentahAudio = j['available_audio'] ?? j['availableAudio'];
    if (mentahAudio is List) {
      for (final a in mentahAudio) {
        final n = audioNormal(a);
        if (n.isNotEmpty && !audioDariApi.contains(n)) audioDariApi.add(n);
      }
    } else if (audioNormal(mentahAudio).isNotEmpty) {
      audioDariApi.add(audioNormal(mentahAudio));
    }
    // Gabungan `available_audio` dan audio server. Audio yang semua
    // servernya mati tidak ditawarkan.
    final availableAudio =
        <String>{
          ...audioDariApi,
          for (final sv in servers)
            if (sv.audio.isNotEmpty) sv.audio,
        }.where((audio) {
          final milik = servers.where((sv) => sv.audio == audio);
          return milik.isEmpty || milik.any((sv) => sv.available);
        }).toList();
    VideoServer? chosen;
    if (serverChoice != null) {
      for (final sv in servers) {
        if (sv.nomor == serverChoice && sv.streams.isNotEmpty) {
          chosen = sv;
          break;
        }
      }
    }
    final selected = intOf(j['selected_server']);
    if (chosen == null && selected != 0) {
      for (final sv in servers) {
        if (sv.nomor == selected && sv.streams.isNotEmpty) {
          chosen = sv;
          break;
        }
      }
    }
    chosen ??= servers.where((sv) => sv.streams.isNotEmpty).firstOrNull;
    final streams = chosen?.streams ?? parseStreams(j['streams']);
    final topHeaders = parseHeaders(j['stream_headers']);
    final headers = (chosen != null && chosen.headers.isNotEmpty)
        ? chosen.headers
        : topHeaders;
    final streamSubs = streams
        .where((s) => s.subtitles.isNotEmpty)
        .map((s) => s.subtitles)
        .firstOrNull;
    final subs = (chosen != null && chosen.adaSubtitleSendiri)
        ? chosen.subtitles
        : (chosen != null && chosen.subtitles.isNotEmpty)
        ? chosen.subtitles
        : (streamSubs != null && streamSubs.isNotEmpty)
        ? streamSubs
        : topSubtitles;
    final flat = _parseDownloadsDatar(j['downloads']);
    final downloads = flat.isNotEmpty
        ? flat
        : _parseDownloads(j['download_qualities']);
    return EpisodeVideo._(
      data: Map.of(j),
      title: title,
      episode: textOf(epObj['number'], textOf(j['episode'])),
      animeSlug: textOf(animeObj['slug']),
      animeTitle: animeTitle.isNotEmpty && animeTitle != title
          ? animeTitle
          : '',
      streams: streams,
      downloads: downloads,
      prevEpisode: textOf(nav['prev_episode']),
      nextEpisode: textOf(nav['next_episode']),
      headers: headers,
      servers: servers,
      selectedServer: chosen?.nomor ?? 1,
      subtitles: subs,
      skip: SkipTimes.fromJson(j),
      availableAudio: availableAudio,
    );
  }

  final Json data;
  final String title, episode, animeSlug, animeTitle, prevEpisode, nextEpisode;
  final List<VideoStream> streams;
  final List<DownloadQuality> downloads;
  final Map<String, String> headers;
  final List<VideoServer> servers;
  final int selectedServer;
  final List<SubtitleTrack> subtitles;
  final SkipTimes skip;

  /// Audio yang tersedia menurut `available_audio` VelyDocs
  /// (mis. `['sub', 'dub']`); diturunkan dari `servers[].audio`
  /// bila field itu tidak dikirim.
  final List<String> availableAudio;

  VideoServer? get activeServer =>
      servers.where((sv) => sv.nomor == selectedServer).firstOrNull;

  /// Audio server aktif (`sub`/`dub`/'' bila tidak dinyatakan).
  String get audioAktif => activeServer?.audio ?? '';

  /// True bila episode ini punya pilihan Sub dan Dub sekaligus.
  bool get adaPilihanAudio =>
      availableAudio.contains('sub') && availableAudio.contains('dub');

  /// Server pertama untuk audio ini: yang stream-nya sudah ikut
  /// didahulukan, lalu yang tersedia (stream diambil lewat `?audio=&server=`).
  VideoServer? serverUntukAudio(String audio) {
    final cocok = servers.where((sv) => sv.audio == audio).toList()
      ..sort((a, b) => a.nomor.compareTo(b.nomor));
    return cocok.where((sv) => sv.streams.isNotEmpty).firstOrNull ??
        cocok.where((sv) => sv.available).firstOrNull;
  }

  EpisodeVideo withServer(int nomor) =>
      EpisodeVideo.fromJson(data, serverChoice: nomor);

  /// Daftar server mentah dengan nomor pasti. Bila tidak ada server
  /// yang membawa stream, `streams` tingkat episode adalah milik
  /// `selected_server`, bukan selalu Server 1.
  static List<Json> _serverNormal(Json j) {
    final daftar = objectsOf(j['servers']);
    final terpilih = intOf(j['selected_server']);
    final pakaiAtas =
        parseStreams(j['streams']).isNotEmpty &&
        daftar.every((sv) => parseStreams(sv['streams']).isEmpty);
    final hasil = <Json>[];
    for (var i = 0; i < daftar.length; i++) {
      final nomor = intOf(daftar[i]['server']) == 0
          ? i + 1
          : intOf(daftar[i]['server']);
      hasil.add({
        ...daftar[i],
        'server': nomor,
        if (pakaiAtas && nomor == terpilih) 'streams': j['streams'],
      });
    }
    return hasil;
  }

  /// Server mentah yang berdiri sendiri: stream, subtitle, dan header
  /// tingkat episode asalnya ditempelkan, supaya sesudah digabung Sub
  /// tidak mewarisi milik response Dub (atau sebaliknya).
  Map<int, Json> _serverMandiri() {
    final hasil = <int, Json>{};
    for (final sv in _serverNormal(data)) {
      final nomor = intOf(sv['server']);
      final salinan = <String, dynamic>{...sv};
      if (parseStreams(sv['streams']).isEmpty &&
          nomor == intOf(data['selected_server']) &&
          parseStreams(data['streams']).isNotEmpty) {
        salinan['streams'] = data['streams'];
      }
      if (!kunciSubtitle.any(sv.containsKey)) {
        final warisan = <String, dynamic>{
          for (final k in kunciSubtitle)
            if (data[k] != null) k: data[k],
        };
        salinan.addAll(
          warisan.isEmpty ? {'subtitles': <dynamic>[]} : warisan,
        );
      }
      if (parseHeaders(sv['headers']).isEmpty &&
          data['stream_headers'] != null) {
        salinan['headers'] = data['stream_headers'];
      }
      hasil[nomor] = salinan;
    }
    return hasil;
  }

  /// Episode ini dengan daftar server dilengkapi dari [lain]. Per nomor,
  /// server episode ini menang, kecuali ia datang tanpa stream sedangkan
  /// [lain] punya. Dipakai sesudah mengambil server lain atau audio lain.
  EpisodeVideo denganServerDari(EpisodeVideo lain) {
    final gabung = lain._serverMandiri();
    _serverMandiri().forEach((nomor, sv) {
      final lama = gabung[nomor];
      final pakaiLama =
          lama != null &&
          sv['available'] != false &&
          parseStreams(sv['streams']).isEmpty &&
          parseStreams(lama['streams']).isNotEmpty;
      if (!pakaiLama) gabung[nomor] = sv;
    });
    final audio = <String>{...availableAudio, ...lain.availableAudio};
    return EpisodeVideo.fromJson({
      ...data,
      'servers': [
        for (final nomor in gabung.keys.toList()..sort()) gabung[nomor],
      ],
      'available_audio': audio.toList(),
    }, serverChoice: selectedServer);
  }

  /// Server untuk menu: hanya yang audionya sama dengan yang sedang
  /// diputar (pindah audio lewat menu Audio).
  List<VideoServer> get serverSeaudio => [
    for (final sv in servers)
      if (audioAktif.isEmpty || sv.audio.isEmpty || sv.audio == audioAktif) sv,
  ];

  List<SubtitleTrack> subtitlesFor(VideoStream? stream) =>
      (stream != null && stream.subtitles.isNotEmpty)
      ? stream.subtitles
      : subtitles;

  Map<String, String> headersFor(VideoStream stream) {
    final props = <String, String>{'Accept': '*/*'};
    void put(Map<String, String> map, {required bool overwrite}) {
      map.forEach((key, value) {
        if (key.trim().isEmpty || value.trim().isEmpty) return;
        final existing = props.keys
            .where((k) => k.toLowerCase() == key.toLowerCase())
            .firstOrNull;
        if (existing == null) {
          props[key] = value;
        } else if (overwrite) {
          props.remove(existing);
          props[key] = value;
        }
      });
    }

    String? get(String name) => props.entries
        .where((e) => e.key.toLowerCase() == name.toLowerCase())
        .firstOrNull
        ?.value;
    put(headers, overwrite: true);
    put(stream.headers, overwrite: true);
    if (get('User-Agent') == null) {
      props['User-Agent'] = AppConfig.streamAgent;
    }
    // Header dari response API adalah yang wajib (VelyDocs v3: baca
    // `streams[].headers` dinamis, jangan hardcode). Pasangan
    // Referer/Origin dilengkapi dari header API dulu; header tetap per
    // host hanya mengisi yang masih kosong — sebelumnya ia menimpa
    // Referer anime-indo/ok.ru/pixeldrain dari API (HLS generik jadi
    // xtwap).
    final referer = get('Referer');
    final origin = get('Origin');
    if (referer != null && origin == null) {
      final uri = Uri.tryParse(referer);
      if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
        props['Origin'] = '${uri.scheme}://${uri.host}';
      }
    } else if (origin != null && referer == null) {
      props['Referer'] =
          '${origin.trimRight().replaceFirst(RegExp(r'/+$'), '')}/';
    }
    final fixed = headerStream(stream.url);
    if (fixed != null) {
      put(fixed, overwrite: false);
    }
    return props;
  }

  Map<String, String> headersForSubtitle(SubtitleTrack track) {
    final props = <String, String>{'Accept': '*/*'};
    track.headers.forEach((k, v) {
      if (k.trim().isNotEmpty && v.trim().isNotEmpty) props[k] = v;
    });
    if (!props.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      props['User-Agent'] = AppConfig.streamAgent;
    }
    return props;
  }
}

/// URL unduhan langsung dari tautan unduhan katalog. `downloads[]`
/// VelyDocs v3 berisi halaman host (mis. `pixeldrain.com/u/<id>`),
/// bukan berkas; bentuk langsungnya `pixeldrain.com/api/file/<id>`
/// (sama seperti stream donghua di dokumentasi). URL lain apa adanya.
String urlUnduhLangsung(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return url;
  final seg = uri.pathSegments;
  if (uri.host.contains('pixeldrain') &&
      seg.length == 2 &&
      seg.first == 'u' &&
      seg.last.isNotEmpty) {
    return uri.replace(pathSegments: ['api', 'file', seg.last]).toString();
  }
  return url;
}

/// Peringkat angka kualitas — port `KyoraDownloads.peringkat` Kotlin.
int peringkatKualitas(String? kualitas) {
  final s = kualitas?.trim().toUpperCase() ?? '';
  final angka = RegExp(r'(\d{3,4})').firstMatch(s)?.group(1);
  if (angka != null) return int.parse(angka);
  if (s.contains('4K') || s.contains('2160')) return 2160;
  if (s.contains('FHD')) return 1080;
  if (s.contains('HD') && !s.contains('SD')) return 720;
  if (s.contains('SD')) return 480;
  return 0;
}

/// Semua stream episode untuk unduhan — port `KyoraDownloads.semuaStream`
/// Kotlin: server tersedia diurutkan kedekatan ke server utama, header
/// server dipakai bila stream tidak membawa header sendiri, non-HLS dulu.
/// Bila ada stream ber-[audio] pilihan (sub/dub), server audio lawannya
/// tidak ikut, supaya unduhan Dub tidak diam-diam jadi Sub.
List<VideoStream> semuaStreamUnduh(
  EpisodeVideo ep,
  int serverUtama, {
  String? audio,
}) {
  final adaAudio =
      audio != null &&
      audio.isNotEmpty &&
      ep.servers.any(
        (sv) => sv.available && sv.audio == audio && sv.streams.isNotEmpty,
      );
  final server = [
    ...ep.servers.where(
      (sv) =>
          sv.available && (!adaAudio || sv.audio.isEmpty || sv.audio == audio),
    ),
  ]
    ..sort((a, b) {
      if (audio != null && audio.isNotEmpty) {
        final aa = a.audio == audio ? 0 : 1;
        final ab = b.audio == audio ? 0 : 1;
        if (aa != ab) return aa.compareTo(ab);
      }
      final da = (a.nomorApi - serverUtama).abs();
      final db = (b.nomorApi - serverUtama).abs();
      return da != db ? da.compareTo(db) : a.nomor.compareTo(b.nomor);
    });
  final dariServer = [
    for (final sv in server)
      for (final st in sv.streams)
        st.headers.isNotEmpty ? st : st.salin(headers: sv.headers),
  ];
  final hasil = (dariServer.isNotEmpty ? dariServer : ep.streams)
      .where((st) => st.url.isNotEmpty)
      .toList();
  // Stabil: non-HLS sebelum HLS, urutan server dipertahankan di dalamnya.
  return [...hasil.where((st) => !st.isHls), ...hasil.where((st) => st.isHls)];
}

/// Pilihan kualitas pemilih unduhan yang jujur: angka kualitas stream
/// unik menurun hanya dari label yang terbukti (berkas langsung/varian
/// HLS); stream HLS master berlabel `Auto` memberi pilihan `Auto` saja
/// — tidak mengarang 1080p/720p/480p seperti dulu. Tidak ada stream
/// -> kosong (terkunci).
List<String> pilihanKualitasUnduh(List<VideoStream> streams) {
  final angka =
      streams
          .map((st) => peringkatKualitas(st.quality))
          .where((n) => n > 0)
          .toSet()
          .toList()
        ..sort((a, b) => b.compareTo(a));
  final adaAuto = streams.any((st) => peringkatKualitas(st.quality) == 0);
  return [for (final n in angka) '${n}p', if (adaAuto) 'Auto'];
}

/// Urutkan stream sebagai sumber unduhan untuk preferensi kualitas — aturan
/// `pilihKualitas` Kotlin: persis, lalu terdekat di bawah, lalu terdekat di
/// atas, label tak dikenal terakhir. Urutan asal dipertahankan bila seri.
List<VideoStream> urutStreamUnduh(
  List<VideoStream> streams,
  String preferensi,
) {
  final target = peringkatKualitas(preferensi);
  int kelompok(VideoStream st) {
    final n = peringkatKualitas(st.quality);
    // Preferensi Auto: stream Auto (HLS master) dulu, sisanya cadangan.
    if (target == 0) return n == 0 ? 0 : 1;
    if (n == target) return 0;
    if (n > 0 && n < target) return 1;
    if (n > target) return 2;
    return 3;
  }

  final berindeks = streams.indexed.toList()
    ..sort((a, b) {
      final ka = kelompok(a.$2);
      final kb = kelompok(b.$2);
      if (ka != kb) return ka.compareTo(kb);
      final na = peringkatKualitas(a.$2.quality);
      final nb = peringkatKualitas(b.$2.quality);
      // Di bawah target (atau cadangan Auto): yang terbesar dulu.
      // Di atas target: yang terkecil dulu.
      final banding = (ka == 1) ? nb.compareTo(na) : na.compareTo(nb);
      return banding != 0 ? banding : a.$1.compareTo(b.$1);
    });
  return [for (final e in berindeks) e.$2];
}

/// Angka kualitas dari label ("720p" → 720) atau resolusi ("1280x720" → 720).
int? angkaKualitasStream(VideoStream s) {
  int? parse(String label) {
    final digits = label.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? null : int.tryParse(digits);
  }

  // Resolusi master HLS bukan bukti kualitas yang sedang diputar
  // (adaptif), jadi hanya label varian terbukti yang dihitung.
  if (s.isHls) return parse(s.quality);
  return parse(s.quality) ??
      parse(
        s.resolution.contains('x')
            ? s.resolution.substring(s.resolution.lastIndexOf('x') + 1)
            : s.resolution,
      );
}

int? angkaKualitasLabel(String? label) {
  if (label == null) return null;
  final digits = label.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

/// Pilih stream sesuai kualitas pilihan; kualitas dibandingkan sebagai angka.
VideoStream? pilihStreamUntukKualitas(
  List<VideoStream> streams,
  String? preferred,
) {
  if (streams.isEmpty) return null;
  final target = angkaKualitasLabel(preferred) ?? 720;
  VideoStream? best;
  (int, int)? bestScore;
  for (final s in streams) {
    final n = angkaKualitasStream(s);
    final score = n == null
        ? (1 << 30, 0)
        : ((n - target).abs(), n > target ? 1 : 0);
    if (bestScore == null ||
        score.$1 < bestScore.$1 ||
        (score.$1 == bestScore.$1 && score.$2 < bestScore.$2)) {
      best = s;
      bestScore = score;
    }
  }
  return best;
}

/// Opsi kualitas player yang jujur untuk stream server aktif.
///
/// Stream HLS master selalu tampil sebagai `Auto`; bila varian playlist
/// master-nya sudah terbaca ([varianPerUrl] per URL master), tiap
/// varian ber-RESOLUTION tampil sebagai pilihan sendiri dan memilihnya
/// memutar URL varian itu. Playlist tak terbaca/tanpa varian berlabel
/// = `Auto` saja. Berkas langsung memakai label API apa adanya.
/// Urutan: angka menurun, `Auto` terakhir.
List<VideoStream> opsiKualitasPlayer(
  List<VideoStream> streams,
  Map<String, List<VarianHls>> varianPerUrl,
) {
  final hasil = <VideoStream>[];
  final terlihat = <String>{};
  void tambah(VideoStream st) {
    if (terlihat.add('${st.quality}|${st.url}')) hasil.add(st);
  }

  for (final st in streams) {
    tambah(st);
    if (!st.isHls) continue;
    for (final v in varianKualitasHls(varianPerUrl[st.url] ?? const [])) {
      tambah(st.salin(url: v.url, quality: v.label));
    }
  }
  final berindeks = hasil.indexed.toList()
    ..sort((a, b) {
      final na = angkaKualitasStream(a.$2) ?? 0;
      final nb = angkaKualitasStream(b.$2) ?? 0;
      final banding = nb.compareTo(na);
      return banding != 0 ? banding : a.$1.compareTo(b.$1);
    });
  return [for (final e in berindeks) e.$2];
}

/// Stream server cadangan bila server aktif gagal: server lain yang
/// tersedia dengan audio yang sama (Sub tidak diam-diam jadi Dub),
/// urut nomor. Tiap pasangan membawa episode yang sudah pindah server.
List<(EpisodeVideo, VideoStream)> cadanganServer(EpisodeVideo ep) {
  final lain =
      ep.servers
          .where(
            (s) =>
                s.available &&
                s.nomor != ep.selectedServer &&
                s.audio == ep.audioAktif,
          )
          .toList()
        ..sort((a, b) => a.nomor.compareTo(b.nomor));
  return [
    for (final sv in lain)
      for (final s in sv.streams) (ep.withServer(sv.nomor), s),
  ];
}

/// Pilih server + stream awal — port `pilihResolusiDanServer` Kotlin.
/// Bila [audio] (sub/dub) dinyatakan dan ada server ber-audio itu yang
/// stream-nya ikut, pilihan dibatasi ke server tersebut; bila tidak
/// ada, jatuh ke semua server seperti sebelumnya.
(EpisodeVideo, VideoStream?) pilihEpisodeServer(
  EpisodeVideo ep,
  String? preferredQuality,
  int preferredServer, {
  String? audio,
}) {
  var kandidat = ep.servers
      .where((s) => s.available && s.streams.isNotEmpty)
      .toList();
  if (audio != null && audio.isNotEmpty) {
    final cocok = kandidat.where((s) => s.audio == audio).toList();
    if (cocok.isNotEmpty) kandidat = cocok;
  }
  final urutan = kandidat
    ..sort((a, b) {
      final da = (a.nomorApi - preferredServer).abs();
      final db = (b.nomorApi - preferredServer).abs();
      if (da != db) return da.compareTo(db);
      return a.nomor.compareTo(b.nomor);
    });
  if (urutan.isEmpty) {
    return (ep, pilihStreamUntukKualitas(ep.streams, preferredQuality));
  }
  final target = angkaKualitasLabel(preferredQuality) ?? 720;
  VideoServer? server;
  VideoStream? stream;
  for (final sv in urutan) {
    for (final s in sv.streams) {
      if (angkaKualitasStream(s) == target) {
        server = sv;
        stream = s;
        break;
      }
    }
    if (stream != null) break;
  }
  if (stream == null) {
    (int, int, int)? bestScore;
    for (final sv in urutan) {
      for (final s in sv.streams) {
        final n = angkaKualitasStream(s);
        // Seri (mis. semua Auto): server bernomor terkecil menang, supaya
        // pilihan audio jatuh ke server utama audio itu, bukan cadangan.
        final score = n == null
            ? (1 << 30, 0, sv.nomor)
            : ((n - target).abs(), n > target ? 1 : 0, sv.nomor);
        if (bestScore == null ||
            score.$1 < bestScore.$1 ||
            (score.$1 == bestScore.$1 &&
                (score.$2 < bestScore.$2 ||
                    (score.$2 == bestScore.$2 && score.$3 < bestScore.$3)))) {
          bestScore = score;
          server = sv;
          stream = s;
        }
      }
    }
  }
  if (server == null || stream == null) {
    return (ep, pilihStreamUntukKualitas(ep.streams, preferredQuality));
  }
  final episode = server.nomor == ep.selectedServer
      ? ep
      : ep.withServer(server.nomor);
  return (episode, stream);
}

class UserProfile {
  UserProfile.fromJson(Json j) : data = Map.of(j);
  final Json data;
  String get id => textOf(data['id']);
  String get email => textOf(data['email']);
  String get name => textOf(data['username'], textOf(data['name'], 'Nakama'));
  String get avatar => textOf(data['avatar_url']);
  String get googleAvatar => textOf(data['google_avatar']);
  String get background => textOf(data['background_url']);
  String get backgroundType => textOf(data['background_type'], 'image');
  bool get backgroundBlur => data['background_blur'] == true;
  double get backgroundScale =>
      double.tryParse('${data['background_scale']}') ?? 1;
  double get backgroundShiftX =>
      double.tryParse('${data['background_shift_x']}') ?? 0;
  double get backgroundShiftY =>
      double.tryParse('${data['background_shift_y']}') ?? 0;
  String get avatarFrame => textOf(data['avatar_frame']);
  String get devTagStyle => textOf(data['dev_tag_style']);
  String get adminTagStyle => textOf(data['admin_tag_style']);
  String get premiumTagStyle => textOf(data['premium_tag_style']);
  String get role => textOf(data['role'], 'member');
  String get publicId => textOf(data['public_id']);
  String get handle => textOf(data['handle']);
  String get bio => textOf(data['bio']);
  String get tag => textOf(data['tag']);
  int get createdAt => intOf(data['created_at']);
  bool get isDeveloper => data['is_developer'] == true;
  bool get isAdmin => data['role'] == 'admin';
  bool get isOwner => data['is_owner'] == true;
  int get premiumUntil => intOf(data['premium_until']);
  bool get isPremium =>
      data['premium_aktif'] == true ||
      intOf(data['premium_until']) > DateTime.now().millisecondsSinceEpoch;
  String get pangkat {
    if (isDeveloper) return 'Developer';
    if (isAdmin) return 'Admin';
    if (tag.isNotEmpty) return '${tag[0].toUpperCase()}${tag.substring(1)}';
    return 'Member';
  }

  Json get loginPayload => {
    for (final key in ['id', 'email', 'name', 'avatar_url', 'google_avatar'])
      if (data.containsKey(key)) key: data[key],
  };
}

class WatchEntry {
  const WatchEntry({
    required this.animeSlug,
    required this.animeTitle,
    required this.episodeSlug,
    required this.episodeTitle,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAt,
    this.poster = '',
  });
  factory WatchEntry.fromJson(Json j) => WatchEntry(
    animeSlug: textOf(j['anime_slug'], textOf(j['animeSlug'])),
    animeTitle: textOf(j['anime_title'], textOf(j['animeTitle'])),
    episodeSlug: textOf(j['episode_slug'], textOf(j['episodeSlug'])),
    episodeTitle: textOf(j['episode_title'], textOf(j['episodeTitle'])),
    positionMs: intOf(j['position_ms'] ?? j['positionMs']),
    durationMs: intOf(j['duration_ms'] ?? j['durationMs']),
    updatedAt: intOf(j['updated_at'] ?? j['updatedAt']),
    poster: textOf(j['poster']),
  );
  final String animeSlug, animeTitle, episodeSlug, episodeTitle, poster;
  final int positionMs, durationMs, updatedAt;
  double get progress =>
      durationMs > 0 ? (positionMs / durationMs).clamp(0, 1) : 0;
  bool get completed => progress >= .95;
  Anime get anime => Anime(slug: animeSlug, title: animeTitle, poster: poster);
  Json toJson() => {
    'anime_slug': animeSlug,
    'anime_title': animeTitle,
    'episode_slug': episodeSlug,
    'episode_title': episodeTitle,
    'poster': poster,
    'position_ms': positionMs,
    'duration_ms': durationMs,
    'updated_at': updatedAt,
    'selesai': completed,
  };
}

/// Satu baris Leaderboard Level (XP tontonan). Developer utama sudah dibuang server.
class LeaderLevelEntry {
  LeaderLevelEntry.fromJson(Json j)
    : rank = intOf(j['rank']),
      userId = textOf(j['user_id']),
      username = textOf(j['username'], 'Penonton'),
      avatarUrl = textOf(j['avatar_url']),
      publicId = textOf(j['public_id']),
      xp = intOf(j['xp']),
      level = intOf(j['level']) == 0 ? 1 : intOf(j['level']),
      tier = textOf(j['tier'], 'Stone'),
      tierIndex = intOf(j['tier_index']),
      role = textOf(j['role'], 'member'),
      tag = textOf(j['tag']),
      avatarFrame = textOf(j['avatar_frame']),
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']);
  final int rank, xp, level, tierIndex;
  final String userId, username, avatarUrl, publicId, tier, role, tag;
  final String avatarFrame, devTagStyle, adminTagStyle;
}

/// Satu baris Leaderboard Giveaway — pemberi hari Premium terbanyak.
class GiveawayLeaderEntry {
  GiveawayLeaderEntry.fromJson(Json j)
    : rank = intOf(j['rank']),
      userId = textOf(j['user_id']),
      username = textOf(j['username'], 'Penonton'),
      avatarUrl = textOf(j['avatar_url']),
      publicId = textOf(j['public_id']),
      totalDays = intOf(j['total_days']),
      recipients = intOf(j['recipients']),
      giveawayCount = intOf(j['giveaway_count']),
      role = textOf(j['role'], 'member'),
      tag = textOf(j['tag']),
      avatarFrame = textOf(j['avatar_frame']),
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']);
  final int rank, totalDays, recipients, giveawayCount;
  final String userId, username, avatarUrl, publicId, role, tag;
  final String avatarFrame, devTagStyle, adminTagStyle;
}

/// Satu baris Leaderboard Clan.
class ClanLeaderEntry {
  ClanLeaderEntry.fromJson(Json j)
    : rank = intOf(j['rank']),
      clanId = textOf(j['clan_id']),
      name = textOf(j['name'], 'Clan'),
      tag = textOf(j['tag']),
      logoUrl = textOf(j['logo_url']),
      bannerUrl = textOf(j['banner_url']),
      equippedColorHex = textOf(j['equipped_color_hex']),
      equippedEmblemIcon = textOf(j['equipped_emblem_icon']),
      level = intOf(j['level']) == 0 ? 1 : intOf(j['level']),
      totalXp = intOf(j['total_xp']),
      memberCount = intOf(j['member_count']),
      score = intOf(j['score']);
  final int rank, level, totalXp, memberCount, score;
  final String clanId, name, tag, logoUrl, bannerUrl;
  final String equippedColorHex, equippedEmblemIcon;
}

/// Profil publik satu pengguna — GET /people?id=.
class PublicProfile {
  PublicProfile.fromJson(Json j)
    : data = Map.of(j),
      id = textOf(j['id']),
      name = textOf(j['name'], 'Pengguna'),
      username = textOf(j['username']),
      handle = textOf(j['handle']),
      avatarUrl = textOf(j['avatar_url']),
      email = textOf(j['email']),
      role = textOf(j['role'], 'member'),
      tag = textOf(j['tag']),
      isDeveloper = j['is_developer'] == true,
      isOwner = j['is_owner'] == true,
      avatarFrame = textOf(j['avatar_frame']),
      backgroundUrl = textOf(j['background_url']),
      backgroundType = textOf(j['background_type'], 'image'),
      backgroundBlur = j['background_blur'] == true,
      backgroundScale = double.tryParse('${j['background_scale']}') ?? 1,
      backgroundShiftX = double.tryParse('${j['background_shift_x']}') ?? 0,
      backgroundShiftY = double.tryParse('${j['background_shift_y']}') ?? 0,
      bio = textOf(j['bio']),
      publicId = textOf(j['public_id']),
      createdAt = intOf(j['created_at']),
      lastSeenAt = intOf(j['last_seen_at']),
      online = j['online'] == true,
      comments = intOf(j['comments']),
      friends = j.containsKey('friends') ? intOf(j['friends']) : -1,
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']),
      levelRank = intOf(j['leader_level_rank']),
      donorRank = intOf(j['leader_donor_rank']),
      giveawayRank = intOf(j['leader_giveaway_rank']);
  final Json data;
  final String id, name, username, handle, avatarUrl, email, role, tag;
  final String avatarFrame, backgroundUrl, backgroundType, bio, publicId;
  final String devTagStyle, adminTagStyle;
  final bool isDeveloper, isOwner, backgroundBlur, online;
  final double backgroundScale, backgroundShiftX, backgroundShiftY;
  final int createdAt, lastSeenAt, comments, friends;

  /// Peringkat papan Leaderboard dari server (`leader_*_rank`, Inbox.kt);
  /// 1..3 = pemegang tag TOP, di luar itu tidak ada tag peringkat.
  final int levelRank, donorRank, giveawayRank;

  String get displayName => username.isNotEmpty ? username : name;
  bool get isAdmin => role == 'admin';
  String get roleLabel => isOwner
      ? 'DEVELOPER'
      : isDeveloper
      ? 'DEVELOPER'
      : role == 'admin'
      ? 'ADMIN'
      : 'MEMBER';
  bool get isPremium => data['premium_aktif'] == true;
}

class ProfileComment {
  ProfileComment.fromJson(Json j)
    : id = textOf(j['id']),
      episodeSlug = textOf(j['episode_slug']),
      animeSlug = textOf(j['anime_slug']),
      animeTitle = textOf(j['anime_title']),
      poster = textOf(j['poster']),
      body = textOf(j['body']),
      isReply = j['is_reply'] == true,
      createdAt = intOf(j['created_at']);
  final String id, episodeSlug, animeSlug, animeTitle, poster, body;
  final bool isReply;
  final int createdAt;
}

class ProfileActivity {
  ProfileActivity.fromJson(Json j)
    : visible = j['visible'] != false,
      isPublic = j['is_public'] != false,
      comments = objectsOf(j['comments']).map(ProfileComment.fromJson).toList(),
      history = objectsOf(j['history']).map(WatchEntry.fromJson).toList();
  ProfileActivity._(this.visible, this.isPublic, this.comments, this.history);
  final bool visible, isPublic;
  final List<ProfileComment> comments;
  final List<WatchEntry> history;

  /// Hanya isi yang cocok dengan mode konten; [modeSlug] menebak mode dari slug.
  ProfileActivity untukMode(String mode, String Function(String) modeSlug) =>
      ProfileActivity._(
        visible,
        isPublic,
        [
          for (final c in comments)
            if (modeSlug(c.animeSlug.isEmpty ? c.episodeSlug : c.animeSlug) ==
                mode)
              c,
        ],
        [
          for (final h in history)
            if (modeSlug(h.animeSlug) == mode) h,
        ],
      );
}

class InboxItem {
  const InboxItem({
    required this.id,
    this.kind = 'system',
    this.title = '',
    this.body = '',
    this.refId = '',
    this.refSlug = '',
    this.fromId = '',
    this.fromName = 'Pengguna',
    this.fromEmail = '',
    this.fromAvatar = '',
    this.isRead = false,
    this.createdAt = 0,
    this.replyId = '',
    this.replyPreview = '',
    this.fromRole = '',
    this.fromTag = '',
    this.fromAvatarFrame = '',
    this.fromDeveloper = false,
    this.fromDevTagStyle = '',
    this.fromAdminTagStyle = '',
    this.fromPremium = false,
  });

  InboxItem.fromJson(Json j)
    : id = textOf(j['id']),
      kind = textOf(j['kind'], 'system'),
      title = textOf(j['title']),
      body = textOf(j['body']),
      refId = textOf(j['ref_id']),
      refSlug = textOf(j['ref_slug']),
      fromId = textOf(j['from_id']),
      fromName = textOf(j['from_name'], 'Pengguna'),
      fromEmail = textOf(j['from_email']),
      fromAvatar = textOf(j['from_avatar']),
      isRead = j['is_read'] == true,
      createdAt = intOf(j['created_at']),
      replyId = textOf(j['reply_id']),
      replyPreview = textOf(j['reply_preview']),
      fromRole = textOf(j['from_role']),
      fromTag = textOf(j['from_tag']),
      fromAvatarFrame = textOf(j['from_avatar_frame'], textOf(j['from_frame'])),
      fromDeveloper =
          j['from_is_developer'] == true || j['is_developer'] == true,
      fromDevTagStyle = textOf(
        j['from_dev_tag_style'],
        textOf(j['dev_tag_style']),
      ),
      fromAdminTagStyle = textOf(
        j['from_admin_tag_style'],
        textOf(j['admin_tag_style']),
      ),
      fromPremium =
          j['from_premium_aktif'] == true || j['premium_aktif'] == true;
  final String id, kind, title, body, refId, refSlug, fromId, fromName;
  final String fromEmail;
  final String fromAvatar, replyId, replyPreview, fromRole, fromTag;
  final String fromAvatarFrame, fromDevTagStyle, fromAdminTagStyle;
  final bool isRead, fromDeveloper, fromPremium;
  final int createdAt;
  bool get isReply => kind == 'reply';
  bool get isChat => kind == 'chat';
  bool get isAffinity => kind == 'affinity';
  bool get isFriend => kind == 'friend';

  /// Di-tag di chat; [refSlug] id room atau `clan`, [replyId] id pesannya.
  bool get isTag => kind == 'tag';

  /// Giveaway Premium di Chat Global; [refSlug] id room.
  bool get isGiveaway => kind == 'giveaway';

  /// Kabar episode/chapter baru judul bookmark; [refSlug] slug detail
  /// bertanda mode, [refId] kunci dedup peristiwa update-nya.
  bool get isUpdate => kind == 'update';

  InboxItem copyWith({bool? isRead}) => InboxItem(
    id: id,
    kind: kind,
    title: title,
    body: body,
    refId: refId,
    refSlug: refSlug,
    fromId: fromId,
    fromName: fromName,
    fromEmail: fromEmail,
    fromAvatar: fromAvatar,
    isRead: isRead ?? this.isRead,
    createdAt: createdAt,
    replyId: replyId,
    replyPreview: replyPreview,
    fromRole: fromRole,
    fromTag: fromTag,
    fromAvatarFrame: fromAvatarFrame,
    fromDeveloper: fromDeveloper,
    fromDevTagStyle: fromDevTagStyle,
    fromAdminTagStyle: fromAdminTagStyle,
    fromPremium: fromPremium,
  );

  /// Bentuk JSON yang sama dengan `NotifikasiLokal.keJson` Kotlin.
  Json toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'body': body,
    'ref_id': refId,
    'ref_slug': refSlug,
    'from_id': fromId,
    'from_name': fromName,
    'from_avatar': fromAvatar,
    'from_role': fromRole,
    'from_tag': fromTag,
    'from_frame': fromAvatarFrame,
    'from_is_developer': fromDeveloper,
    'from_dev_tag_style': fromDevTagStyle,
    'from_admin_tag_style': fromAdminTagStyle,
    'from_premium_aktif': fromPremium,
    'reply_id': replyId,
    'reply_preview': replyPreview,
    'is_read': isRead,
    'created_at': createdAt,
  };
}

/// Balasan komentar baru dari `GET /comments/replies` (cadangan push).
class BalasanKomentar {
  BalasanKomentar.fromJson(Json j)
    : id = textOf(j['id']),
      episode = textOf(j['episode']),
      isi = textOf(j['body']),
      createdAt = intOf(j['created_at']),
      dariId = textOf(j['dari']),
      nama = textOf(j['nama']),
      avatar = textOf(j['avatar']),
      peran = textOf(j['peran']),
      bingkai = textOf(j['bingkai']);
  final String id, episode, isi, dariId, nama, avatar, peran, bingkai;
  final int createdAt;
}

class InboxState {
  InboxState.fromJson(Json j)
    : items = objectsOf(
        j['items'],
      ).map(InboxItem.fromJson).where((i) => i.id.isNotEmpty).toList(),
      unread = intOf(j['unread']);
  final List<InboxItem> items;
  final int unread;
}

/// Hasil satu sesi tontonan — POST /xp/add.
class XpGain {
  XpGain({
    required this.gained,
    required this.total,
    this.kyrstal = 0,
    this.dariGift = false,
    this.rayakanLevel = true,
  });

  XpGain.fromJson(Json j)
    : gained = intOf(j['gained']),
      total = intOf(j['total']),
      kyrstal = intOf(j['kyrstal']),
      dariGift = false,
      rayakanLevel = true;
  final int gained, total, kyrstal;

  /// Bonus giveaway Premium yang diklaim orang (pil BONUS GIVEAWAY).
  final bool dariGift;

  /// False bila hanya popup_xp yang hidup: tampil tanpa perayaan
  /// naik level (judul +N XP, ikon kecil).
  final bool rayakanLevel;

  XpGain salin({bool? rayakanLevel}) => XpGain(
    gained: gained,
    total: total,
    kyrstal: kyrstal,
    dariGift: dariGift,
    rayakanLevel: rayakanLevel ?? this.rayakanLevel,
  );
  int get level => (total ~/ 1000) + 1;
  int get levelSebelum => ((total - gained).clamp(0, 1 << 62) ~/ 1000) + 1;
  bool get naikLevel => level > levelSebelum;
  int get levelNaik => level - levelSebelum;
}
