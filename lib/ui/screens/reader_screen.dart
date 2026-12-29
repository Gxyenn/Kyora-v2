import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/download_service.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../data/reader_progress.dart';
import '../../data/unduh_komik.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/unduh_sheet.dart';
import '../widgets/common.dart';

/// Reader komik (manga, manhwa, manhua) — paritas `ReaderScreen.kt` Kotlin.
///
/// Posisi baca dicatat per halaman dengan 1 halaman = 1000 "ms" (selesai
/// hanya saat halaman terakhir terlihat), disimpan di store reader sendiri
/// ([ReaderProgressStore]) dan dikirim ke server lewat `cloud.progress`,
/// sehingga persen riwayat akurat dan chapter dibuka lagi di halaman
/// terakhir. Zoom cubit/ketuk-dua-kali di semua arah baca, jarak antar
/// halaman, layar tetap menyala, peredup layar, auto scroll + lanjut
/// chapter otomatis, slider halaman, bilah auto-hide, dan XP membaca
/// (per detik selama aktif, ambang diam 90/300 detik) mengikuti Kotlin.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.slug,
    required this.title,
    this.detail,
    this.hanyaUnduhan = false,
  });
  final String slug, title;
  final AnimeDetail? detail;

  /// Dibuka dari Unduhan: daftar dan next/prev hanya berisi chapter
  /// yang sudah diunduh (cermin `hanyaUnduhan` Kotlin).
  final bool hanyaUnduhan;
  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AppState _app;
  final _store = ReaderProgressStore();

  SetelanBaca _setelan = SetelanBaca();
  late String _slug;
  ChapterPage? _chapter;

  /// Chapter yang sedang dibaca berasal dari unduhan di perangkat:
  /// `images` berisi jalur berkas, bukan URL.
  bool _lokal = false;
  ChapterLokal? _chapterLokal;
  bool _loading = true;
  String? _error;

  bool _bilah = true;
  bool _sheetTerbuka = false;
  bool _autoJalan = false;
  bool _menungguLanjut = false;
  bool _resumed = true;
  bool _disentuh = false;
  bool _melompat = false;

  int _halamanKini = 0;
  bool _diAkhir = false;
  double? _tarikSlider;

  ScrollController _scroll = ScrollController();
  PageController _page = PageController();
  List<GlobalKey> _kunciHalaman = const [];
  final Map<int, int> _ulangHalaman = {};

  // Zoom cubit + geser X (persis Kotlin: skala 1..4, ketuk dua kali = 2x).
  double _skala = 1;
  double _geserX = 0;
  final Map<int, Offset> _pointer = {};
  double? _jarakCubitAwal;
  double _skalaAwalCubit = 1;
  int _turunPadaMs = 0;
  int _lamaTekanMs = 0;

  DateTime _sentuhTerakhir = DateTime.now();
  Timer? _bilahTimer;
  Timer? _xpTimer;
  late final Ticker _autoTicker;
  Duration _autoSebelum = Duration.zero;

  /// Tinggi asli halaman yang sudah dimuat, supaya gambar yang dilepas
  /// tidak menciut dan menggeser posisi baca.
  final _tinggiHalaman = <int, double>{};
  Timer? _lanjutTimer;
  Timer? _simpanTimer;
  int _terakhirDicatat = -1;
  int? _menungguSimpan;
  DateTime? _simpanTerakhirPada;
  Future<void> _antreKirim = Future<void>.value();

  bool get _vertikal => _setelan.arah == ArahBaca.bawah;
  int get _total => _chapter?.images.length ?? 0;

  @override
  void initState() {
    super.initState();
    _autoTicker = createTicker(_langkahAuto);
    _app = context.read<AppState>();
    _app.tandaiReaderAktif(true);
    _slug = widget.slug;
    WidgetsBinding.instance.addObserver(this);
    // Ikon unduh di bilah atas mengikuti status antrean chapter ini.
    DownloadManager.instance.addListener(_segarkanUnduhan);
    _mulai();
  }

  @override
  void dispose() {
    DownloadManager.instance.removeListener(_segarkanUnduhan);
    WidgetsBinding.instance.removeObserver(this);
    _bilahTimer?.cancel();
    _xpTimer?.cancel();
    _autoTicker.dispose();
    _lanjutTimer?.cancel();
    _simpanTimer?.cancel();
    // Catat posisi terakhir dan kirim XP sesi ini (Kotlin: onDispose).
    _kirimSimpan(flush: true);
    unawaited(ReaderKeepAwake.set(false));
    _app.tandaiReaderAktif(false);
    unawaited(_app.finishWatchSession(pemutarTertutup: true));
    _scroll.dispose();
    _page.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
  }

  Future<void> _mulai() async {
    _setelan = await SetelanBaca.muat();
    if (!mounted) return;
    unawaited(ReaderKeepAwake.set(_setelan.layarNyala));
    setState(() {});
    await _muatChapter(_slug);
  }

  Future<void> _muatChapter(String slug) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Chapter yang sudah diunduh dibaca dari perangkat, dengan atau
      // tanpa internet (persis Kotlin). Dari Unduhan, tidak ada
      // cadangan jaringan: navigasi dibatasi yang terunduh.
      final unduhan = DownloadManager.instance.chapterLokal(
        slug,
        hanyaUnduhan: widget.hanyaUnduhan,
      );
      final ChapterPage chapter;
      if (unduhan != null) {
        chapter = ChapterPage.lokal(
          slug: slug,
          title: unduhan.judul,
          images: unduhan.halaman,
          prev: unduhan.sebelum,
          next: unduhan.sesudah,
          daftar: unduhan.daftar,
        );
        // Jalur berkas lokal menggantikan URL gambar.
        _chapterLokal = unduhan;
        _lokal = true;
      } else if (widget.hanyaUnduhan) {
        throw const AppFailure('Chapter ini belum terunduh.');
      } else {
        _chapterLokal = null;
        _lokal = false;
        chapter = await _app.catalog.chapter(slug);
      }
      // Resume: store reader dulu, lalu riwayat koleksi (mis. dari perangkat
      // lain yang sudah tersinkron) — aturan 95% sama dengan Kotlin.
      final lokal = await _store.baca(slug);
      final riwayat = _app.entryFor(slug);
      if (!mounted || slug != _slug) return;
      final awal = halamanAwalResume(
        positionMs: lokal?.positionMs ?? riwayat?.positionMs ?? 0,
        durationMs: lokal?.durationMs ?? riwayat?.durationMs ?? 0,
        total: chapter.images.length,
      );
      _scroll.dispose();
      _page.dispose();
      _scroll = ScrollController()..addListener(_onScroll);
      _page = PageController(initialPage: awal);
      setState(() {
        _chapter = chapter;
        _loading = false;
        _halamanKini = awal;
        _diAkhir = false;
        _skala = 1;
        _geserX = 0;
        _terakhirDicatat = -1;
        _menungguSimpan = null;
        _kunciHalaman = [
          for (var i = 0; i < chapter.images.length; i++) GlobalKey(),
        ];
        _ulangHalaman.clear();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || slug != _slug) return;
        if (_vertikal && awal > 0) {
          unawaited(_lompatKeHalaman(awal));
        } else {
          _perbaruiHalamanDariScroll();
          _catatProgres();
        }
        _jadwalBilah();
        _mulaiXp();
        _sinkronAuto();
      });
    } catch (e) {
      if (!mounted || slug != _slug) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  void _pindah(String slug) {
    if (slug.isEmpty || slug == _slug) return;
    // Simpan posisi chapter ini sebelum pindah (Kotlin: onDispose konten).
    _kirimSimpan(flush: true);
    // Pindah chapter: kirim detik + rayakan gain yang menunggu.
    unawaited(_app.finishWatchSession(pindahEpisode: true));
    _lanjutTimer?.cancel();
    _menungguLanjut = false;
    _autoTicker.stop();
    _tinggiHalaman.clear();
    setState(() => _slug = slug);
    unawaited(_muatChapter(slug));
  }

  // ---------------------------------------------------------------- progres

  void _catatProgres() {
    if (_total == 0) return;
    final nomor = nomorTercatat(
      halamanPertamaTerlihat: _halamanKini,
      total: _total,
      sudahDiAkhir: _diAkhir,
    );
    if (nomor == _terakhirDicatat && _menungguSimpan == null) return;
    _menungguSimpan = nomor;
    final terakhir = _simpanTerakhirPada;
    final sejakMs = terakhir == null
        ? jedaSimpanProgresMs
        : DateTime.now().difference(terakhir).inMilliseconds;
    if (sejakMs >= jedaSimpanProgresMs) {
      _kirimSimpan();
    } else {
      _simpanTimer ??= Timer(
        Duration(milliseconds: jedaSimpanProgresMs - sejakMs),
        _kirimSimpan,
      );
    }
  }

  void _kirimSimpan({bool flush = false}) {
    _simpanTimer?.cancel();
    _simpanTimer = null;
    var nomor = _menungguSimpan;
    if (nomor == null && flush && _total > 0) {
      nomor = nomorTercatat(
        halamanPertamaTerlihat: _halamanKini,
        total: _total,
        sudahDiAkhir: _diAkhir,
      );
      if (nomor == _terakhirDicatat) nomor = null;
    }
    if (nomor == null || _total == 0) return;
    _menungguSimpan = null;
    _terakhirDicatat = nomor;
    _simpanTerakhirPada = DateTime.now();
    final slug = _slug;
    final total = _total;
    final chapter = _chapter;
    final detail = widget.detail;
    final user = _app.user;
    unawaited(_store.simpan(slug, nomor, total));
    // Server: jalur yang sama dengan riwayat tontonan (Kotlin putHistory).
    // Tanpa detail seri (dibuka dari Unduhan), identitas seri diambil
    // dari manifes lokal supaya progres per halaman tetap tercatat;
    // kiriman server yang gagal offline tidak menghapus progres lokal.
    final lokal = _chapterLokal;
    if (user == null || chapter == null) return;
    if (detail == null && lokal == null) return;
    final entry = WatchEntry(
      animeSlug: detail?.anime.slug ?? lokal!.seriSlug,
      animeTitle: detail?.anime.title ?? lokal!.seriJudul,
      poster: detail?.anime.poster ?? lokal!.poster,
      episodeSlug: slug,
      episodeTitle: chapter.title,
      positionMs: nomor * 1000,
      durationMs: total * 1000,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    // Antre supaya kiriman lama yang lambat tidak menimpa yang lebih baru.
    _antreKirim = _antreKirim.then((_) async {
      try {
        await _app.cloud.progress(user.id, entry);
      } catch (_) {
        // Gagal jaringan: progres lokal tetap ada, dicoba lagi saat berubah.
      }
    });
  }

  // ------------------------------------------------------------------- XP

  void _mulaiXp() {
    _xpTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_resumed || _total == 0) return;
      final sekarang = DateTime.now().millisecondsSinceEpoch;
      if (xpDihitung(
        sekarangMs: sekarang,
        sentuhTerakhirMs: _sentuhTerakhir.millisecondsSinceEpoch,
        autoJalan: _autoJalan,
      )) {
        _app.recordWatchSeconds(1);
      }
    });
  }

  void _sentuh() {
    _sentuhTerakhir = DateTime.now();
    _jadwalBilah();
  }

  // ------------------------------------------------------------ bilah/auto

  void _jadwalBilah() {
    _bilahTimer?.cancel();
    if (!_bilah || _total == 0 || _sheetTerbuka) return;
    _bilahTimer = Timer(const Duration(milliseconds: bilahSembunyiMs), () {
      if (mounted && !_sheetTerbuka) setState(() => _bilah = false);
    });
  }

  void _aturAuto(bool jalan) {
    // Begitu auto scroll mulai, bilah langsung disembunyikan (Kotlin).
    if (jalan && !_autoJalan) {
      setState(() => _bilah = false);
      _bilahTimer?.cancel();
    }
    setState(() => _autoJalan = jalan);
    _sinkronAuto();
  }

  void _sinkronAuto() {
    final boleh =
        _autoJalan && _vertikal && _total > 0 && !_loading && !_menungguLanjut;
    if (!boleh) {
      _autoTicker.stop();
      return;
    }
    if (_autoTicker.isActive) return;
    _autoSebelum = Duration.zero;
    _autoTicker.start();
  }

  /// Digerakkan tiap frame layar (60/90/120 Hz), bukan Timer, supaya mulus.
  void _langkahAuto(Duration lewat) {
    final detik = ((lewat - _autoSebelum).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _autoSebelum = lewat;
    if (!mounted ||
        !_scroll.hasClients ||
        _disentuh ||
        _tarikSlider != null) {
      return;
    }
    final maks = _scroll.position.maxScrollExtent;
    final berikut = _scroll.offset + lajuAutoDp[_setelan.kecepatan - 1] * detik;
    if (berikut < maks) {
      _scroll.jumpTo(berikut);
      return;
    }
    _scroll.jumpTo(maks);
    _autoTicker.stop();
    final lanjut = _chapter?.next ?? '';
    if (_setelan.lanjutOtomatis && lanjut.isNotEmpty) {
      _menungguLanjut = true;
      _lanjutTimer = Timer(const Duration(milliseconds: 2500), () {
        _menungguLanjut = false;
        if (mounted) _pindah(lanjut);
      });
    } else {
      setState(() => _autoJalan = false);
    }
  }

  // -------------------------------------------------------- halaman/scroll

  void _onScroll() {
    if (!_vertikal || _melompat) return;
    _perbaruiHalamanDariScroll();
  }

  void _perbaruiHalamanDariScroll() {
    if (!_vertikal || _total == 0 || !_scroll.hasClients) return;
    // Halaman pertama yang terlihat dari offset + tinggi kumulatif tiap
    // halaman (koordinat global anak sliver di luar viewport tidak andal,
    // apalagi di bawah Transform zoom).
    final offset = _scroll.offset;
    final bawahViewport = offset + _scroll.position.viewportDimension;
    var kumulatif = 0.0;
    int? pertama;
    var diAkhir = offset >= _scroll.position.maxScrollExtent - 1;
    for (var i = 0; i < _total; i++) {
      final box = _kunciHalaman[i].currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final atas = kumulatif;
      if (i >= _halamanKini - 3 && i <= _halamanKini + 6) {
        // Placeholder 420 tidak dicatat sebagai tinggi asli.
        if (box.size.height > 430) _tinggiHalaman[i] = box.size.height;
      }
      kumulatif += box.size.height;
      if (pertama == null && kumulatif > offset) pertama = i;
      if (i == _total - 1 && atas < bawahViewport) diAkhir = true;
    }
    if (pertama == null) return;
    if (pertama != _halamanKini || diAkhir != _diAkhir) {
      setState(() {
        _halamanKini = pertama!;
        _diAkhir = diAkhir;
      });
      _catatProgres();
    }
  }

  /// Geser posisi baca mengikuti tarikan slider secara langsung
  /// (pecahan halaman), bukan melompat saat jari dilepas.
  void _geserIkutSlider(double v) {
    if (_total == 0) return;
    final nilai = v.clamp(0.0, (_total - 1).toDouble());
    final i = nilai.floor();
    final pecahan = nilai - i;
    if (_vertikal) {
      if (!_scroll.hasClients) return;
      var atas = 0.0;
      var tinggi = 0.0;
      for (var j = 0; j <= i; j++) {
        final box = _kunciHalaman[j].currentContext?.findRenderObject();
        if (box is! RenderBox || !box.hasSize) return;
        if (j < i) {
          atas += box.size.height;
        } else {
          tinggi = box.size.height;
        }
      }
      final maks = _scroll.position.maxScrollExtent;
      _melompat = true;
      _scroll.jumpTo((atas + tinggi * pecahan).clamp(0.0, maks));
      _melompat = false;
      if (i != _halamanKini) {
        setState(() {
          _halamanKini = i;
          _diAkhir = i >= _total - 1;
        });
      }
    } else if (_page.hasClients) {
      _page.jumpTo(_page.position.viewportDimension * nilai);
      if (i != _halamanKini) setState(() => _halamanKini = i);
    }
  }

  Future<void> _lompatKeHalaman(int tujuan) async {
    if (_total == 0) return;
    final i = tujuan.clamp(0, _total - 1);
    if (_vertikal) {
      setState(() {
        _halamanKini = i;
        _diAkhir = i >= _total - 1;
      });
      _catatProgres();
      final ctx = _kunciHalaman[i].currentContext;
      if (ctx != null) {
        _melompat = true;
        try {
          await Scrollable.ensureVisible(ctx, alignment: 0);
        } finally {
          _melompat = false;
        }
      }
      if (mounted) _perbaruiHalamanDariScroll();
    } else if (_page.hasClients) {
      _page.jumpToPage(i);
      _catatProgres();
    }
  }

  // ----------------------------------------------------------------- gestur

  void _pointerTurun(PointerDownEvent e) {
    _pointer[e.pointer] = e.position;
    _disentuh = true;
    _turunPadaMs = e.timeStamp.inMilliseconds;
    _sentuh();
    if (_pointer.length == 2) {
      final titik = _pointer.values.toList();
      _jarakCubitAwal = (titik[0] - titik[1]).distance;
      _skalaAwalCubit = _skala;
    }
  }

  void _pointerGerak(PointerMoveEvent e) {
    final sebelum = _pointer[e.pointer];
    if (sebelum == null) return;
    _pointer[e.pointer] = e.position;
    _lamaTekanMs = e.timeStamp.inMilliseconds - _turunPadaMs;
    if (_pointer.length >= 2 && _jarakCubitAwal != null) {
      final titik = _pointer.values.toList();
      final jarak = (titik[0] - titik[1]).distance;
      if (_jarakCubitAwal! > 0) {
        setState(
          () =>
              _skala = (_skalaAwalCubit * jarak / _jarakCubitAwal!).clamp(1, 4),
        );
      }
    } else if (_skala > 1) {
      final lebar = MediaQuery.of(context).size.width;
      final batas = lebar * (_skala - 1) / 2;
      setState(
        () => _geserX = (_geserX + (e.position.dx - sebelum.dx)).clamp(
          -batas,
          batas,
        ),
      );
    }
  }

  void _pointerNaik(PointerEvent e) {
    _pointer.remove(e.pointer);
    _lamaTekanMs = e.timeStamp.inMilliseconds - _turunPadaMs;
    if (_pointer.isEmpty) {
      _disentuh = false;
      _jarakCubitAwal = null;
      if (_skala <= 1) _geserX = 0;
    }
  }

  Matrix4 get _transformZoom => Matrix4.identity()
    ..translateByDouble(_geserX, 0, 0, 1)
    ..scaleByDouble(_skala, _skala, 1, 1);

  // ---------------------------------------------------------------- gambar

  Widget _gambar(int i, double lebarCachePx) {
    final c = _chapter!;
    final url = c.images[i];
    // Mode scroll: semua halaman dibangun (supaya resume/slider tepat),
    // tetapi gambar hanya dimuat di sekitar halaman kini.
    final bolehMuat =
        !_vertikal || (i >= _halamanKini - 3 && i <= _halamanKini + 6);
    if (!bolehMuat) {
      // Dikurangi jarak antarhalaman yang ikut terukur.
      final tinggi = _tinggiHalaman[i];
      return SizedBox(
        height: tinggi == null ? 420 : tinggi - (_setelan.jarak ? 8 : 0),
      );
    }
    if (_lokal) {
      // Halaman dari berkas unduhan di perangkat.
      return Image.file(
        File(url),
        key: ValueKey('lokal:$url#${_setelan.kualitas.name}'),
        width: double.infinity,
        fit: BoxFit.fitWidth,
        cacheWidth: lebarCachePx.round().clamp(1, 1 << 30),
        errorBuilder: (_, _, _) => const SizedBox(
          height: 220,
          child: Center(
            child: Text(
              'Halaman unduhan tidak bisa dibaca.',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        ),
      );
    }
    return CachedNetworkImage(
      key: ValueKey('$url#${_ulangHalaman[i] ?? 0}#${_setelan.kualitas.name}'),
      imageUrl: url,
      httpHeaders: c.headers.isEmpty ? null : c.headers,
      width: double.infinity,
      fit: BoxFit.fitWidth,
      // Cache disk persisten (flutter_cache_manager) + lebar dekode sesuai
      // kualitas, seperti Coil di Kotlin.
      memCacheWidth: lebarCachePx.round().clamp(1, 1 << 30),
      placeholder: (_, _) => const SizedBox(
        height: 420,
        child: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ),
      ),
      errorWidget: (_, _, _) => SizedBox(
        height: 220,
        child: Center(
          child: _TombolBaca(
            'Muat ulang halaman ${i + 1}',
            onTap: () async {
              await CachedNetworkImage.evictFromCache(url);
              if (mounted) {
                setState(() => _ulangHalaman[i] = (_ulangHalaman[i] ?? 0) + 1);
              }
            },
          ),
        ),
      ),
    );
  }

  Widget _tombolPindah() {
    final c = _chapter!;
    return Padding(
      // Ruang bawah supaya tidak tertutup bilah kendali.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _TombolIkon(
            KyoraIcons.skipPrevious,
            'Chapter sebelumnya',
            c.prev.isNotEmpty,
            () => _pindah(c.prev),
          ),
          const SizedBox(width: 32),
          _TombolIkon(
            KyoraIcons.skipNext,
            'Chapter berikutnya',
            c.next.isNotEmpty,
            () => _pindah(c.next),
          ),
        ],
      ),
    );
  }

  Widget _konten(double lebarCachePx) {
    final Widget isi;
    if (_vertikal) {
      isi = Transform(
        alignment: Alignment.center,
        transform: _transformZoom,
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.zero,
          // Semua halaman dibangun supaya resume/slider bisa melompat tepat
          // ke halaman mana pun (setara scrollToItem LazyColumn Kotlin);
          // pemuatan gambarnya sendiri digerbang di _gambar.
          cacheExtent: 10000000,
          children: [
            for (var i = 0; i < _total; i++)
              Padding(
                padding: EdgeInsets.only(bottom: _setelan.jarak ? 8 : 0),
                child: KeyedSubtree(
                  key: _kunciHalaman[i],
                  child: _gambar(i, lebarCachePx),
                ),
              ),
            _tombolPindah(),
          ],
        ),
      );
    } else {
      isi = PageView.builder(
        controller: _page,
        reverse: _setelan.arah == ArahBaca.kananKiri,
        physics: _skala > 1 ? const NeverScrollableScrollPhysics() : null,
        onPageChanged: (i) {
          setState(() {
            _halamanKini = i.clamp(0, (_total - 1).clamp(0, 1 << 30));
            _diAkhir = i >= _total - 1;
            _skala = 1;
            _geserX = 0;
          });
          _sentuh();
          _catatProgres();
        },
        itemCount: _total + 1,
        itemBuilder: (_, i) => LayoutBuilder(
          builder: (_, batas) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: batas.maxHeight),
              child: Center(
                child: Transform(
                  alignment: Alignment.center,
                  transform: _transformZoom,
                  child: i < _total
                      ? _gambar(i, lebarCachePx)
                      : _tombolPindah(),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // Hanya ketukan singkat yang membuka bilah saat auto scroll jalan.
      onTap: () {
        if (!_autoJalan || _lamaTekanMs < ketukSingkatMs) {
          setState(() => _bilah = !_bilah);
          _jadwalBilah();
        }
      },
      onDoubleTap: () => setState(() {
        _skala = _skala > 1 ? 1 : 2;
        _geserX = 0;
      }),
      child: isi,
    );
  }

  // ------------------------------------------------------------------ sheet

  Future<void> _bukaSheet(Widget Function(BuildContext) builder) async {
    _sheetTerbuka = true;
    _bilahTimer?.cancel();
    await showSheetHalus<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: builder,
    );
    _sheetTerbuka = false;
    if (mounted) _jadwalBilah();
  }

  void _simpanSetelan() => unawaited(_setelan.simpan());

  String _tandaUnduhan = '';

  void _segarkanUnduhan() {
    final t = DownloadManager.instance.byEpisode(_slug);
    final tanda = t == null ? '' : '${t.status}:${t.received}/${t.total}';
    if (tanda != _tandaUnduhan && mounted) {
      setState(() => _tandaUnduhan = tanda);
    }
  }

  /// Entri unduhan dari reader: unduh chapter yang sedang dibaca.
  Widget _tombolUnduh() {
    final t = DownloadManager.instance.byEpisode(_slug);
    if (t != null && t.done) {
      return _TombolBulat(
        KyoraIcons.checkCircle,
        'Sudah terunduh',
        () => message(context, 'Chapter ini sudah terunduh.'),
      );
    }
    final jalan = t != null && t.status == 'downloading';
    return _TombolBulat(
      KyoraIcons.download,
      jalan
          ? 'Mengunduh halaman ${t.received}/${t.total}'
          : 'Unduh chapter ini',
      () => unawaited(_unduhChapterIni()),
    );
  }

  Future<void> _unduhChapterIni() async {
    final chapter = _chapter;
    if (chapter == null) return;
    final t = DownloadManager.instance.byEpisode(_slug);
    if (t != null && !t.done && t.status != 'error') {
      // Sudah di antrean/dijeda: lanjutkan, jangan antrekan ulang.
      await DownloadManager.instance.resume(_slug);
      return;
    }
    var kualitas = pilihanKualitasKomik.first;
    final pilih = await showSheetHalus<String>(
      context: context,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Unduh chapter ini',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  chapter.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                const JudulUnduh('Resolusi'),
                const SizedBox(height: 10),
                PilihanResolusi(
                  pilihan: pilihanKualitasKomik,
                  terpilih: kualitas,
                  onPilih: (q) => setS(() => kualitas = q),
                ),
                const SizedBox(height: 8),
                Text(
                  keteranganKualitasKomik(kualitas),
                  style: const TextStyle(color: K.muted, fontSize: 11),
                ),
                const SizedBox(height: 16),
                TombolUnduh(
                  label: 'Unduh',
                  onTap: () => Navigator.pop(ctx, kualitas),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (pilih == null || !mounted) return;
    final detail = widget.detail;
    final lokal = _chapterLokal;
    final seriSlug =
        detail?.anime.slug ??
        (lokal?.seriSlug.isNotEmpty == true
            ? lokal!.seriSlug
            : chapter.seriSlug.isNotEmpty
            ? chapter.seriSlug
            : _slug.replaceFirst(RegExp(r'-chapter-.*$'), ''));
    final nomor = chapter.nomor.isNotEmpty
        ? chapter.nomor
        : Episode(_slug, chapter.title, '').label;
    await DownloadManager.instance.enqueueKomik(
      episodeSlug: _slug,
      animeSlug: seriSlug,
      animeTitle: detail?.anime.title ?? widget.title,
      episodeTitle: chapter.title,
      episodeNumber: nomor == '—' ? '' : nomor,
      poster: detail?.anime.poster ?? chapter.poster,
      quality: pilih,
    );
    if (mounted) message(context, 'Downloading 1 chapter');
  }

  void _bukaPengaturan() {
    unawaited(
      _bukaSheet(
        (ctx) => StatefulBuilder(
          builder: (ctx, setS) {
            void ubah(VoidCallback f) {
              setState(f);
              _simpanSetelan();
              setS(() {});
            }

            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pengaturan baca',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    _Pilihan(
                      'Resolusi gambar',
                      [for (final q in KualitasGambar.values) q.label],
                      _setelan.kualitas.index,
                      (i) => ubah(
                        () => _setelan.kualitas = KualitasGambar.values[i],
                      ),
                    ),
                    _Pilihan(
                      'Arah baca',
                      [for (final a in ArahBaca.values) a.label],
                      _setelan.arah.index,
                      (i) {
                        final arahBaru = ArahBaca.values[i];
                        if (arahBaru == _setelan.arah) return;
                        // Konten dibuat ulang di halaman kini (Kotlin:
                        // key(slug, arah)), zoom direset.
                        _scroll.dispose();
                        _page.dispose();
                        _scroll = ScrollController()..addListener(_onScroll);
                        _page = PageController(initialPage: _halamanKini);
                        ubah(() {
                          _setelan.arah = arahBaru;
                          _skala = 1;
                          _geserX = 0;
                          _diAkhir = _halamanKini >= _total - 1;
                        });
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          if (_vertikal && _halamanKini > 0) {
                            unawaited(_lompatKeHalaman(_halamanKini));
                          }
                          _sinkronAuto();
                        });
                      },
                    ),
                    _Pilihan(
                      'Jarak antar halaman',
                      const ['Rapat', 'Berjarak'],
                      _setelan.jarak ? 1 : 0,
                      (i) => ubah(() => _setelan.jarak = i == 1),
                    ),
                    _Pilihan(
                      'Layar tetap menyala',
                      const ['Mati', 'Nyala'],
                      _setelan.layarNyala ? 1 : 0,
                      (i) {
                        ubah(() => _setelan.layarNyala = i == 1);
                        unawaited(ReaderKeepAwake.set(_setelan.layarNyala));
                      },
                    ),
                    _Pilihan(
                      'Auto scroll lanjut chapter',
                      const ['Mati', 'Nyala'],
                      _setelan.lanjutOtomatis ? 1 : 0,
                      (i) => ubah(() => _setelan.lanjutOtomatis = i == 1),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 14),
                      child: Text(
                        'Redupkan layar',
                        style: TextStyle(
                          color: Color(0xB3FFFFFF),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Slider(
                      value: _setelan.redup,
                      min: 0,
                      max: 0.7,
                      activeColor: K.primary,
                      onChanged: (v) => ubah(() => _setelan.redup = v),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _bukaDaftarChapter() {
    final chapters =
        widget.detail?.episodes ?? _chapter?.daftar ?? const <Episode>[];
    if (chapters.isEmpty) return;
    // Terbaru di atas; dibuka langsung di sekitar chapter yang sedang dibaca.
    final urut = chapters.reversed.toList();
    final posisi = urut.indexWhere((e) => e.slug == _slug).clamp(0, 1 << 30);
    unawaited(
      _bukaSheet(
        (ctx) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Daftar chapter',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: ListView.builder(
                    controller: ScrollController(
                      initialScrollOffset: posisi * 48.0,
                    ),
                    itemExtent: 48,
                    itemCount: urut.length,
                    itemBuilder: (_, i) {
                      final ep = urut[i];
                      final aktif = ep.slug == _slug;
                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          if (!aktif) _pindah(ep.slug);
                        },
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            ep.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: aktif ? K.primary : Colors.white,
                              fontSize: 14,
                              fontWeight: aktif
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final c = _chapter;
    final mq = MediaQuery.of(context);
    final lebarCachePx =
        mq.size.width * mq.devicePixelRatio * _setelan.kualitas.kali;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        onPointerDown: _pointerTurun,
        onPointerMove: _pointerGerak,
        onPointerUp: _pointerNaik,
        onPointerCancel: _pointerNaik,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_error != null)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    _TombolBaca(
                      'Coba lagi',
                      onTap: () => unawaited(_muatChapter(_slug)),
                    ),
                    const SizedBox(height: 10),
                    _TombolBaca(
                      'Kembali',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              )
            else if (_loading || c == null)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            else if (c.images.isEmpty)
              StatusPanel(
                title: 'Gambar chapter belum tersedia',
                icon: KyoraIcons.image,
                onRetry: () => unawaited(_muatChapter(_slug)),
              )
            else
              _konten(lebarCachePx),
            // Peredup layar: hanya digambar, sentuhan tetap tembus.
            if (_setelan.redup > 0)
              IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: _setelan.redup),
                ),
              ),
            if (_bilah) _bilahAtas(mq),
            if (_bilah && _total > 0 && !_loading && _error == null)
              _bilahBawah(mq),
          ],
        ),
      ),
    );
  }

  Widget _bilahAtas(MediaQueryData mq) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        color: Colors.black.withValues(alpha: 0.8),
        padding: EdgeInsets.fromLTRB(12, mq.padding.top + 8, 12, 8),
        child: Row(
          children: [
            _TombolBulat(
              KyoraIcons.arrowBack,
              'Kembali',
              () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_chapter != null)
                    Text(
                      _chapter!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _tombolUnduh(),
            const SizedBox(width: 8),
            _TombolBulat(
              KyoraIcons.settings,
              'Pengaturan baca',
              _bukaPengaturan,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bilahBawah(MediaQueryData mq) {
    final c = _chapter!;
    final adaDaftar =
        (widget.detail?.episodes.isNotEmpty ?? false) ||
        (_chapter?.daftar.isNotEmpty ?? false);
    return Positioned(
      left: 12,
      right: 12,
      bottom: mq.padding.bottom + 10,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(26),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: Slider(
                      value: (_tarikSlider ?? _halamanKini.toDouble()).clamp(
                        0,
                        (_total - 1).clamp(1, 1 << 30).toDouble(),
                      ),
                      min: 0,
                      max: (_total - 1).clamp(1, 1 << 30).toDouble(),
                      activeColor: K.primary,
                      onChanged: (v) {
                        setState(() => _tarikSlider = v);
                        _geserIkutSlider(v);
                        _sentuh();
                      },
                      onChangeEnd: (v) {
                        // Posisi sudah mengikuti tarikan; tinggal
                        // sinkronkan halaman kini dan catat progres.
                        setState(() => _tarikSlider = null);
                        if (!_vertikal && _page.hasClients) {
                          _page.jumpToPage(v.round());
                        }
                        _perbaruiHalamanDariScroll();
                        _catatProgres();
                        _sentuh();
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 10, right: 4),
                  child: Text(
                    '${(_tarikSlider?.toInt() ?? _halamanKini) + 1}/$_total',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _TombolIkon(
                  KyoraIcons.skipPrevious,
                  'Chapter sebelumnya',
                  c.prev.isNotEmpty,
                  () => _pindah(c.prev),
                ),
                _TombolIkon(
                  KyoraIcons.playlistPlay,
                  'Daftar chapter',
                  adaDaftar,
                  _bukaDaftarChapter,
                ),
                if (_vertikal) ...[
                  _TombolIkon(
                    _autoJalan ? KyoraIcons.pause : KyoraIcons.playArrow,
                    _autoJalan ? 'Hentikan auto scroll' : 'Auto scroll',
                    true,
                    () => _aturAuto(!_autoJalan),
                  ),
                  // Ketuk untuk berganti kecepatan 1–5; hanya tampil selagi
                  // auto scroll jalan.
                  if (_autoJalan)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        setState(
                          () => _setelan.kecepatan = _setelan.kecepatan % 5 + 1,
                        );
                        _simpanSetelan();
                        _sentuh();
                      },
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: Text(
                            '${_setelan.kecepatan}x',
                            style: TextStyle(
                              color: K.primary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
                _TombolIkon(
                  KyoraIcons.skipNext,
                  'Chapter berikutnya',
                  c.next.isNotEmpty,
                  () => _pindah(c.next),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pilihan extends StatelessWidget {
  const _Pilihan(this.judul, this.opsi, this.terpilih, this.onPilih);
  final String judul;
  final List<String> opsi;
  final int terpilih;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            judul,
            style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < opsi.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(50),
                  onTap: () => onPilih(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: i == terpilih ? K.primary : K.secondary,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      opsi[i],
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _TombolIkon extends StatelessWidget {
  const _TombolIkon(this.ikon, this.desc, this.aktif, this.onTap);
  final IconData ikon;
  final String desc;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: desc,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: aktif ? onTap : null,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            ikon,
            size: 22,
            color: Colors.white.withValues(alpha: aktif ? 1 : 0.3),
          ),
        ),
      ),
    );
  }
}

class _TombolBulat extends StatelessWidget {
  const _TombolBulat(this.ikon, this.desc, this.onTap);
  final IconData ikon;
  final String desc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: desc,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: const BoxDecoration(
            color: K.secondary,
            shape: BoxShape.circle,
          ),
          child: Icon(ikon, size: 18, color: Colors.white),
        ),
      ),
    );
  }
}

class _TombolBaca extends StatelessWidget {
  const _TombolBaca(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(50),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: K.secondary,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
