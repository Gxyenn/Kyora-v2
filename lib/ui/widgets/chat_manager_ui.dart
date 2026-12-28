import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Ikon khusus layar Pesan, digambar sendiri pada bidang 24x24: garis membulat
/// dengan isian tipis (dua nada).
enum IkonPesan {
  kembali,
  tutup,
  obrolan,
  bacaSemua,
  kyroom,
  atur,
  teman,
  cari,
  tulis,
  pengumuman,
  room,
  sistem,
}

class GambarIkonPesan extends StatelessWidget {
  const GambarIkonPesan(this.jenis, {super.key, this.size = 22, this.warna});

  final IkonPesan jenis;
  final double size;
  final Color? warna;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _PelukisIkonPesan(jenis, warna ?? K.text)),
  );
}

class _PelukisIkonPesan extends CustomPainter {
  _PelukisIkonPesan(this.jenis, this.warna);
  final IkonPesan jenis;
  final Color warna;

  // Dua lapis seperti ikon navbar aktif: dasar aksen, lalu bentuk putih yang
  // detailnya berlubang sehingga tampak berwarna aksen.
  @override
  void paint(Canvas canvas, Size size) {
    _gambar(canvas, size, true);
    _gambar(canvas, size, false);
  }

  void _gambar(Canvas canvas, Size size, bool dasar) {
    dasar ? canvas.save() : canvas.saveLayer(Offset.zero & size, Paint());
    canvas.scale(size.width / 24, size.height / 24);
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = dasar ? Colors.transparent : warna
      ..blendMode = dasar ? BlendMode.srcOver : BlendMode.xor;
    final isi = Paint()..color = dasar ? K.action : warna;
    final tepi = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..color = dasar ? Colors.transparent : warna;
    final penuh = Paint()
      ..color = dasar ? Colors.transparent : warna
      ..blendMode = dasar ? BlendMode.srcOver : BlendMode.xor;

    void bentuk(Path p) {
      canvas.drawPath(p, isi);
      canvas.drawPath(p, tepi);
    }

    void ruas(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), garis);

