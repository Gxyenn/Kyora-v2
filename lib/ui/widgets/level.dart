import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/cache_swr.dart';
import '../../data/cloud_api.dart';
import '../theme.dart';
import 'clan_badge.dart';
import '../kyora_icons.dart';
import 'mode_ringan.dart';
import 'efek_ketuk.dart';

/// Level & XP — port `XpStore.kt` + `Level.kt`: 1.000 XP = 1 level, mulai Lv.1.
const int xpPerLevel = 1000;
const int xpPerMenit = 100;

/// Akun Developer selalu di level maksimum (tier Eternal), sama dengan Kotlin.
const int xpEternal = 149999999;

class TierLevel {
  const TierLevel(this.nama, this.batas, this.warna, this.aksen);
  final String nama;
  final int batas;
  final Color warna, aksen;
}

const List<TierLevel> daftarTier = [
  TierLevel('Stone', 1, Color(0xFF9AA3B2), Color(0xFFD3D9E3)),
  TierLevel('Bronze', 50, Color(0xFFE08A45), Color(0xFFFFC890)),
  TierLevel('Silver', 100, Color(0xFFCBD5E6), Color(0xFFFFFFFF)),
  TierLevel('Gold', 400, Color(0xFFFFC53D), Color(0xFFFFF0B0)),
  TierLevel('Emerald', 1500, Color(0xFF2FD27A), Color(0xFFB8FFD9)),
  TierLevel('Sapphire', 5500, Color(0xFF4FB8FF), Color(0xFFC4EAFF)),
  TierLevel('Amethyst', 10000, Color(0xFFB076FF), Color(0xFFE6D0FF)),
  TierLevel('Ruby Star', 25000, Color(0xFFFF4D6D), Color(0xFFFFB3C1)),
  TierLevel('Celestial', 75000, Color(0xFFFF9F43), Color(0xFFFFE0B0)),
  TierLevel('Eternal', 150000, Color(0xFFB794FF), Color(0xFFFF9AE0)),
];

const List<Color> _pelangi = [
  Color(0xFFFF5CA8),
  Color(0xFFFFD76A),
  Color(0xFF3DE0D0),
  Color(0xFF7C8CFF),
  Color(0xFFFF5CA8),
];

int levelDariXp(int xp) => (xp ~/ xpPerLevel) + 1;

int indeksTier(int level) {
  var idx = 0;
  for (var i = 0; i < daftarTier.length; i++) {
    if (level >= daftarTier[i].batas) idx = i;
  }
  return idx;
}

/// Ukuran lencana level bertingkat mengikuti tier: makin tinggi tier,
/// makin besar emblem, huruf, dan ruangnya (tetap muat di baris sempit).
double skalaLencanaLevel(int idx) => switch (idx) {
  >= 9 => 1.28,
  >= 6 => 1.16,
  >= 3 => 1.07,
  _ => 1.0,
};

String _angka(int v) => v.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]}.',
);

/// Cache XP bersama; permintaan dikumpulkan supaya satu daftar = satu panggilan.
class XpStore {
  static final ValueNotifier<Map<String, int>> data = ValueNotifier({});
  static final Map<String, DateTime> _diambil = {};
  static final Set<String> _antrean = {};
  static bool _jalan = false;
  static int _generasi = 0;

  /// Batas entri cache XP (paling lama dibuang lebih dulu).
  static const maksEntri = 500;

  /// Buang cache XP saat logout/ganti akun; hasil permintaan yang
  /// sedang berjalan dari ruang lama dibuang lewat [_generasi].
  static void bersihkanCache() {
    _generasi++;
    _diambil.clear();
    _antrean.clear();
    if (data.value.isNotEmpty) data.value = {};
  }

