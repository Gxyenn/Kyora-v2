import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/catalog_api.dart';
import '../../data/music.dart';
import '../../state/app_state.dart';
import '../../state/pemutar_musik.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/musik_ui.dart';

const _negara = [
  ('id', 'Indonesia'),
  ('us', 'Amerika'),
  ('jp', 'Jepang'),
  ('kr', 'Korea'),
  ('gb', 'Inggris'),
  ('my', 'Malaysia'),
];

const _tipeCari = [('track', 'Lagu'), ('album', 'Album'), ('artist', 'Artis')];

/// Explore → Music: trending, top chart, genre, dan pencarian.
class MusikScreen extends StatefulWidget {
  const MusikScreen({super.key});
  @override
  State<MusikScreen> createState() => _MusikScreenState();
}

class _MusikScreenState extends State<MusikScreen> {
  final _cari = TextEditingController();
  late final CatalogApi _api = context.read<AppState>().catalog;
  List<GenreMusik> _genres = const [];
  String _kategori = 'trending';
  String _kodeNegara = 'id';
  String _kueri = '';
  String _tipe = 'track';
  late Future<Object> _isi = _muat();

  @override
  void initState() {
    super.initState();
    _muatGenre();
  }

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muatGenre() async {
    try {
      final hasil = await _api.musikGenres();
      if (mounted) setState(() => _genres = hasil);
    } catch (_) {
      // Tanpa daftar genre, trending dan chart tetap bisa dipakai.
    }
  }

  Future<Object> _muat() {
    if (_kueri.isNotEmpty) {
      return _tipe == 'track'
          ? _api.musikCariLagu(_kueri)
          : _api.musikCariKoleksi(_kueri, _tipe);
    }
    return switch (_kategori) {
      'trending' => _api.musikTrending(_kodeNegara),
      'chart' => _api.musikChart(_kodeNegara),
      'album' => _api.musikChartAlbum(_kodeNegara),
      _ => _api.musikGenre(_kategori),
    };
  }

  void _ubah(VoidCallback aksi) => setState(() {
    aksi();
    _isi = _muat();
  });

