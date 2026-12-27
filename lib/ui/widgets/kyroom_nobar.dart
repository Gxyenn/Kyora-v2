import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../state/mini_player.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';

// Ambang sinkron, sama dengan `KyroomNobar.kt` (DESIGN.md §9.2).
const _toleransiPerintahMs = 1500;
const _toleransiDriftMs = 3500;
const _jedaKoreksi = Duration(seconds: 10);
const _lompatanMs = 3000;

/// Status nobar beserta waktu diterima, supaya posisi kini bisa dihitung.
class SinyalNobar {
  SinyalNobar(this.data) : diterima = DateTime.now();
  final KyroomNobar data;
  final DateTime diterima;

  int get posisiKiniMs {
    final lewat = data.main
        ? DateTime.now().difference(diterima).inMilliseconds * data.speed
        : 0;
    return (data.posisi * 1000 + lewat).round();
  }
}

/// Video nobar: diputar penuh di tiap HP, server hanya meneruskan sinyal.
class PanelNobar extends StatefulWidget {
  const PanelNobar({
    super.key,
    required this.sinyal,
    required this.pegang,
    required this.layarPenuh,
    required this.onLayarPenuh,
    required this.onKirim,
    this.onStop,
  });

  final SinyalNobar sinyal;

  /// Perangkat ini mengendalikan video (host atau pengganti).
  final bool pegang;
  final bool layarPenuh;
  final ValueChanged<bool> onLayarPenuh;
  final void Function({
    required String eps,
    required String judul,
    required String animeSlug,
    required int posisiMs,
    required bool main,
    required double speed,
  })
  onKirim;

  /// Hanya host.
  final VoidCallback? onStop;

  @override
  State<PanelNobar> createState() => _PanelNobarState();
}

class _PanelNobarState extends State<PanelNobar> {
  VideoPlayerController? _player;
  EpisodeVideo? _video;
  VideoStream? _stream;
  List<Episode> _episodes = const [];
  String? _galat;
  int _generasi = 0;
  int _detik = 0;
  bool _ingin = false;
  bool _selesai = false;
  double? _geser;
  DateTime _koreksi = DateTime.fromMillisecondsSinceEpoch(0);
  // §9.2: dijeda karena aplikasi ke latar; saat kembali harus seek ke
  // posisi room dulu sebelum mengirim sinyal apa pun.
  bool _jedaLatar = false;
  bool _menyelaraskan = false;
  Timer? _timer;

  KyroomNobar get _nobar => widget.sinyal.data;

