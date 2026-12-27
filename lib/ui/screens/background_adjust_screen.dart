import 'dart:ui';

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Hasil pengaturan posisi, zoom, dan blur banner profil.
class BackgroundAdjustResult {
  const BackgroundAdjustResult({
    required this.scale,
    required this.shiftX,
    required this.shiftY,
    required this.blur,
  });

  final double scale, shiftX, shiftY;
  final bool blur;
}

/// Layar atur posisi & zoom banner profil — paritas dengan `BackgroundAdjustScreen.kt` Kotlin.
class BackgroundAdjustScreen extends StatefulWidget {
  const BackgroundAdjustScreen({
    super.key,
    required this.imageUrl,
    required this.initialScale,
    required this.initialShiftX,
    required this.initialShiftY,
    required this.initialBlur,
  });

  final String imageUrl;
  final double initialScale, initialShiftX, initialShiftY;
  final bool initialBlur;

  @override
  State<BackgroundAdjustScreen> createState() => _BackgroundAdjustScreenState();
}

class _BackgroundAdjustScreenState extends State<BackgroundAdjustScreen> {
  late double _scale = widget.initialScale.clamp(1.0, 3.0);
  late double _shiftX = widget.initialShiftX.clamp(-0.5, 0.5);
  late double _shiftY = widget.initialShiftY.clamp(-0.5, 0.5);
  late bool _blur = widget.initialBlur;

  void _reset() => setState(() {
    _scale = 1.0;
    _shiftX = 0.0;
    _shiftY = 0.0;
    _blur = false;
  });

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            pad,
            8,
            pad,
            K.ruangBawahAman + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: K.lebarMaksPengaturan,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        KyoraTombolIkon(
                          ikon: KyoraIcons.arrowBack,
                          label: 'Kembali',
                          ukuran: 44,
                          ukuranIkon: 20,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Atur posisi banner',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KyoraTeks.headline,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(K.radiusKartu),
                      child: AspectRatio(
                        aspectRatio: 16 / 7,
                        child: ColoredBox(
                          color: K.surface2,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..translateByDouble(
                                    _shiftX * 160,
                                    _shiftY * 120,
                                    0,
                                    1,
                                  )
                                  ..scaleByDouble(_scale, _scale, _scale, 1),
                                child: Image.network(
                                  widget.imageUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Center(
                                    child: Icon(
                                      KyoraIcons.brokenImage,
                                      size: 28,
                                      color: K.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                              if (_blur)
                                BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: 8,
                                    sigmaY: 8,
                                  ),
                                  child: const ColoredBox(
                                    color: Color(0x22000000),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Text('Penyesuaian', style: KyoraTeks.labelGrup),
                    ),
                    KyoraSurface(
                      level: KyoraSurfaceLevel.surface1,
                      borderRadius: BorderRadius.circular(K.radiusBaris),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _slider(
                            'Perbesar',
                            '${_scale.toStringAsFixed(2)}x',
                            _scale,
                            1.0,
                            3.0,
                            (v) => setState(() => _scale = v),
                          ),
                          _slider(
                            'Geser horizontal',
                            null,
                            _shiftX,
                            -0.5,
                            0.5,
                            (v) => setState(() => _shiftX = v),
                          ),
                          _slider(
                            'Geser vertikal',
                            null,
                            _shiftY,
                            -0.5,
                            0.5,
                            (v) => setState(() => _shiftY = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    KyoraListGroup(
                      baris: [
                        KyoraListRow(
                          judul: 'Efek buram halus',
                          ikon: KyoraIcons.image,
                          jenis: KyoraJenisBaris.sakelar,
                          sakelar: _blur,
                          onSakelar: (v) => setState(() => _blur = v),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: KyoraTombol(
                            label: 'Reset',
                            jenis: KyoraJenisTombol.sekunder,
                            lebarPenuh: true,
                            onTap: _reset,
                          ),
                        ),
                        Expanded(
                          child: KyoraTombol(
                            label: 'Terapkan',
                            lebarPenuh: true,
                            onTap: () => Navigator.of(context).pop(
                              BackgroundAdjustResult(
                                scale: _scale,
                                shiftX: _shiftX,
                                shiftY: _shiftY,
                                blur: _blur,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    String? nilai,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(label, style: KyoraTeks.judulBaris)),
          if (nilai != null)
            Text(
              nilai,
              style: KyoraTeks.angka.copyWith(color: K.textSecondary),
            ),
        ],
      ),
      Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        onChanged: onChanged,
      ),
    ],
  );
}