  static void minta(CloudApi cloud, String userId) {
    CacheStatisAkun.daftarkan(bersihkanCache);
    if (userId.isEmpty) return;
    final waktu = _diambil[userId];
    if (waktu != null &&
        DateTime.now().difference(waktu) < const Duration(minutes: 5)) {
      return;
    }
    _diambil.remove(userId);
    _diambil[userId] = DateTime.now();
    while (_diambil.length > maksEntri) {
      final lama = _diambil.keys.first;
      _diambil.remove(lama);
      if (data.value.containsKey(lama)) {
        data.value = {...data.value}..remove(lama);
      }
    }
    _antrean.add(userId);
    if (_jalan) return;
    _jalan = true;
    scheduleMicrotask(() => _kuras(cloud));
  }

  static Future<void> _kuras(CloudApi cloud) async {
    final generasi = _generasi;
    try {
      while (_antrean.isNotEmpty) {
        final ids = _antrean.take(50).toList();
        _antrean.removeAll(ids);
        try {
          final hasil = await cloud.fetchXpBanyak(ids);
          if (generasi != _generasi) return;
          final baru = {...data.value, ...hasil};
          while (baru.length > maksEntri) {
            baru.remove(baru.keys.first);
          }
          data.value = baru;
        } catch (_) {
          // Badge hanya pelengkap; dicoba lagi pada permintaan berikutnya.
          ids.forEach(_diambil.remove);
        }
      }
    } finally {
      _jalan = false;
      // Permintaan yang masuk sesudah cache dibersihkan (generasi baru)
      // tetap harus dikuras, bukan menunggu permintaan berikutnya.
      if (_antrean.isNotEmpty) {
        _jalan = true;
        scheduleMicrotask(() => _kuras(cloud));
      }
    }
  }
}

/// Fase 0..1 yang berulang. Diam bila animasi dimatikan atau [aktif] false.
class _Fase extends StatefulWidget {
  const _Fase({required this.builder, this.aktif = true});
  final bool aktif;
  final Widget Function(BuildContext, Animation<double>) builder;

  @override
  State<_Fase> createState() => _FaseState();
}

class _FaseState extends State<_Fase> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  void _atur() {
    final jalan = widget.aktif && hiasanBergerak(context);
    if (jalan && !_c.isAnimating) {
      _c.repeat();
    } else if (!jalan) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _atur();
  }

  @override
  void didUpdateWidget(_Fase oldWidget) {
    super.didUpdateWidget(oldWidget);
    _atur();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: widget.builder(context, _c));
}

/// Emblem permata per tier: makin tinggi makin ramai (aura, sinar, orbit, cincin).
class EmblemLevel extends StatelessWidget {
  const EmblemLevel({
    super.key,
    required this.level,
    required this.ukuran,
    this.bergerak = true,
  });
  final int level;
  final double ukuran;
  final bool bergerak;

  @override
  Widget build(BuildContext context) {
    final idx = indeksTier(level);
    return _Fase(
      aktif: bergerak && idx >= 1,
      builder: (_, fase) => CustomPaint(
        size: Size.square(ukuran),
        painter: _PelukisEmblem(idx, fase),
      ),
    );
  }
}

class _PelukisEmblem extends CustomPainter {
  _PelukisEmblem(this.idx, this.fase) : super(repaint: fase);
  final int idx;
  final Animation<double> fase;

  static const _tau = math.pi * 2;