    // Kerlip empat sudut, ciri khas set ikon ini.
    void kerlip(double x, double y, double r) => canvas.drawPath(
      Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x, y, x + r, y)
        ..quadraticBezierTo(x, y, x, y + r)
        ..quadraticBezierTo(x, y, x - r, y)
        ..quadraticBezierTo(x, y, x, y - r)
        ..close(),
      penuh,
    );

    // Gelembung dengan satu sudut lancip di kiri bawah.
    Path gelembung(Rect r) => Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          r,
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
          bottomRight: const Radius.circular(6),
          bottomLeft: const Radius.circular(1.5),
        ),
      );

    switch (jenis) {
      case IkonPesan.kembali:
        // Mata panah dengan ekor putus, seperti meluncur.
        canvas.drawPath(
          Path()
            ..moveTo(11, 5.5)
            ..lineTo(4.5, 12)
            ..lineTo(11, 18.5),
          garis,
        );
        ruas(5.5, 12, 14.5, 12);
        canvas.drawCircle(const Offset(19.2, 12), 1.3, penuh);
      case IkonPesan.tutup:
        ruas(6.5, 6.5, 17.5, 17.5);
        ruas(17.5, 6.5, 13.8, 10.2);
        ruas(10.2, 13.8, 6.5, 17.5);
      case IkonPesan.obrolan:
        bentuk(gelembung(const Rect.fromLTRB(3, 7, 17, 19.5)));
        canvas.drawPath(
          Path()
            ..moveTo(8.5, 4)
            ..lineTo(16, 4)
            ..quadraticBezierTo(21, 4, 21, 9)
            ..lineTo(21, 14),
          garis,
        );
        canvas.drawCircle(const Offset(7.5, 13.2), 1.1, penuh);
        canvas.drawCircle(const Offset(12.5, 13.2), 1.1, penuh);
      case IkonPesan.bacaSemua:
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 13)
            ..lineTo(7, 17.5)
            ..lineTo(15.5, 8.5),
          garis,
        );
        canvas.drawPath(
          Path()
            ..moveTo(12, 17)
            ..lineTo(12.6, 17.5)
            ..lineTo(21.5, 8.5),
          garis,
        );
        kerlip(19, 4, 3);
      case IkonPesan.kyroom:
        // Gelombang suara di dalam kapsul.
        bentuk(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTRB(2.5, 5, 21.5, 19),
              const Radius.circular(7),
            ),
          ),
        );
        ruas(7.5, 10.5, 7.5, 13.5);
        ruas(10.5, 8.5, 10.5, 15.5);
        ruas(13.5, 10, 13.5, 14);
        ruas(16.5, 11.2, 16.5, 12.8);
      case IkonPesan.atur:
        ruas(3.5, 7.5, 9, 7.5);
        ruas(15, 7.5, 20.5, 7.5);
        ruas(3.5, 16.5, 7, 16.5);
        ruas(13, 16.5, 20.5, 16.5);
        for (final c in const [Offset(12, 7.5), Offset(10, 16.5)]) {
          final belah = Path()
            ..moveTo(c.dx, c.dy - 3.6)
            ..lineTo(c.dx + 3.6, c.dy)
            ..lineTo(c.dx, c.dy + 3.6)
            ..lineTo(c.dx - 3.6, c.dy)
            ..close();
          bentuk(belah);
        }
      case IkonPesan.teman:
        // Dua kepala dalam orbit miring.
        bentuk(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(9, 9), radius: 3.6),
          ),
        );
        canvas.drawCircle(const Offset(17, 11), 2.4, garis);
        canvas.drawArc(
          const Rect.fromLTRB(3, 14, 15, 25),
          math.pi,
          math.pi,
          false,
          garis,
        );
        canvas.drawArc(
          const Rect.fromLTRB(13, 15.5, 21.5, 23.5),
          math.pi * 1.25,
          math.pi * .75,
          false,
          garis,
        );
        kerlip(18.5, 4.5, 2.6);
      case IkonPesan.cari:
        bentuk(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(10.5, 11), radius: 6.5),
          ),
        );
        ruas(15.4, 15.9, 20, 20.5);
        kerlip(18.8, 5, 3);
      case IkonPesan.tulis:
        // Pesawat kertas dengan jejak.
        bentuk(
          Path()
            ..moveTo(21, 3.5)
            ..lineTo(14.5, 20)
            ..lineTo(11, 13)
            ..lineTo(4, 9.5)
            ..close(),
        );
        ruas(11, 13, 21, 3.5);
        ruas(3, 17, 6.5, 15);
        ruas(6, 21, 8.5, 18.5);
      case IkonPesan.pengumuman:
        bentuk(
          Path()
            ..moveTo(4, 9.5)
            ..lineTo(9, 9.5)
            ..lineTo(18, 4.5)
            ..lineTo(18, 18.5)
            ..lineTo(9, 13.5)
            ..lineTo(4, 13.5)
            ..close(),
        );
        ruas(7, 14, 8.5, 19.5);
        ruas(21, 9.5, 21, 13.5);
      case IkonPesan.room:
        bentuk(gelembung(const Rect.fromLTRB(3, 4, 21, 19)));
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(Offset(8 + i * 4, 11.5), 1.3, penuh);
        }
      case IkonPesan.sistem:
        bentuk(
          Path()
            ..moveTo(12, 3)
            ..lineTo(19.5, 6)
            ..lineTo(19.5, 12)
            ..quadraticBezierTo(19, 18, 12, 21)
            ..quadraticBezierTo(5, 18, 4.5, 12)
            ..lineTo(4.5, 6)
            ..close(),
        );
        kerlip(12, 11.5, 4);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisIkonPesan old) =>
      old.jenis != jenis || old.warna != warna;
}

/// Ubin kaca persegi membulat untuk tombol header.
class UbinPesan extends StatelessWidget {
  const UbinPesan({
    super.key,
    required this.ikon,
    required this.tooltip,
    required this.onTap,
    this.size = 44,
  });

  final IkonPesan ikon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: K.surfaceTint,
      borderRadius: BorderRadius.circular(15),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Center(child: GambarIkonPesan(ikon)),
        ),
      ),
    ),
  );
}

/// Angka kecil membulat (jumlah belum dibaca).
class AngkaPesan extends StatelessWidget {
  const AngkaPesan(this.jumlah, {super.key, this.warna});
  final int jumlah;
  final Color? warna;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 20),
    height: 20,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: warna ?? K.action,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      jumlah > 99 ? '99+' : '$jumlah',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// Tab dua pilihan dengan isian yang meluncur. [terpilih] di luar 0..1 berarti
/// tidak ada yang aktif.
class TabPesan extends StatelessWidget {
  const TabPesan({
    super.key,
    required this.label,
    required this.jumlah,
    required this.terpilih,
    required this.onPilih,
  });

  final List<String> label;
  final List<int> jumlah;
  final int terpilih;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) {
    final durasi = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    final aktif = terpilih >= 0 && terpilih < label.length;
    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: durasi,
            curve: Curves.easeOutBack,
            alignment: Alignment(terpilih == 1 ? 1 : -1, 0),
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: AnimatedOpacity(
                duration: durasi,
                opacity: aktif ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: K.surfaceTint,
                    borderRadius: BorderRadius.circular(21),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < label.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == terpilih,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onPilih(i),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                label[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: i == terpilih ? K.text : K.muted,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (jumlah[i] > 0) ...[
                              const SizedBox(width: 6),
                              AngkaPesan(jumlah[i]),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
