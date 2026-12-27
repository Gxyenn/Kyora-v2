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
              child: Material(
                color: K.sheetSurface,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                elevation: 8,
                shadowColor: Colors.black54,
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
                            width: 96,
                            height: 54,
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
                                style: const TextStyle(
                                  color: K.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Episode ${episode.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Previous episode',
                          onPressed: prev == null ? null : () => buka(prev),
                          icon: Icon(
                            KyoraIcons.skipPrevious,
                            color: prev == null
                                ? K.muted.withValues(alpha: .35)
                                : K.text,
                            size: 22,
                          ),
                        ),
                        ValueListenableBuilder<VideoPlayerValue>(
                          valueListenable: controller,
                          builder: (_, value, _) => IconButton(
                            tooltip: value.isPlaying ? 'Pause' : 'Play',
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
                              color: K.text,
                              size: 24,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next episode',
                          onPressed: next == null ? null : () => buka(next),
                          icon: Icon(
                            KyoraIcons.skipNext,
                            color: next == null
                                ? K.muted.withValues(alpha: .35)
                                : K.text,
                            size: 22,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close mini player',
                          onPressed: () => unawaited(session.clear()),
                          icon: const Icon(
                            KyoraIcons.close,
                            color: K.muted,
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
