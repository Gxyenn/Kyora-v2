// Dihasilkan dari SeniLegendaris.kt (Kyora Kotlin). Satuan: radius foto = 100.
part of 'avatar_frame.dart';

enum _W { o, emas, kilau, putih, rona, hidung, dasar, terang, bayang, dalam, mata, aksen }

class _B {
  _B(this.path, this.fill, this.width, [this.line = _W.o]);
  final Path path;
  final _W? fill;
  final double width;
  final _W line;
}

final _cincin = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-105, 0)..relativeArcToPoint(Offset(210, 0), radius: const Radius.elliptical(105, 105), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-210, 0), radius: const Radius.elliptical(105, 105), largeArc: true, clockwise: false)..close(), null, 9.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-105, 0)..relativeArcToPoint(Offset(210, 0), radius: const Radius.elliptical(105, 105), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-210, 0), radius: const Radius.elliptical(105, 105), largeArc: true, clockwise: false)..close(), null, 5.5, _W.emas),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-105, 0)..relativeArcToPoint(Offset(210, 0), radius: const Radius.elliptical(105, 105), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-210, 0), radius: const Radius.elliptical(105, 105), largeArc: true, clockwise: false)..close(), null, 1.4, _W.kilau),
];
final _permata = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(105, -7)..lineTo(110.6, 0)..lineTo(105, 7)..lineTo(99.4, 0)..close(), _W.aksen, 2.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(102.1, -2.1)..relativeArcToPoint(Offset(2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..close(), _W.kilau, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-105, -7)..lineTo(-99.4, 0)..lineTo(-105, 7)..lineTo(-110.6, 0)..close(), _W.aksen, 2.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-107.9, -2.1)..relativeArcToPoint(Offset(2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..close(), _W.kilau, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(55.6, 82)..lineTo(61.2, 89)..lineTo(55.6, 96)..lineTo(50, 89)..close(), _W.aksen, 2.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(52.7, 86.9)..relativeArcToPoint(Offset(2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..close(), _W.kilau, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-55.6, 82)..lineTo(-50, 89)..lineTo(-55.6, 96)..lineTo(-61.2, 89)..close(), _W.aksen, 2.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-58.6, 86.9)..relativeArcToPoint(Offset(2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-2.8, 0), radius: const Radius.elliptical(1.4, 1.4), largeArc: true, clockwise: false)..close(), _W.kilau, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, 94)..lineTo(8.8, 105)..lineTo(0, 116)..lineTo(-8.8, 105)..close(), _W.aksen, 2.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-4.6, 101.7)..relativeArcToPoint(Offset(4.4, 0), radius: const Radius.elliptical(2.2, 2.2), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-4.4, 0), radius: const Radius.elliptical(2.2, 2.2), largeArc: true, clockwise: false)..close(), _W.kilau, 0.0),
];
final _lonceng = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-20, 103)..quadraticBezierTo(0, 114, 20, 103), null, 7.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-20, 103)..quadraticBezierTo(0, 114, 20, 103), null, 3.5, _W.aksen),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-11, 120)..relativeArcToPoint(Offset(22, 0), radius: const Radius.elliptical(11, 11), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-22, 0), radius: const Radius.elliptical(11, 11), largeArc: true, clockwise: false)..close(), _W.emas, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-9, 120)..lineTo(9, 120), null, 2.2),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-2.6, 126)..relativeArcToPoint(Offset(5.2, 0), radius: const Radius.elliptical(2.6, 2.6), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-5.2, 0), radius: const Radius.elliptical(2.6, 2.6), largeArc: true, clockwise: false)..close(), _W.o, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-7, 115)..relativeArcToPoint(Offset(6, 0), radius: const Radius.elliptical(3, 3), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-6, 0), radius: const Radius.elliptical(3, 3), largeArc: true, clockwise: false)..close(), _W.kilau, 0.0),
];
final _mata = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-33.5, -112)..relativeArcToPoint(Offset(23, 0), radius: const Radius.elliptical(11.5, 14), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-23, 0), radius: const Radius.elliptical(11.5, 14), largeArc: true, clockwise: false)..close(), _W.o, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-31, -110)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 11), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 11), largeArc: true, clockwise: false)..close(), _W.mata, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-26.5, -111)..relativeArcToPoint(Offset(9, 0), radius: const Radius.elliptical(4.5, 7.5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-9, 0), radius: const Radius.elliptical(4.5, 7.5), largeArc: true, clockwise: false)..close(), _W.o, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-29.5, -117)..relativeArcToPoint(Offset(8, 0), radius: const Radius.elliptical(4, 4), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-8, 0), radius: const Radius.elliptical(4, 4), largeArc: true, clockwise: false)..close(), _W.putih, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-20.5, -105)..relativeArcToPoint(Offset(4, 0), radius: const Radius.elliptical(2, 2), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-4, 0), radius: const Radius.elliptical(2, 2), largeArc: true, clockwise: false)..close(), _W.putih, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(10.5, -112)..relativeArcToPoint(Offset(23, 0), radius: const Radius.elliptical(11.5, 14), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-23, 0), radius: const Radius.elliptical(11.5, 14), largeArc: true, clockwise: false)..close(), _W.o, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(13, -110)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 11), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 11), largeArc: true, clockwise: false)..close(), _W.mata, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(17.5, -111)..relativeArcToPoint(Offset(9, 0), radius: const Radius.elliptical(4.5, 7.5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-9, 0), radius: const Radius.elliptical(4.5, 7.5), largeArc: true, clockwise: false)..close(), _W.o, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(14.5, -117)..relativeArcToPoint(Offset(8, 0), radius: const Radius.elliptical(4, 4), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-8, 0), radius: const Radius.elliptical(4, 4), largeArc: true, clockwise: false)..close(), _W.putih, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(23.5, -105)..relativeArcToPoint(Offset(4, 0), radius: const Radius.elliptical(2, 2), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-4, 0), radius: const Radius.elliptical(2, 2), largeArc: true, clockwise: false)..close(), _W.putih, 0.0),
];
final _tutup = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-34, -110)..quadraticBezierTo(-22, -99, -10, -110), null, 4.2),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-32, -108)..lineTo(-38, -105), null, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(10, -110)..quadraticBezierTo(22, -99, 34, -110), null, 4.2),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(32, -108)..lineTo(38, -105), null, 3.0),
];
final _cakar = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-52, -80)..cubicTo(-56, -94, -44, -100, -34, -97)..cubicTo(-24, -96, -18, -86, -22, -76)..cubicTo(-28, -66, -48, -66, -52, -80)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-43, -76)..quadraticBezierTo(-44, -70, -43, -68), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-31, -76)..quadraticBezierTo(-30, -70, -31, -68), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(52, -80)..cubicTo(56, -94, 44, -100, 34, -97)..cubicTo(24, -96, 18, -86, 22, -76)..cubicTo(28, -66, 48, -66, 52, -80)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(31, -76)..quadraticBezierTo(30, -70, 31, -68), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(43, -76)..quadraticBezierTo(44, -70, 43, -68), null, 2.4),
];
final _ekorKucing = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(62, 84)..cubicTo(112, 128, 166, 100, 150, 52)..cubicTo(142, 26, 112, 34, 122, 54)..cubicTo(136, 78, 112, 102, 80, 66)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(150, 52)..cubicTo(142, 26, 112, 34, 122, 54)..cubicTo(132, 48, 144, 46, 150, 52)..close(), _W.terang, 3.0),
];
final _kepalaKucing = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-47, -128)..cubicTo(-55, -152, -52, -176, -46, -188)..cubicTo(-30, -182, -16, -168, -10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(47, -128)..cubicTo(55, -152, 52, -176, 46, -188)..cubicTo(30, -182, 16, -168, 10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -140)..cubicTo(-46, -156, -44, -170, -41, -177)..cubicTo(-32, -172, -24, -163, -20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(42, -140)..cubicTo(46, -156, 44, -170, 41, -177)..cubicTo(32, -172, 24, -163, 20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -140)..lineTo(-34, -154)..lineTo(-32, -146)..lineTo(-24, -157)..lineTo(-22, -148)..lineTo(-18, -154)..cubicTo(-26, -146, -34, -140, -42, -140)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(42, -140)..lineTo(34, -154)..lineTo(32, -146)..lineTo(24, -157)..lineTo(22, -148)..lineTo(18, -154)..cubicTo(26, -146, 34, -140, 42, -140)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-50, -112)..cubicTo(-50, -146, -28, -160, 0, -160)..cubicTo(28, -160, 50, -146, 50, -112)..cubicTo(50, -104, 58, -98, 62, -94)..cubicTo(52, -92, 48, -90, 46, -86)..cubicTo(50, -84, 52, -82, 52, -78)..cubicTo(40, -72, 22, -68, 0, -68)..cubicTo(-22, -68, -40, -72, -52, -78)..cubicTo(-52, -82, -50, -84, -46, -86)..cubicTo(-48, -90, -52, -92, -62, -94)..cubicTo(-58, -98, -50, -104, -50, -112)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-30, -92)..cubicTo(-24, -104, -10, -102, 0, -96)..cubicTo(10, -102, 24, -104, 30, -92)..cubicTo(32, -78, 16, -72, 0, -72)..cubicTo(-16, -72, -32, -78, -30, -92)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(6, -148)..cubicTo(-8, -152, -14, -136, -4, -128)..cubicTo(0, -125, 6, -126, 8, -129)..cubicTo(-2, -129, -4, -142, 6, -148)..close(), _W.emas, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(24, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-6, -97)..cubicTo(-3, -100, 3, -100, 6, -97)..cubicTo(4, -93, 2, -91, 0, -91)..cubicTo(-2, -91, -4, -93, -6, -97)..close(), _W.hidung, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, -7, -83)..quadraticBezierTo(-11, -83, -12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, 7, -83)..quadraticBezierTo(11, -83, 12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(26, -160)..cubicTo(40, -180, 60, -176, 54, -162)..cubicTo(58, -148, 40, -146, 26, -160)..close(), _W.aksen, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(26, -160)..cubicTo(10, -182, -2, -170, 6, -160)..cubicTo(2, -148, 16, -148, 26, -160)..close(), _W.aksen, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(19.5, -160)..relativeArcToPoint(Offset(13, 0), radius: const Radius.elliptical(6.5, 6.5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-13, 0), radius: const Radius.elliptical(6.5, 6.5), largeArc: true, clockwise: false)..close(), _W.emas, 3.0),
];
final _ekorHarimau = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(62, 84)..cubicTo(112, 128, 166, 100, 150, 52)..cubicTo(142, 26, 112, 34, 122, 54)..cubicTo(136, 78, 112, 102, 80, 66)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(150, 52)..cubicTo(142, 26, 112, 34, 122, 54)..cubicTo(132, 48, 144, 46, 150, 52)..close(), _W.terang, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(104, 108)..lineTo(116, 90)..lineTo(124, 108)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(134, 104)..lineTo(132, 84)..lineTo(148, 94)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(152, 82)..lineTo(134, 70)..lineTo(154, 66)..close(), _W.bayang, 0.0),
];
final _kepalaHarimau = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-47, -128)..cubicTo(-55, -152, -52, -176, -46, -188)..cubicTo(-30, -182, -16, -168, -10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(47, -128)..cubicTo(55, -152, 52, -176, 46, -188)..cubicTo(30, -182, 16, -168, 10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -140)..cubicTo(-46, -156, -44, -170, -41, -177)..cubicTo(-32, -172, -24, -163, -20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(42, -140)..cubicTo(46, -156, 44, -170, 41, -177)..cubicTo(32, -172, 24, -163, 20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -140)..lineTo(-34, -154)..lineTo(-32, -146)..lineTo(-24, -157)..lineTo(-22, -148)..lineTo(-18, -154)..cubicTo(-26, -146, -34, -140, -42, -140)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(42, -140)..lineTo(34, -154)..lineTo(32, -146)..lineTo(24, -157)..lineTo(22, -148)..lineTo(18, -154)..cubicTo(26, -146, 34, -140, 42, -140)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-50, -112)..cubicTo(-50, -146, -28, -160, 0, -160)..cubicTo(28, -160, 50, -146, 50, -112)..cubicTo(50, -104, 58, -98, 62, -94)..cubicTo(52, -92, 48, -90, 46, -86)..cubicTo(50, -84, 52, -82, 52, -78)..cubicTo(40, -72, 22, -68, 0, -68)..cubicTo(-22, -68, -40, -72, -52, -78)..cubicTo(-52, -82, -50, -84, -46, -86)..cubicTo(-48, -90, -52, -92, -62, -94)..cubicTo(-58, -98, -50, -104, -50, -112)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-30, -92)..cubicTo(-24, -104, -10, -102, 0, -96)..cubicTo(10, -102, 24, -104, 30, -92)..cubicTo(32, -78, 16, -72, 0, -72)..cubicTo(-16, -72, -32, -78, -30, -92)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-8, -159)..lineTo(0, -138)..lineTo(8, -159)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-24, -154)..lineTo(-15, -139)..lineTo(-13, -157)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(24, -154)..lineTo(15, -139)..lineTo(13, -157)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-50, -114)..lineTo(-34, -108)..lineTo(-50, -103)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(50, -114)..lineTo(34, -108)..lineTo(50, -103)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-53, -97)..lineTo(-40, -94)..lineTo(-51, -90)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(53, -97)..lineTo(40, -94)..lineTo(51, -90)..close(), _W.bayang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(24, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-6, -97)..cubicTo(-3, -100, 3, -100, 6, -97)..cubicTo(4, -93, 2, -91, 0, -91)..cubicTo(-2, -91, -4, -93, -6, -97)..close(), _W.hidung, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, -7, -83)..quadraticBezierTo(-11, -83, -12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, 7, -83)..quadraticBezierTo(11, -83, 12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-18, -158)..lineTo(-22, -182)..lineTo(-10, -172)..lineTo(0, -190)..lineTo(10, -172)..lineTo(22, -182)..lineTo(18, -158)..quadraticBezierTo(0, -164, -18, -158)..close(), _W.emas, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-4.5, -170)..relativeArcToPoint(Offset(9, 0), radius: const Radius.elliptical(4.5, 4.5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-9, 0), radius: const Radius.elliptical(4.5, 4.5), largeArc: true, clockwise: false)..close(), _W.aksen, 2.0),
];
final _ekorRubah = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(58, 86)..cubicTo(96, 142, 180, 128, 178, 56)..cubicTo(177, 24, 160, 4, 146, -4)..cubicTo(150, 22, 136, 30, 128, 46)..cubicTo(116, 70, 108, 82, 80, 66)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(178, 56)..cubicTo(177, 24, 160, 4, 146, -4)..cubicTo(150, 22, 136, 30, 130, 44)..lineTo(144, 40)..lineTo(142, 54)..lineTo(158, 46)..lineTo(160, 62)..close(), _W.terang, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(76, 94)..cubicTo(106, 120, 150, 112, 164, 82)..cubicTo(140, 100, 112, 100, 92, 82)..close(), _W.bayang, 0.0),
];
final _kepalaRubah = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-48, -126)..cubicTo(-66, -152, -68, -186, -62, -204)..cubicTo(-40, -194, -18, -174, -10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(48, -126)..cubicTo(66, -152, 68, -186, 62, -204)..cubicTo(40, -194, 18, -174, 10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-44, -138)..cubicTo(-56, -158, -56, -178, -54, -190)..cubicTo(-40, -182, -26, -168, -20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(44, -138)..cubicTo(56, -158, 56, -178, 54, -190)..cubicTo(40, -182, 26, -168, 20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-44, -138)..lineTo(-40, -158)..lineTo(-35, -148)..lineTo(-28, -160)..lineTo(-26, -150)..lineTo(-20, -155)..cubicTo(-28, -146, -36, -140, -44, -138)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(44, -138)..lineTo(40, -158)..lineTo(35, -148)..lineTo(28, -160)..lineTo(26, -150)..lineTo(20, -155)..cubicTo(28, -146, 36, -140, 44, -138)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-50, -112)..cubicTo(-50, -146, -28, -160, 0, -160)..cubicTo(28, -160, 50, -146, 50, -112)..cubicTo(50, -104, 58, -98, 62, -94)..cubicTo(52, -92, 48, -90, 46, -86)..cubicTo(50, -84, 52, -82, 52, -78)..cubicTo(40, -72, 22, -68, 0, -68)..cubicTo(-22, -68, -40, -72, -52, -78)..cubicTo(-52, -82, -50, -84, -46, -86)..cubicTo(-48, -90, -52, -92, -62, -94)..cubicTo(-58, -98, -50, -104, -50, -112)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-30, -92)..cubicTo(-24, -104, -10, -102, 0, -96)..cubicTo(10, -102, 24, -104, 30, -92)..cubicTo(32, -78, 16, -72, 0, -72)..cubicTo(-16, -72, -32, -78, -30, -92)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -150)..cubicTo(6, -140, 6, -134, 0, -126)..cubicTo(-6, -134, -6, -140, 0, -150)..close(), _W.aksen, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(24, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-6, -97)..cubicTo(-3, -100, 3, -100, 6, -97)..cubicTo(4, -93, 2, -91, 0, -91)..cubicTo(-2, -91, -4, -93, -6, -97)..close(), _W.hidung, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, -7, -83)..quadraticBezierTo(-11, -83, -12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, 7, -83)..quadraticBezierTo(11, -83, 12, -86), null, 2.4),
];
final _ekorSerigala = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(58, 86)..cubicTo(96, 142, 180, 128, 178, 56)..cubicTo(177, 24, 160, 4, 146, -4)..cubicTo(150, 22, 136, 30, 128, 46)..cubicTo(116, 70, 108, 82, 80, 66)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(178, 56)..cubicTo(177, 24, 160, 4, 146, -4)..cubicTo(150, 22, 136, 30, 130, 44)..lineTo(144, 40)..lineTo(142, 54)..lineTo(158, 46)..lineTo(160, 62)..close(), _W.terang, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(76, 94)..cubicTo(106, 120, 150, 112, 164, 82)..cubicTo(140, 100, 112, 100, 92, 82)..close(), _W.bayang, 0.0),
];
final _kepalaSerigala = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-48, -126)..cubicTo(-66, -152, -68, -186, -62, -204)..cubicTo(-40, -194, -18, -174, -10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(48, -126)..cubicTo(66, -152, 68, -186, 62, -204)..cubicTo(40, -194, 18, -174, 10, -156)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-44, -138)..cubicTo(-56, -158, -56, -178, -54, -190)..cubicTo(-40, -182, -26, -168, -20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(44, -138)..cubicTo(56, -158, 56, -178, 54, -190)..cubicTo(40, -182, 26, -168, 20, -155)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-44, -138)..lineTo(-40, -158)..lineTo(-35, -148)..lineTo(-28, -160)..lineTo(-26, -150)..lineTo(-20, -155)..cubicTo(-28, -146, -36, -140, -44, -138)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(44, -138)..lineTo(40, -158)..lineTo(35, -148)..lineTo(28, -160)..lineTo(26, -150)..lineTo(20, -155)..cubicTo(28, -146, 36, -140, 44, -138)..close(), _W.terang, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-50, -112)..cubicTo(-50, -146, -28, -160, 0, -160)..cubicTo(28, -160, 50, -146, 50, -112)..cubicTo(50, -104, 58, -98, 62, -94)..cubicTo(52, -92, 48, -90, 46, -86)..cubicTo(50, -84, 52, -82, 52, -78)..cubicTo(40, -72, 22, -68, 0, -68)..cubicTo(-22, -68, -40, -72, -52, -78)..cubicTo(-52, -82, -50, -84, -46, -86)..cubicTo(-48, -90, -52, -92, -62, -94)..cubicTo(-58, -98, -50, -104, -50, -112)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-30, -92)..cubicTo(-24, -104, -10, -102, 0, -96)..cubicTo(10, -102, 24, -104, 30, -92)..cubicTo(32, -78, 16, -72, 0, -72)..cubicTo(-16, -72, -32, -78, -30, -92)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -160)..cubicTo(10, -148, 14, -136, 6, -122)..lineTo(0, -130)..lineTo(-6, -122)..cubicTo(-14, -136, -10, -148, 0, -160)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(24, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-6, -97)..cubicTo(-3, -100, 3, -100, 6, -97)..cubicTo(4, -93, 2, -91, 0, -91)..cubicTo(-2, -91, -4, -93, -6, -97)..close(), _W.hidung, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, -7, -83)..quadraticBezierTo(-11, -83, -12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, 7, -83)..quadraticBezierTo(11, -83, 12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-18, -158)..lineTo(-22, -182)..lineTo(-10, -172)..lineTo(0, -190)..lineTo(10, -172)..lineTo(22, -182)..lineTo(18, -158)..quadraticBezierTo(0, -164, -18, -158)..close(), _W.emas, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-4.5, -170)..relativeArcToPoint(Offset(9, 0), radius: const Radius.elliptical(4.5, 4.5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-9, 0), radius: const Radius.elliptical(4.5, 4.5), largeArc: true, clockwise: false)..close(), _W.aksen, 2.0),
];
final _ekorKelinci = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(76, 86)..relativeArcToPoint(Offset(48, 0), radius: const Radius.elliptical(24, 24), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-48, 0), radius: const Radius.elliptical(24, 24), largeArc: true, clockwise: false)..close(), _W.terang, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(107, 74)..relativeArcToPoint(Offset(26, 0), radius: const Radius.elliptical(13, 13), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-26, 0), radius: const Radius.elliptical(13, 13), largeArc: true, clockwise: false)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(104, 100)..relativeArcToPoint(Offset(24, 0), radius: const Radius.elliptical(12, 12), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-24, 0), radius: const Radius.elliptical(12, 12), largeArc: true, clockwise: false)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(81, 108)..relativeArcToPoint(Offset(22, 0), radius: const Radius.elliptical(11, 11), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-22, 0), radius: const Radius.elliptical(11, 11), largeArc: true, clockwise: false)..close(), _W.terang, 0.0),
];
final _kepalaKelinci = <_B>[
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-34, -148)..cubicTo(-52, -176, -60, -222, -42, -232)..cubicTo(-24, -238, -10, -196, -10, -158)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(34, -148)..cubicTo(52, -176, 60, -222, 42, -232)..cubicTo(24, -238, 10, -196, 10, -158)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-30, -160)..cubicTo(-42, -182, -48, -214, -39, -221)..cubicTo(-27, -224, -18, -194, -17, -162)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(30, -160)..cubicTo(42, -182, 48, -214, 39, -221)..cubicTo(27, -224, 18, -194, 17, -162)..close(), _W.dalam, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-50, -112)..cubicTo(-50, -146, -28, -160, 0, -160)..cubicTo(28, -160, 50, -146, 50, -112)..cubicTo(50, -104, 58, -98, 62, -94)..cubicTo(52, -92, 48, -90, 46, -86)..cubicTo(50, -84, 52, -82, 52, -78)..cubicTo(40, -72, 22, -68, 0, -68)..cubicTo(-22, -68, -40, -72, -52, -78)..cubicTo(-52, -82, -50, -84, -46, -86)..cubicTo(-48, -90, -52, -92, -62, -94)..cubicTo(-58, -98, -50, -104, -50, -112)..close(), _W.dasar, 3.5),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-30, -92)..cubicTo(-24, -104, -10, -102, 0, -96)..cubicTo(10, -102, 24, -104, 30, -92)..cubicTo(32, -78, 16, -72, 0, -72)..cubicTo(-16, -72, -32, -78, -30, -92)..close(), _W.terang, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-42, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(24, -94)..relativeArcToPoint(Offset(18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-18, 0), radius: const Radius.elliptical(9, 5), largeArc: true, clockwise: false)..close(), _W.rona, 0.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(-6, -97)..cubicTo(-3, -100, 3, -100, 6, -97)..cubicTo(4, -93, 2, -91, 0, -91)..cubicTo(-2, -91, -4, -93, -6, -97)..close(), _W.hidung, 2.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, -7, -83)..quadraticBezierTo(-11, -83, -12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(0, -91)..quadraticBezierTo(0, -84, 7, -83)..quadraticBezierTo(11, -83, 12, -86), null, 2.4),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(26, -160)..cubicTo(40, -180, 60, -176, 54, -162)..cubicTo(58, -148, 40, -146, 26, -160)..close(), _W.aksen, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(26, -160)..cubicTo(10, -182, -2, -170, 6, -160)..cubicTo(2, -148, 16, -148, 26, -160)..close(), _W.aksen, 3.0),
  _B(Path()..fillType = PathFillType.evenOdd..moveTo(19.5, -160)..relativeArcToPoint(Offset(13, 0), radius: const Radius.elliptical(6.5, 6.5), largeArc: true, clockwise: false)..relativeArcToPoint(Offset(-13, 0), radius: const Radius.elliptical(6.5, 6.5), largeArc: true, clockwise: false)..close(), _W.emas, 3.0),
];
// Urutan warna: dasar, terang, bayang, dalam, mata, aksen.
final _seni = <(List<_B>, List<_B>, List<Color>)>[
  (_ekorKucing, _kepalaKucing, const [Color(0xFF8F86D8), Color(0xFFF1EEFF), Color(0xFF645BB0), Color(0xFFFFB3CF), Color(0xFFFFD45A), Color(0xFFFF79A8)]), // Kucing Rembulan
  (_ekorHarimau, _kepalaHarimau, const [Color(0xFFEEF2F8), Color(0xFFFFFFFF), Color(0xFF4A5575), Color(0xFFFFB9C8), Color(0xFF5ED3F3), Color(0xFF5B8CFF)]), // Harimau Salju
  (_ekorRubah, _kepalaRubah, const [Color(0xFFFF8A3D), Color(0xFFFFF3E2), Color(0xFFC9521B), Color(0xFFFFC2A8), Color(0xFFFFCF3F), Color(0xFFE8364F)]), // Rubah Senja
  (_ekorSerigala, _kepalaSerigala, const [Color(0xFF6FA8DC), Color(0xFFEAF8FF), Color(0xFF3D6FA8), Color(0xFFC9B8FF), Color(0xFF7CF5D0), Color(0xFF8E6CFF)]), // Serigala Aurora
  (_ekorKelinci, _kepalaKelinci, const [Color(0xFFFFF4F6), Color(0xFFFFFFFF), Color(0xFFE8B9C6), Color(0xFFFF9FBC), Color(0xFFE0527E), Color(0xFFFF5C93)]), // Kelinci Sakura
  (_ekorKucing, _kepalaKucing, const [Color(0xFFFFC94D), Color(0xFFFFF5D6), Color(0xFFC98A14), Color(0xFFFF9E8A), Color(0xFF4FD1A5), Color(0xFFD9304C)]), // Kucing Emas
  (_ekorHarimau, _kepalaHarimau, const [Color(0xFFFF9A2E), Color(0xFFFFF0D2), Color(0xFF3A1E14), Color(0xFFFFB8A0), Color(0xFFFFE14D), Color(0xFFE02F2F)]), // Harimau Api
  (_ekorRubah, _kepalaRubah, const [Color(0xFFF4F1FF), Color(0xFFFFFFFF), Color(0xFFB9A8E8), Color(0xFFFF9CC4), Color(0xFFB36BFF), Color(0xFF9B4DFF)]), // Rubah Mistik
  (_ekorSerigala, _kepalaSerigala, const [Color(0xFF3F4668), Color(0xFFC9D2F0), Color(0xFF262B45), Color(0xFF8C7BC9), Color(0xFFFF5A6E), Color(0xFF4CC9F0)]), // Serigala Malam
  (_ekorKelinci, _kepalaKelinci, const [Color(0xFFBFE4FF), Color(0xFFFFFFFF), Color(0xFF7FB2E0), Color(0xFFFFC1DC), Color(0xFF3D6BFF), Color(0xFFFFD23F)]), // Kelinci Bintang
];

