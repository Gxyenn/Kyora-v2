import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum _ArahBaca {
  bawah('Scroll bawah'),
  kiriKanan('Geser →'),
  kananKiri('← Manga');

  const _ArahBaca(this.label);
  final String label;
}

enum _KualitasGambar {
  hemat('Hemat', 0.75),
  standar('Standar', 1.0),
  tajam('Tajam', 1.5);

  const _KualitasGambar(this.label, this.kali);
  final String label;
  final double kali;
}

/// Reader komik/manga/manhwa/manhua — paritas penuh dengan `ReaderScreen.kt` Kotlin:
/// 3 arah baca, auto-scroll 5 kecepatan, 3 tingkat kualitas dekode, dan daftar chapter.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.slug,
    required this.title,
    this.detail,
  });
  final String slug, title;
  final AnimeDetail? detail;
  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  static const _kecepatanDp = [0.0, 42.0, 72.0, 108.0, 154.0, 210.0];

  ChapterPage? _chapter;
  bool _loading = true;
  String? _error;

  _ArahBaca _arah = _ArahBaca.bawah;
  _KualitasGambar _kualitas = _KualitasGambar.tajam;
  int _autoSpeed = 0; // 0 = mati, 1..5 = kecepatan auto-scroll
  bool _sedangSentuh = false;
  int _halamanAktif = 0;

  final ScrollController _scroll = ScrollController();
  final PageController _page = PageController();
  Timer? _autoTimer;

  @override
  void initState() {
    super.initState();
    _muatPreferensi();
    _load();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _scroll.dispose();
    _page.dispose();
    super.dispose();
  }

  Future<void> _muatPreferensi() async {
    final p = await SharedPreferences.getInstance();
    final arahStr = p.getString('reader_arah');
    final kualStr = p.getString('reader_kualitas');
    if (!mounted) return;
    setState(() {
      _arah = _ArahBaca.values.firstWhere(
        (e) => e.name == arahStr,
        orElse: () => _ArahBaca.bawah,
      );
      _kualitas = _KualitasGambar.values.firstWhere(
        (e) => e.name == kualStr,
        orElse: () => _KualitasGambar.tajam,
      );
    });
  }

  Future<void> _simpanPreferensi() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('reader_arah', _arah.name);
    await p.setString('reader_kualitas', _kualitas.name);
  }

  void _aturAutoScroll(int speed) {
    _autoTimer?.cancel();
    setState(() => _autoSpeed = speed.clamp(0, 5));
    if (_autoSpeed == 0 || _arah != _ArahBaca.bawah) return;
    _autoTimer = Timer.periodic(const Duration(milliseconds: 32), (_) {
      if (!mounted || _sedangSentuh || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      final next = _scroll.offset + (_kecepatanDp[_autoSpeed] * 0.032);
      if (next >= max) {
        _autoTimer?.cancel();
        setState(() => _autoSpeed = 0);
      } else {
        _scroll.jumpTo(next);
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final chapter = await context.read<AppState>().catalog.chapter(
        widget.slug,
      );
      if (!mounted) return;
      setState(() {
        _chapter = chapter;
        _loading = false;
      });
      _simpanProgres(chapter);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _simpanProgres(ChapterPage chapter) async {
    final detail = widget.detail;
    final app = context.read<AppState>();
    if (detail == null) return;
    final total = chapter.images.length;
    if (total == 0) return;
    await app.saveProgress(
      WatchEntry(
        animeSlug: detail.anime.slug,
        animeTitle: detail.anime.title,
        poster: detail.anime.poster,
        episodeSlug: widget.slug,
        episodeTitle: chapter.title,
        positionMs: total * 1000,
        durationMs: total * 1000,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  void _buka(String slug) {
    if (slug.isEmpty) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => KyoraBackdrop(
          child: ReaderScreen(
            slug: slug,
            title: widget.title,
            detail: widget.detail,
          ),
        ),
      ),
    );
  }

  void _bukaPengaturan() {
    showModalBottomSheet<void>(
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
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Pengaturan pembaca',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: K.text,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(KyoraIcons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Arah baca',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: K.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final a in _ArahBaca.values)
                      ChoiceChip(
                        label: Text(a.label),
                        selected: _arah == a,
                        onSelected: (_) {
                          setState(() => _arah = a);
                          if (a != _ArahBaca.bawah) _aturAutoScroll(0);
                          _simpanPreferensi();
                          setS(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Kualitas gambar',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: K.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final q in _KualitasGambar.values)
                      ChoiceChip(
                        label: Text(q.label),
                        selected: _kualitas == q,
                        onSelected: (_) {
                          setState(() => _kualitas = q);
                          _simpanPreferensi();
                          setS(() {});
                        },
                      ),
                  ],
                ),
                if (_arah == _ArahBaca.bawah) ...[
                  const SizedBox(height: 14),
                  Text(
                    _autoSpeed == 0
                        ? 'Auto-scroll: Mati'
                        : 'Auto-scroll: Kecepatan $_autoSpeed / 5',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: K.muted,
                    ),
                  ),
                  Slider(
                    value: _autoSpeed.toDouble(),
                    min: 0,
                    max: 5,
                    divisions: 5,
                    onChanged: (v) {
                      _aturAutoScroll(v.round());
                      setS(() {});
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _bukaDaftarChapter() {
    final chapters = widget.detail?.episodes ?? const <Episode>[];
    if (chapters.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        maxChildSize: .85,
        builder: (_, sc) => SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Daftar chapter',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: K.text,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(KyoraIcons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: sc,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                  itemCount: chapters.length,
                  itemBuilder: (_, i) {
                    final ep = chapters[i];
                    final aktif = ep.slug == widget.slug;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      tileColor: aktif ? K.pilihanBrush : null,
                      title: Text(
                        ep.title.isNotEmpty ? ep.title : 'Chapter ${ep.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: aktif ? FontWeight.w800 : FontWeight.w600,
                          color: K.text,
                          fontSize: 13.5,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        if (!aktif) _buka(ep.slug);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gambar(String url, int index, int cacheW) => Image.network(
    url,
    headers: _chapter?.headers,
    width: double.infinity,
    cacheWidth: cacheW,
    fit: _arah == _ArahBaca.bawah ? BoxFit.fitWidth : BoxFit.contain,
    loadingBuilder: (context, child, progress) => progress == null
        ? child
        : AspectRatio(
            aspectRatio: 2 / 3,
            child: Center(
              child: CircularProgressIndicator(
                value: progress.expectedTotalBytes != null
                    ? progress.cumulativeBytesLoaded /
                          progress.expectedTotalBytes!
                    : null,
              ),
            ),
          ),
    errorBuilder: (_, _, _) => Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(
          'Halaman ${index + 1} gagal dimuat.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = _chapter;
    final mq = MediaQuery.of(context);
    final cacheW = (mq.size.width * mq.devicePixelRatio * _kualitas.kali)
        .round()
        .clamp(480, 2400);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            if (c != null)
              Text(
                _arah == _ArahBaca.bawah
                    ? c.title
                    : '${c.title} · ${_halamanAktif + 1}/${c.images.length}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: K.muted),
              ),
          ],
        ),
        actions: [
          if ((widget.detail?.episodes.isNotEmpty ?? false))
            IconButton(
              tooltip: 'Daftar chapter',
              onPressed: _bukaDaftarChapter,
              icon: const Icon(KyoraIcons.playlistPlay),
            ),
          IconButton(
            tooltip: 'Pengaturan pembaca',
            onPressed: _bukaPengaturan,
            icon: const Icon(KyoraIcons.settings),
          ),
          if (c?.prev.isNotEmpty == true)
            IconButton(
              tooltip: 'Chapter sebelumnya',
              onPressed: () => _buka(c!.prev),
              icon: const Icon(KyoraIcons.skipPrevious),
            ),
          if (c?.next.isNotEmpty == true)
            IconButton(
              tooltip: 'Chapter berikutnya',
              onPressed: () => _buka(c!.next),
              icon: const Icon(KyoraIcons.skipNext),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? StatusPanel(title: _error!, onRetry: _load)
          : c == null || c.images.isEmpty
          ? const StatusPanel(
              title: 'Gambar chapter belum tersedia',
              icon: KyoraIcons.image,
            )
          : _arah == _ArahBaca.bawah
          ? Listener(
              onPointerDown: (_) => _sedangSentuh = true,
              onPointerUp: (_) => _sedangSentuh = false,
              onPointerCancel: (_) => _sedangSentuh = false,
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.only(bottom: 32),
                itemCount: c.images.length,
                itemBuilder: (_, i) => _gambar(c.images[i], i, cacheW),
              ),
            )
          : PageView.builder(
              controller: _page,
              reverse: _arah == _ArahBaca.kananKiri,
              onPageChanged: (i) => setState(() => _halamanAktif = i),
              itemCount: c.images.length,
              itemBuilder: (_, i) => InteractiveViewer(
                minScale: 1.0,
                maxScale: 3.0,
                child: Center(child: _gambar(c.images[i], i, cacheW)),
              ),
            ),
    );
  }
}
