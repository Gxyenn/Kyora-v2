import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'gacha_ui.dart';
import 'mode_ringan.dart';

/// Panggung gacha bersama (Border, Warna Nama, dan Clan): peti harta di atas
/// latar navy dengan cahaya hangat dari bawah, plus panel datar di bawahnya.
/// Cahaya hanya ada di panggung; panel lain sengaja polos.

const _tau = math.pi * 2;
const _garisPanel = Color(0xFF393C40);
const _isiPanel = Color(0xFF25272A);

/// Satu item yang melayang di atas peti.
class PajanganGacha {
  const PajanganGacha({required this.warna, required this.child});

  /// Warna pendar di belakang item.
  final Color warna;
  final Widget child;
}

/// Posisi pusat item (pecahan lebar, tinggi). Urutan pertama = tengah.
const _posisi = <Offset>[
  Offset(.50, .34),
  Offset(.17, .45),
  Offset(.83, .45),
  Offset(.28, .18),
  Offset(.72, .18),
];

class PanggungGacha extends StatefulWidget {
  const PanggungGacha({
    super.key,
    required this.mengisi,
    required this.meledak,
    required this.warnaLedak,
    this.pajangan = const [],
    this.atas,
  });
  final bool mengisi, meledak;
  final Color warnaLedak;

  /// Maksimal lima item; sisanya diabaikan.
  final List<PajanganGacha> pajangan;

  /// Isi opsional di bagian atas panggung (pratinjau warna nama).
  final Widget? atas;

  @override
  State<PanggungGacha> createState() => _PanggungGachaState();
}

