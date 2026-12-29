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
          .withSaturation(
            netral ? hsl.saturation : hsl.saturation.clamp(.24, .44),
          )
          .withLightness(.15)
          .toColor(),
      aksen: hsl
          .withSaturation(
            netral ? hsl.saturation : hsl.saturation.clamp(.5, .8),
          )
          .withLightness(.72)
          .toColor(),
    );
  }

  static WarnaPoster get bawaan => WarnaPoster(
    dasar: K.latarAtas,
    aksen: const Color(0xFFD8D4E4),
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

/// Latar atas halaman detail: gradasi warna poster yang melebur ke latar
/// Kyora, ditambah grain sangat tipis sebagai dither supaya transisi warna
/// gelap tidak patah bertingkat.
class LatarPoster extends StatelessWidget {
  const LatarPoster({super.key, required this.warna});
  final WarnaPoster warna;

  @override
  Widget build(BuildContext context) {
    final atas = Color.lerp(warna.dasar, warna.aksen, .14)!;
    return Align(
      alignment: Alignment.topCenter,
      child: FractionallySizedBox(
        widthFactor: 1,
        heightFactor: .55,
        child: RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Gradasi polos warna poster: tanpa gambar yang diburamkan,
              // jadi tidak ada garis tarikan piksel di latar.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .25, .5, .75, 1],
                    // Memudar ke transparan supaya menyatu dengan latar app.
                    colors: [
                      for (final a in const [1.0, .84, .5, .16, 0.0])
                        atas.withValues(alpha: a),
                    ],
                  ),
                ),
              ),
              const CustomPaint(painter: _GrainLatar()),
            ],
          ),
        ),
      ),
    );
  }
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
