import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

/// Latar kartu profil: gambar/GIF dengan blur, zoom, dan geser yang diatur pengguna.
class ProfileBackdrop extends StatelessWidget {
  const ProfileBackdrop({
    super.key,
    required this.url,
    this.blur = false,
    this.type = 'image',
    this.scale = 1,
    this.shiftX = 0,
    this.shiftY = 0,
    this.fallback,
  });
  final String url;
  final bool blur;
  final String type;
  final double scale, shiftX, shiftY;
  final Decoration? fallback;

  @override
  Widget build(BuildContext context) {
    final dasar =
        fallback ??
        BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              K.bannerFrom.withValues(alpha: 0.85),
              K.bannerTo.withValues(alpha: 0.25),
              K.latarAtas,
            ],
            stops: const [0.0, 0.58, 1.0],
          ),
        );
    if (url.isEmpty) {
      return DecoratedBox(decoration: dasar, child: const SizedBox.expand());
    }
    Widget media = type == 'video'
        ? _VideoBackdrop(url: url, fallback: dasar)
        : type == 'gif'
        ? Image.network(
            url,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.expand(),
          )
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            fadeInDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : K.motion,
            placeholder: (_, _) => DecoratedBox(decoration: dasar),
            errorWidget: (_, _, _) => DecoratedBox(decoration: dasar),
          );
    if (blur) {
      media = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: media,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: dasar),
        ClipRect(
          child: Transform.translate(
            offset: Offset(shiftX * 320, shiftY * 230),
            child: Transform.scale(scale: 1.08 * scale, child: media),
          ),
        ),
        if (blur)
          const DecoratedBox(
            decoration: BoxDecoration(color: Color(0x44141222)),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x1A000000), Color(0x47000000), Color(0x7A000000)],
            ),
          ),
        ),
      ],
    );
  }
}

/// Latar video MP4 tanpa suara, berulang, untuk banner profil Premium.
class _VideoBackdrop extends StatefulWidget {
  const _VideoBackdrop({required this.url, required this.fallback});
  final String url;
  final Decoration fallback;
  @override
  State<_VideoBackdrop> createState() => _VideoBackdropState();
}

class _VideoBackdropState extends State<_VideoBackdrop> {
  VideoPlayerController? _controller;
  bool _siap = false;

  @override
  void initState() {
    super.initState();
    _mulai();
  }

  @override
  void didUpdateWidget(_VideoBackdrop old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _controller?.dispose();
      _controller = null;
      _siap = false;
      _mulai();
    }
  }

  Future<void> _mulai() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await c.initialize().timeout(const Duration(seconds: 20));
      if (!mounted) {
        await c.dispose();
        return;
      }
      await c.setVolume(0);
      await c.setLooping(true);
      await c.play();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _controller = c;
        _siap = true;
      });
    } catch (_) {
      // Fallback ke gradien bila video gagal dimuat.
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (!_siap || c == null) {
      return DecoratedBox(decoration: widget.fallback);
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: c.value.size.width > 0 ? c.value.size.width : 16,
        height: c.value.size.height > 0 ? c.value.size.height : 9,
        child: VideoPlayer(c),
      ),
    );
  }
}