class _PanggungGachaState extends State<PanggungGacha>
    with TickerProviderStateMixin {
  late final AnimationController _ayun = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );
  late final AnimationController _daya = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final AnimationController _ledak = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  void _sinkron() {
    if (!hiasanBergerak(context)) {
      _ayun.stop();
    } else if (!_ayun.isAnimating) {
      _ayun.repeat();
    }
    if (widget.mengisi) {
      if (!_daya.isAnimating && _daya.value < 1) _daya.forward();
    } else if (_daya.value != 0) {
      _daya.value = 0;
    }
    if (widget.meledak) {
      if (!_ledak.isAnimating && _ledak.value < 1) _ledak.forward();
    } else if (_ledak.value != 0) {
      _ledak.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sinkron();
  }

  @override
  void didUpdateWidget(PanggungGacha old) {
    super.didUpdateWidget(old);
    _sinkron();
  }

  @override
  void dispose() {
    _ayun.dispose();
    _daya.dispose();
    _ledak.dispose();
    super.dispose();
  }

  Widget _item(int i, PajanganGacha p, double w, double h) {
    final sisi = i == 0 ? 96.0 : 72.0;
    final pos = _posisi[i];
    return Positioned(
      left: w * pos.dx - sisi / 2,
      // Beri ruang bila ada pratinjau nama di atas panggung.
      top: h * pos.dy - sisi / 2 + (widget.atas == null ? 0 : 22),
      width: sisi,
      height: sisi,
      child: AnimatedBuilder(
        animation: Listenable.merge([_ayun, _daya]),
        builder: (_, child) {
          final naik = math.sin(_ayun.value * _tau + i * 1.7) * 4;
          // Saat mengisi, item tersedot ke arah mulut peti.
          final sedot = Curves.easeIn.transform(_daya.value);
          return Transform.translate(
            offset: Offset(
              (w * .5 - w * pos.dx) * sedot,
              naik * (1 - sedot) + (h * .66 - h * pos.dy) * sedot,
            ),
            child: Transform.scale(scale: 1 - .7 * sedot, child: child),
          );
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                p.warna.withValues(alpha: .38),
                p.warna.withValues(alpha: .12),
                p.warna.withValues(alpha: 0),
              ],
              stops: const [0, .55, 1],
            ),
          ),
          child: Center(child: p.child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final atas = widget.atas;
    return Container(
      height: 300,
      width: double.infinity,
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: const Color(0xFF3B4157)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: LayoutBuilder(
          builder: (_, batas) {
            final w = batas.maxWidth;
            final h = batas.maxHeight;
            return Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_daya, _ledak]),
                    builder: (_, _) => CustomPaint(
                      painter: _PetiPainter(
                        daya: _daya.value,
                        ledak: _ledak.value,
                        warnaLedak: widget.warnaLedak,
                      ),
                    ),
                  ),
                ),
                for (
                  var i = 0;
                  i < math.min(widget.pajangan.length, _posisi.length);
                  i++
                )
                  _item(i, widget.pajangan[i], w, h),
                if (atas != null)
                  Positioned(top: 16, left: 16, right: 16, child: atas),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PetiPainter extends CustomPainter {
  const _PetiPainter({
    required this.daya,
    required this.ledak,
    required this.warnaLedak,
  });
  final double daya, ledak;
  final Color warnaLedak;

  static const _tinta = Color(0xFF141627);
  static const _emas = Color(0xFFF2BE3C);
  static const _emasGelap = Color(0xFFD89E22);

  /// Partikel samar: (x, y, jari) dalam pecahan lebar/tinggi.
  static const _partikel = <(double, double, double)>[
    (.07, .12, 8),
    (.16, .68, 5),
    (.23, .31, 10),
    (.36, .08, 5),
    (.40, .52, 7),
    (.60, .06, 8),
    (.66, .50, 5),
    (.78, .33, 12),
    (.90, .10, 5),
    (.93, .62, 8),
    (.08, .47, 7),
    (.86, .74, 10),
  ];

  void _latar(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final semua = Offset.zero & size;
    canvas.drawRect(
      semua,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -.75),
          radius: 1.1,
          colors: [Color(0xFF253158), Color(0xFF1E2645), Color(0xFF171B2E)],
          stops: [0, .55, 1],
        ).createShader(semua),
    );
    final hangat = Rect.fromCenter(
      center: Offset(w / 2, h * .70),
      width: w * 1.1,
      height: h * .85,
    );
    canvas.drawOval(
      hangat,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFB58520).withValues(alpha: .48 + .3 * daya),
            const Color(0xFF7A5C20).withValues(alpha: .20),
            const Color(0x007A5C20),
          ],
          stops: const [0, .55, 1],
        ).createShader(hangat),
    );
    for (var i = 0; i < _partikel.length; i++) {
      final (x, y, r) = _partikel[i];
      final c = Offset(w * x, h * y);
      final warna = i % 3 == 2
          ? const Color(0xFFD9B56A)
          : const Color(0xFF7FB2E0);
      if (i.isEven) {
        final garis = Paint()
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..color = warna.withValues(alpha: .24);
        canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), garis);
        canvas.drawLine(c - Offset(0, r), c + Offset(0, r), garis);
      } else {
        canvas.drawCircle(c, r, Paint()..color = warna.withValues(alpha: .09));
        canvas.drawCircle(
          c,
          r * .28,
          Paint()..color = warna.withValues(alpha: .40),
        );
      }
    }
  }

  void _bentuk(Canvas canvas, Path path, Color isi) {
    canvas.drawPath(path, Paint()..color = isi);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = _tinta,
    );
  }

  /// Peti digambar pada bidang 180 x 150, titik (90, 150) = tengah bawah.
  void _peti(Canvas canvas) {
    final buka = Curves.easeOutBack.transform((ledak * 1.6).clamp(0.0, 1.0));
    canvas.save();
    // Tutup terangkat saat meledak.
    canvas.translate(0, -26 * buka);
    _bentuk(
      canvas,
      Path()
        ..moveTo(3, 66)
        ..lineTo(15, 10)
        ..quadraticBezierTo(90, -18, 165, 10)
        ..lineTo(177, 66)
        ..quadraticBezierTo(90, 46, 3, 66)
        ..close(),
      const Color(0xFF2E3D7C),
    );
    _bentuk(
      canvas,
      Path()
        ..moveTo(15, 10)
        ..quadraticBezierTo(90, -18, 165, 10)
        ..lineTo(162, 22)
        ..quadraticBezierTo(90, -5, 18, 22)
        ..close(),
      _emas,
    );
    canvas.restore();

    // Isi peti yang bersinar.
    canvas.drawPath(
      Path()
        ..moveTo(9, 66)
        ..quadraticBezierTo(90, 44, 171, 66)
        ..quadraticBezierTo(90, 90, 9, 66)
        ..close(),
      Paint()..color = const Color(0xFFFFD466),
    );

    final badan = Path()
      ..moveTo(3, 68)
      ..quadraticBezierTo(90, 92, 177, 68)
      ..lineTo(167, 140)
      ..quadraticBezierTo(90, 162, 13, 140)
      ..close();
    _bentuk(canvas, badan, const Color(0xFF33478F));
    canvas.save();
    canvas.clipPath(badan);
    canvas.drawRect(
      const Rect.fromLTWH(90, 60, 90, 100),
      Paint()..color = const Color(0x33000000),
    );
    canvas.restore();
    _bentuk(
      canvas,
      Path()
        ..moveTo(3, 68)
        ..quadraticBezierTo(90, 92, 177, 68)
        ..lineTo(175, 84)
        ..quadraticBezierTo(90, 108, 5, 84)
        ..close(),
      _emas,
    );
    for (final x in const [33.0, 130.0]) {
      _bentuk(
        canvas,
        Path()
          ..moveTo(x, 90)
          ..lineTo(x + 18, 94)
          ..lineTo(x + 19, 150)
          ..lineTo(x + 2, 146)
          ..close(),
        _emasGelap,
      );
    }
    _bentuk(
      canvas,
      Path()
        ..moveTo(71, 88)
        ..lineTo(109, 88)
        ..lineTo(109, 116)
        ..quadraticBezierTo(90, 138, 71, 116)
        ..close(),
      const Color(0xFFF7CB52),
    );
    final kunci = Paint()..color = _tinta;
    canvas.drawCircle(const Offset(90, 103), 6, kunci);
    canvas.drawPath(
      Path()
        ..moveTo(87, 106)
        ..lineTo(93, 106)
        ..lineTo(95, 119)
        ..lineTo(85, 119)
        ..close(),
      kunci,
    );
  }

  void _koin(Canvas canvas, Offset c, Color warna) {
    final oval = Rect.fromCenter(center: c, width: 26, height: 14);
    canvas.drawOval(oval, Paint()..color = warna);
    canvas.drawOval(
      oval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = _tinta,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    _latar(canvas, size);
    final dasar = Offset(w / 2, h - 18);
    canvas.drawOval(
      Rect.fromCenter(center: dasar, width: 210, height: 24),
      Paint()..color = const Color(0x59000000),
    );
    _koin(canvas, dasar + const Offset(-108, -3), _emas);
    _koin(canvas, dasar + const Offset(-92, -11), const Color(0xFFFFD466));
    _koin(canvas, dasar + const Offset(96, -7), _emasGelap);
    _koin(canvas, dasar + const Offset(112, 1), _emas);

    // Peti bergetar makin kuat selama mengisi.
    final getar = ledak > 0 ? 0.0 : math.sin(daya * 90) * 5 * daya;
    canvas.save();
    canvas.translate(dasar.dx - 90 + getar, dasar.dy - 150);
    _peti(canvas);
    canvas.restore();

    if (ledak > 0 && ledak < 1) {
      final mulut = Offset(w / 2, dasar.dy - 84);
      canvas.drawCircle(
        mulut,
        w * .7 * ledak,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12 * (1 - ledak)
          ..color = warnaLedak.withValues(alpha: 1 - ledak),
      );
      for (var i = 0; i < 16; i++) {
        final a = i * _tau / 16;
        canvas.drawCircle(
          mulut + Offset(math.cos(a), math.sin(a)) * (w * .55 * ledak),
          5 * (1 - ledak),
          Paint()..color = warnaLedak,
        );
      }
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = Colors.white.withValues(alpha: math.max(0, .7 - ledak * 2)),
      );
    }
  }

  @override
  bool shouldRepaint(_PetiPainter old) =>
      old.daya != daya ||
      old.ledak != ledak ||
      old.warnaLedak != warnaLedak;
}

