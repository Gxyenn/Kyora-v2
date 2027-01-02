import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../data/models.dart';
import '../../data/subtitle_parser.dart';
import '../../state/kyroom_session.dart';
import '../../state/mini_player.dart';
import '../kyora_icons.dart';
import '../screens/watch_screen.dart';
import 'common.dart';
import 'pemutar_ui.dart' show TeksSubtitle;

/// Mini player melayang — port `MiniPlayer.kt`: jendela video 176dp
/// 16:9 radius 16 menempel kanan bawah, bisa diseret ke mana saja
/// (posisi diingat sesi), kontrol ringkas prev · putar/jeda · next di
/// bawah di atas gradien, tombol tutup 22dp di kanan atas, ketuk video
/// kembali ke layar Tonton. Judul tidak ditampilkan.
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
          // Mini player hidup di atas Navigator; buka lewat konteks
          // overlay navigator akar supaya route tetap masuk tumpukan.
          final ctx =
              kunciNavigatorKyora.currentState?.overlay?.context ?? context;
          openPage(ctx, WatchScreen(detail: detail, initialEpisode: ep));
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
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 176,
                  height: 176 * 9 / 16,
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
                      if (session.cues.isNotEmpty)
                        Positioned(
                          left: 4,
                          right: 4,
                          bottom: 36,
                          child: ValueListenableBuilder<VideoPlayerValue>(
                            valueListenable: controller,
                            builder: (_, value, _) => TeksSubtitle(
                              cueAt(session.cues, value.position),
                              huruf: 9,
                              maksBaris: 2,
                              gaya:
                                  session.app?.preferences.getString(
                                    'sub_tampilan',
                                  ) ??
                                  'bayangan',
                            ),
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
                            color: Colors.black.withValues(alpha: .45),
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => unawaited(session.clear()),
                              child: const SizedBox(
                                width: 22,
                                height: 22,
                                child: Icon(
                                  KyoraIcons.close,
                                  color: Colors.white,
                                  size: 13,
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
        );
      },
    );
  }
}

/// Tombol mini persis `TombolMini` Kotlin: 25dp (besar 30dp latar putih
/// 0.22), ikon 17 (besar 20), nonaktif putih 0.35.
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
      color: besar ? Colors.white.withValues(alpha: .22) : Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aktif ? onTap : null,
        child: SizedBox(
          width: besar ? 30 : 25,
          height: besar ? 30 : 25,
          child: Icon(
            ikon,
            color: Colors.white.withValues(alpha: aktif ? 1 : .35),
            size: besar ? 20 : 17,
          ),
        ),
      ),
    ),
  );
}

/// Lapisan mini player solo global di atas Navigator, seperti mini
/// player nobar Kyroom: tetap terlihat di route mana pun (Chat Global,
/// profil, dll), bukan hanya di tab utama. Sembunyi saat nobar/room
/// Kyroom mengambil alih layar.
class MiniPlayerOverlay extends StatefulWidget {
  const MiniPlayerOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<MiniPlayerOverlay> createState() => _MiniPlayerOverlayState();
}

class _MiniPlayerOverlayState extends State<MiniPlayerOverlay>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Engine Flutter sengaja tetap hidup setelah aplikasi ditutup (unduhan),
  /// jadi sesi mini player harus dibuang di sini supaya tidak muncul lagi
  /// saat aplikasi dibuka ulang.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      unawaited(MiniPlayerSession.instance.clear(total: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Di atas Navigator tidak ada Overlay bawaan; Tooltip mini player
    // membutuhkannya.
    return Overlay.wrap(
      child: Stack(
      children: [
        widget.child,
        Positioned(
          right: 0,
          bottom: media.padding.bottom + media.viewInsets.bottom + 86,
          child: ListenableBuilder(
            listenable: KyroomSession.instance,
            builder: (_, _) {
              final kyroom = KyroomSession.instance;
              if (kyroom.miniNobarAktif ||
                  (kyroom.room != null && kyroom.penuh)) {
                return const SizedBox.shrink();
              }
              return const MiniPlayerBar();
            },
          ),
        ),
        ],
      ),
    );
  }
}
