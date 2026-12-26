import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Reader komik/manga/manhwa/manhua — gambar chapter digulir vertikal.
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
  ChapterPage? _chapter;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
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

  @override
  Widget build(BuildContext context) {
    final c = _chapter;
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
                c.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: K.muted),
              ),
          ],
        ),
        actions: [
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
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 32),
              itemCount: c.images.length,
              itemBuilder: (context, i) => Image.network(
                c.images[i],
                width: double.infinity,
                fit: BoxFit.fitWidth,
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
                      'Halaman ${i + 1} gagal dimuat. Ketuk untuk mencoba lagi.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
