// Port 1:1 `SeniMythic.kt` (Kyora Kotlin): 10 border Mythic prosedural (`mh011`–`mh020`).
// Satuan gambar: jari-jari foto = 100, pusat = (0, 0). Foto digambar di atas kanvas.
part of 'avatar_frame.dart';

class _TemaMythic {
  const _TemaMythic(this.gelap, this.utama, this.terang, this.aksen);
  final Color gelap, utama, terang, aksen;
}

const List<_TemaMythic> _temaMythic = [
  _TemaMythic(Color(0xFF1A0705), Color(0xFFFF6A1A), Color(0xFFFFF0C2), Color(0xFFFFB020)), // 0: Gerhana Abadi
  _TemaMythic(Color(0xFF7A5A18), Color(0xFFE9C25A), Color(0xFFFFFBEA), Color(0xFF9FD8FF)), // 1: Tahta Surgawi
  _TemaMythic(Color(0xFF140B3A), Color(0xFF6D4BFF), Color(0xFFE6F4FF), Color(0xFF38E1FF)), // 2: Amarah Petir
  _TemaMythic(Color(0xFF0B2A4A), Color(0xFF4FA8E8), Color(0xFFF0FCFF), Color(0xFF9AF0FF)), // 3: Zirah Es Abadi
  _TemaMythic(Color(0xFF12031F), Color(0xFF9B3DF0), Color(0xFFFFD9F5), Color(0xFFFF4FA8)), // 4: Singularitas
  _TemaMythic(Color(0xFF1D2538), Color(0xFF8FA3C8), Color(0xFFF7FAFF), Color(0xFF5AC8FF)), // 5: Pedang Langit
  _TemaMythic(Color(0xFF4A0F38), Color(0xFFE0559C), Color(0xFFFFEAF5), Color(0xFFFFD27A)), // 6: Teratai Ilahi
  _TemaMythic(Color(0xFF07261F), Color(0xFF12A87A), Color(0xFFDFFFF2), Color(0xFF5CFFC4)), // 7: Segel Arkana
  _TemaMythic(Color(0xFF2A0306), Color(0xFFD81E1E), Color(0xFFFFD36B), Color(0xFFFF6B1F)), // 8: Api Neraka
  _TemaMythic(Color(0xFF0A1238), Color(0xFF3B6BFF), Color(0xFFE4ECFF), Color(0xFFFFC857)), // 9: Orbit Kosmos
];

/// Tiap lapis statis digambar sekali ke gambar tersimpan (seperti `SimpananMythic`
/// Kotlin); tiap frame hanya memutar, menskalakan, atau memudarkannya.
class _SimpananMythic {
  static const int _batasByte = 48 * 1024 * 1024;
  static final Map<int, ui.Image> _isi = <int, ui.Image>{};
  static int _byte = 0;

  static ui.Image ambil(int kunci, double jari, double skala, void Function(Canvas) gambar) {
    final lama = _isi.remove(kunci);
    if (lama != null) return _isi[kunci] = lama; // pindah ke urutan terbaru
    final sisi = math.max(1, (jari * 2 * skala).ceil());
    final perekam = ui.PictureRecorder();
    final c = Canvas(perekam)
      ..scale(skala, skala)
      ..translate(jari, jari);
    gambar(c);
    final rekaman = perekam.endRecording();
    final hasil = rekaman.toImageSync(sisi, sisi);
    rekaman.dispose();
    _isi[kunci] = hasil;
    _byte += sisi * sisi * 4;
    while (_byte > _batasByte && _isi.length > 1) {
      final tua = _isi.remove(_isi.keys.first)!;
      _byte -= tua.width * tua.height * 4;
      tua.dispose();
    }
    return hasil;
  }
}

void _paintMythic(Canvas canvas, Offset pusat, double r, double t, int jenis, double dpr) {
  if (r <= 0) return;
  final h = _temaMythic[jenis.clamp(0, _temaMythic.length - 1)];
  canvas.save();
  canvas.translate(pusat.dx, pusat.dy);
  canvas.scale(r / 100.0, r / 100.0);
  // Ukuran dibulatkan per 4 px fisik supaya tidak membuat gambar baru terus.
  final tingkat = (r * dpr / 4).ceil().clamp(2, 75);
  _PelukisMythic(canvas, h, t, jenis, tingkat).gambar(jenis);
  canvas.restore();
}

