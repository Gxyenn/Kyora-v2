import 'catalog_api.dart';
import 'models.dart';

/// Model + akses musik VelyDocs (`/music/*`), lewat proksi server Kyora
/// seperti katalog lain: API key tetap hanya ada di server.
class Lagu {
  Lagu.fromJson(Json j)
    : id = textOf(j['id']),
      judul = textOf(j['title'], 'Tanpa judul'),
      artis = textOf(j['artist']),
      artisId = textOf(j['artist_id']),
      album = textOf(j['album']),
      albumId = textOf(j['album_id']),
      sampul = textOf(j['artwork']),
      durasi = textOf(j['duration']),
      pratinjau = textOf(j['preview_url']);
  final String id, judul, artis, artisId, album, albumId, sampul, durasi;

  /// URL cuplikan 30 detik (cadangan bila lagu penuh tidak tersedia).
  final String pratinjau;
}

/// Album (dari chart/pencarian/artis) atau artis (hasil pencarian).
class KoleksiMusik {
  KoleksiMusik.fromJson(Json j)
    : id = textOf(j['id'], textOf(j['artist_id'], textOf(j['album_id']))),
      nama = textOf(j['title'], textOf(j['name'], textOf(j['artist']))),
      keterangan = textOf(j['title']).isNotEmpty
          ? textOf(j['artist'])
          : textOf(j['genre']),
      sampul = textOf(j['artwork']);
  final String id, nama, keterangan, sampul;
}

class StreamLagu {
  StreamLagu.fromJson(Json j)
    : url = textOf(j['url']),
      tipe = textOf(j['type']).toLowerCase(),
      penuh = j['is_full_track'] == true,
      headers = parseHeaders(j['headers']);
  const StreamLagu.pratinjau(this.url)
    : tipe = 'm4a',
      penuh = false,
      headers = const {};
  final String url, tipe;
  final bool penuh;
  final Map<String, String> headers;
  bool get hls => tipe == 'm3u8' || url.split('?').first.endsWith('.m3u8');
}

class BarisLirik {
  const BarisLirik(this.waktu, this.teks);
  final Duration waktu;
  final String teks;
}

class Lirik {
  Lirik.fromJson(Json j)
    : polos = textOf(j['plain_lyrics']),
      baris = [
        for (final b in objectsOf(j['synced_lines']))
          BarisLirik(
            Duration(milliseconds: intOf(b['time_ms'])),
            textOf(b['text']),
          ),
      ];
  final String polos;
  final List<BarisLirik> baris;
  bool get ada => baris.isNotEmpty || polos.isNotEmpty;

  /// Indeks baris yang sedang dinyanyikan; -1 sebelum baris pertama.
  int aktif(Duration posisi) {
    var hasil = -1;
    for (var i = 0; i < baris.length; i++) {
      if (baris[i].waktu > posisi) break;
      hasil = i;
    }
    return hasil;
  }
}

class DetailLagu {
  DetailLagu.fromJson(Json j)
    : lagu = Lagu.fromJson(j),
      streams = [
        for (final s in objectsOf(j['streams'])) StreamLagu.fromJson(s),
      ],
      lirik = Lirik.fromJson(objectOf(j['lyrics']));
  final Lagu lagu;
  final List<StreamLagu> streams;
  final Lirik lirik;

  /// Urutan putar: lagu penuh (HLS/MP3) dulu, lalu cuplikan. `embed`
  /// (YouTube) dilewati karena butuh halaman web.
  List<StreamLagu> get bisaDiputar {
    bool audio(StreamLagu s) =>
        s.url.startsWith('http') &&
        const {'m3u8', 'mp3', 'm4a'}.contains(s.tipe);
    final hasil = [
      ...streams.where((s) => audio(s) && s.penuh),
      ...streams.where((s) => audio(s) && !s.penuh),
    ];
    if (hasil.isEmpty && lagu.pratinjau.startsWith('http')) {
      hasil.add(StreamLagu.pratinjau(lagu.pratinjau));
    }
    return hasil;
  }
}

class GenreMusik {
  GenreMusik.fromJson(Json j)
    : nama = textOf(j['name']),
      slug = textOf(j['slug']);
  final String nama, slug;
}

class ArtisMusik {
  ArtisMusik.fromJson(Json j)
    : nama = textOf(j['name']),
      sampul = textOf(j['artwork']),
      lagu = daftarLagu(j['top_tracks']),
      album = [
        for (final a in objectsOf(j['albums'])) KoleksiMusik.fromJson(a),
      ];
  final String nama, sampul;
  final List<Lagu> lagu;
  final List<KoleksiMusik> album;
}

List<Lagu> daftarLagu(dynamic value) => [
  for (final j in objectsOf(value))
    if (textOf(j['id']).isNotEmpty) Lagu.fromJson(j),
];

extension MusikKatalog on CatalogApi {
  Future<dynamic> _data(
    String path, [
    Map<String, String> query = const {},
  ]) async => (await request(path, query: query, mode: 'music'))['data'];

  Future<List<Lagu>> musikTrending(String negara) async =>
      daftarLagu(await _data('trending', {'country': negara, 'limit': '50'}));

  Future<List<Lagu>> musikChart(String negara) async => daftarLagu(
    await _data('charts', {'country': negara, 'type': 'songs', 'limit': '50'}),
  );

  Future<List<KoleksiMusik>> musikChartAlbum(String negara) async => [
    for (final j in objectsOf(
      await _data('charts', {
        'country': negara,
        'type': 'albums',
        'limit': '50',
      }),
    ))
      KoleksiMusik.fromJson(j),
  ];

  Future<List<GenreMusik>> musikGenres() async => [
    for (final j in objectsOf(await _data('genres')))
      if (textOf(j['slug']).isNotEmpty) GenreMusik.fromJson(j),
  ];

  Future<List<Lagu>> musikGenre(String slug) async => daftarLagu(
    await _data('genre/${Uri.encodeComponent(slug)}', {'limit': '50'}),
  );

  Future<List<Lagu>> musikCariLagu(String q) async => daftarLagu(
    await _data('search', {'q': q, 'type': 'track', 'limit': '30'}),
  );

  /// [tipe] `album` atau `artist`.
  Future<List<KoleksiMusik>> musikCariKoleksi(String q, String tipe) async => [
    for (final j in objectsOf(
      await _data('search', {'q': q, 'type': tipe, 'limit': '30'}),
    ))
      KoleksiMusik.fromJson(j),
  ];

  Future<List<Lagu>> musikAlbum(String id) async => daftarLagu(
    objectOf(await _data('album/${Uri.encodeComponent(id)}'))['tracks'],
  );

  Future<ArtisMusik> musikArtis(String id) async => ArtisMusik.fromJson(
    objectOf(await _data('artist/${Uri.encodeComponent(id)}')),
  );

  /// Tanpa cache: URL stream bertanda tangan dan cepat kedaluwarsa.
  Future<DetailLagu> musikDetail(String id, {bool segar = false}) async =>
      DetailLagu.fromJson(
        objectOf(
          (await request(
            'track/${Uri.encodeComponent(id)}',
            query: segar ? const {'refresh': 'true'} : const {},
            cache: false,
            mode: 'music',
          ))['data'],
        ),
      );

  Future<Lirik> musikLirik(Lagu lagu) async => Lirik.fromJson(
    objectOf(
      await _data('lyrics', {'title': lagu.judul, 'artist': lagu.artis}),
    ),
  );
}
