import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/premium_popup.dart';
import '../kyora_icons.dart';
import '../theme.dart';

/// Aksen popup, sama dengan `PopupPremium.kt` Kotlin.
const _aksen = Color(0xFF7B73FE);
const _aksenTerang = Color(0xFFB9C0FF);
const _aksenUjung = Color(0xFF5B8CFF);
const _logamTerkunci = Color(0xFF7F86A8);
const _keyhole = Color(0xFF1B1636);

const _daftarKeuntungan = <(IconData, String)>[
  (KyoraIcons.speed, '3× XP per menit'),
  (KyoraIcons.checkCircle, 'Centang biru'),
  (KyoraIcons.image, 'Background profil'),
  (KyoraIcons.image, 'Foto profil GIF'),
  (KyoraIcons.chatBubble, 'Popup chat kecil'),
  (KyoraIcons.comment, '15 komentar/episode'),
  (KyoraIcons.star, 'Tampil di Leaderboard'),
  (KyoraIcons.gift, 'Bonus Kyrstal'),
];

String _tanggalIndonesia(int ms) {
  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${bulan[d.month - 1]} ${d.year}';
}

String _ribuan(int v) {
  final s = v.abs().toString();
  final out = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return '$out';
}

/// Tampilkan popup Unlock Premium sebagai dialog di atas semua rute
/// (termasuk halaman Premium saat pembayaran baru lunas), sama seperti
/// `Dialog` di `MainActivity` Kotlin.
Future<void> tampilPopupPremium(BuildContext context, PopupPremiumData data) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: .45),
    builder: (_) => PopupPremiumTerbuka(data: data),
  );
}

/// Popup **segel Premium terbuka** — port `PopupPremiumTerbuka` Kotlin:
/// kartu masuk dengan gembok terkunci, gembok bergetar, cincin segel
/// pecah dan gerendel terbuka, lalu isi kartu muncul. Popup baru bisa
/// ditutup setelah animasinya selesai supaya tidak terlewat tanpa
/// sengaja; mode gerak dikurangi langsung menampilkan keadaan akhir.
class PopupPremiumTerbuka extends StatefulWidget {
  const PopupPremiumTerbuka({super.key, required this.data});
  final PopupPremiumData data;

  @override
  State<PopupPremiumTerbuka> createState() => _PopupPremiumTerbukaState();
}

