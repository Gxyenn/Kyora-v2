import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../data/download_service.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Daftar unduhan offline: progres, jeda/lanjut, hapus, dan putar lokal.
class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(title: const Text('Unduhan offline')),
    body: ListenableBuilder(
      listenable: DownloadManager.instance,
      builder: (context, _) {
        final tasks = DownloadManager.instance.tasks;
        if (tasks.isEmpty) {
          return const StatusPanel(
            title: 'Belum ada unduhan',
            subtitle:
                'Buka episode di layar Tonton, tekan pengaturan pemutar, lalu pilih Unduh episode.',
            icon: KyoraIcons.download,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: tasks.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final t = tasks[i];
            final aktif = t.status == 'downloading';
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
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
                              '${t.episodeTitle}${t.sources.isNotEmpty ? ' · ${t.sources.first.quality} · ${t.sources.first.host}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(50),
                              child: LinearProgressIndicator(
                                value: t.done ? 1 : t.progress,
                                minHeight: 5,
                                backgroundColor: K.elevated,
                                color: t.status == 'error' ? K.rose : K.accent,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              switch (t.status) {
                                'done' => 'Selesai · siap diputar offline',
                                'downloading' =>
                                  'Mengunduh ${t.total > 0 ? '${(t.progress * 100).round()}%' : '${t.received ~/ 1024} KB'}',
                                'paused' => 'Dijeda',
                                'error' =>
                                  t.error.isEmpty ? 'Gagal mengunduh' : t.error,
                                _ => 'Menunggu antrean',
                              },
                              style: TextStyle(
                                color: t.status == 'error' ? K.rose : K.muted,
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
                      if (t.done)
                        TextButton.icon(
                          onPressed: () =>
                              openPage(context, OfflinePlayerScreen(task: t)),
                          icon: const Icon(KyoraIcons.playArrow, size: 17),
                          label: const Text('Putar'),
                        )
                      else if (aktif)
                        TextButton.icon(
                          onPressed: () =>
                              DownloadManager.instance.pause(t.episodeSlug),
                          icon: const Icon(KyoraIcons.pause, size: 16),
                          label: const Text('Jeda'),
                        )
                      else
                        TextButton.icon(
                          onPressed: () =>
                              DownloadManager.instance.resume(t.episodeSlug),
                          icon: const Icon(KyoraIcons.playArrow, size: 16),
                          label: const Text('Lanjutkan'),
                        ),
                      TextButton.icon(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (d) => AlertDialog(
                              backgroundColor: K.sheetSurface,
                              title: const Text('Hapus unduhan?'),
                              content: Text(
                                '${t.animeTitle} — ${t.episodeTitle} akan dihapus dari perangkat.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(d, false),
                                  child: const Text('Batal'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(d, true),
                                  child: const Text(
                                    'Hapus',
                                    style: TextStyle(color: K.destructive),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await DownloadManager.instance.delete(
                              t.episodeSlug,
                            );
                          }
                        },
                        icon: const Icon(KyoraIcons.deleteSweep, size: 16),
                        label: const Text('Hapus'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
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

  @override
  void initState() {
    super.initState();
    _open();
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
      body: SafeArea(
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
                                  color: Colors.black54,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Text(
                      _time(c.value.position),
                      style: const TextStyle(color: Colors.white, fontSize: 11),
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
                            milliseconds: (c.value.duration.inMilliseconds * v)
                                .round(),
                          ),
                        ),
                      ),
                    ),
                    Text(
                      _time(c.value.duration),
                      style: const TextStyle(color: Colors.white, fontSize: 11),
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
    );
  }
}
