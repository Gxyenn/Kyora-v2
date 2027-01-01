import 'package:flutter/material.dart';

/// Tombol Lewati Intro/Outro gaya player hitam-putih: pil putih teks
/// hitam, tanpa border, tanpa warna aksen. Muncul/hilang halus.
class TombolSkip extends StatelessWidget {
  const TombolSkip({super.key, required this.label, required this.onTap});
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tanpaAnimasi = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: tanpaAnimasi
          ? Duration.zero
          : const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(.12, 0),
            end: Offset.zero,
          ).animate(anim),
          child: child,
        ),
      ),
      child: label == null
          ? const SizedBox.shrink(key: ValueKey('skip-kosong'))
          : Material(
              key: ValueKey(label),
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label!,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.skip_next_rounded,
                        color: Colors.black,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
