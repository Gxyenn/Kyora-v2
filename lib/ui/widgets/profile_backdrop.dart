import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../data/media_upload.dart';
import '../../data/models.dart' show headerGambarKyora;
import 'mode_ringan.dart';

/// Latar kartu profil bila pengguna belum memasang background
/// (`LATAR_KOSONG` Kotlin).
const Color _latarKosong = Color(0x0FFFFFFF);

/// Skeleton loading latar profil (`SkeletonLatar` Kotlin): dasar
/// [_latarKosong] + satu pita cahaya putih 8% selebar ±0,35 lebar area
/// yang menyapu kiri→kanan dalam 1400 ms, berulang linear.
class SkeletonLatar extends StatefulWidget {
  const SkeletonLatar({super.key});

  @override
  State<SkeletonLatar> createState() => _SkeletonLatarState();
}

class _SkeletonLatarState extends State<SkeletonLatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!hiasanBergerak(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _latarKosong,
    child: AnimatedBuilder(
      animation: _clock,
      builder: (_, _) => CustomPaint(
        painter: _PelukisSkeleton(-0.5 + 2 * _clock.value),
        size: Size.infinite,
      ),
    ),
  );
}

class _PelukisSkeleton extends CustomPainter {
  const _PelukisSkeleton(this.geser);
  final double geser;

  @override
  void paint(Canvas canvas, Size size) {
    final x = geser * size.width;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader =
            LinearGradient(
              colors: [
                Colors.transparent,
                Colors.white.withValues(alpha: 0.08),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromLTRB(
                x - size.width * 0.35,
                0,
                x + size.width * 0.35,
                size.height,
              ),
            ),
    );
  }

  @override
  bool shouldRepaint(_PelukisSkeleton old) => old.geser != geser;
}

/// Latar (background) kartu profil — port `ProfileBackdrop.kt`.
///
/// Media memenuhi area (crop), zoom `1,16 × scale`, geser
/// `shiftX × lebar` / `shiftY × tinggi`; `blur` = buram 12 + lapisan kabut
/// `0x44141222`; lapisan gelap vertikal 0,10→0,28→0,48 menjaga teks.
/// Selama media dimuat, [SkeletonLatar] mengisi area. [pudarBawah] > 0:
/// tepi bawah memudar jadi transparan (kurva alfa Kotlin) ditambah salinan
/// media buram 22 yang hanya terlihat di zona bawah (mask 1,6×), sehingga
/// sampul menyatu dengan background app tanpa garis pemisah.
class ProfileBackdrop extends StatefulWidget {
  const ProfileBackdrop({
    super.key,
    required this.url,
    this.blur = false,
    this.type = 'image',
    this.scale = 1,
    this.shiftX = 0,
    this.shiftY = 0,
    this.radius = 24,
    this.pudarBawah = 0,
    this.fallback,
    this.bytes,
    this.filePath,
  });
  final String url;

  /// Media lokal yang belum diunggah (pratinjau Edit Profil): [bytes] untuk
  /// gambar/GIF, [filePath] untuk video. Menang atas [url] bila terisi.
  final Uint8List? bytes;
  final String? filePath;
  final bool blur;

  /// `image` (statis), `gif` (animasi), atau `video` (bisu & berulang).
  final String type;
  final double scale, shiftX, shiftY;
  final double radius;

  /// Tinggi zona pudar di tepi bawah; 0 = tanpa pudar.
  final double pudarBawah;
  final Decoration? fallback;

  @override
  State<ProfileBackdrop> createState() => _ProfileBackdropState();
}

class _ProfileBackdropState extends State<ProfileBackdrop> {
  bool _dimuat = false;