/// Panel datar abu gelap yang dipakai di bawah panggung.
class _Panel extends StatelessWidget {
  const _Panel({required this.padding, required this.child});
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: _isiPanel,
      border: Border.all(color: _garisPanel),
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}

/// Saldo Kyrstal / kas clan dalam bentuk pil, dengan tombol hadiah di kanan.
class BarisSaldoGacha extends StatelessWidget {
  const BarisSaldoGacha({
    super.key,
    required this.label,
    required this.nilai,
    required this.aksen,
    required this.onHadiah,
  });
  final String label, nilai;
  final Color aksen;
  final VoidCallback onHadiah;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              const IkonKyrstal(ukuran: 24),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  nilai,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 10),
      TombolHadiah(aksen: aksen, onClick: onHadiah),
    ],
  );
}

/// Satu kolom peluang: nama raritas, persen, dan warnanya.
typedef KolomPeluang = ({String label, String persen, Color warna});

class PanelPeluang extends StatelessWidget {
  const PanelPeluang({super.key, required this.kolom});
  final List<KolomPeluang> kolom;

  @override
  Widget build(BuildContext context) => _Panel(
    padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
    child: Row(
      children: [
        for (final k in kolom)
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: k.warna,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${k.persen}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    k.label,
                    style: TextStyle(
                      color: k.warna,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Satu bar jaminan (pity).
typedef BarisJaminan = ({String label, int nilai, int maks, Color warna});

class PanelJaminan extends StatelessWidget {
  const PanelJaminan({super.key, required this.baris});
  final List<BarisJaminan> baris;

  @override
  Widget build(BuildContext context) => _Panel(
    padding: const EdgeInsets.fromLTRB(15, 3, 15, 15),
    child: Column(
      children: [
        for (final b in baris) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Jaminan ${b.label}',
                  style: TextStyle(
                    color: b.warna,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${formatAngkaGacha(b.nilai)} / ${formatAngkaGacha(b.maks)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: b.maks <= 0 ? 0 : (b.nilai / b.maks).clamp(0.0, 1.0),
              minHeight: 6,
              color: b.warna,
              backgroundColor: const Color(0xFF43464B),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Satu pilihan tarik di [BarTarik].
typedef PilihanTarik = ({
  String label,
  String harga,
  bool aktif,
  VoidCallback onClick,
});

/// Tombol 1x dan 10x dalam satu bar.
class BarTarik extends StatelessWidget {
  const BarTarik({super.key, required this.satu, required this.sepuluh});
  final PilihanTarik satu, sepuluh;

  Widget _tombol(PilihanTarik p, Color isi) => Semantics(
    button: true,
    enabled: p.aktif,
    child: Opacity(
      opacity: p.aktif ? 1 : .45,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: p.aktif ? p.onClick : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isi,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              Text(
                p.label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const IkonKyrstal(ukuran: 13),
                  const SizedBox(width: 4),
                  Text(
                    p.harga,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => _Panel(
    padding: const EdgeInsets.all(7),
    child: Row(
      children: [
        Expanded(flex: 2, child: _tombol(satu, const Color(0x00000000))),
        const SizedBox(width: 7),
        Expanded(flex: 3, child: _tombol(sepuluh, const Color(0xFF2F6FDF))),
      ],
    ),
  );
}