void _paintLegendaris(Canvas canvas, Offset c, double r, double t, int index) {
  final (ekor, kepala, pal) = _seni[index];
  double wave(int n, [double shift = 0]) =>
      math.sin(2 * math.pi * (t * n + shift));
  Color color(_W w) => switch (w) {
    _W.o => const Color(0xFF231B33),
    _W.emas => const Color(0xFFFFD24A),
    _W.kilau || _W.putih => Colors.white,
    _W.rona => const Color(0x80FF6F91),
    _W.hidung => const Color(0xFFFF6F91),
    _W.dasar => pal[0],
    _W.terang => pal[1],
    _W.bayang => pal[2],
    _W.dalam => pal[3],
    _W.mata => pal[4],
    _W.aksen => pal[5],
  };
  void draw(List<_B> list) {
    for (final s in list) {
      final fill = s.fill;
      if (fill != null) canvas.drawPath(s.path, Paint()..color = color(fill));
      if (s.width > 0) {
        canvas.drawPath(
          s.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s.width
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = color(s.line),
        );
      }
    }
  }

  void turn(double degrees, double x, double y, VoidCallback body) {
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(degrees * math.pi / 180)
      ..translate(-x, -y);
    body();
    canvas.restore();
  }

  Offset at(double degrees, double d) =>
      c +
      Offset(
            math.cos(degrees * math.pi / 180),
            math.sin(degrees * math.pi / 180),
          ) *
          (r * d);

  final breath = 0.5 + 0.5 * wave(2);
  final glow = r * (1.70 + 0.08 * breath);
  canvas.drawCircle(
    c,
    glow,
    Paint()
      ..shader = ui.Gradient.radial(
        c,
        glow,
        [pal[5].withValues(alpha: 0.45 + 0.20 * breath), Colors.transparent],
        [0.5, 1],
      ),
  );
  final blink =
      (t >= .30 && t <= .33) ||
      (t >= .76 && t <= .79) ||
      (t >= .82 && t <= .85);
  canvas
    ..save()
    ..translate(c.dx, c.dy)
    ..scale(r / 100);
  turn(wave(3) * 7, 70, 78, () => draw(ekor));
  draw(_cincin);
  draw(_permata);
  turn(wave(5) * 10, 0, 104, () => draw(_lonceng));
  canvas
    ..save()
    ..translate(0, -80)
    ..scale(0.82)
    ..translate(0, 80)
    ..save()
    ..translate(0, wave(2) * 3);
  turn(wave(1) * 4, 0, -80, () {
    draw(kepala);
    draw(blink ? _tutup : _mata);
  });
  canvas.restore();
  draw(_cakar);
  canvas
    ..restore()
    ..restore();

  for (final start in [0.0, 180.0]) {
    for (var i = 0; i < 8; i++) {
      final fade = 1 - i / 8;
      canvas.drawCircle(
        at(t * 720 + start - i * 5, 1.05),
        r * 0.035 * fade,
        Paint()..color = Colors.white.withValues(alpha: 0.8 * fade),
      );
    }
  }
  void sparkle(Offset p, double size, Color col) {
    if (size <= 0.5) return;
    canvas.drawCircle(p, size * 0.8, Paint()..color = col.withValues(alpha: .25));
    for (final d in [Offset(size, 0), Offset(0, size)]) {
      final from = p - d, to = p + d;
      final n = Offset(-d.dy, d.dx) / size * (size * 0.28);
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..quadraticBezierTo(p.dx + n.dx, p.dy + n.dy, to.dx, to.dy)
          ..quadraticBezierTo(p.dx - n.dx, p.dy - n.dy, from.dx, from.dy)
          ..close(),
        Paint()..color = col,
      );
    }
    canvas.drawCircle(p, size * 0.2, Paint()..color = Colors.white);
  }

  for (var i = 0; i < 3; i++) {
    sparkle(
      at(t * 360 + i * 120, 1.45),
      r * 0.10 * (0.5 + 0.5 * wave(4, i / 3)),
      Colors.white,
    );
  }
  for (final (i, p) in [(-160.0, 1.55), (-20.0, 1.60), (150.0, 1.45)].indexed) {
    sparkle(at(p.$1, p.$2), r * 0.12 * (0.5 + 0.5 * wave(3, i / 3)), pal[1]);
  }
}