class _PelukisMythic {
  _PelukisMythic(this.canvas, this.h, this.t, this.jenis, this.tingkat);
  Canvas canvas;
  final int jenis, tingkat;
  int _nomor = 0;
  final _TemaMythic h;
  final double t;

  static const double _duaPi = 2.0 * math.pi;

  Offset _polar(double derajat, double jarak) {
    final a = derajat * _duaPi / 360.0;
    return Offset(math.cos(a) * jarak, math.sin(a) * jarak);
  }

  double _gelombang(int kali, [double geser = 0]) =>
      math.sin(_duaPi * (t * kali + geser));

  Color _alfa(Color c, double a) => c.withValues(alpha: a.clamp(0.0, 1.0));

  void _pose(double putarDeg, double skala, double alfa, VoidCallback body, [double jari = 240]) {
    // Nomor naik walau lapis tidak tampak, supaya kunci tiap lapis tetap.
    final nomor = _nomor++;
    if (alfa <= 0.02) return;
    final skalaGambar = tingkat * 4 / 100;
    final gambar = _SimpananMythic.ambil(
      jenis * 10000 + nomor * 100 + tingkat,
      jari,
      skalaGambar,
      (c) {
        final asli = canvas;
        canvas = c;
        body();
        canvas = asli;
      },
    );
    canvas.save();
    if (putarDeg != 0) canvas.rotate(putarDeg * math.pi / 180.0);
    if (skala != 1.0) canvas.scale(skala, skala);
    canvas.translate(-jari, -jari);
    canvas.scale(1 / skalaGambar, 1 / skalaGambar);
    canvas.drawImage(
      gambar,
      Offset.zero,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(255, 255, 255, alfa.clamp(0.0, 1.0)),
    );
    canvas.restore();
  }

  void _lingkar(Color warna, double jari, double tebal) => canvas.drawCircle(
    Offset.zero,
    jari,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal
      ..color = warna,
  );

