import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../theme.dart';

/// Warna halaman detail yang diambil dari poster.
@immutable
class WarnaPoster {
  const WarnaPoster({required this.dasar, required this.aksen});

  /// Turunan satu warna dominan: [dasar] gelap untuk latar, [aksen] terang
  /// supaya tetap terbaca di atasnya.
  factory WarnaPoster.dari(Color warna) {
    final hsl = HSLColor.fromColor(warna);
    // Poster hitam putih tetap netral, jangan dipaksa berwarna.
    final netral = hsl.saturation < .12;
    return WarnaPoster(
      dasar: hsl
          .withSaturation(netral ? hsl.saturation : hsl.saturation.clamp(.24, .44))
          .withLightness(.15)
          .toColor(),
      aksen: hsl
          .withSaturation(netral ? hsl.saturation : hsl.saturation.clamp(.5, .8))
          .withLightness(.72)
          .toColor(),
    );
  }

  static const bawaan = WarnaPoster(
    dasar: K.latarAtas,
    aksen: Color(0xFFD8D4E4),
  );

  final Color dasar, aksen;
}

/// Warna dominan dari piksel RGBA. Piksel pekat berbobot lebih besar; piksel
/// nyaris hitam, putih, atau abu tidak ikut memilih rona.
Color? warnaDominan(Uint8List rgba) {
  const jumlahRona = 18;
  final bobot = List<double>.filled(jumlahRona, 0);
  final r = List<double>.filled(jumlahRona, 0);
  final g = List<double>.filled(jumlahRona, 0);
  final b = List<double>.filled(jumlahRona, 0);
  var abu = 0.0;
  var banyak = 0;
  var berwarna = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue;
    final warna = Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]);
    final hsv = HSVColor.fromColor(warna);
    abu += hsv.value;
    banyak++;
    if (hsv.saturation < .2 || hsv.value < .2) continue;
    berwarna++;
    final n = (hsv.hue / (360 / jumlahRona)).floor() % jumlahRona;
    final w = hsv.saturation * hsv.value;
    bobot[n] += w;
    r[n] += rgba[i] * w;
    g[n] += rgba[i + 1] * w;
    b[n] += rgba[i + 2] * w;
  }
  if (banyak == 0) return null;
  if (berwarna < banyak * .05) {
    final v = (abu / banyak * 255).round().clamp(0, 255);
    return Color.fromARGB(255, v, v, v);
  }
  var n = 0;
  for (var i = 1; i < jumlahRona; i++) {
    if (bobot[i] > bobot[n]) n = i;
  }
  return Color.fromARGB(
    255,
    (r[n] / bobot[n]).round(),
    (g[n] / bobot[n]).round(),
    (b[n] / bobot[n]).round(),
  );
}

/// Unduh poster berukuran kecil lalu ambil warnanya. Null bila gagal.
Future<WarnaPoster?> muatWarnaPoster(String url) async {
  if (url.isEmpty) return null;
  final hasil = Completer<ImageInfo?>();
  final aliran = ResizeImage(
    CachedNetworkImageProvider(url, headers: headerGambarKyora),
    width: 48,
  ).resolve(ImageConfiguration.empty);
  final pendengar = ImageStreamListener(
    (info, _) {
      if (!hasil.isCompleted) {
        hasil.complete(info);
      } else {
        info.dispose();
      }
    },
    onError: (_, _) {
      if (!hasil.isCompleted) hasil.complete(null);
    },
  );
  aliran.addListener(pendengar);
  final info = await hasil.future;
  aliran.removeListener(pendengar);
  if (info == null) return null;
  try {
    final data = await info.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (data == null) return null;
    final warna = warnaDominan(data.buffer.asUint8List());
    return warna == null ? null : WarnaPoster.dari(warna);
  } catch (_) {
    // Warna hanya hiasan; halaman tetap memakai warna bawaan.
    return null;
  } finally {
    info.dispose();
  }
}

/// Poster yang diburamkan kuat di 40% atas layar, dilapisi warna dominannya
/// lalu memudar; 60% di bawahnya latar asli Kyora.
///
/// Anti garis/banding: dekode poster tidak terlalu kecil (baris piksel
/// hasil upscale terlihat sebagai garis horizontal), blur kuat, gradasi
/// lapisan dibuat bertahap banyak titik, dan ditambah grain sangat tipis
/// sebagai dither supaya transisi warna gelap tidak patah bertingkat.
class LatarPoster extends StatelessWidget {
  const LatarPoster({super.key, required this.poster, required this.warna});
  final String poster;
  final WarnaPoster warna;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: FractionallySizedBox(
      widthFactor: 1,
      heightFactor: .4,
      child: RepaintBoundary(
        // Tepi bawah dipudarkan sampai tembus ke latar Kyora.
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, .6, 1],
            colors: [Colors.white, Colors.white, Colors.transparent],
          ).createShader(r),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: warna.dasar),
              if (poster.isNotEmpty)
                ClipRect(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: 64,
                      sigmaY: 64,
                      tileMode: TileMode.clamp,
                    ),
                    // Dekode 256: cukup kecil untuk GPU, tapi baris
                    // pikselnya tidak lagi terlihat sebagai garis
                    // setelah dibentangkan selebar layar.
                    child: Image(
                      image: ResizeImage(
                        CachedNetworkImageProvider(
                          poster,
                          headers: headerGambarKyora,
                        ),
                        width: 256,
                      ),
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // Banyak titik antara: transisi alpha mulus,
                    // tidak patah jadi garis-garis bertingkat.
                    stops: const [0, .25, .5, .75, 1],
                    colors: [
                      warna.dasar.withValues(alpha: .52),
                      warna.dasar.withValues(alpha: .62),
                      warna.dasar.withValues(alpha: .72),
                      warna.dasar.withValues(alpha: .8),
                      warna.dasar.withValues(alpha: .86),
                    ],
                  ),
                ),
              ),
              const Positioned.fill(
                child: CustomPaint(painter: _GrainLatar()),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Grain dither sangat tipis di atas latar poster: titik acak
/// deterministik beralpha rendah memecah banding gradasi gelap
/// tanpa terlihat sebagai tekstur kasar.
class _GrainLatar extends CustomPainter {
  const _GrainLatar();

  @override
  void paint(Canvas canvas, Size size) {
    // Benih tetap: pola sama tiap frame, tidak berkedip saat scroll.
    var benih = 0x2F6E2B1;
    double acak() {
      benih = (benih * 1103515245 + 12345) & 0x7FFFFFFF;
      return benih / 0x7FFFFFFF;
    }

    final terang = Paint()..color = Colors.white.withValues(alpha: .028);
    final gelap = Paint()..color = Colors.black.withValues(alpha: .032);
    final jumlah = (size.width * size.height / 600).round().clamp(300, 2200);
    for (var i = 0; i < jumlah; i++) {
      final titik = Offset(acak() * size.width, acak() * size.height);
      canvas.drawCircle(titik, .6, i.isEven ? terang : gelap);
    }
  }

  @override
  bool shouldRepaint(_GrainLatar old) => false;
}