class _PopupPremiumTerbukaState extends State<PopupPremiumTerbuka>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  bool _mulai = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mulai) return;
    _mulai = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.value = 1;
    } else {
      _anim.forward();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  double _fase(double t, double awal, double akhir) =>
      ((t - awal) / (akhir - awal)).clamp(0, 1);

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        final t = _anim.value;
        final masuk = Curves.easeOutBack.transform(_fase(t, 0, .2));
        final gemetar = _fase(t, .22, .58);
        final buka = Curves.fastOutSlowIn.transform(_fase(t, .58, .82));
        final isi = Curves.fastOutSlowIn.transform(_fase(t, .76, 1));
        final bisaTutup = t >= 1;
        void tutup() {
          if (bisaTutup) Navigator.of(context).pop();
        }

        return PopScope(
          canPop: bisaTutup,
          child: Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: GestureDetector(
              onTap: tutup,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: GestureDetector(
                    // Ketukan di kartu tidak ikut menutup lewat latarnya.
                    onTap: () {},
                    child: Transform.scale(
                      scale: .82 + .18 * masuk.clamp(0, 1),
                      child: Opacity(
                        opacity: masuk.clamp(0, 1),
                        child: Container(
                          decoration: BoxDecoration(
                            color: K.sheetSurface,
                            borderRadius: BorderRadius.circular(28),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                _aksen.withValues(alpha: .20),
                                _aksen.withValues(alpha: .04),
                                Colors.transparent,
                              ],
                              stops: const [0, .45, 1],
                            ),
                            border: Border.all(
                              color: _aksen.withValues(alpha: .35),
                            ),
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 168,
                                  height: 168,
                                  child: CustomPaint(
                                    painter: _SegelGembokPainter(
                                      gemetar: gemetar,
                                      buka: buka,
                                      rayakan: _fase(t, .7, 1),
                                    ),
                                  ),
                                ),
                                Opacity(
                                  opacity: isi,
                                  child: Transform.translate(
                                    offset: Offset(0, (1 - isi) * 24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'SEGEL TERBUKA',
                                          style: TextStyle(
                                            color: _aksenTerang,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.8,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'Premium Aktif!',
                                          style: TextStyle(
                                            color: K.text,
                                            fontSize: 21,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          data.sumber ==
                                                  SumberPerolehanPremium.gift
                                              ? 'Temanmu memberimu Premium. '
                                                    'Fitur Premium kini terbuka.'
                                              : 'Pembayaranmu sudah disetujui. '
                                                    'Fitur Premium kini terbuka.',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: K.muted,
                                            fontSize: 12,
                                            height: 1.35,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          alignment: WrapAlignment.center,
                                          children: [
                                            if (data.labelChip.isNotEmpty)
                                              _chip(data.labelChip),
                                            if (data.berlakuSampai > 0)
                                              _chip(
                                                'Sampai ${_tanggalIndonesia(data.berlakuSampai)}',
                                              ),
                                          ],
                                        ),
                                        if (data.bonusKyrstal > 0) ...[
                                          const SizedBox(height: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _aksen.withValues(
                                                alpha: .18,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(50),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  KyoraIcons.star,
                                                  size: 16,
                                                  color: _aksenTerang,
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    '+${_ribuan(data.bonusKyrstal)} Kyrstal bonus',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: _aksenTerang,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 12),
                                        const Text(
                                          'YANG KINI TERBUKA',
                                          style: TextStyle(
                                            color: K.muted,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.4,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        for (
                                          var i = 0;
                                          i < _daftarKeuntungan.length;
                                          i += 2
                                        ) ...[
                                          Row(
                                            children: [
                                              Expanded(
                                                child: _selKeuntungan(
                                                  _daftarKeuntungan[i],
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child:
                                                    i + 1 <
                                                        _daftarKeuntungan.length
                                                    ? _selKeuntungan(
                                                        _daftarKeuntungan[i +
                                                            1],
                                                      )
                                                    : const SizedBox.shrink(),
                                              ),
                                            ],
                                          ),
                                          if (i + 2 < _daftarKeuntungan.length)
                                            const SizedBox(height: 6),
                                        ],
                                        const SizedBox(height: 14),
                                        SizedBox(
                                          width: double.infinity,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                colors: [_aksen, _aksenUjung],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(50),
                                            ),
                                            child: Material(
                                              color: Colors.transparent,
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(50),
                                                onTap: bisaTutup
                                                    ? () => Navigator.of(
                                                        context,
                                                      ).pop()
                                                    : null,
                                                child: const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    vertical: 11,
                                                  ),
                                                  child: Text(
                                                    'Mulai Nikmati',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _chip(String teks) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: _aksen.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      teks,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: K.text,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _selKeuntungan((IconData, String) item) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    decoration: BoxDecoration(
      color: _aksen.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(item.$1, size: 14, color: _aksenTerang),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            item.$2,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Gembok bersegel yang terbuka — port ringkas `SegelGembok` Kotlin.
/// Semua parameter 0..1: [gemetar] bergetar/memanas, [buka] segel
/// pecah dan gerendel terangkat, [rayakan] sinar/percikan menyebar.
class _SegelGembokPainter extends CustomPainter {
  const _SegelGembokPainter({
    required this.gemetar,
    required this.buka,
    required this.rayakan,
  });
  final double gemetar, buka, rayakan;

  @override
  void paint(Canvas canvas, Size size) {
    // Kanvas Kotlin 240dp diperkecil 0,7 → skala dari ukuran 168.
    final s = size.width / 240;
    final c = Offset(size.width / 2, size.height / 2);
    final panas = math.max(gemetar * .55, buka);
    final logam = Color.lerp(_logamTerkunci, _aksen, panas)!;

    // Pendar di belakang.
    final pendar = .10 + .22 * gemetar + .40 * buka * (1 - .45 * rayakan);
    canvas.drawCircle(
      c,
      112 * s,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _aksen.withValues(alpha: pendar),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: c, radius: 112 * s)),
    );

    // Sinar berputar setelah terbuka.
    if (buka > 0) {
      final alfa = .55 * buka * (1 - .55 * rayakan);
      final cat = Paint()
        ..color = _aksenTerang.withValues(alpha: alfa)
        ..strokeWidth = 2.2 * s
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 14; i++) {
        final a = (i * (360 / 14) + rayakan * 50) * math.pi / 180;
        final dalam = 60 * s;
        final luar = dalam + (22 + 30 * (i % 3) / 2) * s * buka;
        canvas.drawLine(
          c + Offset(math.cos(a) * dalam, math.sin(a) * dalam),
          c + Offset(math.cos(a) * luar, math.sin(a) * luar),
          cat,
        );
      }
    }

    // Cincin segel: 12 ruas yang pecah ke luar saat dibuka.
    for (var i = 0; i < 12; i++) {
      final alfa = (1 - buka).clamp(0, 1).toDouble();
      if (alfa <= 0) continue;
      final tengah = i * 30 + 15.0;
      final rad = tengah * math.pi / 180;
      final jauh = 40 * s * buka;
      canvas.save();
      canvas.translate(math.cos(rad) * jauh, math.sin(rad) * jauh);
      canvas.translate(c.dx, c.dy);
      canvas.rotate(buka * (i % 2 == 0 ? 25 : -25) * math.pi / 180);
      canvas.translate(-c.dx, -c.dy);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: 80 * s),
        (tengah - 12) * math.pi / 180,
        24 * math.pi / 180,
        false,
        Paint()
          ..color = logam.withValues(alpha: alfa)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7 * s
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    }
    canvas.drawCircle(
      c,
      66 * s,
      Paint()
        ..color = logam.withValues(alpha: .30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * s,
    );

    // Piringan medali.
    canvas.drawCircle(
      c,
      56 * s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2E2658), Color(0xFF16112F)],
        ).createShader(Rect.fromCircle(center: c, radius: 56 * s)),
    );
    canvas.drawCircle(
      c,
      56 * s,
      Paint()
        ..color = logam.withValues(alpha: .85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s,
    );

    _gambarGembok(canvas, c, s, logam);

    // Kilatan saat terbuka.
    if (buka > 0 && buka < 1) {
      canvas.drawCircle(
        c,
        (30 + 95 * buka) * s,
        Paint()
          ..color = _aksenTerang.withValues(alpha: (1 - buka) * .9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * s * (1 - buka * .6),
      );
    }

    // Percikan deterministik.
    if (rayakan > 0 && rayakan < 1) {
      final ease = 1 - (1 - rayakan) * (1 - rayakan);
      const warna = [_aksen, _aksenTerang, Colors.white, _aksenUjung];
      for (var i = 0; i < 34; i++) {
        final sudut = i * 137.5 * math.pi / 180;
        final laju = (54 + (i * 53 % 74)) * s;
        final p =
            c +
            Offset(
              math.cos(sudut) * laju * ease,
              math.sin(sudut) * laju * ease + 46 * s * rayakan * rayakan,
            );
        final w = warna[i % warna.length].withValues(alpha: 1 - rayakan);
        final r = (1.6 + (i % 4) * .8) * s;
        if (i % 3 == 0) {
          final k = r * 2.2;
          final cat = Paint()
            ..color = w
            ..strokeWidth = 1.3 * s
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(p + Offset(-k, 0), p + Offset(k, 0), cat);
          canvas.drawLine(p + Offset(0, -k), p + Offset(0, k), cat);
        } else {
          canvas.drawCircle(p, r, Paint()..color = w);
        }
      }
    }
  }

  void _gambarGembok(Canvas canvas, Offset c, double s, Color logam) {
    final amplitudo = buka > 0 ? 0.0 : math.sin(gemetar * math.pi) * 3 * s;
    final gesekX = math.sin(gemetar * 2 * math.pi * 7) * amplitudo;
    final miring = math.sin(gemetar * 2 * math.pi * 7 + 1) * amplitudo / s * .9;
    canvas.save();
    canvas.translate(gesekX, 0);
    canvas.translate(c.dx, c.dy);
    canvas.rotate(miring * math.pi / 180);
    canvas.translate(-c.dx, -c.dy);

    final badan = Rect.fromLTWH(c.dx - 24 * s, c.dy - 4 * s, 48 * s, 36 * s);
    // Gerendel: kaki kiri poros, kaki kanan terangkat saat terbuka.
    final kaki = 14 * s;
    final gerendel = Path()
      ..moveTo(c.dx - kaki, badan.top)
      ..lineTo(c.dx - kaki, badan.top - 12 * s)
      ..arcTo(
        Rect.fromLTRB(
          c.dx - kaki,
          badan.top - 12 * s - kaki,
          c.dx + kaki,
          badan.top - 12 * s + kaki,
        ),
        math.pi,
        math.pi,
        false,
      )
      ..lineTo(c.dx + kaki, badan.top);
    canvas.save();
    canvas.translate(0, -9 * s * buka);
    canvas.translate(c.dx - kaki, badan.top);
    canvas.rotate(-32 * buka * math.pi / 180);
    canvas.translate(-(c.dx - kaki), -badan.top);
    canvas.drawPath(
      gerendel,
      Paint()
        ..color = logam
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7 * s
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // Badan gembok.
    canvas.drawRRect(
      RRect.fromRectAndRadius(badan, Radius.circular(9 * s)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(logam, Colors.white, .18)!,
            logam,
            Color.lerp(logam, Colors.black, .25)!,
          ],
        ).createShader(badan),
    );
    // Lubang kunci; menyala saat terbuka.
    final pusat = Offset(c.dx, badan.top + 14 * s);
    if (buka > 0) {
      canvas.drawCircle(
        pusat,
        22 * s,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _aksenTerang.withValues(alpha: .95 * (1 - buka * .5)),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: pusat, radius: 22 * s)),
      );
    }
    canvas.drawCircle(pusat, 4.8 * s, Paint()..color = _keyhole);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(c.dx - 2.2 * s, pusat.dy + 2 * s, 4.4 * s, 10 * s),
        Radius.circular(2 * s),
      ),
      Paint()..color = _keyhole,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SegelGembokPainter old) =>
      old.gemetar != gemetar || old.buka != buka || old.rayakan != rayakan;
}
