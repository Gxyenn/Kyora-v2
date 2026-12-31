import 'package:flutter/material.dart';

/// Cahaya soft Kyora: semburat warna radial halus di belakang [child],
/// misalnya ikon atau kartu, mengikuti warna ikon/aksen bagiannya.
///
/// Satu bahasa cahaya untuk semua permukaan: gradasi statis beralpha
/// rendah, tanpa blur dan tanpa animasi berjalan, jadi sangat ringan
/// dan tidak perlu dimatikan Mode Ringan. Ukuran dan letak [child]
/// tidak berubah; cahaya hanya meluber sejauh [sebaran] ke sekeliling
/// dan tidak menangkap sentuhan. Luberan bisa terpotong leluhur yang
/// meng-clip (kartu, gulir), jadi pilih [sebaran] yang muat di ruang
/// kosong sekitar [child] bila cahayanya harus utuh.
class CahayaSoft extends StatelessWidget {
  const CahayaSoft({
    super.key,
    required this.warna,
    required this.child,
    this.intensitas = 1,
    this.sebaran = 18,
    this.posisi = Alignment.center,
  }) : assert(intensitas >= 0),
       assert(sebaran >= 0);

  /// Warna cahaya, biasanya warna ikon/aksen bagian itu.
  final Color warna;

  /// Kekuatan cahaya: 1 bawaan tenang, di bawahnya lebih samar,
  /// di atasnya (maksimal sekitar 1,2) lebih terasa.
  final double intensitas;

  /// Jarak luberan cahaya keluar dari tepi [child], dalam dp.
  final double sebaran;

  /// Titik terterang cahaya. Bawaan di tengah [child]; geser ke kiri
  /// untuk kartu lebar supaya cahaya berkumpul di ikonnya lalu memudar
  /// ke kanan, misalnya `Alignment(-.72, 0)`.
  final Alignment posisi;

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    // Passthrough: batas ukuran diteruskan apa adanya ke child, jadi
    // membungkus kartu/ikon tidak mengubah layout sama sekali.
    fit: StackFit.passthrough,
    clipBehavior: Clip.none,
    children: [
      Positioned(
        left: -sebaran,
        top: -sebaran,
        right: -sebaran,
        bottom: -sebaran,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _PelukisCahayaSoft(
                  warna: warna,
                  intensitas: intensitas.clamp(0.0, 1.2),
                  posisi: posisi,
                ),
              ),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

/// Menggambar satu elips radial: terterang di [posisi], memudar halus
/// sampai hilang di tepi. Satu gambar statis, tanpa blur.
class _PelukisCahayaSoft extends CustomPainter {
  const _PelukisCahayaSoft({
    required this.warna,
    required this.intensitas,
    required this.posisi,
  });

  final Color warna;
  final double intensitas;
  final Alignment posisi;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || intensitas <= 0) return;
    final puncak = .30 * intensitas * warna.a;
    final gradasi = RadialGradient(
      colors: [
        warna.withValues(alpha: puncak),
        warna.withValues(alpha: puncak * .55),
        warna.withValues(alpha: puncak * .18),
        warna.withValues(alpha: 0),
      ],
      stops: const [0, .42, .72, 1],
    );
    final pena = Paint()
      ..shader = gradasi.createShader(
        Rect.fromCircle(center: Offset.zero, radius: 1),
      );
    canvas
      ..save()
      ..translate(posisi.alongSize(size).dx, posisi.alongSize(size).dy)
      ..scale(size.width / 2, size.height / 2)
      ..drawCircle(Offset.zero, 1, pena)
      ..restore();
  }

  @override
  bool shouldRepaint(_PelukisCahayaSoft lama) =>
      lama.warna != warna ||
      lama.intensitas != intensitas ||
      lama.posisi != posisi;
}
