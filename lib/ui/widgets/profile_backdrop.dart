import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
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
    if (url.isEmpty || type == 'video') {
      return DecoratedBox(decoration: dasar, child: const SizedBox.expand());
    }
    Widget media = type == 'gif'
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
