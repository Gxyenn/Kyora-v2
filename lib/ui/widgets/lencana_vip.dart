import 'package:flutter/material.dart';

import '../theme.dart';

/// Penanda VIP: pil mahkota + teks VIP. Warnanya turunan aksen mode aktif
/// (gradasi aksen terang ke aksen pekat), jadi ganti mode ikut berubah
/// halus — bukan biru mati.
class LencanaVip extends StatelessWidget {
  const LencanaVip({super.key, this.besar = false});

  /// Varian lebih besar untuk banner/kartu, bukan pil kecil di profil.
  final bool besar;

  @override
  Widget build(BuildContext context) {
    final ikon = besar ? 18.0 : 14.0;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: besar ? 16 : 12,
        vertical: besar ? 10 : 7,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(K.accent, Colors.white, .18)!,
            K.action,
          ],
        ),
        borderRadius: BorderRadius.circular(50),
        boxShadow: [
          BoxShadow(
            color: K.action.withValues(alpha: .35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.workspace_premium_rounded,
            size: ikon,
            color: Colors.white,
          ),
          SizedBox(width: besar ? 7 : 5),
          Text(
            'VIP',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: Colors.white,
              fontSize: besar ? 15 : 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
