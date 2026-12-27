import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/profile_backdrop.dart';

/// Hasil pengaturan ukuran & posisi background GIF/MP4.
class BackgroundAdjustResult {
  const BackgroundAdjustResult({
    required this.scale,
    required this.shiftX,
    required this.shiftY,
  });

  final double scale, shiftX, shiftY;
}

/// Layar atur tampilan background GIF/MP4 — port
/// `BackgroundAdjustScreen.kt` Kotlin. GIF/video tidak dipotong agar
/// animasinya utuh; ukurannya diatur lewat cubit (zoom 1–3×) + geser
/// (pecahan lebar/tinggi pratinjau, −0,5..0,5). Nilainya disimpan
/// bersama profil dan diterapkan di semua kartu profil.
class BackgroundAdjustScreen extends StatefulWidget {
  const BackgroundAdjustScreen({
    super.key,
    this.url = '',
    this.bytes,
    this.filePath,
    required this.type,
    required this.initialScale,
    required this.initialShiftX,
    required this.initialShiftY,
  });

  /// Media yang sudah terunggah/terpasang.
  final String url;

  /// GIF lokal yang belum diunggah.
  final Uint8List? bytes;

  /// Video lokal yang belum diunggah.
  final String? filePath;

  /// `gif` atau `video`.
  final String type;
  final double initialScale, initialShiftX, initialShiftY;

  @override
  State<BackgroundAdjustScreen> createState() => _BackgroundAdjustScreenState();
}

class _BackgroundAdjustScreenState extends State<BackgroundAdjustScreen> {
  late double _skala = widget.initialScale.clamp(1.0, 3.0);
  late Offset _geser = Offset(
    widget.initialShiftX.clamp(-0.5, 0.5),
    widget.initialShiftY.clamp(-0.5, 0.5),
  );
  double _skalaAwal = 1;
  Offset _geserAwal = Offset.zero;
  Offset _fokalAwal = Offset.zero;
  Size _ukuranPratinjau = const Size(1, 1);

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
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(KyoraIcons.arrowBack, color: K.text),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Atur Tampilan',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.type == 'video'
                              ? 'Video tanpa suara, diputar berulang'
                              : 'GIF beranimasi',
                          style: const TextStyle(color: K.muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, batas) {
                        _ukuranPratinjau = Size(
                          batas.maxWidth,
                          batas.maxWidth / (16 / 9),
                        );
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onScaleStart: (d) {
                            _skalaAwal = _skala;
                            _geserAwal = _geser;
                            _fokalAwal = d.focalPoint;
                          },
                          onScaleUpdate: (d) => setState(() {
                            _skala = (_skalaAwal * d.scale).clamp(1.0, 3.0);
                            // Geser dalam pecahan lebar/tinggi pratinjau
                            // supaya konsisten di ukuran layar apa pun.
                            final pan = d.focalPoint - _fokalAwal;
                            _geser = Offset(
                              (_geserAwal.dx + pan.dx / _ukuranPratinjau.width)
                                  .clamp(-0.5, 0.5),
                              (_geserAwal.dy + pan.dy / _ukuranPratinjau.height)
                                  .clamp(-0.5, 0.5),
                            );
                          }),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: ProfileBackdrop(
                              url: widget.url,
                              bytes: widget.bytes,
                              filePath: widget.filePath,
                              blur: false,
                              type: widget.type,
                              scale: _skala,
                              shiftX: _geser.dx,
                              shiftY: _geser.dy,
                              radius: 22,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Cubit untuk memperbesar, geser untuk memposisikan. '
                      'Hasilnya tampil persis seperti di kartu profil.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: K.muted,
                        fontSize: 11,
                        height: 16 / 11,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Zoom ${(_skala * 100).toInt()}%',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: K.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text(
                      'Batal',
                      style: TextStyle(color: K.muted, fontSize: 13),
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(
                        BackgroundAdjustResult(
                          scale: _skala,
                          shiftX: _geser.dx,
                          shiftY: _geser.dy,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: K.aksiIsi,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Row(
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
                              'Gunakan',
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
