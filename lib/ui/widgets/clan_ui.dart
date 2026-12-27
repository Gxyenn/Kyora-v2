import 'package:flutter/material.dart';

import '../theme.dart';
import 'clan_emblem_data.dart';

const emasClan = K.premium;

/// Aksen halaman clan: selalu ikut tema aktif.
Color get biruClan => K.accent;

/// Warna identitas clan dari hex server; cadangan bawaan aksen aktif
/// (DESIGN.md §1: jangan hardcode ungu).
Color warnaHexClan(String hex, [Color? cadangan]) {
  final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return v == null || hex.length != 7
      ? (cadangan ?? K.accent)
      : Color(0xFF000000 | v);
}

/// Latar area clan (DESIGN.md §2 Backgrounds): gradasi dasar
/// LatarAtas→LatarBawah + glow aksen lembut di sepertiga atas,
/// maks [K.glowMaks] (8%).
class LatarClan extends StatelessWidget {
  const LatarClan({super.key, required this.child, this.glow = K.glowMaks});
  final Widget child;
  final double glow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(gradient: K.backgroundGradient),
    child: Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -1.15),
                radius: 1.1,
                colors: [
                  K.accent.withValues(alpha: glow.clamp(0, K.glowMaks)),
                  K.accent.withValues(alpha: 0),
                ],
                stops: const [0, 0.65],
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// 2434 -> 2.434
String ribuan(int n) =>
    '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// Pembaca path SVG (M L H V C S Q T A Z) untuk gambar emblem.
Path bacaPath(String d) {
  final t = RegExp(
    r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)',
  ).allMatches(d).map((m) => m[0]!).toList();
  final p = Path()..fillType = PathFillType.evenOdd;
  var i = 0;
  var cmd = '';
  var cur = Offset.zero, awal = Offset.zero, kontrol = Offset.zero;
  var sebelum = '';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    if (RegExp(r'[A-Za-z]').hasMatch(t[i])) cmd = t[i++];
    final rel = cmd == cmd.toLowerCase();
    final c = cmd.toUpperCase();
    Offset titik() {
      final o = Offset(n(), n());
      return rel ? cur + o : o;
    }

    // Titik kontrol pertama untuk S/T: cerminan kontrol sebelumnya.
    Offset cermin(String keluarga) =>
        keluarga.contains(sebelum) ? cur * 2 - kontrol : cur;
    switch (c) {
      case 'M':
        cur = awal = titik();
        p.moveTo(cur.dx, cur.dy);
        cmd = rel ? 'l' : 'L';
      case 'L':
        cur = titik();
        p.lineTo(cur.dx, cur.dy);
      case 'H':
        cur = Offset(n() + (rel ? cur.dx : 0), cur.dy);
        p.lineTo(cur.dx, cur.dy);
      case 'V':
        cur = Offset(cur.dx, n() + (rel ? cur.dy : 0));
        p.lineTo(cur.dx, cur.dy);
      case 'C' || 'S':
        final a = c == 'C' ? titik() : cermin('CS');
        final b = titik();
        final e = titik();
        p.cubicTo(a.dx, a.dy, b.dx, b.dy, e.dx, e.dy);
        kontrol = b;
        cur = e;
      case 'Q' || 'T':
        final a = c == 'Q' ? titik() : cermin('QT');
        final e = titik();
        p.quadraticBezierTo(a.dx, a.dy, e.dx, e.dy);
        kontrol = a;
        cur = e;
      case 'A':
        final r = Radius.elliptical(n(), n());
        final putar = n();
        final besar = n() != 0;
        final jarum = n() != 0;
        cur = titik();
        p.arcToPoint(
          cur,
          radius: r,
          rotation: putar,
          largeArc: besar,
          clockwise: jarum,
        );
      case 'Z':
        p.close();
        cur = awal;
      default:
        return p;
    }
    sebelum = c;
  }
  return p;
}

/// Medali bulat berisi emblem; `mahkota` menambah mahkota emas di atasnya.
class MedaliEmblem extends StatelessWidget {
  const MedaliEmblem({
    super.key,
    required this.emblem,
    required this.warna,
    this.ukuran = 56,
    this.mahkota = false,
  });
  final String emblem;
  final Color warna;
  final double ukuran;
  final bool mahkota;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(ukuran, ukuran * 1.25),
    painter: _Medali(emblem.toLowerCase(), warna, mahkota),
  );
}

