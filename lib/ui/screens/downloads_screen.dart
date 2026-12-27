import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../data/catalog_api.dart';
import '../../data/download_service.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/broadcast_offline.dart';
import '../widgets/common.dart';
import '../widgets/mode_sheet.dart';
import 'reader_screen.dart';

/// Daftar unduhan offline: progres, jeda/lanjut, hapus, dan putar lokal.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  /// Hanya mengganti isi halaman ini, jadi tetap bisa dipakai saat offline.
  String? _mode;
  bool _dockTampil = true;
  String get mode => _mode ?? context.read<AppState>().contentMode;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: koneksiOffline,
    builder: (context, offline, _) => PopScope(
      // Selama offline halaman ini terkunci: tidak bisa kembali ke
      // shell/tab lain sampai koneksi pulih (cermin kunci Kotlin).
      canPop: !offline,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          automaticallyImplyLeading: !offline,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Unduhan'),
              if (offline)
                const Text(
                  'Terkunci selama tanpa internet',
                  style: TextStyle(color: K.muted, fontSize: 11),
                ),
            ],
          ),
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: (n) {
                  final delta = n.scrollDelta ?? 0;
                  final diUjung =
                      n.metrics.pixels <= 0 ||
                      n.metrics.pixels >= n.metrics.maxScrollExtent;
                  if (diUjung || delta < -4) {
                    if (!_dockTampil) setState(() => _dockTampil = true);
                  } else if (delta > 4 && _dockTampil) {
                    setState(() => _dockTampil = false);
                  }
                  return false;
                },
                child: PenandaHalamanLuring(
                  child: ListenableBuilder(
                    listenable: DownloadManager.instance,
                    builder: (context, _) {
                      final tasks = DownloadManager.instance.tasks
                          .where(
                            (t) => CatalogApi.modeSlug(t.animeSlug) == mode,
                          )
                          .toList();
                      final komikMode = const [
                        'manga',
                        'manhwa',
                        'manhua',
                      ].contains(mode);
                      final satuan = komikMode ? 'chapter' : 'episode';
                      if (tasks.isEmpty) {
                        return StatusPanel(
                          title: 'Belum ada unduhan',
                          subtitle: komikMode
                              ? 'Buka judul komik, ketuk tombol unduh di daftar chapter, lalu pilih yang mau disimpan.'
                              : 'Buka judul anime, ketuk tombol unduh di daftar episode, lalu pilih yang mau disimpan.',
                          icon: KyoraIcons.download,
                        );
                      }
                      final grup = <String, List<DownloadTask>>{};
                      for (final t in tasks) {
                        (grup[t.animeSlug] ??= []).add(t);
                      }
                      for (final g in grup.values) {
                        g.sort(
                          (a, b) =>
                              Episode(
                                a.episodeSlug,
                                a.episodeTitle,
                                a.episodeNumber,
                              ).order.compareTo(
                                Episode(
                                  b.episodeSlug,
                                  b.episodeTitle,
                                  b.episodeNumber,
                                ).order,
                              ),
                        );
                      }
                      Widget kartu(DownloadTask t) {
                        final aktif = t.status == 'downloading';
                        return Container(
                          key: ValueKey(t.episodeSlug),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: K.kacaTipis,
                            borderRadius: BorderRadius.circular(K.radiusBaris),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      K.radiusPoster,
                                    ),
                                    child: Poster(
                                      t.poster,
                                      width: 54,
                                      height: 76,
                                      label: t.animeTitle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t.animeTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: K.text,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${t.episodeTitle}${t.quality.isNotEmpty ? ' · ${t.quality}' : ''}${!t.komik && t.host.isNotEmpty ? ' · ${t.host}' : ''} · ${formatUkuranUnduhan(t.ukuran)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: K.muted,
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            50,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: t.done ? 1 : t.progress,
                                            minHeight: 5,
                                            backgroundColor: K.kacaKuat,
                                            color: t.status == 'error'
                                                ? K.rose
                                                : K.accent,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          switch (t.status) {
                                            'done' =>
                                              'Selesai · ${formatUkuranUnduhan(t.ukuran)} · siap ${t.komik ? 'dibaca' : 'diputar'} offline',
                                            'downloading' =>
                                              t.komik
                                                  ? 'Mengunduh halaman ${t.received}/${t.total} · ${formatUkuranUnduhan(t.ukuran)}'
                                                  : 'Mengunduh ${(t.progress * 100).round()}%${t.total > 0 && t.received > t.total ? '' : ' · ${formatUkuranUnduhan(t.ukuran)}'}',
                                            'paused' =>
                                              t.komik && t.total > 0
                                                  ? 'Dijeda · halaman ${t.received}/${t.total} · ${formatUkuranUnduhan(t.ukuran)}'
                                                  : 'Dijeda ${(t.progress * 100).round()}% · ${formatUkuranUnduhan(t.ukuran)}',
                                            'error' =>
                                              t.error.isEmpty
                                                  ? 'Gagal mengunduh'
                                                  : t.error,
                                            _ =>
                                              'Menunggu antrean${t.quality.isNotEmpty ? ' · ${t.quality}' : ''}',
                                          },
                                          style: TextStyle(
                                            color: t.status == 'error'
                                                ? K.rose
                                                : K.muted,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => _detailUnduhan(context, t),
                                    icon: const Icon(
                                      KyoraIcons.info,
                                      size: K.ikonKecil,
                                    ),
                                    label: const Text('Detail'),
                                  ),
                                  if (t.status == 'error')
                                    TextButton.icon(
                                      onPressed: () => DownloadManager.instance
                                          .resume(t.episodeSlug),
                                      icon: const Icon(
                                        KyoraIcons.refresh,
                                        size: K.ikonKecil,
                                      ),
                                      label: const Text('Coba lagi'),
                                    )
                                  else if (t.done)
                                    TextButton.icon(
                                      onPressed: () => openPage(
                                        context,
                                        t.komik
                                            ? ReaderScreen(
                                                slug: t.episodeSlug,
                                                title: t.animeTitle,
                                                hanyaUnduhan: true,
                                              )
                                            : OfflinePlayerScreen(task: t),
                                      ),
                                      icon: Icon(
                                        t.komik
                                            ? KyoraIcons.bookmark
                                            : KyoraIcons.playArrow,
                                        size: K.ikonKecil,
                                      ),
                                      label: Text(t.komik ? 'Baca' : 'Putar'),
                                    )
                                  else if (aktif)
                                    TextButton.icon(
                                      onPressed: () => DownloadManager.instance
                                          .pause(t.episodeSlug),
                                      icon: const Icon(
                                        KyoraIcons.pause,
                                        size: K.ikonKecil,
                                      ),
                                      label: const Text('Jeda'),
                                    )
                                  else
                                    TextButton.icon(
                                      onPressed: () => DownloadManager.instance
                                          .resume(t.episodeSlug),
                                      icon: const Icon(
                                        KyoraIcons.playArrow,
                                        size: K.ikonKecil,
                                      ),
                                      label: const Text('Lanjutkan'),
                                    ),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: K.rose,
                                    ),
                                    onPressed: () async {
                                      final ok = await showKyoraDialog<bool>(
                                        context,
                                        judul: 'Hapus unduhan?',
                                        isi:
                                            '${t.animeTitle} — ${t.episodeTitle} akan dihapus dari perangkat.',
                                        labelKonfirmasi: 'Hapus',
                                        bahaya: true,
                                      );
                                      if (ok == true) {
                                        await DownloadManager.instance.delete(
                                          t.episodeSlug,
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      KyoraIcons.deleteSweep,
                                      size: K.ikonKecil,
                                    ),
                                    label: const Text('Hapus'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView(
                        padding: EdgeInsets.fromLTRB(
                          KyoraDimensScope.of(context).paddingLayar,
                          8,
                          KyoraDimensScope.of(context).paddingLayar,
                          K.ruangBawahAman + 76,
                        ),
                        children: [
                          Text(
                            '${tasks.where((t) => t.done).length}/${tasks.length} $satuan siap ${komikMode ? 'dibaca' : 'diputar'} offline · ${formatUkuranUnduhan(tasks.fold(0, (a, t) => a + t.ukuran))}',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final g in grup.values)
                            ExpansionTile(
                              key: PageStorageKey(g.first.animeSlug),
                              tilePadding: EdgeInsets.zero,
                              shape: const Border(),
                              collapsedShape: const Border(),
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  K.radiusPoster,
                                ),
                                child: Poster(
                                  g.first.poster,
                                  width: 40,
                                  height: 56,
                                  label: g.first.animeTitle,
                                ),
                              ),
                              title: Text(
                                g.first.animeTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${g.where((t) => t.done).length}/${g.length} $satuan terunduh · ${formatUkuranUnduhan(g.fold(0, (a, t) => a + t.ukuran))}',
                              ),
                              children: [
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () async {
                                      final ok = await showKyoraDialog<bool>(
                                        context,
                                        judul: 'Hapus semua unduhan judul ini?',
                                        isi:
                                            '${g.length} $satuan ${g.first.animeTitle} akan dihapus dari perangkat.',
                                        labelKonfirmasi: 'Hapus',
                                        bahaya: true,
                                      );
                                      if (ok == true) {
                                        await DownloadManager.instance
                                            .hapusJudul(g.first.animeSlug);
                                      }
                                    },
                                    icon: const Icon(
                                      KyoraIcons.deleteSweep,
                                      size: K.ikonKecil,
                                    ),
                                    label: const Text('Hapus semua'),
                                  ),
                                ),
                                for (final t in g)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: kartu(t),
                                  ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 12,
              child: Center(child: _dockUnduhan(context)),
            ),
          ],
        ),
      ),
    ),
  );

  /// Dock aksi §7: ganti mode, coba lagi semua, hapus semua unduhan mode ini.
  Widget _dockUnduhan(BuildContext context) {
    final labelMode = switch (mode) {
      'donghua' => 'Donghua',
      'manga' => 'Manga',
      'manhwa' => 'Manhwa',
      'manhua' => 'Manhua',
      _ => 'Anime',
    };
    return ListenableBuilder(
      listenable: DownloadManager.instance,
      builder: (context, _) {
        final tasks = DownloadManager.instance.tasks
            .where((t) => CatalogApi.modeSlug(t.animeSlug) == mode)
            .toList();
        final adaError = tasks.any((t) => t.status == 'error');
        return AnimatedSlide(
          offset: _dockTampil ? Offset.zero : const Offset(0, 1.6),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _dockTampil ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !_dockTampil,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: K.sheetSurface,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: K.text,
                        backgroundColor: K.kacaSedang,
                        minimumSize: const Size(48, 48),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () async {
                        final pilih = await pilihMode(context, mode);
                        if (pilih != null && mounted) {
                          setState(() => _mode = pilih);
                        }
                      },
                      icon: const Icon(KyoraIcons.tukar, size: 20),
                      label: Text(labelMode),
                    ),
                    if (adaError)
                      IconButton(
                        tooltip: 'Coba lagi semua',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        onPressed: () => DownloadManager.instance.retryAll(),
                        icon: const Icon(
                          KyoraIcons.refresh,
                          size: K.ikonAksi,
                          color: K.text,
                        ),
                      ),
                    if (tasks.isNotEmpty)
                      IconButton(
                        tooltip: 'Hapus semua unduhan',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        onPressed: () async {
                          final ok = await showKyoraDialog<bool>(
                            context,
                            judul: 'Hapus semua unduhan?',
                            isi:
                                '${tasks.length} unduhan $labelMode akan dihapus dari perangkat.',
                            labelKonfirmasi: 'Hapus',
                            bahaya: true,
                          );
                          if (ok == true) {
                            for (final t in tasks) {
                              await DownloadManager.instance.delete(
                                t.episodeSlug,
                              );
                            }
                          }
                        },
                        icon: const Icon(
                          KyoraIcons.deleteSweep,
                          size: K.ikonAksi,
                          color: K.rose,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Pemutar berkas lokal hasil unduhan.
class OfflinePlayerScreen extends StatefulWidget {
  const OfflinePlayerScreen({super.key, required this.task});
  final DownloadTask task;
  @override
  State<OfflinePlayerScreen> createState() => _OfflinePlayerScreenState();
}

class _OfflinePlayerScreenState extends State<OfflinePlayerScreen> {
  VideoPlayerController? _controller;
  String? _error;
  bool _loading = true;
  Timer? _simpanTimer;
  late final AppState _app;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _open();
    // Progres + XP sama seperti pemutar daring (Kotlin: tonton
    // unduhan tetap tercatat riwayatnya).
    _simpanTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final c = _controller;
      if (c != null && c.value.isPlaying) {
        _app.recordWatchSeconds(5);
        unawaited(_simpanProgres());
      }
    });
  }

  Future<void> _simpanProgres() async {
    final c = _controller;
    if (c == null ||
        !c.value.isInitialized ||
        c.value.duration.inMilliseconds <= 0) {
      return;
    }
    await _app.saveProgress(
      WatchEntry(
        animeSlug: widget.task.animeSlug,
        animeTitle: widget.task.animeTitle,
        poster: widget.task.poster,
        episodeSlug: widget.task.episodeSlug,
        episodeTitle: widget.task.episodeTitle,
        positionMs: c.value.position.inMilliseconds,
        durationMs: c.value.duration.inMilliseconds,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> _open() async {
    try {
      final file = File(widget.task.filePath);
      if (!await file.exists()) {
        throw Exception('Berkas hilang');
      }
      final c = VideoPlayerController.file(file);
      await c.initialize().timeout(const Duration(seconds: 20));
      if (!mounted) {
        await c.dispose();
        return;
      }
      c.addListener(_tick);
      // Lanjutkan dari posisi terakhir, sama seperti pemutar daring.
      final sebelumnya = _app.entryFor(widget.task.episodeSlug);
      if (sebelumnya != null && !sebelumnya.completed) {
        await c.seekTo(Duration(milliseconds: sebelumnya.positionMs));
      }
      await c.play();
      setState(() {
        _controller = c;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Video offline belum bisa diputar. Berkas mungkin rusak atau HLS terenkripsi.';
          _loading = false;
        });
      }
    }
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _simpanTimer?.cancel();
    unawaited(_simpanProgres());
    unawaited(_app.finishWatchSession());
    _controller?.removeListener(_tick);
    _controller?.dispose();
    super.dispose();
  }

  String _time(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          '${widget.task.animeTitle} · ${widget.task.episodeTitle}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
      ),
      body: PenandaHalamanLuring(
        child: SafeArea(
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: Colors.black,
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null || c == null
                      ? StatusPanel(
                          title: _error!,
                          icon: KyoraIcons.cloudOff,
                          onRetry: () {
                            setState(() {
                              _loading = true;
                              _error = null;
                            });
                            _open();
                          },
                        )
                      : GestureDetector(
                          onTap: () {
                            if (c.value.isPlaying) {
                              c.pause();
                            } else {
                              c.play();
                            }
                          },
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Center(
                                child: AspectRatio(
                                  aspectRatio: c.value.aspectRatio,
                                  child: VideoPlayer(c),
                                ),
                              ),
                              if (!c.value.isPlaying)
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: K.sheetSurface,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    KyoraIcons.playArrow,
                                    color: Colors.white,
                                    size: 30,
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ),
              if (c != null && c.value.isInitialized)
                Container(
                  margin: EdgeInsets.symmetric(
                    horizontal: KyoraDimensScope.of(context).paddingLayar,
                    vertical: 8,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: K.sheetSurface,
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Mundur 10 detik',
                        icon: const Icon(
                          KyoraIcons.replay10,
                          color: Colors.white,
                          size: 20,
                        ),
                        onPressed: () => c.seekTo(
                          c.value.position - const Duration(seconds: 10),
                        ),
                      ),
                      Text(
                        _time(c.value.position),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: c.value.duration.inMilliseconds > 0
                              ? (c.value.position.inMilliseconds /
                                        c.value.duration.inMilliseconds)
                                    .clamp(0, 1)
                              : 0,
                          onChanged: (v) => c.seekTo(
                            Duration(
                              milliseconds:
                                  (c.value.duration.inMilliseconds * v).round(),
                            ),
                          ),
                        ),
                      ),
                      Text(
                        _time(c.value.duration),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Maju 10 detik',
                        icon: const Icon(
                          KyoraIcons.forward10,
                          color: Colors.white,
                          size: 20,
                        ),
                        onPressed: () => c.seekTo(
                          c.value.position + const Duration(seconds: 10),
                        ),
                      ),
                    ],
                  ),
                ),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Mode offline memakai berkas di perangkat. Kualitas dan sumber mengikuti pilihan saat mengunduh.',
                  style: TextStyle(color: K.muted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detail satu unduhan: kualitas/host yang dipakai, ukuran, progres,
/// status, dan galat terakhir.
void _detailUnduhan(BuildContext context, DownloadTask t) {
  String baris(String label, String nilai) => '$label: $nilai';
  final status = switch (t.status) {
    'done' => 'Selesai',
    'downloading' =>
      t.komik
          ? 'Mengunduh halaman ${t.received}/${t.total}'
          : 'Mengunduh ${(t.progress * 100).round()}%',
    'paused' =>
      t.komik && t.total > 0
          ? 'Dijeda · halaman ${t.received}/${t.total}'
          : 'Dijeda ${(t.progress * 100).round()}%',
    'error' => 'Gagal',
    _ => 'Menunggu antrean',
  };
  showKyoraSheet<void>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KyoraSheetHeader(
          judul: t.animeTitle,
          subjudul: t.episodeTitle,
          ikon: KyoraIcons.download,
          onClose: () => Navigator.pop(sheet),
        ),
        for (final teks in [
          baris('Status', status),
          baris('Kualitas', t.quality.isEmpty ? '—' : t.quality),
          if (!t.komik && t.host.isNotEmpty) baris('Sumber', t.host),
          if (t.komik && t.total > 0)
            baris('Halaman', '${t.received}/${t.total}'),
          baris('Ukuran', formatUkuranUnduhan(t.ukuran)),
          if (t.error.isNotEmpty) baris('Galat', t.error),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Icon(KyoraIcons.info, size: 18, color: K.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    teks,
                    style: const TextStyle(color: K.muted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
