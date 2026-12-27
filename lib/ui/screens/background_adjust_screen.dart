import 'dart:ui';

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';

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
      appBar: AppBar(
        title: const Text('Atur posisi banner'),
        actions: [
          TextButton(onPressed: _reset, child: const Text('Reset')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(
              BackgroundAdjustResult(
                scale: _scale,
                shiftX: _shiftX,
                shiftY: _shiftY,
                blur: _blur,
              ),
            ),
            child: const Text(
              'Terapkan',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            pad,
            16,
            pad,
            K.ruangBawahAman + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(K.radiusKartu),
              child: AspectRatio(
                aspectRatio: 16 / 7,
                child: ColoredBox(
                  color: K.surface,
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
                              color: K.accent,
                            ),
                          ),
                        ),
                      ),
                      if (_blur)
                        BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                          child: const ColoredBox(color: Color(0x22000000)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: K.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _slider(
                    'Perbesar (${_scale.toStringAsFixed(2)}x)',
                    _scale,
                    1.0,
                    3.0,
                    (v) => setState(() => _scale = v),
                  ),
                  _slider(
                    'Geser horizontal',
                    _shiftX,
                    -0.5,
                    0.5,
                    (v) => setState(() => _shiftX = v),
                  ),
                  _slider(
                    'Geser vertikal',
                    _shiftY,
                    -0.5,
                    0.5,
                    (v) => setState(() => _shiftY = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(
                      KyoraIcons.image,
                      color: K.accent,
                      size: 20,
                    ),
                    title: const Text(
                      'Efek buram halus',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    value: _blur,
                    onChanged: (v) => setState(() => _blur = v),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: K.text,
        ),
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