class _Medali extends CustomPainter {
  _Medali(this.emblem, this.warna, this.mahkota);
  final String emblem;
  final Color warna;
  final bool mahkota;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final pusat = Offset(s / 2, size.height - s / 2);
    canvas.drawCircle(
      pusat,
      s * .48,
      Paint()..color = Color.lerp(warna, Colors.black, .68)!,
    );
    canvas.drawCircle(
      pusat,
      s * .46,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .075
        ..color = Color.lerp(warna, Colors.white, .5)!,
    );
    // Kode lama tanpa gambar sendiri memakai bintang.
    final data = gambarEmblem[emblem] ?? gambarEmblem['l_105']!;
    canvas.save();
    canvas.translate(pusat.dx - s * .3, pusat.dy - s * .3);
    canvas.scale(s * .6 / 24);
    canvas.drawPath(
      bacaPath(data),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(warna, Colors.white, .7)!, warna],
        ).createShader(const Rect.fromLTWH(0, 0, 24, 24)),
    );
    canvas.restore();
    if (mahkota) {
      final y = pusat.dy - s * .44;
      final m = Path()
        ..moveTo(s * .25, y)
        ..lineTo(s * .2, y - s * .26)
        ..lineTo(s * .37, y - s * .12)
        ..lineTo(s * .5, y - s * .3)
        ..lineTo(s * .63, y - s * .12)
        ..lineTo(s * .8, y - s * .26)
        ..lineTo(s * .75, y)
        ..close();
      canvas.drawPath(m, Paint()..color = emasClan);
    }
  }

  @override
  bool shouldRepaint(_Medali o) =>
      o.emblem != emblem || o.warna != warna || o.mahkota != mahkota;
}

/// Plat nama clan: medali menimpa pita berujung runcing berisi tag.
class PlatClan extends StatelessWidget {
  const PlatClan({
    super.key,
    required this.tag,
    required this.emblem,
    required this.warna,
    required this.level,
    this.tinggi = 56,
  });
  final String tag, emblem;
  final Color warna;
  final int level;
  final double tinggi;

  @override
  Widget build(BuildContext context) {
    // Pita = blok warna identitas clan (§2.3): kedua ujung gradien
    // digelapkan sampai teks putih lolos kontras 4.5, warna clan terang
    // sekalipun.
    var ujung = warna;
    for (var i = 0; i < 40 && rasioKontras(Colors.white, ujung) < 4.5; i++) {
      ujung = Color.lerp(ujung, Colors.black, 0.10)!;
    }
    final pangkal = Color.lerp(ujung, Colors.black, .35)!;
    return Stack(
      alignment: Alignment.bottomLeft,
      children: [
        Padding(
          padding: EdgeInsets.only(left: tinggi * .55, bottom: tinggi * .08),
          child: ClipPath(
            clipper: _Pita(),
            child: Container(
              height: tinggi * .84,
              padding: EdgeInsets.only(left: tinggi * .65, right: tinggi * .55),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [pangkal, ujung]),
              ),
              // widthFactor 1: pita selebar tag saja, tidak melar selebar layar.
              child: Center(
                widthFactor: 1,
                child: Text(
                  tag.toUpperCase(),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: tinggi * .32,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ),
        MedaliEmblem(
          emblem: emblem,
          warna: warna,
          ukuran: tinggi,
          mahkota: level >= 200,
        ),
      ],
    );
  }
}

class _Pita extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(s.width - s.height * .5, 0)
    ..lineTo(s.width, s.height / 2)
    ..lineTo(s.width - s.height * .5, s.height)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(_Pita oldClipper) => false;
}

/// Kartu clan: permukaan surface1, radius kartu fitur 22 (baris daftar
/// pakai [radius] 18), tanpa clip supaya bingkai avatar/plat tidak
/// terpotong. Jarak bawah 12 antar kartu.
class KartuClan extends StatelessWidget {
  const KartuClan({
    super.key,
    required this.child,
    this.padding = 16,
    this.radius = K.radiusKartu,
  });
  final Widget child;
  final double padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: K.surface1,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );
}

class BarClan extends StatelessWidget {
  const BarClan(this.nilai, {super.key, this.warna = emasClan});
  final double nilai;
  final Color warna;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: nilai.isFinite ? nilai.clamp(0.0, 1.0) : 0,
    color: warna,
    backgroundColor: K.surface2,
    minHeight: 8,
    borderRadius: BorderRadius.circular(50),
  );
}

/// Gaya tombol sekunder: isi lembut, tanpa garis tepi.
final tombolLembut = FilledButton.styleFrom(
  backgroundColor: K.surface2,
  foregroundColor: K.textPrimary,
  shape: const StadiumBorder(),
);

/// Judul kartu dengan lencana ikon beraksen.
class IkonClan extends StatelessWidget {
  const IkonClan(this.ikon, {super.key, this.warna});
  final IconData ikon;
  final Color? warna;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: warna == null ? K.accentTint : warna!.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(K.radiusInput),
    ),
    child: Icon(
      ikon,
      size: 20,
      color: warna == null ? K.accentText : K.teksMakna(warna!),
    ),
  );
}