  @override
  void initState() {
    super.initState();
    MiniPlayerSession.instance.controller?.pause();
    _muat();
    _muatEpisode();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _detak());
  }

  @override
  void didUpdateWidget(PanelNobar old) {
    super.didUpdateWidget(old);
    final lama = old.sinyal.data;
    if (lama.eps != _nobar.eps) {
      _muat();
      if (lama.animeSlug != _nobar.animeSlug) _muatEpisode();
      return;
    }
    final p = _player;
    if (p == null) return;
    // Kendali baru pindah ke HP ini, atau kembali dari latar (§9.2):
    // lompat ke posisi room dulu, baru ambil kendali/kirim sinyal.
    // Episode+server sama: seek saja, tidak pernah reload sumber.
    final ambilAlih = widget.pegang && !old.pegang;
    final kembali = _jedaLatar;
    _jedaLatar = false;
    if (widget.pegang && !ambilAlih && !kembali) return;
    final target = widget.sinyal.posisiKiniMs;
    final perintah =
        ambilAlih ||
        kembali ||
        lama.main != _nobar.main ||
        lama.speed != _nobar.speed ||
        (target - old.sinyal.posisiKiniMs).abs() > _lompatanMs;
    if (lama.speed != _nobar.speed) p.setPlaybackSpeed(_nobar.speed);
    if (perintah &&
        (p.value.position.inMilliseconds - target).abs() >
            _toleransiPerintahMs) {
      _selaraskan(target);
    }
    if (lama.main != _nobar.main || ambilAlih || kembali) {
      _putar(_nobar.main);
    }
  }

  @override
  void dispose() {
    _generasi++;
    _timer?.cancel();
    _player?.dispose();
    super.dispose();
  }

  void _putar(bool main) {
    _ingin = main;
    final p = _player;
    if (p == null) return;
    main ? p.play() : p.pause();
  }

  /// Jeda dari luar (aplikasi ke latar belakang / layar mati).
  void jeda() {
    _jedaLatar = true;
    _player?.pause();
  }

  /// Seek penyelarasan; selama berjalan sinyal keluar ditahan agar posisi
  /// lama tidak pernah terkirim ke room (§9.2 host kembali).
  Future<void> _selaraskan(int targetMs) async {
    final p = _player;
    if (p == null) return;
    _menyelaraskan = true;
    _koreksi = DateTime.now();
    try {
      await p.seekTo(Duration(milliseconds: targetMs));
    } catch (_) {
      // Seek gagal: heartbeat berikutnya tetap memakai posisi aktual.
    } finally {
      _menyelaraskan = false;
    }
  }

  Future<void> _muatEpisode() async {
    final slug = _nobar.animeSlug;
    if (slug.isEmpty) return;
    try {
      final d = await context.read<AppState>().catalog.detail(slug);
      if (mounted && slug == _nobar.animeSlug) {
        setState(() => _episodes = d.episodes);
      }
    } catch (_) {
      // Tombol episode sebelum/berikut saja yang tidak tampil.
    }
  }

  Future<void> _muat({int? server, VideoStream? pilihan}) async {
    final generasi = ++_generasi;
    final app = context.read<AppState>();
    final lama = _player;
    _player = null;
    lama?.dispose();
    setState(() {
      _galat = null;
      _geser = null;
      _selesai = false;
    });
    try {
      EpisodeVideo video;
      VideoStream? stream;
      if (pilihan != null && _video != null) {
        video = server == null ? _video! : _video!.withServer(server);
        stream = pilihan;
      } else {
        final data = await app.catalog.episode(_nobar.eps);
        final hasil = pilihEpisodeServer(data, app.quality, app.serverUtama);
        video = hasil.$1;
        stream = hasil.$2 ?? video.streams.firstOrNull;
      }
      if (!mounted || generasi != _generasi) return;
      if (stream == null) throw const AppFailure('No video for this episode.');
      final p = VideoPlayerController.networkUrl(
        Uri.parse(stream.url),
        formatHint: stream.needsHlsHint ? VideoFormat.hls : null,
        httpHeaders: video.headersFor(stream),
      );
      try {
        await p.initialize().timeout(const Duration(seconds: 35));
        await p.setPlaybackSpeed(_nobar.speed);
        await p.seekTo(Duration(milliseconds: widget.sinyal.posisiKiniMs));
      } catch (_) {
        await p.dispose();
        throw const AppFailure('Failed to load video.');
      }
      if (!mounted || generasi != _generasi) {
        await p.dispose();
        return;
      }
      _video = video;
      _stream = stream;
      _player = p;
      _putar(_nobar.main);
      setState(() {});
    } catch (e) {
      if (mounted && generasi == _generasi) {
        setState(() => _galat = friendlyError(e));
      }
    }
  }

  void _kirim({int? posisiMs, bool? main, double? speed}) {
    final p = _player;
    if (!widget.pegang || p == null || _menyelaraskan) return;
    widget.onKirim(
      eps: _nobar.eps,
      judul: _nobar.judul,
      animeSlug: _nobar.animeSlug,
      posisiMs: posisiMs ?? p.value.position.inMilliseconds,
      main: main ?? _ingin,
      speed: speed ?? _nobar.speed,
    );
  }

  void _pindah(Episode e) {
    if (!widget.pegang) return;
    final seri = _nobar.judul.split(' - Ep ').first;
    widget.onKirim(
      eps: e.slug,
      judul: '$seri - Ep ${e.label}',
      animeSlug: _nobar.animeSlug,
      posisiMs: 0,
      main: true,
      speed: _nobar.speed,
    );
  }

  Episode? _tetangga(int arah) {
    final i = _episodes.indexWhere((e) => e.slug == _nobar.eps);
    final n = i + arah;
    return i < 0 || n < 0 || n >= _episodes.length ? null : _episodes[n];
  }

  void _detak() {
    final p = _player;
    if (!mounted || p == null || !p.value.isInitialized) return;
    final v = p.value;
    final pos = v.position.inMilliseconds;
    if (widget.pegang) {
      final habis =
          v.duration > Duration.zero &&
          v.position >= v.duration - const Duration(milliseconds: 500);
      if (habis && !_selesai) {
        _selesai = true;
        final lanjut = _tetangga(1);
        if (lanjut != null) {
          _pindah(lanjut);
        } else {
          _ingin = false;
          _kirim(main: false);
        }
      } else if (_ingin && ++_detik % 8 == 0) {
        // intent, bukan isPlaying (§9.2)
        _kirim(main: true);
      }
    } else {
      final target = widget.sinyal.posisiKiniMs;
      if ((pos - target).abs() > _toleransiDriftMs &&
          DateTime.now().difference(_koreksi) > _jedaKoreksi) {
        p.seekTo(Duration(milliseconds: target));
        _koreksi = DateTime.now();
      }
    }
  }

  void _toggle() {
    final main = !_ingin;
    setState(() {
      _putar(main);
      if (main) _selesai = false;
    });
    _kirim(main: main);
  }

  void _cari(int ms) {
    final p = _player;
    if (p == null) return;
    final target = ms.clamp(0, p.value.duration.inMilliseconds);
    p.seekTo(Duration(milliseconds: target));
    _selesai = false;
    _kirim(posisiMs: target);
  }

  void _pengaturan() {
    final video = _video;
    if (video == null) return;
    showKyoraSheet<void>(
      context,
      tinggiMaks: 0.75,
      builder: (s) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KyoraSheetHeader(
            judul: 'Quality',
            ikon: KyoraIcons.settings,
            onClose: () => Navigator.pop(s),
          ),
          KyoraListGroup(
            label: 'Server · kualitas',
            jarakBawah: widget.pegang ? 16 : 0,
            baris: [
              for (final sv in video.servers.where((x) => x.streams.isNotEmpty))
                for (final st in sv.streams)
                  KyoraListRow(
                    judul: '${sv.name} · ${st.quality}',
                    ikon: KyoraIcons.liveTv,
                    jenis: KyoraJenisBaris.aksi,
                    trailing: st.url == _stream?.url
                        ? Icon(
                            KyoraIcons.checkCircle,
                            color: K.accentText,
                            size: 18,
                          )
                        : null,
                    onTap: () {
                      Navigator.pop(s);
                      // Episode+server sama = pakai sumber ter-resolve,
                      // jangan reload.
                      if (st.url != _stream?.url) {
                        _muat(server: sv.nomor, pilihan: st);
                      }
                    },
                  ),
            ],
          ),
          if (widget.pegang) ...[
            Text('Kecepatan', style: KyoraTeks.labelGrup),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in const [0.75, 1.0, 1.25, 1.5, 2.0])
                  KyoraChip(
                    label: '${k}x',
                    terpilih: _nobar.speed == k,
                    onTap: () {
                      Navigator.pop(s);
                      _player?.setPlaybackSpeed(k);
                      _kirim(speed: k);
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _jam(int ms) {
    final d = Duration(milliseconds: ms);
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _tombol(
    IconData ikon,
    String label,
    VoidCallback? onTap, {
    double ukuran = 20,
  }) => IconButton(
    tooltip: label,
    visualDensity: VisualDensity.compact,
    onPressed: onTap,
    icon: Icon(
      ikon,
      size: ukuran,
      color: onTap == null ? Colors.white54 : Colors.white,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = _player;
    final isi = ColoredBox(
      color: Colors.black,
      child: _galat != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      _galat!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      KyoraTombol(label: 'Retry', onTap: _muat),
                      if (widget.onStop != null)
                        KyoraTombol(
                          label: 'Close video',
                          jenis: KyoraJenisTombol.sekunder,
                          onTap: widget.onStop,
                        ),
                    ],
                  ),
                ],
              ),
            )
          : p == null
          ? const Center(child: CircularProgressIndicator())
          : ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: p,
              builder: (_, v, _) => _pemutar(p, v),
            ),
    );
    if (widget.layarPenuh) return SizedBox.expand(child: isi);
    return ClipRRect(
      borderRadius: BorderRadius.circular(K.radiusMedia),
      child: AspectRatio(aspectRatio: 16 / 9, child: isi),
    );
  }

  Widget _pemutar(VideoPlayerController p, VideoPlayerValue v) {
    final total = v.duration.inMilliseconds;
    final pos = (_geser?.round() ?? v.position.inMilliseconds).clamp(0, total);
    final sebelum = _tetangga(-1);
    final berikut = _tetangga(1);
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(p)),
        ),
        if (v.isBuffering) const Center(child: CircularProgressIndicator()),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          // HUD di atas video: mediaScrim 60% di belakang ikon/teks putih.
          child: ColoredBox(
            color: K.mediaScrim,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.pegang)
                  SizedBox(
                    height: 24,
                    child: Slider(
                      value: pos.toDouble(),
                      max: total <= 0 ? 1 : total.toDouble(),
                      onChanged: (x) => setState(() => _geser = x),
                      onChangeEnd: (x) {
                        _geser = null;
                        _cari(x.round());
                      },
                    ),
                  )
                else
                  LinearProgressIndicator(
                    value: total <= 0 ? 0 : pos / total,
                    minHeight: 2,
                  ),
                Row(
                  children: [
                    if (widget.pegang) ...[
                      _tombol(
                        KyoraIcons.skipPrevious,
                        'Previous episode',
                        sebelum == null ? null : () => _pindah(sebelum),
                      ),
                      _tombol(
                        KyoraIcons.replay10,
                        'Back 10 seconds',
                        () => _cari(pos - 10000),
                      ),
                      _tombol(
                        _ingin ? KyoraIcons.pause : KyoraIcons.playArrow,
                        _ingin ? 'Pause' : 'Play',
                        _toggle,
                        ukuran: 24,
                      ),
                      _tombol(
                        KyoraIcons.forward10,
                        'Forward 10 seconds',
                        () => _cari(pos + 10000),
                      ),
                      _tombol(
                        KyoraIcons.skipNext,
                        'Next episode',
                        berikut == null ? null : () => _pindah(berikut),
                      ),
                    ],
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '${_jam(pos)} / ${_jam(total)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontFeatures: KyoraTeks.fiturAngkaTabular,
                          ),
                        ),
                      ),
                    ),
                    _tombol(Icons.tune_rounded, 'Quality', _pengaturan),
                    _tombol(
                      widget.layarPenuh
                          ? KyoraIcons.fullscreenExit
                          : KyoraIcons.fullscreen,
                      'Fullscreen',
                      () => widget.onLayarPenuh(!widget.layarPenuh),
                    ),
                    if (widget.onStop != null)
                      _tombol(KyoraIcons.close, 'Close video', widget.onStop),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Pilih series lalu episode untuk nobar (pengganti isian slug manual).
