import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../kyora_icons.dart';
import '../theme.dart';

/// Layar atur foto/background — port `AvatarCropScreen.kt` +
/// `BackgroundCropScreen.kt` Kotlin.
///
/// [lingkaran] = foto profil: pratinjau lingkaran (radius 0,34 sisi
/// terpendek kanvas), hasil persegi 512px. Selain itu background: bingkai
/// persegi panjang dengan pilihan rasio 16:9 / 4:3 / 1:1, hasil maks
/// 1600px lebar. Cubit untuk memperbesar (1–6×), geser untuk
/// memposisikan; tombol ceklis memotong bagian di dalam bingkai dan
/// mengembalikan bytes-nya (unggah baru terjadi saat Simpan di Edit
/// Profil, persis Kotlin).
class ImageCropScreen extends StatefulWidget {
  const ImageCropScreen({
    super.key,
    required this.bytes,
    required this.judul,
    required this.labelGunakan,
    this.lingkaran = false,
  });
  final Uint8List bytes;
  final String judul;
  final String labelGunakan;
  final bool lingkaran;

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

const _rasioPilihan = <(String, double)>[
  ('16:9', 16 / 9),
  ('4:3', 4 / 3),
  ('1:1', 1),
];

class _ImageCropScreenState extends State<ImageCropScreen> {
  final GlobalKey _kanvas = GlobalKey();
  Size? _ukuranGambar;
  double _rasio = 16 / 9;
  double _skala = 1;
  Offset _geser = Offset.zero;
  double _skalaAwal = 1;
  Offset _geserAwal = Offset.zero;
  Offset _fokalAwal = Offset.zero;
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    ui.decodeImageFromList(widget.bytes, (gambar) {
      if (mounted) {
        setState(
          () => _ukuranGambar = Size(
            gambar.width.toDouble(),
            gambar.height.toDouble(),
          ),
        );
      }
      gambar.dispose();
    });
  }

  /// Ukuran bingkai potong di kanvas [area] (`frameSize`/`radiusLingkaran`
  /// Kotlin).
  Size _bingkai(Size area) {
    if (widget.lingkaran) {
      final d = math.min(area.width, area.height) * 0.68;
      return Size(d, d);
    }
    var fw = area.width * 0.92;
    var fh = fw / _rasio;
    final maksH = area.height * 0.72;
    if (fh > maksH) {
      fh = maksH;
      fw = fh * _rasio;
    }
    return Size(fw, fh);
  }

  /// Ukuran dasar gambar: memuati bingkai (cover), sama seperti Kotlin.
  Size _dasar(Size bingkai) {
    final g = _ukuranGambar;
    if (g == null || g.height == 0) return bingkai;
    final r = g.width / g.height;
    if (widget.lingkaran) {
      final d = bingkai.width;
      return r >= 1 ? Size(d * r, d) : Size(d, d / r);
    }
    return r >= _rasio
        ? Size(bingkai.height * r, bingkai.height)
        : Size(bingkai.width, bingkai.width / r);
  }

