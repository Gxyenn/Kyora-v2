import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../../state/mini_player.dart';
import '../kyora_icons.dart';
import '../screens/watch_screen.dart';
import '../theme.dart';
import 'common.dart';

/// Bilah mini player lintas halaman — port `MiniPlayer.kt`: bisa diseret
/// ke mana saja di layar (posisi diingat sesi), kontrol prev · putar/jeda ·
/// next, ketuk untuk kembali ke layar Tonton, tombol tutup di kanan.

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final session = MiniPlayerSession.instance;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final controller = session.controller;
        final detail = session.detail;
        final episode = session.episode;
        if (!session.visible ||
            controller == null ||
            detail == null ||
            episode == null) {
          return const SizedBox.shrink();
        }
        final episodes = detail.episodes;
        final indeks = episodes.indexWhere((e) => e.slug == episode.slug);
        final prev = indeks > 0 ? episodes[indeks - 1] : null;
        final next = indeks >= 0 && indeks < episodes.length - 1
            ? episodes[indeks + 1]
            : null;
        void buka(Episode ep) {
          session.hideForWatch();
          openPage(context, WatchScreen(detail: detail, initialEpisode: ep));
        }

        return Transform.translate(
          offset: session.geser,
          child: GestureDetector(
            onPanUpdate: (d) => session.setGeser(
              session.geser + d.delta,
              MediaQuery.sizeOf(context),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: KyoraDimensScope.of(context).paddingLayar,
                vertical: 6,
              ),
              // Bilah mini player: permukaan bar blur radius baris.
              child: KyoraSurface(
                level: KyoraSurfaceLevel.bar,
                borderRadius: BorderRadius.circular(K.radiusBaris),
                child: InkWell(
                  onTap: () {
                    session.hideForWatch();
                    openPage(
                      context,
                      WatchScreen(detail: detail, initialEpisode: episode),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(K.radiusPoster),
                          child: SizedBox(
                            width: 80,
                            height: 45,
                            child: ColoredBox(
                              color: Colors.black,
                              child: FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: controller.value.size.width > 0
                                      ? controller.value.size.width
                                      : 160,
                                  height: controller.value.size.height > 0
                                      ? controller.value.size.height
                                      : 90,
                                  child: VideoPlayer(controller),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                judul(detail.anime),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: KyoraTeks.judulBaris,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Episode ${episode.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: KyoraTeks.caption,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Previous episode',
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: prev == null ? null : () => buka(prev),
                          icon: Icon(
                            KyoraIcons.skipPrevious,
                            color: prev == null ? K.textMuted : K.textPrimary,
                            size: 22,
                          ),
                        ),
                        ValueListenableBuilder<VideoPlayerValue>(
                          valueListenable: controller,
                          builder: (_, value, _) => IconButton(
                            tooltip: value.isPlaying ? 'Pause' : 'Play',
                            constraints: const BoxConstraints.tightFor(
                              width: 44,
                              height: 44,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: () {
                              if (value.isPlaying) {
                                controller.pause();
                              } else {
                                controller.play();
                              }
                            },
                            icon: Icon(
                              value.isPlaying
                                  ? KyoraIcons.pause
                                  : KyoraIcons.playArrow,
                              color: K.textPrimary,
                              size: 24,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next episode',
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: next == null ? null : () => buka(next),
                          icon: Icon(
                            KyoraIcons.skipNext,
                            color: next == null ? K.textMuted : K.textPrimary,
                            size: 22,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close mini player',
                          constraints: const BoxConstraints.tightFor(
                            width: 36,
                            height: 36,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => unawaited(session.clear()),
                          icon: Icon(
                            KyoraIcons.close,
                            color: K.textMuted,
                            size: 19,
                          ),
                        ),
                      ],
                    ),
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
