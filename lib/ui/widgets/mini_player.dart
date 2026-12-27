import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../data/models.dart';
import '../../state/mini_player.dart';
import '../kyora_icons.dart';
import '../screens/watch_screen.dart';
import '../theme.dart';
import 'common.dart';

/// Mini player melayang overhaul: jendela video 184dp 16:9 radius 20
/// berpendar ungu, bisa diseret ke mana saja (posisi diingat sesi),
/// kontrol prev · putar/jeda (pill ungu elektrik) · next di bawah di
/// atas gradien, tombol tutup 26dp di kanan atas, ketuk video kembali
/// ke layar Tonton. Judul tidak ditampilkan.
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
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: GestureDetector(
              onPanUpdate: (d) => session.setGeser(
                session.geser + d.delta,
                MediaQuery.sizeOf(context),
              ),
              onTap: () => buka(episode),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    const BoxShadow(
                      color: Color(0x730B0620),
                      blurRadius: 28,
                      offset: Offset(0, 12),
                    ),
                    BoxShadow(
                      color: K.action.withValues(alpha: 0.25),
                      blurRadius: 24,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: 184,
                    height: 184 * 9 / 16,
                    color: Colors.black,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        FittedBox(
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
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.only(top: 12, bottom: 3),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: .62),
                                ],
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _TombolMini(
                                  ikon: KyoraIcons.skipPrevious,
                                  label: 'Episode sebelumnya',
                                  aktif: prev != null,
                                  onTap: prev == null ? null : () => buka(prev),
                                ),
                                const SizedBox(width: 10),
                                ValueListenableBuilder<VideoPlayerValue>(
                                  valueListenable: controller,
                                  builder: (_, value, _) => _TombolMini(
                                    ikon: value.isPlaying
                                        ? KyoraIcons.pause
                                        : KyoraIcons.playArrow,
                                    label: value.isPlaying ? 'Jeda' : 'Putar',
                                    besar: true,
                                    onTap: () {
                                      if (value.isPlaying) {
                                        controller.pause();
                                      } else {
                                        controller.play();
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                _TombolMini(
                                  ikon: KyoraIcons.skipNext,
                                  label: 'Episode berikutnya',
                                  aktif: next != null,
                                  onTap: next == null ? null : () => buka(next),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 5,
                          right: 5,
                          child: Tooltip(
                            message: 'Tutup',
                            child: Material(
                              color: Colors.black.withValues(alpha: .55),
                              shape: const CircleBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => unawaited(session.clear()),
                                child: const SizedBox(
                                  width: 26,
                                  height: 26,
                                  child: Icon(
                                    KyoraIcons.close,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                ),
                              ),
                            ),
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

/// Tombol mini: 28dp (besar 34dp pill ungu elektrik), ikon 19 (besar
/// 22), nonaktif putih 0.35.
class _TombolMini extends StatelessWidget {
  const _TombolMini({
    required this.ikon,
    required this.label,
    required this.onTap,
    this.besar = false,
    this.aktif = true,
  });
  final IconData ikon;
  final String label;
  final VoidCallback? onTap;
  final bool besar;
  final bool aktif;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: besar ? K.action : Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aktif ? onTap : null,
        child: SizedBox(
          width: besar ? 34 : 28,
          height: besar ? 34 : 28,
          child: Icon(
            ikon,
            color: Colors.white.withValues(alpha: aktif ? 1 : .35),
            size: besar ? 22 : 19,
          ),
        ),
      ),
    ),
  );
}