  void _busur(
    Color warna,
    double jari,
    double mulaiDeg,
    double panjangDeg,
    double tebal,
  ) => canvas.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: jari),
    mulaiDeg * math.pi / 180.0,
    panjangDeg * math.pi / 180.0,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal
      ..strokeCap = StrokeCap.round
      ..color = warna,
  );

  Path _garisJalur(List<Offset> titik, [bool tutup = false]) {
    final p = Path()..moveTo(titik[0].dx, titik[0].dy);
    for (var i = 1; i < titik.length; i++) {
      p.lineTo(titik[i].dx, titik[i].dy);
    }
    if (tutup) p.close();
    return p;
  }

  void _pendar(Path p, Color warna, Color inti, double tebal) {
    for (final (kali, a) in [(5.0, 0.10), (3.0, 0.22), (1.7, 0.55)]) {
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = tebal * kali
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = _alfa(warna, a),
      );
    }
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tebal
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = inti,
    );
  }

  void _faset(
    double s,
    double dalam,
    double luar,
    double lebar,
    Color terang,
    Color gelap,
    Color tepi, [
    double bahu = 0.3,
  ]) {
    final pangkal = _polar(s, dalam);
    final ujung = _polar(s, luar);
    final tengah = _polar(s, dalam + (luar - dalam) * bahu);
    final n = _polar(s + 90, lebar);
    canvas.drawPath(
      _garisJalur([pangkal, tengah + n, ujung], true),
      Paint()..shader = ui.Gradient.linear(pangkal, ujung, [gelap, terang]),
    );
    canvas.drawPath(
      _garisJalur([pangkal, tengah - n, ujung], true),
      Paint()..shader = ui.Gradient.linear(pangkal, ujung, [Colors.black, gelap]),
    );
    canvas.drawPath(
      _garisJalur([pangkal, tengah + n, ujung, tengah - n], true),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeJoin = StrokeJoin.round
        ..color = tepi,
    );
    canvas.drawLine(
      pangkal,
      ujung,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round
        ..color = _alfa(tepi, 0.8),
    );
  }

  void _lidah(
    double s,
    double dalam,
    double luar,
    double sebar,
    double liuk,
    List<Color> warna,
    Color tepi,
  ) {
    final a = _polar(s - sebar, dalam);
    final b = _polar(s + sebar, dalam);
    final u = _polar(s + liuk, luar);
    final tinggi = luar - dalam;
    final k1 = _polar(s - sebar * 1.5, dalam + tinggi * 0.55);
    final k2 = _polar(s + sebar * 1.5, dalam + tinggi * 0.55);
    final p = Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(k1.dx, k1.dy, u.dx, u.dy)
      ..quadraticBezierTo(k2.dx, k2.dy, b.dx, b.dy)
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..shader = ui.Gradient.linear(
          _polar(s, dalam),
          u,
          warna,
          [for (var i = 0; i < warna.length; i++) i / (warna.length - 1)],
        ),
    );
    if (tepi.a > 0) {
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeJoin = StrokeJoin.round
          ..color = tepi,
      );
    }
  }

  void _permata(Offset o, double u, Color warna, Color terang) {
    canvas.drawCircle(
      o,
      u * 2.6,
      Paint()
        ..shader = ui.Gradient.radial(
          o,
          u * 2.6,
          [_alfa(warna, 0.75), Colors.transparent],
        ),
    );
    canvas.drawPath(
      _garisJalur([
        Offset(o.dx, o.dy - u * 1.4),
        Offset(o.dx + u, o.dy),
        Offset(o.dx, o.dy + u * 1.4),
        Offset(o.dx - u, o.dy),
      ], true),
      Paint()..color = warna,
    );
    canvas.drawPath(
      _garisJalur([
        Offset(o.dx, o.dy - u * 1.4),
        Offset(o.dx, o.dy),
        Offset(o.dx - u, o.dy),
      ], true),
      Paint()..color = terang,
    );
    canvas.drawCircle(
      Offset(o.dx - u * 0.2, o.dy - u * 0.4),
      u * 0.22,
      Paint()..color = Colors.white,
    );
  }

  void _bintang(Offset o, double u, Color warna) {
    final p = Path()
      ..moveTo(o.dx, o.dy - u)
      ..quadraticBezierTo(o.dx, o.dy, o.dx + u, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + u)
      ..quadraticBezierTo(o.dx, o.dy, o.dx - u, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - u)
      ..close();
    canvas.drawPath(p, Paint()..color = warna);
  }

  // ── Bagian bersama ────────────────────────────────────────────────────────

  void _aura([double kuat = 0.45]) {
    final g = _gelombang(2);
    _pose(0, 1.0 + 0.035 * g, 0.85 + 0.15 * g, () {
      canvas.drawCircle(
        Offset.zero,
        200,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            200,
            [_alfa(h.utama, kuat), _alfa(h.utama, kuat * 0.35), Colors.transparent],
            [0.45, 0.72, 1.0],
          ),
      );
    });
  }

  void _cincin() => _pose(0, 1, 1, _gambarCincin, 125);

  void _gambarCincin() {
    _lingkar(Colors.black, 108, 17);
    for (var i = 0; i < 72; i++) {
      final k = 0.5 + 0.5 * math.cos(_duaPi * (i / 36.0) - 1.0);
      final dasar = k > 0.5
          ? Color.lerp(h.utama, h.terang, (k - 0.5) * 2.0)!
          : Color.lerp(h.gelap, h.utama, k * 2.0)!;
      _busur(dasar, 108, i * 5.0, 4.6, 9);
    }
    _lingkar(h.terang, 101.5, 1.8);
    _lingkar(h.aksen, 114.5, 1.5);
  }

  void _sapuan() {
    for (var i = 0; i < 2; i++) {
      _pose(t * 720.0 + i * 180.0, 1.0, 1.0, () {
        for (var j = 0; j < 24; j++) {
          final f = j / 24.0;
          _busur(_alfa(Colors.white, 0.75 * f * f), 108, j * 3.0, 3.4, 4);
        }
      }, 125);
    }
  }

  void _debu(double jari, int putaran) {
    for (var i = 0; i < 2; i++) {
      _pose(
        t * 360.0 * putaran * (i == 0 ? 1 : -1) + i * 23.0,
        1.0,
        0.55 + 0.45 * _gelombang(4, i * 0.5),
        () {
          for (var k = 0; k < 9; k++) {
            _bintang(
              _polar(k * 40.0 + (k * 13) % 25, jari + (k * 29) % 34),
              4.0 + (k * 7) % 6,
              k.isEven ? h.terang : h.aksen,
            );
          }
        },
      );
    }
  }

  // ── 10 Tema Mythic ────────────────────────────────────────────────────────

  void gambar(int jenis) {
    switch (jenis) {
      case 0:
        _gerhana();
      case 1:
        _tahta();
      case 2:
        _petir();
      case 3:
        _es();
      case 4:
        _singularitas();
      case 5:
        _pedangLangit();
      case 6:
        _teratai();
      case 7:
        _arkana();
      case 8:
        _neraka();
      default:
        _kosmos();
    }
  }

  void _gerhana() {
    _aura(0.55);
    _pose(t * 360.0, 1.0, 1.0, () {
      for (var i = 0; i < 40; i++) {
        _lidah(
          i * 9.0,
          112,
          150.0 + (i * 37) % 60,
          4.5,
          7,
          [_alfa(h.utama, 0.9), Colors.transparent],
          Colors.transparent,
        );
      }
    });
    _pose(-t * 360.0, 1.0 + 0.04 * _gelombang(3), 1.0, () {
      for (var i = 0; i < 24; i++) {
        _lidah(
          i * 15.0 + 6.0,
          112,
          140.0 + (i * 53) % 45,
          5,
          -9,
          [h.terang, _alfa(h.aksen, 0)],
          Colors.transparent,
        );
      }
    });
    _cincin();
    _pose(0, 1, 1, () {
    canvas.drawCircle(const Offset(0, -138), 30, Paint()..color = Colors.black);
    canvas.drawCircle(
      const Offset(0, -138),
      31,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = h.terang,
    );
    _permata(const Offset(22, -160), 9, h.aksen, Colors.white);
    _bintang(const Offset(22, -160), 34, _alfa(Colors.white, 0.85));
    });
    _sapuan();
    _debu(175, 1);
  }

  void _tahta() {
    _aura(0.4);
    _pose(0, 1.0 + 0.03 * _gelombang(2), 1.0, () {
      for (final sisi in [-1.0, 1.0]) {
        for (var i = 0; i < 7; i++) {
          final s = sisi > 0 ? -58.0 + i * 16.0 : 238.0 - i * 16.0;
          _faset(
            s,
            112,
            236.0 - i * 17.0 - (i == 0 ? 8.0 : 0.0),
            11.0 - i * 0.6,
            h.terang,
            h.utama,
            Colors.white,
            0.55,
          );
        }
      }
    });
    _pose(t * 360.0, 1.0, 1.0, () {
      for (var i = 0; i < 36; i++) {
        _faset(i * 10.0, 114, i % 3 == 0 ? 146 : 130, 3, h.terang, h.utama, h.terang, 0.4);
      }
    });
    _cincin();
    _pose(0, 1, 1, () {
    const halo = Rect.fromLTWH(-62, -232, 124, 34);
    canvas.drawOval(
      halo,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..color = _alfa(h.utama, 0.35),
    );
    canvas.drawOval(
      halo,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = h.terang,
    );
    for (final (x, y) in [(-44.0, -168.0), (44.0, -168.0), (-24.0, -186.0), (24.0, -186.0), (0.0, -204.0)]) {
      final p = _garisJalur([Offset(x * 0.5 - 13, -112), Offset(x, y), Offset(x * 0.5 + 13, -112)], true);
      canvas.drawPath(
        p,
        Paint()..shader = ui.Gradient.linear(Offset(x, y), Offset(x, -108), [h.terang, h.utama, h.gelap], [0, 0.5, 1]),
      );
      canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = h.terang);
      canvas.drawCircle(Offset(x, y), 3.4, Paint()..color = h.terang);
    }
    _permata(const Offset(0, -127), 10, h.aksen, Colors.white);
    _permata(const Offset(0, 112), 9, h.aksen, Colors.white);
    });
    _sapuan();
    _debu(170, 1);
  }

  void _petir() {
    _aura(0.55);
    _pose(t * 360.0, 1.0, 1.0, () {
      for (var i = 0; i < 6; i++) {
        _faset(i * 60.0 - 90.0, 112, 176, 13, h.utama, h.gelap, h.aksen, 0.25);
      }
    });
    _cincin();
    for (var benih = 0; benih < 3; benih++) {
      final geser = benih * 0.33;
      final f = (t * 8.0 + geser) % 1.0;
      final a = f < 0.55 ? 1.0 - f * 1.4 : 0.0;
      final putar = (t * 8.0 + geser).floor() * 67.0;
      _pose(putar, 1.0, a, () {
        for (var k = 0; k < 4; k++) {
          final awal = k * 90.0 + benih * 31.0;
          final titik = [
            for (var i = 0; i <= 9; i++)
              _polar(
                awal + i * 8.0,
                126.0 + ((i * 37 + k * 17 + benih * 53) % 34) - (i == 0 || i == 9 ? 10.0 : 0.0),
              ),
          ];
          _pendar(_garisJalur(titik), h.aksen, Colors.white, 2.6);
          _pendar(
            _garisJalur([
              titik[4],
              _polar(awal + 40, 172),
              _polar(awal + 34, 188),
              _polar(awal + 48, 206),
            ]),
            h.utama,
            h.terang,
            1.6,
          );
        }
      });
    }
    _sapuan();
  }

  void _es() {
    _aura(0.45);
    _pose(_gelombang(1) * 8.0, 1.0, 1.0, () {
      for (var i = 0; i < 12; i++) {
        final s = i * 30.0 + 15.0;
        _faset(s, 108, 168, 9, h.terang, h.utama, h.terang);
        for (final d in [-1.0, 1.0]) {
          _faset(s + d * 7.0, 108, 142, 6, h.aksen, h.utama, h.terang);
        }
      }
    });
    _cincin();
    _pose(0, 1, 1, () {
    for (final (s, l) in [(-122.0, 190.0), (-58.0, 190.0), (-106.0, 212.0), (-74.0, 212.0), (-90.0, 240.0)]) {
      _faset(s, 110, l, 16, h.terang, h.utama, Colors.white, 0.55);
    }
    for (final (s, l) in [(66.0, 160.0), (114.0, 160.0), (90.0, 188.0)]) {
      _faset(s, 110, l, 13, h.aksen, h.gelap, h.terang, 0.55);
    }
    _permata(const Offset(0, -112), 12, h.utama, h.terang);
    });
    _sapuan();
    for (var i = 0; i < 2; i++) {
      _pose(
        t * 360.0 * (i == 0 ? 1 : -1),
        1.0 - i * 0.1,
        0.6 + 0.4 * _gelombang(3, i * 0.5),
        () {
          for (var k = 0; k < 7; k++) {
            final o = _polar(k * 51.0 + 10.0, 178.0 + (k * 23) % 30);
            for (var a = 0; a < 6; a++) {
              final u = _polar(a * 60.0, 10);
              canvas.drawLine(
                o,
                o + u,
                Paint()..color = h.terang..strokeWidth = 1.8..strokeCap = StrokeCap.round,
              );
              canvas.drawLine(
                o + u * 0.6,
                o + u * 0.6 + _polar(a * 60.0 + 45.0, 4),
                Paint()..color = h.terang..strokeWidth = 1.2..strokeCap = StrokeCap.round,
              );
            }
          }
        },
      );
    }
  }

  void _singularitas() {
    void lengan(Color warna) {
      for (var k = 0; k < 5; k++) {
        for (var i = 0; i < 30; i++) {
          final u = i / 30.0;
          _busur(
            _alfa(warna, (1.0 - u) * 0.95),
            112.0 + u * u * 96.0,
            k * 72.0 + u * 150.0,
            7,
            11.0 * (1.0 - u) + 1.0,
          );
        }
      }
    }
    _aura(0.6);
    _pose(-t * 360.0, 1.0, 1.0, () => lengan(h.utama));
    _pose(-t * 720.0 + 36.0, 0.9, 1.0, () => lengan(h.aksen));
    _cincin();
    for (var i = 0; i < 3; i++) {
      final u = (t * 4.0 + i / 3.0) % 1.0;
      _pose(-u * 140.0 + i * 40.0, 1.0 - u * 0.42, math.sin(u * math.pi), () {
        for (var k = 0; k < 26; k++) {
          canvas.drawCircle(
            _polar(k * 137.5, 196.0 + (k * 11) % 30),
            1.6 + (k % 3),
            Paint()..color = k.isEven ? h.terang : h.aksen,
          );
        }
      });
    }
    _sapuan();
  }

  void _pedangLangit() {
    _aura(0.4);
    _pose(t * 360.0, 1.0 + 0.035 * _gelombang(4), 1.0, () {
      for (var i = 0; i < 8; i++) {
        final s = i * 45.0;
        _faset(s, 140, i.isEven ? 232 : 204, 9, h.terang, h.utama, h.aksen, 0.12);
        canvas.drawLine(
          _polar(s - 7, 141),
          _polar(s + 7, 141),
          Paint()..color = h.gelap..strokeWidth = 7..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          _polar(s - 7, 141),
          _polar(s + 7, 141),
          Paint()..color = h.aksen..strokeWidth = 2.4..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          _polar(s, 138),
          _polar(s, 121),
          Paint()..color = h.utama..strokeWidth = 6..strokeCap = StrokeCap.round,
        );
        _permata(_polar(s, 118), 4.5, h.aksen, Colors.white);
      }
    });
    _pose(-t * 360.0, 1.0, 1.0, () {
      for (var i = 0; i < 4; i++) {
        _busur(_alfa(h.aksen, 0.8), 131, i * 90.0 + 12.0, 56, 2.5);
      }
      for (var i = 0; i < 16; i++) {
        _faset(i * 22.5 + 11.0, 126, 160, 3, h.aksen, h.utama, h.aksen);
      }
    });
    _cincin();
    _sapuan();
    _debu(180, 1);
  }

  void _teratai() {
    void mahkota(int n, double geser, double luar, double sebar, bool gelapnya) {
      for (var i = 0; i < n; i++) {
        final s = i * 360.0 / n + geser;
        _lidah(s, 108, luar, sebar, 0, gelapnya ? [h.gelap, h.utama] : [h.utama, h.terang], h.aksen);
        _lidah(s, 108, luar - 20, sebar * 0.45, 0, [_alfa(h.utama, 0.2), _alfa(h.terang, 0.85)], Colors.transparent);
      }
    }
    _aura(0.45);
    _pose(_gelombang(1) * 12.0, 0.96 + 0.05 * _gelombang(2), 1.0, () => mahkota(12, 15, 200, 12, true));
    _pose(-_gelombang(1) * 9.0, 1.0 - 0.04 * _gelombang(2), 1.0, () => mahkota(12, 0, 164, 12, false));
    _cincin();
    _pose(0, 1, 1, () {
    for (var i = 0; i < 12; i++) {
      _permata(_polar(i * 30.0 + 15.0, 115), 4, h.aksen, Colors.white);
    }
    });
    _sapuan();
    _debu(180, 1);
  }

  void _arkana() {
    _aura(0.4);
    _pose(t * 360.0, 1.0, 1.0, () {
      Path jalurBintang(double mulai) =>
          _garisJalur([for (var i = 0; i < 3; i++) _polar(mulai + i * 120.0, 196)], true);
      _pendar(jalurBintang(-90), h.utama, h.aksen, 1.8);
      _pendar(jalurBintang(90), h.utama, h.aksen, 1.8);
      for (var i = 0; i < 6; i++) {
        final o = _polar(i * 60.0 - 90.0, 196);
        canvas.drawCircle(o, 13, Paint()..color = h.gelap);
        canvas.drawCircle(
          o,
          13,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..color = h.aksen,
        );
        _permata(o, 5, h.utama, h.terang);
      }
    });
    _pose(-t * 360.0, 1.0, 0.85 + 0.15 * _gelombang(4), () {
      _lingkar(_alfa(h.aksen, 0.9), 124, 1.8);
      _lingkar(_alfa(h.aksen, 0.9), 154, 1.8);
      _lingkar(_alfa(h.utama, 0.6), 159, 4);
      for (var i = 0; i < 24; i++) {
        final s = i * 15.0;
        final titik = [
          for (var k = 0; k <= 3; k++)
            _polar(s + (((i * 7 + k * 5) % 9) - 4.0) * 0.8, 129.0 + k * 6.6),
        ];
        canvas.drawPath(
          _garisJalur(titik),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = h.terang,
        );
      }
    });
    _cincin();
    _sapuan();
    _debu(178, 1);
  }

  void _neraka() {
    void api(int benih, double tinggi, bool warnaDalam) {
      for (var i = 0; i < 22; i++) {
        final s = i * 360.0 / 22.0 + benih * 8.0;
        final rad = s * _duaPi / 360.0;
        final atas = 0.5 - 0.5 * math.sin(rad);
        final luar = 128.0 + tinggi * atas + (i * 41 + benih * 19) % 22;
        final liuk = math.cos(rad) > 0 ? -14.0 : 14.0;
        _lidah(
          s,
          106,
          luar,
          10,
          liuk * (0.6 + 0.4 * ((i + benih) % 2)),
          warnaDalam
              ? [h.terang, h.aksen, _alfa(h.aksen, 0)]
              : [h.aksen, h.utama, _alfa(h.gelap, 0.2)],
          Colors.transparent,
        );
      }
    }
    void jilat(double fase, VoidCallback body) {
      final g = _gelombang(10, fase);
      _pose(2.5 * _gelombang(6, fase), 1.0 + 0.035 * g, 0.72 + 0.28 * g, body);
    }
    _aura(0.6);
    jilat(0.0, () => api(0, 86, false));
    jilat(0.5, () => api(1, 78, false));
    jilat(0.25, () => api(2, 42, true));
    _cincin();
    for (var i = 0; i < 3; i++) {
      final u = (t * 4.0 + i / 3.0) % 1.0;
      _pose(u * 18.0 - 9.0 + i * 7.0, 0.82 + u * 0.34, math.sin(u * math.pi), () {
        for (var k = 0; k < 18; k++) {
          canvas.drawCircle(
            _polar(200.0 + (k * 43) % 140, 150.0 + (k * 29) % 60),
            1.5 + (k % 3),
            Paint()..color = k.isEven ? h.terang : h.aksen,
          );
        }
      });
    }
    _sapuan();
  }

  void _kosmos() {
    void orbit(double rx, double ry, double ukuran, bool pakaiAksen) {
      final warna = pakaiAksen ? h.aksen : h.utama;
      final pts = [
        for (var i = 0; i < 72; i++)
          Offset(math.cos(i * _duaPi / 72.0) * rx, math.sin(i * _duaPi / 72.0) * ry),
      ];
      _pendar(_garisJalur(pts, true), warna, h.terang, 1.4);
      canvas.drawCircle(
        Offset(rx, 0),
        ukuran,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(rx - ukuran * 0.3, -ukuran * 0.3),
            ukuran * 1.4,
            [Colors.white, warna, h.gelap],
            [0, 0.5, 1],
          ),
      );
    }
    _aura(0.5);
    _pose(t * 360.0, 1.0, 1.0, () => orbit(212, 118, 15, false));
    _pose(-t * 720.0 + 60.0, 1.0, 1.0, () => orbit(194, 112, 11, true));
    _pose(t * 1080.0 + 120.0, 1.0, 1.0, () => orbit(166, 108, 8, false));
    _cincin();
    _sapuan();
    _debu(186, 1);
  }
}