  Future<void> _potong() async {
    if (_sibuk || _ukuranGambar == null) return;
    setState(() => _sibuk = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final objek = _kanvas.currentContext?.findRenderObject();
      if (objek is! RenderRepaintBoundary) {
        throw StateError('Area potong belum siap.');
      }
      // Tangkap kanvas pada resolusi cukup untuk output (512 / maks 1600).
      final area = objek.size;
      final bingkai = _bingkai(area);
      final targetLebar = widget.lingkaran ? 512.0 : 1600.0;
      final rasioPiksel = (targetLebar / bingkai.width).clamp(1.0, 4.0);
      final tangkapan = await objek.toImage(pixelRatio: rasioPiksel);
      final kiri = (area.width - bingkai.width) / 2 * rasioPiksel;
      final atas = (area.height - bingkai.height) / 2 * rasioPiksel;
      final sumber = Rect.fromLTWH(
        kiri,
        atas,
        bingkai.width * rasioPiksel,
        bingkai.height * rasioPiksel,
      );
      final keluarLebar = widget.lingkaran
          ? 512
          : math.min(1600, sumber.width.round());
      final keluarTinggi = widget.lingkaran
          ? 512
          : math.max(1, (keluarLebar / _rasio).round());
      final perekam = ui.PictureRecorder();
      final kanvas = Canvas(perekam);
      kanvas.drawImageRect(
        tangkapan,
        sumber,
        Rect.fromLTWH(0, 0, keluarLebar.toDouble(), keluarTinggi.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final hasil = await perekam.endRecording().toImage(
        keluarLebar,
        keluarTinggi,
      );
      tangkapan.dispose();
      final data = await hasil.toByteData(format: ui.ImageByteFormat.png);
      hasil.dispose();
      final bytes = data?.buffer.asUint8List();
      if (bytes == null || bytes.isEmpty) {
        throw StateError('Gagal membaca hasil potongan.');
      }
      if (mounted) Navigator.of(context).pop<Uint8List>(bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sibuk = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memotong gambar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: K.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: _sibuk
                        ? null
                        : () => Navigator.of(context).maybePop(),
                    icon: const Icon(KyoraIcons.arrowBack, color: K.text),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.judul,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          'Cubit untuk memperbesar, geser untuk memposisikan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: K.muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, batas) {
                  final area = Size(batas.maxWidth, batas.maxHeight);
                  final bingkai = _bingkai(area);
                  final dasar = _dasar(bingkai);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: (d) {
                      _skalaAwal = _skala;
                      _geserAwal = _geser;
                      _fokalAwal = d.focalPoint;
                    },
                    onScaleUpdate: (d) => setState(() {
                      _skala = (_skalaAwal * d.scale).clamp(1.0, 6.0);
                      // Geser dibatasi supaya bingkai selalu tertutup
                      // gambar (Kotlin menjepit rect sumber ke tepi).
                      final maksX = math.max(
                        0.0,
                        (dasar.width * _skala - bingkai.width) / 2,
                      );
                      final maksY = math.max(
                        0.0,
                        (dasar.height * _skala - bingkai.height) / 2,
                      );
                      final mentah = _geserAwal + (d.focalPoint - _fokalAwal);
                      _geser = Offset(
                        mentah.dx.clamp(-maksX, maksX),
                        mentah.dy.clamp(-maksY, maksY),
                      );
                    }),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          key: _kanvas,
                          child: ColoredBox(
                            color: K.background,
                            child: Center(
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..translateByDouble(
                                    _geser.dx,
                                    _geser.dy,
                                    0,
                                    1,
                                  )
                                  ..scaleByDouble(_skala, _skala, 1, 1),
                                child: Image.memory(
                                  widget.bytes,
                                  width: dasar.width,
                                  height: dasar.height,
                                  fit: BoxFit.fill,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Topeng gelap + garis bingkai di atas gambar.
                        IgnorePointer(
                          child: CustomPaint(
                            painter: _PelukisTopeng(
                              bingkai: bingkai,
                              lingkaran: widget.lingkaran,
                            ),
                            size: Size.infinite,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (!widget.lingkaran)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    const Text(
                      'Ukuran',
                      style: TextStyle(
                        color: K.muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final (label, rasio) in _rasioPilihan) ...[
                      GestureDetector(
                        onTap: () => setState(() => _rasio = rasio),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            gradient: _rasio == rasio ? K.primaryBrush : null,
                            color: _rasio == rasio ? null : K.secondary,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: _rasio == rasio ? Colors.white : K.muted,
                              fontSize: 11,
                              fontWeight: _rasio == rasio
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _sibuk
                        ? null
                        : () => Navigator.of(context).maybePop(),
                    child: const Text(
                      'Batal',
                      style: TextStyle(color: K.muted, fontSize: 13),
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: FilledButton(
                      onPressed: _sibuk || _ukuranGambar == null
                          ? null
                          : _potong,
                      style: FilledButton.styleFrom(
                        backgroundColor: K.aksiIsi,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _sibuk
                          ? const Text(
                              'Memotong…',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  KyoraIcons.checkCircle,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    widget.labelGunakan,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Topeng gelap 70% di luar bingkai + garis putih 90% 2dp (`Canvas` di
/// layar potong Kotlin).
class _PelukisTopeng extends CustomPainter {
  const _PelukisTopeng({required this.bingkai, required this.lingkaran});
  final Size bingkai;
  final bool lingkaran;

  @override
  void paint(Canvas canvas, Size size) {
    final tengah = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCenter(
      center: tengah,
      width: bingkai.width,
      height: bingkai.height,
    );
    final luar = Path()
      ..addRect(Offset.zero & size)
      ..addPath(
        lingkaran ? (Path()..addOval(rect)) : (Path()..addRect(rect)),
        Offset.zero,
      )
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(luar, Paint()..color = const Color(0xB3000000));
    final garis = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    if (lingkaran) {
      canvas.drawCircle(tengah, bingkai.width / 2, garis);
    } else {
      canvas.drawRect(rect, garis);
    }
  }

  @override
  bool shouldRepaint(_PelukisTopeng old) =>
      old.bingkai != bingkai || old.lingkaran != lingkaran;
}