  Path _bintang(Offset c, double r, int ujung, double dalam) {
    final path = Path();
    for (var i = 0; i < ujung * 2; i++) {
      final a = i / (ujung * 2) * _tau - math.pi / 2;
      final j = i.isEven ? r : r * dalam;
      final p = c + Offset(math.cos(a), math.sin(a)) * j;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  /// Bentuk inti: batu, koin segi, permata, bintang, lalu berlian.
  Path _badan(Offset c, double r) => switch (idx) {
    0 => _bintang(c, r * .62, 4, .86),
    1 || 2 || 3 => _bintang(c, r * .66, 3, .92),
    4 => _bintang(c, r * .68, 3, .87),
    6 => _bintang(c, r * .8, 4, .42),
    7 => _bintang(c, r * .8, 5, .5),
    8 => _bintang(c, r * .78, 8, .62),
    _ =>
      Path()
        ..moveTo(c.dx - r * .36, c.dy - r * .48)
        ..lineTo(c.dx + r * .36, c.dy - r * .48)
        ..lineTo(c.dx + r * .64, c.dy - r * .14)
        ..lineTo(c.dx, c.dy + r * .62)
        ..lineTo(c.dx - r * .64, c.dy - r * .14)
        ..close(),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final t = daftarTier[idx];
    final p = fase.value;
    final napas = .5 + .5 * math.sin(p * _tau);
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final kotak = Rect.fromCircle(center: c, radius: r);

    if (idx >= 1) {
      final kuat = (.18 + .045 * idx) * (.65 + .35 * napas);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              t.warna.withValues(alpha: kuat.clamp(0.0, 1.0)),
              t.warna.withValues(alpha: 0),
            ],
          ).createShader(kotak),
      );
    }

    if (idx >= 6) {
      final sinar = Paint()
        ..color = t.aksen.withValues(alpha: .55)
        ..strokeWidth = r * .04
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 12; i++) {
        final a = (i / 12 + p / 4) * _tau;
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(
          c + d * (r * .7),
          c + d * (r * (i.isEven ? .98 : .84)),
          sinar,
        );
      }
    }

    if (idx >= 9) {
      // Sayap Eternal.
      for (final sisi in const [-1.0, 1.0]) {
        for (var k = 0; k < 3; k++) {
          final y = c.dy - r * .2 + k * r * .2;
          canvas.drawPath(
            Path()
              ..moveTo(c.dx + sisi * r * .3, y)
              ..lineTo(
                c.dx + sisi * r * (.99 - k * .1),
                y - r * (.28 - k * .05) - r * .05 * napas,
              )
              ..lineTo(c.dx + sisi * r * .4, y + r * .16)
              ..close(),
            Paint()..color = t.aksen.withValues(alpha: .85 - k * .2),
          );
        }
      }
    }

    final badan = _badan(c, r);
    canvas.drawPath(
      badan,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.aksen, t.warna, Color.lerp(t.warna, Colors.black, .55)!],
        ).createShader(kotak),
    );

    canvas.save();
    canvas.clipPath(badan);
    // Faset: separuh atas lebih terang.
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - r, c.dy - r)
        ..lineTo(c.dx + r, c.dy - r)
        ..lineTo(c.dx, c.dy)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: .26),
    );
    canvas.drawCircle(
      c,
      r * .24,
      Paint()..color = Colors.white.withValues(alpha: .12 + .16 * napas),
    );
    // Kilatan melintas.
    if (idx >= 1 && p > 0 && p < .4) {
      final x = c.dx - r * 1.2 + r * 2.4 * (p / .4);
      canvas.drawLine(
        Offset(x + r * .35, c.dy - r),
        Offset(x - r * .35, c.dy + r),
        Paint()
          ..color = Colors.white.withValues(alpha: .7)
          ..strokeWidth = r * .2,
      );
    }
    canvas.restore();

    if (idx >= 8) {
      canvas.drawCircle(
        c,
        r * .93,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .055
          ..shader = SweepGradient(
            colors: idx >= 9 ? _pelangi : [t.warna, t.aksen, t.warna],
            transform: GradientRotation(p * _tau),
          ).createShader(kotak),
      );
    }

    // Percikan mengorbit: jumlahnya bertambah mengikuti tier.
    final percik = idx < 3 ? 0 : math.min(idx - 2, 4);
    for (var k = 0; k < percik; k++) {
      final a = (p + k / percik) * _tau;
      final kedip = .5 + .5 * math.sin((p * 3 + k * .33) * _tau);
      canvas.drawPath(
        _bintang(
          c + Offset(math.cos(a), math.sin(a)) * (r * .82),
          r * .16 * (.5 + .5 * kedip),
          4,
          .22,
        ),
        Paint()..color = Colors.white.withValues(alpha: .55 + .45 * kedip),
      );
    }
  }

  @override
  bool shouldRepaint(_PelukisEmblem oldDelegate) => oldDelegate.idx != idx;
}

