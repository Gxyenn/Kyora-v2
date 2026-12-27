import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../data/media_upload.dart';
import '../../data/models.dart' show headerGambarKyora;
import '../kyora_icons.dart';
import '../theme.dart';

/// Skeleton loading latar profil (`SkeletonLatar` Kotlin): dasar
/// kartu solid gaya foto + satu pita cahaya putih 8% selebar ±0,35 lebar area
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
    if (MediaQuery.disableAnimationsOf(context)) {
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
    color: kartuFotoDalam,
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
    this.radius = 32,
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
    final dasar =
        widget.fallback ??
        BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(K.accent.withValues(alpha: 0.38), K.latarAtas),
              Color.alphaBlend(K.accent.withValues(alpha: 0.14), K.latarBawah),
            ],
          ),
        );
    Widget isi;
    if (widget.url.isEmpty && widget.bytes == null && widget.filePath == null) {
      // Tanpa banner: ungu-navy berbintang gaya foto, bukan kaca polos.
      isi = DecoratedBox(
        decoration: dasar,
        child: const Stack(
          fit: StackFit.expand,
          children: [TaburBintangFoto(kerapatan: 34)],
        ),
      );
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

/* ------------------------------------------------------ bahasa gaya foto ----
   Token turunan K.* untuk area Profil & Sistem: kartu solid ungu-navy
   radius 28–32 tanpa border keras, tipografi besar, label kapital
   letter-spaced abu-ungu, CTA/tab pill ungu elektrik, oranye gift,
   emas VIP/rank. Semua warna diturunkan dari K.* supaya ikut fondasi
   tema (aksen + latar) tanpa menyentuh theme/komponen bersama. */

/// Radius kartu besar gaya foto.
const double radiusFoto = K.radiusKartuBesar;

/// Radius kartu dalam / baris lega gaya foto.
const double radiusFotoDalam = K.radiusKartu;

/// Permukaan kartu solid: latar atas disemburat aksen (ungu-navy).
const Color kartuFoto = K.permukaanKartu;

/// Permukaan kartu dalam yang sedikit lebih terang dari [kartuFoto].
const Color kartuFotoDalam = K.permukaanTinggi;

/// Permukaan paling lembut (chip idle, isian input).
const Color kartuFotoLembut = K.surfaceTint;

/// Abu-ungu untuk label kapital & teks sekunder gaya foto.
const Color mutedFoto = K.labelRedup;

/// Oranye gift: campuran emas + rose semantik K.
const Color oranyeGift = K.oranye;

/// Gradasi ungu elektrik CTA/tab aktif.
LinearGradient get gradasiFoto => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color.lerp(K.accent, Colors.white, 0.16)!,
    K.action,
    Color.lerp(K.action, Colors.black, 0.16)!,
  ],
);

/// Gradasi emas VIP/rank.
LinearGradient get gradasiEmasFoto => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [K.emasTerang, K.gold],
);

/// Gradasi oranye gift.
LinearGradient get gradasiGiftFoto => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [K.oranyeTerang, K.oranye],
);

/// Durasi gerak gaya foto (200–300 ms), nol bila reduced motion.
Duration durasiFoto(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 240);

/// Email tersamar untuk profil sendiri: `ab•••@gmail.com`.
String emailTersamarFoto(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return email;
  final nama = email.substring(0, at);
  final awal = nama.length <= 2 ? nama : nama.substring(0, 2);
  return '$awal•••${email.substring(at)}';
}

