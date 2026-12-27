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

  /// Status unduhan: kata + ikon + warna makna (skill §2.2).
  (String, IconData, Color) _statusUnduhan(DownloadTask t) =>
      switch (t.status) {
        'done' => ('Selesai', KyoraIcons.checkCircle, K.success),
        'downloading' => ('Mengunduh', KyoraIcons.download, K.info),
        'paused' => ('Dijeda', KyoraIcons.pause, K.warning),
        'error' => ('Gagal', KyoraIcons.info, K.danger),
        _ => ('Menunggu antrean', KyoraIcons.download, K.info),
      };

  String _teksStatus(DownloadTask t) => switch (t.status) {
    'done' => 'Selesai · siap ${t.komik ? 'dibaca' : 'diputar'} offline',
    'downloading' =>
      t.komik
          ? 'Mengunduh halaman ${t.received}/${t.total}'
          : 'Mengunduh ${(t.progress * 100).round()}%',
    'paused' =>
      t.komik && t.total > 0
          ? 'Dijeda · halaman ${t.received}/${t.total}'
          : 'Dijeda ${(t.progress * 100).round()}%',
    'error' => t.error.isEmpty ? 'Gagal mengunduh' : t.error,
    _ => 'Menunggu antrean',
  };

  /// Satu unduhan = baris §8: ikon status 20, judul episode, subjudul
  /// status + kualitas/sumber/ukuran, aksi utama + hapus di trailing.
  /// Ketuk baris membuka detail (sheet modal fondasi).
  KyoraListRow _barisUnduhan(BuildContext context, DownloadTask t) {
    final (_, ikonStatus, makna) = _statusUnduhan(t);
    final meta = [
      _teksStatus(t),
      if (t.quality.isNotEmpty) t.quality,
      if (!t.komik && t.host.isNotEmpty) t.host,
      formatUkuranUnduhan(t.ukuran),
    ].join(' · ');
    final (labelAksi, ikonAksi, warnaAksi, aksi) = switch (t.status) {
      'done' => (
        t.komik ? 'Baca' : 'Putar',
        t.komik ? KyoraIcons.bookmark : KyoraIcons.playArrow,
        K.accentText,
        () => openPage(
          context,
          t.komik
              ? ReaderScreen(
                  slug: t.episodeSlug,
                  title: t.animeTitle,
                  hanyaUnduhan: true,
                )
              : OfflinePlayerScreen(task: t),
        ),
      ),
      'downloading' => (
        'Jeda',
        KyoraIcons.pause,
        K.warningText,
        () => DownloadManager.instance.pause(t.episodeSlug),
      ),
      'error' => (
        'Coba lagi',
        KyoraIcons.refresh,
        K.dangerText,
        () => DownloadManager.instance.resume(t.episodeSlug),
      ),
      'paused' => (
        'Lanjutkan',
        KyoraIcons.playArrow,
        K.infoText,
        () => DownloadManager.instance.resume(t.episodeSlug),
      ),
      _ => ('Menunggu antrean', KyoraIcons.download, K.textMuted, null),
    };
    return KyoraListRow(
      key: ValueKey(t.episodeSlug),
      judul: t.episodeTitle,
      subjudul: meta,
      ikon: ikonStatus,
      warnaIkon: K.teksMakna(makna),
      jenis: KyoraJenisBaris.aksi,
      onTap: () => _detailUnduhan(context, t),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (t.status == 'downloading')
            Semantics(
              button: true,
              label: labelAksi,
              child: KyoraClickable(
                tight: true,
                onTap: aksi,
                borderRadius: BorderRadius.circular(K.radiusPil),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: K.surface2,
                    shape: BoxShape.circle,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 34,
                        height: 34,
                        child: CircularProgressIndicator(
                          value: t.progress.clamp(0, 1),
                          strokeWidth: 3,
                          color: K.info,
                          backgroundColor: K.surface3,
                        ),
                      ),
                      Icon(ikonAksi, size: 18, color: warnaAksi),
                    ],
                  ),
                ),
              ),
            )
          else
            KyoraTombolIkon(
              ikon: ikonAksi,
              label: labelAksi,
              ukuran: 40,
              ukuranIkon: 18,
              warnaIkon: warnaAksi,
              onTap: aksi,
            ),
          KyoraTombolIkon(
            ikon: KyoraIcons.deleteSweep,
            label: 'Hapus unduhan',
            ukuran: 40,
            ukuranIkon: 18,
            terisi: false,
            warnaIkon: K.dangerText,
            onTap: () async {
              final ok = await showKyoraDialog<bool>(
                context,
                judul: 'Hapus unduhan?',
                isi:
                    '${t.animeTitle} — ${t.episodeTitle} akan dihapus dari perangkat.',
                labelKonfirmasi: 'Hapus',
                bahaya: true,
                ikon: KyoraIcons.deleteSweep,
              );
              if (ok == true) {
                await DownloadManager.instance.delete(t.episodeSlug);
              }
            },
          ),
        ],
      ),
    );
  }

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
                Text(
                  'Terkunci selama tanpa internet',
                  style: TextStyle(color: K.warningText, fontSize: 11),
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
                      final pad = K.paddingLayar(
                        MediaQuery.sizeOf(context).width,
                      );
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
                      return ListView(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          8,
                          pad,
                          K.ruangBawahAman + 76,
                        ),
                        children: [
                          KyoraBannerRingkas(
                            ikon: KyoraIcons.download,
                            judul:
                                '${tasks.where((t) => t.done).length}/${tasks.length} $satuan siap ${komikMode ? 'dibaca' : 'diputar'} offline',
                            pesan:
                                'Total ${formatUkuranUnduhan(tasks.fold(0, (a, t) => a + t.ukuran))} di perangkat',
                            warna: K.success,
                          ),
                          if (offline) ...[
                            const SizedBox(height: 10),
                            const KyoraBannerRingkas(
                              ikon: KyoraIcons.cloudOff,
                              judul: 'Sedang offline',
                              pesan: 'Unduhan tetap bisa dibuka dari sini.',
                              warna: K.warning,
                            ),
                          ],
                          const SizedBox(height: 8),
                          for (final g in grup.values)
                            ExpansionTile(
                              key: PageStorageKey(g.first.animeSlug),
                              tilePadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              childrenPadding: const EdgeInsets.only(bottom: 8),
                              shape: const Border(),
                              collapsedShape: const Border(),
                              iconColor: K.textMuted,
                              collapsedIconColor: K.textMuted,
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
                                style: KyoraTeks.judulBaris.copyWith(
                                  fontSize: 15,
                                ),
                              ),
                              subtitle: Text(
                                '${g.where((t) => t.done).length}/${g.length} $satuan terunduh · ${formatUkuranUnduhan(g.fold(0, (a, t) => a + t.ukuran))}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: KyoraTeks.caption,
                              ),
                              children: [
                                KyoraListGroup(
                                  jarakBawah: 8,
                                  baris: [
                                    for (final t in g)
                                      _barisUnduhan(context, t),
                                  ],
                                ),
                                KyoraListGroup(
                                  jarakBawah: 0,
                                  baris: [
                                    KyoraListRow(
                                      judul: 'Hapus semua unduhan judul ini',
                                      ikon: KyoraIcons.deleteSweep,
                                      jenis: KyoraJenisBaris.merusak,
                                      onTap: () async {
                                        final ok = await showKyoraDialog<bool>(
                                          context,
                                          judul:
                                              'Hapus semua unduhan judul ini?',
                                          isi:
                                              '${g.length} $satuan ${g.first.animeTitle} akan dihapus dari perangkat.',
                                          labelKonfirmasi: 'Hapus',
                                          bahaya: true,
                                          ikon: KyoraIcons.deleteSweep,
                                        );
                                        if (ok == true) {
                                          await DownloadManager.instance
                                              .hapusJudul(g.first.animeSlug);
                                        }
                                      },
                                    ),
                                  ],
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

  /// Dok aksi permukaan bar (skill §9.1): ganti mode, coba lagi semua,
  /// hapus semua unduhan mode ini. Sembunyi saat gulir turun.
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
        final diam = MediaQuery.disableAnimationsOf(context);
        return AnimatedSlide(
          offset: _dockTampil ? Offset.zero : const Offset(0, 1.6),
          duration: diam ? Duration.zero : K.motionStandar,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _dockTampil ? 1 : 0,
            duration: diam ? Duration.zero : K.motionStandar,
            child: IgnorePointer(
              ignoring: !_dockTampil,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: K.paddingLayar(MediaQuery.sizeOf(context).width),
                ),
                child: KyoraSurface(
                  level: KyoraSurfaceLevel.bar,
                  borderRadius: BorderRadius.circular(K.radiusPil),
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 190),
                          child: KyoraTombol(
                            label: labelMode,
                            ikon: KyoraIcons.tukar,
                            jenis: KyoraJenisTombol.sekunder,
                            onTap: () async {
                              final pilih = await pilihMode(context, mode);
                              if (pilih != null && mounted) {
                                setState(() => _mode = pilih);
                              }
                            },
                          ),
                        ),
                      ),
                      if (adaError)
                        KyoraTombolIkon(
                          ikon: KyoraIcons.refresh,
                          label: 'Coba lagi semua',
                          terisi: false,
                          onTap: () => DownloadManager.instance.retryAll(),
                        ),
                      if (tasks.isNotEmpty)
                        KyoraTombolIkon(
                          ikon: KyoraIcons.deleteSweep,
                          label: 'Hapus semua unduhan',
                          terisi: false,
                          warnaIkon: K.dangerText,
                          onTap: () async {
                            final ok = await showKyoraDialog<bool>(
                              context,
                              judul: 'Hapus semua unduhan?',
                              isi:
                                  '${tasks.length} unduhan $labelMode akan dihapus dari perangkat.',
                              labelKonfirmasi: 'Hapus',
                              bahaya: true,
                              ikon: KyoraIcons.deleteSweep,
                            );
                            if (ok == true) {
                              for (final t in tasks) {
                                await DownloadManager.instance.delete(
                                  t.episodeSlug,
                                );
                              }
                            }
                          },
                        ),
                    ],
                  ),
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
                                  decoration: const BoxDecoration(
                                    color: K.mediaScrim,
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
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: K.paddingLayar(
                      MediaQuery.sizeOf(context).width,
                    ),
                    vertical: 8,
                  ),
                  child: KyoraSurface(
                    level: KyoraSurfaceLevel.bar,
                    borderRadius: BorderRadius.circular(K.radiusPil),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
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
                            fontFeatures: KyoraTeks.fiturAngkaTabular,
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
                                    (c.value.duration.inMilliseconds * v)
                                        .round(),
                              ),
                            ),
                          ),
                        ),
                        Text(
                          _time(c.value.duration),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontFeatures: KyoraTeks.fiturAngkaTabular,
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
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Mode offline memakai berkas di perangkat. Kualitas dan sumber mengikuti pilihan saat mengunduh.',
                  style: TextStyle(color: K.textMuted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detail satu unduhan: sheet modal fondasi + daftar info §8
/// (status bermakna, kualitas/host, ukuran, progres, galat terakhir).
void _detailUnduhan(BuildContext context, DownloadTask t) {
  final (labelStatus, ikonStatus, makna) = switch (t.status) {
    'done' => ('Selesai', KyoraIcons.checkCircle, K.success),
    'downloading' => (
      t.komik
          ? 'Mengunduh halaman ${t.received}/${t.total}'
          : 'Mengunduh ${(t.progress * 100).round()}%',
      KyoraIcons.download,
      K.info,
    ),
    'paused' => (
      t.komik && t.total > 0
          ? 'Dijeda · halaman ${t.received}/${t.total}'
          : 'Dijeda ${(t.progress * 100).round()}%',
      KyoraIcons.pause,
      K.warning,
    ),
    'error' => ('Gagal', KyoraIcons.info, K.danger),
    _ => ('Menunggu antrean', KyoraIcons.download, K.info),
  };
  KyoraListRow info(
    String judul,
    String nilai,
    IconData ikon, [
    Color? warna,
  ]) => KyoraListRow(
    judul: judul,
    ikon: ikon,
    warnaIkon: warna ?? K.textSecondary,
    jenis: KyoraJenisBaris.info,
    nilai: nilai,
  );
  showKyoraSheet<void>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KyoraSheetHeader(
          judul: t.animeTitle,
          subjudul: t.episodeTitle,
          ikon: KyoraIcons.download,
          onClose: () => Navigator.pop(sheet),
        ),
        KyoraListGroup(
          jarakBawah: 0,
          baris: [
            info('Status', labelStatus, ikonStatus, K.teksMakna(makna)),
            info(
              'Kualitas',
              t.quality.isEmpty ? '—' : t.quality,
              KyoraIcons.highQuality,
            ),
            if (!t.komik && t.host.isNotEmpty)
              info('Sumber', t.host, KyoraIcons.cloudOff),
            if (t.komik && t.total > 0)
              info('Halaman', '${t.received}/${t.total}', KyoraIcons.bookmark),
            info('Ukuran', formatUkuranUnduhan(t.ukuran), KyoraIcons.info),
            if (t.error.isNotEmpty)
              KyoraListRow(
                judul: 'Galat',
                subjudul: t.error,
                ikon: KyoraIcons.info,
                warnaIkon: K.dangerText,
                jenis: KyoraJenisBaris.info,
              ),
          ],
        ),
      ],
    ),
  );
}