class CariNobar extends StatefulWidget {
  const CariNobar({super.key});
  @override
  State<CariNobar> createState() => _CariNobarState();
}

class _CariNobarState extends State<CariNobar> {
  Timer? _tunda;
  List<Anime> _hasil = const [];
  AnimeDetail? _detail;
  String _info = 'Type at least 2 letters.';
  String _kata = '';
  final _ctrlCari = TextEditingController();
  late String _mode;
  int _generasi = 0;

  @override
  void initState() {
    super.initState();
    _mode = context.read<AppState>().contentMode == 'donghua'
        ? 'donghua'
        : 'anime';
  }

  @override
  void dispose() {
    _tunda?.cancel();
    _ctrlCari.dispose();
    super.dispose();
  }

  void _ketik(String kata) {
    _kata = kata.trim();
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 500), _cari);
  }

  Future<void> _cari() async {
    final generasi = ++_generasi;
    if (_kata.length < 2) {
      setState(() {
        _hasil = const [];
        _info = 'Type at least 2 letters.';
      });
      return;
    }
    setState(() => _info = 'Searching...');
    try {
      final raw = await context.read<AppState>().catalog.request(
        'search',
        query: {'q': _kata, 'page': '1'},
        mode: _mode,
      );
      if (!mounted || generasi != _generasi) return;
      final items = CatalogPage.fromJson(raw).items;
      setState(() {
        _hasil = items;
        _info = items.isEmpty ? 'Nothing found.' : '';
      });
    } catch (_) {
      if (mounted && generasi == _generasi) {
        setState(() => _info = 'Search failed.');
      }
    }
  }

  Future<void> _pilih(Anime a) async {
    final generasi = ++_generasi;
    setState(() => _info = 'Loading episodes...');
    try {
      final slug = _mode == 'donghua' ? 'dh--${a.slug}' : a.slug;
      final d = await context.read<AppState>().catalog.detail(slug);
      if (!mounted || generasi != _generasi) return;
      setState(() {
        _detail = d;
        _info = d.episodes.isEmpty ? 'No episodes yet.' : '';
      });
    } catch (e) {
      if (mounted && generasi == _generasi) {
        setState(() => _info = friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .65,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (d != null)
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => setState(() {
                    _detail = null;
                    _info = '';
                  }),
                  icon: const Icon(KyoraIcons.arrowBack, size: 20),
                ),
              Expanded(
                child: Text(
                  d?.anime.title ?? 'Watch together',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KyoraTeks.judulPopup,
                ),
              ),
              KyoraTombolTutup(
                onTap: () => Navigator.pop(context),
                label: 'Close',
              ),
            ],
          ),
          if (d == null) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final (kode, label) in const [
                  ('anime', 'Anime'),
                  ('donghua', 'Donghua'),
                ])
                  KyoraChip(
                    label: label,
                    terpilih: _mode == kode,
                    onTap: () {
                      setState(() {
                        _mode = kode;
                        _hasil = const [];
                      });
                      _cari();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            KyoraKolom(
              controller: _ctrlCari,
              hint: 'Search series',
              ikonAwal: KyoraIcons.search,
              onChanged: _ketik,
            ),
          ],
          if (_info.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_info, style: KyoraTeks.caption),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: d == null
                ? ListView.builder(
                    itemCount: _hasil.length,
                    itemBuilder: (_, i) {
                      final a = _hasil[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: KyoraClickable(
                          onTap: () => _pilih(a),
                          borderRadius: BorderRadius.circular(K.radiusBaris),
                          child: KyoraSurface(
                            level: KyoraSurfaceLevel.surface1,
                            borderRadius: BorderRadius.circular(K.radiusBaris),
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    K.radiusInput,
                                  ),
                                  child: Poster(
                                    a.poster,
                                    width: 40,
                                    height: 56,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    a.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: KyoraTeks.judulBaris,
                                  ),
                                ),
                                Icon(
                                  KyoraIcons.chevronRight,
                                  size: 18,
                                  color: K.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  )
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 64,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                    itemCount: d.episodes.length,
                    itemBuilder: (_, i) {
                      final e = d.episodes[i];
                      return Material(
                        color: K.surface2,
                        borderRadius: BorderRadius.circular(K.radiusInput),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(K.radiusInput),
                          onTap: () => Navigator.pop(context, (
                            eps: e.slug,
                            judul: '${d.anime.title} - Ep ${e.label}',
                            animeSlug: d.anime.slug,
                          )),
                          child: Center(
                            child: Text(
                              e.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KyoraTeks.judulBaris.copyWith(
                                fontFeatures: KyoraTeks.fiturAngkaTabular,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