  @override
  void didUpdateWidget(ProfileBackdrop old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url ||
        old.type != widget.type ||
        old.bytes != widget.bytes ||
        old.filePath != widget.filePath) {
      _dimuat = false;
    }
  }

  void _tandaiDimuat() {
    if (_dimuat) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_dimuat) setState(() => _dimuat = true);
    });
  }

  Widget _media({required bool salinanBuram}) {
    if (widget.bytes != null) {
      if (!salinanBuram) _tandaiDimuat();
      return Image.memory(
        widget.bytes!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const SizedBox.expand(),
      );
    }
    final url = widget.url;
    // Tipe dari server bisa tertinggal (mis. banner lama): URL .gif tetap
    // harus bergerak, jangan jatuh ke jalur gambar statis.
    if (widget.type == 'gif' || urlGif(url)) {
      return Image.network(
        url,
        headers: headerGambarKyora,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        frameBuilder: (_, child, frame, _) {
          if (frame != null && !salinanBuram) _tandaiDimuat();
          return child;
        },
        errorBuilder: (_, _, _) => const SizedBox.expand(),
      );
    }
    return CachedNetworkImage(
      imageUrl: url,
      httpHeaders: headerGambarKyora,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      fadeInDuration: Duration.zero,
      placeholder: (_, _) => const SizedBox.expand(),
      errorWidget: (_, _, _) => const SizedBox.expand(),
      imageBuilder: (_, provider) {
        if (!salinanBuram) _tandaiDimuat();
        return Image(
          image: provider,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      },
    );
  }

  /// Zoom/geser gambar persis `graphicsLayer` Kotlin: skala 1,16×scale
  /// dari tengah, translasi shift×ukuran area.
  Widget _transformGambar(Widget child, Size area) => Transform(
    alignment: Alignment.center,
    transform: Matrix4.identity()
      ..translateByDouble(
        widget.shiftX * area.width,
        widget.shiftY * area.height,
        0,
        1,
      )
      ..scaleByDouble(1.16 * widget.scale, 1.16 * widget.scale, 1, 1),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final dasar = widget.fallback ?? const BoxDecoration(color: _latarKosong);
    Widget isi;
    if (widget.url.isEmpty && widget.bytes == null && widget.filePath == null) {
      isi = DecoratedBox(decoration: dasar, child: const SizedBox.expand());
    } else {
      isi = LayoutBuilder(
        builder: (context, constraints) {
          final area = constraints.biggest;
          final video = widget.type == 'video' && !urlGif(widget.url);
          Widget media = video
              ? _VideoBackdrop(
                  url: widget.url,
                  filePath: widget.filePath,
                  scale: widget.scale,
                  shiftX: widget.shiftX,
                  shiftY: widget.shiftY,
                  area: area,
                  onSiap: _tandaiDimuat,
                )
              : _transformGambar(_media(salinanBuram: false), area);
          if (widget.blur) {
            media = ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: media,
            );
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(decoration: dasar),
              if (!_dimuat) const SkeletonLatar(),
              ClipRect(child: media),
              if (widget.blur)
                const DecoratedBox(
                  decoration: BoxDecoration(color: Color(0x44141222)),
                ),
              // Salinan buram kuat khusus zona pudar (bukan video).
              if (widget.pudarBawah > 0 && !video)
                ClipRect(
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) {
                      final t = (widget.pudarBawah * 1.6).clamp(
                        0.0,
                        rect.height,
                      );
                      final awal = rect.height <= 0
                          ? 0.0
                          : (rect.height - t) / rect.height;
                      return LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: const [
                          Colors.transparent,
                          Colors.transparent,
                          Colors.black,
                        ],
                        stops: [0, awal, 1],
                      ).createShader(rect);
                    },
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                      child: _transformGambar(_media(salinanBuram: true), area),
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.10),
                      Colors.black.withValues(alpha: 0.28),
                      Colors.black.withValues(alpha: 0.48),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    }
    if (widget.pudarBawah > 0 &&
        (widget.url.isNotEmpty || widget.bytes != null)) {
      // Pudar tepi bawah jadi transparan dengan kurva halus Kotlin
      // (`pudarBawahAlfa`: alfa 1 → 0,78 → 0,34 → 0,08 → 0).
      isi = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) {
          final t = widget.pudarBawah.clamp(0.0, rect.height);
          final awal = rect.height <= 0 ? 0.0 : (rect.height - t) / rect.height;
          double pada(double f) => awal + (1 - awal) * f;
          return LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black,
              Colors.black,
              Colors.black.withValues(alpha: 0.78),
              Colors.black.withValues(alpha: 0.34),
              Colors.black.withValues(alpha: 0.08),
              Colors.transparent,
            ],
            stops: [0, awal, pada(0.35), pada(0.65), pada(0.88), 1],
          ).createShader(rect);
        },
        child: isi,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: isi,
    );
  }
}

/// Latar video MP4 tanpa suara, berulang (`LatarVideo` Kotlin): crop
/// memenuhi area, zoom scale (1..3), geser shift×ukuran area; skeleton
/// tampil sampai bingkai pertama siap.
class _VideoBackdrop extends StatefulWidget {
  const _VideoBackdrop({
    required this.url,
    this.filePath,
    required this.scale,
    required this.shiftX,
    required this.shiftY,
    required this.area,
    required this.onSiap,
  });
  final String url;
  final String? filePath;
  final double scale, shiftX, shiftY;
  final Size area;
  final VoidCallback onSiap;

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
    if (old.url != widget.url || old.filePath != widget.filePath) {
      _controller?.dispose();
      _controller = null;
      _siap = false;
      _mulai();
    }
  }

  Future<void> _mulai() async {
    try {
      final c = widget.filePath != null
          ? VideoPlayerController.file(File(widget.filePath!))
          : VideoPlayerController.networkUrl(Uri.parse(widget.url));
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
      widget.onSiap();
    } catch (_) {
      // Skeleton tetap tampil bila video gagal dimuat.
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
    if (!_siap || c == null) return const SizedBox.expand();
    final skala = widget.scale.clamp(1.0, 3.0);
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..translateByDouble(
          widget.shiftX * widget.area.width,
          widget.shiftY * widget.area.height,
          0,
          1,
        )
        ..scaleByDouble(skala, skala, 1, 1),
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: c.value.size.width > 0 ? c.value.size.width : 16,
          height: c.value.size.height > 0 ? c.value.size.height : 9,
          child: VideoPlayer(c),
        ),
      ),
    );
  }
}