  Widget _pilihan(
    List<(String, String)> isi,
    String terpilih,
    ValueChanged<String> onPilih,
  ) => SizedBox(
    height: 46,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        for (final (nilai, label) in isi)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              label: Text(label),
              selected: nilai == terpilih,
              onSelected: (_) => onPilih(nilai),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(title: const Text('Music')),
    bottomNavigationBar: const SafeArea(top: false, child: MiniMusik()),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _cari,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => _ubah(() => _kueri = v.trim()),
            decoration: InputDecoration(
              hintText: 'Cari lagu, album, atau artis',
              prefixIcon: const Icon(KyoraIcons.search),
              suffixIcon: IconButton(
                tooltip: 'Hapus pencarian',
                icon: const Icon(KyoraIcons.close),
                onPressed: () {
                  _cari.clear();
                  if (_kueri.isNotEmpty) _ubah(() => _kueri = '');
                },
              ),
            ),
          ),
        ),
        if (_kueri.isNotEmpty)
          _pilihan(_tipeCari, _tipe, (v) => _ubah(() => _tipe = v))
        else ...[
          _pilihan(
            [
              ('trending', 'Trending'),
              ('chart', 'Top Lagu'),
              ('album', 'Top Album'),
              for (final g in _genres) (g.slug, g.nama),
            ],
            _kategori,
            (v) => _ubah(() => _kategori = v),
          ),
          if (const {'trending', 'chart', 'album'}.contains(_kategori))
            _pilihan(_negara, _kodeNegara, (v) => _ubah(() => _kodeNegara = v)),
        ],
        Expanded(
          child: _Muatan<Object>(
            masaDepan: _isi,
            onUlang: () => _ubah(() {}),
            bangun: (data) {
              if (data is List<Lagu>) return DaftarLagu(data);
              return DaftarKoleksi(
                data as List<KoleksiMusik>,
                artis: _kueri.isNotEmpty && _tipe == 'artist',
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _Muatan<T> extends StatelessWidget {
  const _Muatan({
    required this.masaDepan,
    required this.bangun,
    required this.onUlang,
  });
  final Future<T> masaDepan;
  final Widget Function(T data) bangun;
  final VoidCallback onUlang;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: masaDepan,
    builder: (context, hasil) {
      if (hasil.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final data = hasil.data;
      if (data == null) {
        return StatusPanel(
          title: friendlyError(hasil.error ?? 'Musik belum bisa dimuat'),
          onRetry: onUlang,
        );
      }
      return bangun(data);
    },
  );
}

/// Daftar lagu; ketuk = putar dengan seluruh daftar sebagai antrean.
class DaftarLagu extends StatelessWidget {
  const DaftarLagu(this.lagu, {super.key});
  final List<Lagu> lagu;

  @override
  Widget build(BuildContext context) {
    if (lagu.isEmpty) {
      return const StatusPanel(
        title: 'Lagu tidak ditemukan',
        icon: KyoraIcons.searchOff,
      );
    }
    final pemutar = PemutarMusik.instance;
    return ListenableBuilder(
      listenable: pemutar,
      builder: (context, _) => ListView.builder(
        itemCount: lagu.length,
        itemBuilder: (context, i) => BarisMusik(
          sampul: lagu[i].sampul,
          judul: lagu[i].judul,
          keterangan: lagu[i].artis,
          ekor: lagu[i].durasi,
          aktif: pemutar.lagu?.id == lagu[i].id,
          onTap: () => pemutar.putar(context.read<AppState>().catalog, lagu, i),
        ),
      ),
    );
  }
}

class DaftarKoleksi extends StatelessWidget {
  const DaftarKoleksi(this.isi, {super.key, this.artis = false});
  final List<KoleksiMusik> isi;
  final bool artis;

  @override
  Widget build(BuildContext context) {
    if (isi.isEmpty) {
      return const StatusPanel(
        title: 'Tidak ada hasil',
        icon: KyoraIcons.searchOff,
      );
    }
    return ListView.builder(
      itemCount: isi.length,
      itemBuilder: (context, i) => BarisMusik(
        sampul: isi[i].sampul,
        judul: isi[i].nama,
        keterangan: isi[i].keterangan,
        bulat: artis,
        onTap: () => openPage(
          context,
          artis ? ArtisScreen(isi[i].id) : AlbumScreen(isi[i]),
        ),
      ),
    );
  }
}

class AlbumScreen extends StatefulWidget {
  const AlbumScreen(this.album, {super.key});
  final KoleksiMusik album;
  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  late Future<List<Lagu>> _isi = _muat();
  Future<List<Lagu>> _muat() =>
      context.read<AppState>().catalog.musikAlbum(widget.album.id);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: K.latarBawah,
    appBar: AppBar(title: Text(widget.album.nama)),
    bottomNavigationBar: const SafeArea(top: false, child: MiniMusik()),
    body: _Muatan<List<Lagu>>(
      masaDepan: _isi,
      onUlang: () => setState(() {
        _isi = _muat();
      }),
      bangun: DaftarLagu.new,
    ),
  );
}

class ArtisScreen extends StatefulWidget {
  const ArtisScreen(this.id, {super.key});
  final String id;
  @override
  State<ArtisScreen> createState() => _ArtisScreenState();
}

class _ArtisScreenState extends State<ArtisScreen> {
  late Future<ArtisMusik> _isi = _muat();
  Future<ArtisMusik> _muat() =>
      context.read<AppState>().catalog.musikArtis(widget.id);

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      backgroundColor: K.latarBawah,
      appBar: AppBar(
        title: const Text('Artis'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Lagu teratas'),
            Tab(text: 'Album'),
          ],
        ),
      ),
      bottomNavigationBar: const SafeArea(top: false, child: MiniMusik()),
      body: _Muatan<ArtisMusik>(
        masaDepan: _isi,
        onUlang: () => setState(() {
          _isi = _muat();
        }),
        bangun: (a) =>
            TabBarView(children: [DaftarLagu(a.lagu), DaftarKoleksi(a.album)]),
      ),
    ),
  );
}