/// Badge "Lv.N". Tanpa garis tepi: isian berkaca, pendar, dan kilau yang lewat.
/// Diketuk = popup progres level.
class LencanaLevel extends StatelessWidget {
  const LencanaLevel({
    super.key,
    required this.xp,
    this.besar = false,
    this.kecil = false,
  });
  final int xp;
  final bool besar;

  /// Varian ringkas seukuran nama (komentar): tinggi 20, huruf 9.
  final bool kecil;

  @override
  Widget build(BuildContext context) {
    final level = levelDariXp(xp);
    final idx = indeksTier(level);
    final t = daftarTier[idx];
    final radius = BorderRadius.circular(50);
    final skala = besar ? 1.24 : skalaLencanaLevel(idx);
    final huruf =
        (kecil
            ? 9.0
            : besar
            ? 12.5
            : 10.0) *
        (skala >= 1.15 ? 1.1 : 1.0);
    final ukuranEmblem = math.min(
      (kecil
              ? 13.5
              : besar
              ? 22.0
              : 16.0) *
          skala,
      kecil
          ? 15.0
          : besar
          ? 23.0
          : 18.0,
    );
    final padKanan =
        (kecil
            ? 6.0
            : besar
            ? 9.0
            : 7.0) +
        (idx >= 6 ? 1.0 : 0.0);

    return Semantics(
      button: true,
      label: 'Level $level, ${t.nama}. Buka progres level',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            EfekKetuk.lalu(context, () => tampilkanPopupLevel(context, xp)),
        child: EfekKetuk(
          warna: t.warna,
          child: _Fase(
            aktif: idx >= 3,
            builder: (_, fase) => AnimatedBuilder(
              animation: fase,
              builder: (_, _) {
                final p = fase.value;
                final napas = .5 + .5 * math.sin(p * math.pi * 2);
                final x = -2.0 + p * 6;
                final isiLencana = DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      colors: [
                        Color.lerp(t.warna, Colors.black, .45)!,
                        Color.lerp(t.aksen, Colors.black, .62)!,
                      ],
                    ),
                    boxShadow: [
                      if (idx >= 5)
                        BoxShadow(
                          color: t.warna.withValues(alpha: .25 + .3 * napas),
                          blurRadius: besar ? 14 : 9,
                        ),
                    ],
                  ),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      gradient: idx >= 3
                          ? LinearGradient(
                              begin: Alignment(x - .6, -1),
                              end: Alignment(x + .6, 1),
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                (idx >= 9 ? _pelangi[1] : Colors.white)
                                    .withValues(alpha: .38),
                                Colors.white.withValues(alpha: 0),
                              ],
                            )
                          : null,
                    ),
                    // Tinggi tetap (24 / 30 besar) supaya sejajar persis
                    // dengan badge clan di sebelahnya di baris identitas.
                    child: SizedBox(
                      height: kecil
                          ? 20
                          : besar
                          ? 30
                          : 24,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          besar ? 4 : 3,
                          0,
                          padKanan,
                          0,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            EmblemLevel(level: level, ukuran: ukuranEmblem),
                            const SizedBox(width: 3),
                            Text(
                              'Lv.$level',
                              style: TextStyle(
                                color: Color.lerp(t.aksen, Colors.white, .55),
                                fontSize: huruf,
                                height: 1,
                                fontWeight: FontWeight.w800,
                                shadows: idx >= 6
                                    ? [Shadow(color: t.warna, blurRadius: 8)]
                                    : null,
                              ),
                            ),
                            if (besar && idx >= 6) ...[
                              const SizedBox(width: 5),
                              Text(
                                t.nama.toUpperCase(),
                                style: TextStyle(
                                  color: t.aksen,
                                  fontSize: huruf * .72,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: .8,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
                // Cincin tipis berkilau untuk tier menengah ke atas.
                if (idx < 4) return isiLencana;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: t.aksen.withValues(alpha: .28 + .28 * napas),
                      width: 1,
                    ),
                  ),
                  child: isiLencana,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Badge untuk pengguna lain (chat, komentar). Kosong selama datanya belum ada.
class LencanaLevelUser extends StatelessWidget {
  const LencanaLevelUser({
    super.key,
    required this.cloud,
    required this.userId,
    this.developer = false,
    this.besar = false,
    this.kecil = false,
    this.mentokKiri = false,
    this.tanpaClan = false,
  });
  final CloudApi cloud;
  final String userId;
  final bool developer;
  final bool besar;

  /// Badge ringkas seukuran nama (komentar).
  final bool kecil;

  /// Badge clan mentok sisi kiri baris identitas (chat/komentar),
  /// rata dengan badge peran di baris yang sama/di atasnya.
  final bool mentokKiri;

  /// Hanya pil level; badge clan dipasang sendiri oleh pemanggil.
  final bool tanpaClan;

  @override
  Widget build(BuildContext context) {
    if (tanpaClan) return _level();
    // Wrap: lencana turun baris bila ruangnya tidak cukup.
    return Wrap(
      spacing: 5,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Lebih tinggi daripada pil level: kotak badge juga memuat sayap
        // dan mahkota, jadi pitanya sendiri baru terlihat seukuran pil.
        LencanaClanUser(
          userId,
          tinggi: kecil
              ? 27
              : besar
              ? 40
              : 34,
          mentokKiri: mentokKiri,
        ),
        _level(),
      ],
    );
  }

  Widget _level() {
    if (developer) {
      return LencanaLevel(xp: xpEternal, besar: besar, kecil: kecil);
    }
    XpStore.minta(cloud, userId);
    return ValueListenableBuilder<Map<String, int>>(
      valueListenable: XpStore.data,
      builder: (_, peta, _) {
        final xp = peta[userId];
        return xp == null
            ? const SizedBox.shrink()
            : LencanaLevel(xp: xp, besar: besar, kecil: kecil);
      },
    );
  }
}

/// Bilah progres bergradasi yang mengisi dengan mulus.
class _Bilah extends StatelessWidget {
  const _Bilah({required this.nilai, required this.tier, this.tinggi = 6});
  final double nilai, tinggi;
  final TierLevel tier;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(50),
    child: ColoredBox(
      color: Colors.white.withValues(alpha: .10),
      child: SizedBox(
        height: tinggi,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: nilai.clamp(0.0, 1.0)),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(50),
                gradient: LinearGradient(colors: [tier.warna, tier.aksen]),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Kartu progres di profil. Diketuk = popup progres level.
class KartuLevel extends StatelessWidget {
  const KartuLevel({super.key, required this.xp});
  final int xp;

  @override
  Widget build(BuildContext context) {
    final level = levelDariXp(xp);
    final t = daftarTier[indeksTier(level)];
    final sisa = xp % xpPerLevel;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => tampilkanPopupLevel(context, xp),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              colors: [
                t.warna.withValues(alpha: .22),
                Colors.white.withValues(alpha: .05),
              ],
            ),
          ),
          child: Row(
            children: [
              EmblemLevel(level: level, ukuran: 46),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Lv.$level · ${t.nama}',
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          xp == xpEternal
                              ? 'LEVEL MAKS'
                              : '$sisa/$xpPerLevel XP',
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    _Bilah(nilai: sisa / xpPerLevel, tier: t),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Popup "Progres Level": emblem besar, progres, dan seluruh tier.
Future<void> tampilkanPopupLevel(BuildContext context, int xp) {
  final diam = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tutup',
    barrierColor: Colors.black.withValues(alpha: .65),
    transitionDuration: diam
        ? Duration.zero
        : const Duration(milliseconds: 420),
    pageBuilder: (_, _, _) => _PopupLevel(xp: xp),
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: const Interval(0, .5)),
      child: ScaleTransition(
        scale: Tween(begin: .82, end: 1.0).animate(
          CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeIn,
          ),
        ),
        child: child,
      ),
    ),
  );
}

class _PopupLevel extends StatelessWidget {
  const _PopupLevel({required this.xp});
  final int xp;

  @override
  Widget build(BuildContext context) {
    final level = levelDariXp(xp);
    final idx = indeksTier(level);
    final t = daftarTier[idx];
    final berikut = idx + 1 < daftarTier.length ? daftarTier[idx + 1] : null;
    final menit = xp ~/ xpPerMenit;

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Material(
              color: K.sheetSurface,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [
                      t.warna.withValues(alpha: .26),
                      t.warna.withValues(alpha: 0),
                    ],
                  ),
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(18),
                  children: [
                    Center(child: EmblemLevel(level: level, ukuran: 112)),
                    Text(
                      t.nama.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: t.aksen,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 3,
                      ),
                    ),
                    Text(
                      'Level ${_angka(level)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: K.text,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        shadows: [Shadow(color: t.warna, blurRadius: 18)],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _Bilah(
                      nilai: berikut == null
                          ? 1
                          : (level - t.batas) / (berikut.batas - t.batas),
                      tier: t,
                      tinggi: 9,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      berikut == null
                          ? 'Tier tertinggi'
                          : '${_angka(berikut.batas - level)} level lagi ke ${berikut.nama}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: K.muted, fontSize: 11.5),
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < daftarTier.length; i++)
                      _BarisTier(i: i, sekarang: idx),
                    const SizedBox(height: 10),
                    Text(
                      'EXP ${_angka(xp)}  ·  Waktu ${menit ~/ 60}j ${menit % 60}m',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarisTier extends StatelessWidget {
  const _BarisTier({required this.i, required this.sekarang});
  final int i, sekarang;

  @override
  Widget build(BuildContext context) {
    final t = daftarTier[i];
    final aktif = i == sekarang;
    final terbuka = i <= sekarang;
    final isi = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        children: [
          Opacity(
            opacity: terbuka ? 1 : .4,
            child: EmblemLevel(level: t.batas, ukuran: 40, bergerak: aktif),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.nama,
                  style: TextStyle(
                    color: t.warna.withValues(alpha: terbuka ? 1 : .45),
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  i + 1 < daftarTier.length
                      ? 'Level ${_angka(t.batas)} – ${_angka(daftarTier[i + 1].batas - 1)}'
                      : 'Level ${_angka(t.batas)}+',
                  style: const TextStyle(color: K.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          Icon(
            terbuka ? KyoraIcons.checkCircle : KyoraIcons.lock,
            size: 20,
            color: aktif
                ? Colors.white
                : terbuka
                ? K.success
                : K.muted.withValues(alpha: .6),
          ),
        ],
      ),
    );
    if (!aktif) return isi;

    // Satu-satunya elemen bergaris tepi: tier sekarang, dengan kilau ungu.
    return _Fase(
      builder: (_, fase) => AnimatedBuilder(
        animation: fase,
        child: isi,
        builder: (_, child) => Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.all(1.4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: SweepGradient(
              colors: const [
                Color(0x337052E8),
                Color(0xFFB794FF),
                Colors.white,
                Color(0xFF7052E8),
                Color(0x337052E8),
              ],
              transform: GradientRotation(fase.value * math.pi * 2),
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16.6),
              color: Color.alphaBlend(
                t.warna.withValues(alpha: .14),
                K.sheetSurface,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