/// Press-scale 0,97 selama 220 ms; diam bila reduced motion.
class TekanFoto extends StatefulWidget {
  const TekanFoto({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.label,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? label;

  @override
  State<TekanFoto> createState() => _TekanFotoState();
}

class _TekanFotoState extends State<TekanFoto> {
  bool _tekan = false;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: widget.onTap != null,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _tekan = true),
        onTapCancel: () => setState(() => _tekan = false),
        onTapUp: (_) => setState(() => _tekan = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: _tekan && !diam ? 0.97 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Label kapital letter-spaced abu-ungu.
class LabelKapitalFoto extends StatelessWidget {
  const LabelKapitalFoto(this.teks, {super.key, this.warna, this.ukuran = 11});
  final String teks;
  final Color? warna;
  final double ukuran;

  @override
  Widget build(BuildContext context) => Text(
    teks.toUpperCase(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: warna ?? mutedFoto,
      fontSize: ukuran,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.6,
    ),
  );
}

/// Taburan bintang halus + semburat ungu untuk kartu hero/premium.
/// Deterministik (tanpa acak per frame), tidak menangkap sentuhan.
class TaburBintangFoto extends StatelessWidget {
  const TaburBintangFoto({super.key, this.kerapatan = 26});
  final int kerapatan;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: _PelukisBintangFoto(kerapatan),
      size: Size.infinite,
    ),
  );
}

class _PelukisBintangFoto extends CustomPainter {
  const _PelukisBintangFoto(this.jumlah);
  final int jumlah;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Semburat ungu elektrik di pojok atas.
    final semburat = Rect.fromCircle(
      center: Offset(size.width * 0.85, -size.height * 0.15),
      radius: size.width * 0.75,
    );
    canvas.drawCircle(
      semburat.center,
      semburat.width / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [K.accent.withValues(alpha: 0.30), Colors.transparent],
        ).createShader(semburat),
    );
    for (var i = 0; i < jumlah; i++) {
      // Posisi pseudo-acak stabil dari indeks (hash sederhana).
      final hx = ((i * 2654435761) % 1000) / 1000;
      final hy = ((i * 40503 + 12345) % 1000) / 1000;
      final r = 0.8 + (i % 3) * 0.55;
      final a = 0.18 + (i % 5) * 0.09;
      canvas.drawCircle(
        Offset(hx * size.width, hy * size.height),
        r,
        Paint()..color = Colors.white.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_PelukisBintangFoto old) => old.jumlah != jumlah;
}

/// Kartu solid gaya foto; [onTap] membuatnya press-scale.
class KartuFoto extends StatelessWidget {
  const KartuFoto({
    super.key,
    required this.child,
    this.padding,
    this.radius = radiusFoto,
    this.warna,
    this.gradasi,
    this.onTap,
    this.label,
    this.bintang = false,
  });
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? warna;
  final Gradient? gradasi;
  final VoidCallback? onTap;
  final String? label;

  /// Taburan bintang di belakang isi (kartu hero/premium).
  final bool bintang;

  @override
  Widget build(BuildContext context) {
    Widget isi = Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: BoxDecoration(
        color: gradasi == null ? (warna ?? kartuFoto) : null,
        gradient: gradasi,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: K.bayanganKartu,
      ),
      child: bintang
          ? Stack(
              children: [
                const Positioned.fill(child: TaburBintangFoto()),
                child,
              ],
            )
          : child,
    );
    if (onTap != null) {
      isi = TekanFoto(onTap: onTap, label: label, child: isi);
    }
    return isi;
  }
}

enum GayaTombolFoto { utama, putih, oranye, emas, lembut }

/// CTA pill besar gaya foto (tinggi 56, teks 15–16 w800).
class TombolPilFoto extends StatelessWidget {
  const TombolPilFoto({
    super.key,
    required this.label,
    required this.onTap,
    this.ikon,
    this.gaya = GayaTombolFoto.utama,
    this.tinggi = 56,
    this.memuat = false,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData? ikon;
  final GayaTombolFoto gaya;
  final double tinggi;
  final bool memuat;

  @override
  Widget build(BuildContext context) {
    final aktif = onTap != null && !memuat;
    final (Gradient? gradasi, Color? warna, Color teks) = switch (gaya) {
      GayaTombolFoto.utama => (gradasiFoto, null, Colors.white),
      GayaTombolFoto.putih => (null, Colors.white, K.latarBawah),
      GayaTombolFoto.oranye => (gradasiGiftFoto, null, Colors.white),
      GayaTombolFoto.emas => (gradasiEmasFoto, null, K.latarBawah),
      GayaTombolFoto.lembut => (null, kartuFotoDalam, K.text),
    };
    return TekanFoto(
      onTap: aktif ? onTap : null,
      label: label,
      child: AnimatedOpacity(
        opacity: aktif ? 1 : 0.55,
        duration: durasiFoto(context),
        child: Container(
          height: tinggi,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: warna,
            gradient: gradasi,
            borderRadius: BorderRadius.circular(50),
            boxShadow: gaya == GayaTombolFoto.utama && aktif
                ? K.bayanganAksen
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (memuat)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: teks,
                  ),
                )
              else ...[
                if (ikon != null) ...[
                  Icon(ikon, size: 20, color: teks),
                  const SizedBox(width: 9),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: teks,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol ikon bulat 52 gaya foto (pesan/gift/kembali).
class TombolIkonBulatFoto extends StatelessWidget {
  const TombolIkonBulatFoto({
    super.key,
    required this.ikon,
    required this.onTap,
    this.tooltip,
    this.gaya = GayaTombolFoto.lembut,
    this.ukuran = 52,
  });
  final IconData ikon;
  final VoidCallback? onTap;
  final String? tooltip;
  final GayaTombolFoto gaya;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final (Gradient? gradasi, Color? warna, Color teks) = switch (gaya) {
      GayaTombolFoto.utama => (gradasiFoto, null, Colors.white),
      GayaTombolFoto.putih => (null, Colors.white, K.latarBawah),
      GayaTombolFoto.oranye => (gradasiGiftFoto, null, Colors.white),
      GayaTombolFoto.emas => (gradasiEmasFoto, null, K.latarBawah),
      GayaTombolFoto.lembut => (null, kartuFotoDalam, K.text),
    };
    final tombol = TekanFoto(
      onTap: onTap,
      label: tooltip,
      child: Container(
        width: ukuran,
        height: ukuran,
        decoration: BoxDecoration(
          color: warna,
          gradient: gradasi,
          shape: BoxShape.circle,
        ),
        child: Icon(ikon, size: 22, color: teks),
      ),
    );
    return tooltip == null ? tombol : Tooltip(message: tooltip!, child: tombol);
  }
}

/// Chip Premium gradasi ungu (pojok kartu hero).
class ChipPremiumFoto extends StatelessWidget {
  const ChipPremiumFoto({super.key, this.teks = 'PREMIUM'});
  final String teks;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      gradient: gradasiFoto,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(KyoraIcons.star, size: 13, color: K.gold),
        const SizedBox(width: 5),
        Text(
          teks,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
      ],
    ),
  );
}

/// Lencana rank pill emas di bawah avatar.
class PillRankFoto extends StatelessWidget {
  const PillRankFoto({super.key, required this.teks, this.ikon});
  final String teks;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      gradient: gradasiEmasFoto,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ikon != null) ...[
          Icon(ikon, size: 13, color: K.latarBawah),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            teks.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: K.latarBawah,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Header besar gaya foto: tombol kembali bulat + judul 28 w800.
class HeaderFoto extends StatelessWidget {
  const HeaderFoto({
    super.key,
    required this.judul,
    this.subjudul,
    this.onKembali,
    this.aksi = const [],
  });
  final String judul;
  final String? subjudul;
  final VoidCallback? onKembali;
  final List<Widget> aksi;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (onKembali != null) ...[
          TombolIkonBulatFoto(
            ikon: KyoraIcons.arrowBack,
            tooltip: 'Kembali',
            ukuran: 46,
            onTap: onKembali,
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  judul,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    height: 1.1,
                  ),
                ),
              ),
              if (subjudul != null)
                Text(
                  subjudul!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: mutedFoto, fontSize: 13.5),
                ),
            ],
          ),
        ),
        ...aksi,
      ],
    ),
  );
}

/// Tab pill gaya foto: wadah solid, aktif gradasi ungu elektrik.
class TabPilFoto extends StatelessWidget {
  const TabPilFoto({
    super.key,
    required this.label,
    required this.aktif,
    required this.onPilih,
  });
  final List<String> label;
  final int aktif;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: kartuFoto,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      children: [
        for (var i = 0; i < label.length; i++)
          Expanded(
            child: TekanFoto(
              onTap: () => onPilih(i),
              label: label[i],
              child: AnimatedContainer(
                duration: durasiFoto(context),
                curve: Curves.easeOutCubic,
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: aktif == i ? gradasiFoto : null,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  label[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: aktif == i ? Colors.white : mutedFoto,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Dekorasi input pill/radius besar gaya foto (solid, tanpa border keras).
InputDecoration dekorasiInputFoto({
  String? label,
  String? petunjuk,
  IconData? ikon,
  String? bantuan,
  String? galat,
  Widget? akhiran,
  String? awalanTeks,
  bool tanpaPenghitung = false,
}) {
  OutlineInputBorder garis(Color warna, [double lebar = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: lebar <= 0
            ? BorderSide.none
            : BorderSide(color: warna, width: lebar),
      );
  return InputDecoration(
    labelText: label,
    hintText: petunjuk,
    helperText: bantuan,
    counterText: tanpaPenghitung ? '' : null,
    prefixText: awalanTeks,
    prefixStyle: TextStyle(color: mutedFoto, fontSize: 14.5),
    helperMaxLines: 2,
    errorText: galat,
    errorMaxLines: 3,
    filled: true,
    fillColor: kartuFotoDalam,
    prefixIcon: ikon == null ? null : Icon(ikon, size: 20, color: mutedFoto),
    suffixIcon: akhiran,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    hintStyle: TextStyle(color: mutedFoto, fontSize: 14.5),
    labelStyle: TextStyle(color: mutedFoto, fontSize: 14),
    helperStyle: TextStyle(color: mutedFoto, fontSize: 12),
    border: garis(Colors.transparent, 0),
    enabledBorder: garis(Colors.transparent, 0),
    focusedBorder: garis(K.accent.withValues(alpha: 0.65), 1.6),
    errorBorder: garis(K.rose.withValues(alpha: 0.7), 1.4),
    focusedErrorBorder: garis(K.rose, 1.6),
  );
}
