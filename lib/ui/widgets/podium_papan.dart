import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'avatar_frame.dart';
import 'common.dart';
import 'tag_user.dart';
import 'warna_nama.dart';

/// Podium papan peringkat bersama (Giveaway/Level/Clan) — port persis
/// `BannerTiga` (LeaderboardScreen.kt) + `PodiumHalaman`/`Podium`/
/// `KolomPodium`/`kilauBanner` (ExploreScreen.kt) Kyora Kotlin.
///
/// Warna peringkat Kotlin **bukan** emas/perak/perunggu:
/// 1 = aksen aktif (KyoraPrimary), 2 = biru #3B82F6, 3 = perak #C0C7D4.
Color warnaPeringkat(int rank) => switch (rank) {
  1 => K.accent,
  2 => const Color(0xFF3B82F6),
  3 => const Color(0xFFC0C7D4),
  _ => K.accent,
};

/// Warna tier Level (`warnaTier` Kotlin, indeks 0 = Stone … 9 = Eternal).
Color warnaTierPapan(int indeks) => switch (indeks) {
  0 => const Color(0xFF9AA3B2),
  1 => const Color(0xFFE08A45),
  2 => const Color(0xFFCBD5E6),
  3 => K.gold,
  4 => const Color(0xFF2FD27A),
  5 => const Color(0xFF4FB8FF),
  6 => const Color(0xFFB076FF),
  7 => const Color(0xFFFF4D6D),
  8 => const Color(0xFFFF9F43),
  _ => const Color(0xFFB794FF),
};

/// Format angka ala Indonesia: 1234567 → "1.234.567" (`formatRupiah` Kotlin).
String formatRupiah(int nilai) {
  final raw = nilai.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) out.write('.');
    out.write(raw[i]);
  }
  return nilai < 0 ? '-$out' : out.toString();
}

/// Urutan kolom podium: 2 · 1 · 3.
const urutanKolomPodium = [2, 1, 3];

/// Tinggi balok podium per posisi (dp Kotlin).
double tinggiBalokPodium(int posisi) => switch (posisi) {
  1 => 60,
  2 => 44,
  _ => 34,
};

/// Lebar relatif kolom podium (weight Kotlin 0.92 / 1.12 / 0.92).
int flexKolomPodium(int posisi) => posisi == 1 ? 112 : 92;

/// Jeda masuk per kolom: tengah dulu, lalu kiri, lalu kanan.
double jedaMasukPodium(int posisi) => switch (posisi) {
  1 => 0,
  2 => 0.15,
  _ => 0.30,
};

/// Kemajuan masuk satu kolom dari kemajuan global [naik] 0..1
/// (`kemajuan(jeda)` Kotlin).
double kemajuanPodium(double naik, int posisi) {
  final jeda = jedaMasukPodium(posisi);
  return ((naik - jeda) / (1 - jeda)).clamp(0.0, 1.0);
}

/// Baris di bawah podium: peringkat 4..100 saja (filter Kotlin).
bool tampilDiDaftarPeringkat(int rank) => rank >= 4 && rank <= 100;

/// Satu baris peringkat di banner (`BarisPapan` Kotlin).
class BarisPapan {
  const BarisPapan({
    required this.rank,
    required this.nama,
    required this.avatar,
    required this.nilai,
    required this.keterangan,
    this.bingkai = '',
    this.centang,
    this.bingkaiCentang,
    this.lencanaClan,
    this.onTap,
  });

  final int rank;
  final String nama, avatar, nilai, keterangan, bingkai;
  final Color? centang;
  final BingkaiTagUser? bingkaiCentang;

  /// Badge clan lengkung (khusus papan Clan); menggantikan avatar+cincin.
  final Widget? lencanaClan;
  final VoidCallback? onTap;
}

/// Avatar pengguna + bingkai (`UserAvatar` Kotlin): foto sebesar [size],
/// bingkai boleh meluber keluar tanpa terpotong; tanpa foto tampil huruf
/// awal nama di atas permukaan kartu.
class AvatarPapan extends StatelessWidget {
  const AvatarPapan({
    super.key,
    required this.url,
    required this.nama,
    required this.size,
    this.bingkai = '',
  });

  final String url, nama, bingkai;
  final double size;

  @override
  Widget build(BuildContext context) {
    final adaBingkai = frameById(bingkai) != null;
    if (!adaBingkai) {
      if (url.isNotEmpty) {
        return ClipOval(
          child: Poster(url, width: size, height: size, label: nama),
        );
      }
      final awal = nama.trim();
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Color(0x0DFFFFFF),
          shape: BoxShape.circle,
        ),
        child: Text(
          awal.isEmpty ? '?' : awal[0].toUpperCase(),
          style: TextStyle(
            color: K.text,
            fontSize: size * 0.4,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    // FramedAvatar mengecilkan foto 9% per sisi; kompensasi supaya foto
    // tetap sebesar [size] seperti Kotlin, bingkainya meluber.
    final total = size / 0.82;
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        maxWidth: total,
        maxHeight: total,
        child: FramedAvatar(url: url, size: total, frameId: bingkai),
      ),
    );
  }
}

/// Nama + centang (`NamaBercentang` Kotlin): tebal, centang sebesar
/// fontSize + 2.5 dengan jarak 3.
class NamaBercentangPapan extends StatelessWidget {
  const NamaBercentangPapan({
    super.key,
    required this.nama,
    required this.fontSize,
    this.centang,
    this.bingkaiCentang,
    this.frameId = '',
    this.tengah = false,
  });

  final String nama;
  final double fontSize;
  final Color? centang;
  final BingkaiTagUser? bingkaiCentang;
  final String frameId;
  final bool tengah;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: tengah ? MainAxisSize.min : MainAxisSize.max,
    mainAxisAlignment: tengah
        ? MainAxisAlignment.center
        : MainAxisAlignment.start,
    children: [
      Flexible(
        child: NamaWarna(
          nama,
          id: idWarnaNama(frameId),
          cadangan: K.text,
          ukuran: fontSize,
          fontWeight: FontWeight.w700,
          textAlign: tengah ? TextAlign.center : null,
        ),
      ),
      if (centang case final warna?) ...[
        const SizedBox(width: 3),
        CentangUser(
          warna: warna,
          ukuran: fontSize + 2.5,
          bingkai: bingkaiCentang,
        ),
      ],
    ],
  );
}

/// Lencana peringkat (`LencanaPeringkat` Kotlin): tiga teratas lingkaran
/// penuh warna medali, sisanya lingkaran kaca netral berisi angka.
class LencanaPeringkat extends StatelessWidget {
  const LencanaPeringkat(this.rank, {super.key, this.ukuran = 34});

  final int rank;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final medali = rank >= 1 && rank <= 3;
    return Container(
      width: ukuran,
      height: ukuran,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: medali ? warnaPeringkat(rank) : const Color(0x1FFFFFFF),
      ),
      child: Text(
        '$rank',
        style: TextStyle(
          color: medali ? const Color(0xFF14161C) : K.muted,
          fontSize: ukuran * 0.40,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Banner podium tiga teratas (`BannerTiga` Kotlin): tanpa border, semburat
/// aksen + kilau menyapu, podium 2 · 1 · 3 setinggi 188.
class BannerTiga extends StatefulWidget {
  const BannerTiga({
    super.key,
    required this.label,
    required this.aksen,
    required this.baris,
  });

  final String label;
  final Color aksen;
  final List<BarisPapan> baris;

  @override
  State<BannerTiga> createState() => _BannerTigaState();
}

class _BannerTigaState extends State<BannerTiga> with TickerProviderStateMixin {
  // Satu jam podium 3.600 ms (cincin juara, bintang, kilau balok) dan jam
  // kilau banner 5.200 ms, sama seperti Kotlin.
  late final AnimationController _waktu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );
  late final AnimationController _kilau = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  );
  // Balok naik 420 + 120 ms EaseOutCubic saat pertama muncul.
  late final AnimationController _naik = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _waktu.stop();
      _kilau.stop();
      _naik.value = 1;
    } else {
      if (!_waktu.isAnimating) _waktu.repeat();
      if (!_kilau.isAnimating) _kilau.repeat();
      if (_naik.value == 0) _naik.forward();
    }
  }

  @override
  void dispose() {
    _waktu.dispose();
    _kilau.dispose();
    _naik.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aksen = widget.aksen;
    final top = [...widget.baris]..sort((a, b) => a.rank.compareTo(b.rank));
    final tiga = top.take(3).toList();
    final halamanClan = tiga.any((b) => b.lencanaClan != null);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: CustomPaint(
        foregroundPainter: _KilauBanner(_kilau),
        child: Container(
          padding: const EdgeInsets.only(top: 14, bottom: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                aksen.withValues(alpha: 0.24),
                aksen.withValues(alpha: 0.06),
                const Color(0x0DFFFFFF),
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(KyoraIcons.star, color: aksen, size: 18),
                    const SizedBox(width: 8),
                    const Text(
                      'TOP 3',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: aksen.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        widget.label,
                        style: TextStyle(
                          color: aksen,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 188,
                child: Stack(
                  children: [
                    if (!halamanClan)
                      Positioned.fill(
                        child: CustomPaint(painter: _KilauBintang(_waktu)),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 8,
                        children: [
                          for (final posisi in urutanKolomPodium)
                            Expanded(
                              flex: flexKolomPodium(posisi),
                              child: _KolomPodium(
                                baris: tiga
                                    .where((b) => b.rank == posisi)
                                    .firstOrNull,
                                posisi: posisi,
                                waktu: _waktu,
                                naik: _naik,
                              ),
                            ),
                        ],
                      ),
                    ),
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

/// Sapuan kilau diagonal tipis (`kilauBanner` Kotlin): aktif 0–60% siklus
/// 5.200 ms, lebar 35% banner, miring setinggi 60% banner.
class _KilauBanner extends CustomPainter {
  _KilauBanner(this.fase) : super(repaint: fase);
  final Animation<double> fase;

  @override
  void paint(Canvas canvas, Size size) {
    final s = fase.value / 0.6;
    if (s < 0 || s > 1) return;
    final lebar = size.width * 0.35;
    final x = -lebar + s * (size.width + lebar * 2);
    final miring = size.height * 0.6;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.03),
            Colors.white.withValues(alpha: 0.09),
            Colors.white.withValues(alpha: 0.03),
            Colors.transparent,
          ],
          begin: Alignment((x - lebar / 2) / size.width * 2 - 1, -1),
          end: Alignment((x + lebar / 2 + miring) / size.width * 2 - 1, 1),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_KilauBanner old) => false;
}

/// Bintang kecil berkedip di atas podium (`KILAU_BINTANG` Kotlin):
/// posisi pecahan ukuran + fase kedip masing-masing.
class _KilauBintang extends CustomPainter {
  _KilauBintang(this.waktu) : super(repaint: waktu);
  final Animation<double> waktu;

  static const _titik = [
    (0.10, 0.14, 0.0),
    (0.29, 0.42, 1.7),
    (0.50, 0.06, 3.1),
    (0.71, 0.34, 4.2),
    (0.91, 0.12, 5.5),
    (0.19, 0.66, 2.4),
    (0.84, 0.62, 0.9),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (fx, fy, fase) in _titik) {
      final denyut = math.sin(waktu.value * 2 * math.pi + fase) * 0.5 + 0.5;
      final pusat = Offset(size.width * fx, size.height * fy);
      final r = 2.5 + 3 * denyut;
      final a = 0.12 + 0.55 * denyut;
      final garis = Paint()
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: a);
      canvas.drawLine(pusat - Offset(r, 0), pusat + Offset(r, 0), garis);
      canvas.drawLine(pusat - Offset(0, r), pusat + Offset(0, r), garis);
      canvas.drawCircle(
        pusat,
        1.3,
        Paint()..color = const Color(0xFFFFE9A8).withValues(alpha: a * 0.8),
      );
    }
  }

  @override
  bool shouldRepaint(_KilauBintang old) => false;
}

class _KolomPodium extends StatelessWidget {
  const _KolomPodium({
    required this.baris,
    required this.posisi,
    required this.waktu,
    required this.naik,
  });

  final BarisPapan? baris;
  final int posisi;
  final Animation<double> waktu, naik;

  @override
  Widget build(BuildContext context) {
    final b = baris;
    final medali = warnaPeringkat(posisi);
    final juara = posisi == 1;
    final ukuranAvatar = juara ? 58.0 : 46.0;
    return AnimatedBuilder(
      animation: Listenable.merge([waktu, naik]),
      builder: (context, _) {
        final eased = Curves.easeOutCubic.transform(naik.value);
        final kemajuan = kemajuanPodium(eased, posisi);
        final denyut = math.sin(waktu.value * 2 * math.pi) * 0.5 + 0.5;
        final kolom = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (juara && b?.lencanaClan == null)
              Transform.translate(
                offset: Offset(0, -1.5 * denyut),
                child: Transform.scale(
                  scale: 1 + 0.16 * denyut,
                  child: Icon(KyoraIcons.star, color: medali, size: 18),
                ),
              ),
            if (b?.lencanaClan case final lencana?)
              SizedBox(
                height: ukuranAvatar + 10,
                width: double.infinity,
                child: Center(
                  child: OverflowBox(maxWidth: double.infinity, child: lencana),
                ),
              )
            else
              SizedBox(
                width: ukuranAvatar + 10,
                height: ukuranAvatar + 10,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _CincinPodium(
                          medali: medali,
                          juara: juara,
                          waktu: waktu.value,
                          denyut: denyut,
                        ),
                      ),
                    ),
                    if (b != null)
                      AvatarPapan(
                        url: b.avatar,
                        nama: b.nama,
                        size: ukuranAvatar,
                        bingkai: b.bingkai,
                      )
                    else
                      Container(
                        width: ukuranAvatar,
                        height: ukuranAvatar,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: K.muted.withValues(alpha: 0.14),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: NamaBercentangPapan(
                nama: b?.nama ?? '—',
                centang: b?.centang,
                bingkaiCentang: b?.bingkaiCentang,
                frameId: b?.bingkai ?? '',
                fontSize: juara ? 13 : 12,
                tengah: true,
              ),
            ),
            Text(
              b?.nilai ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: medali,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 6),
            _BalokPodium(
              posisi: posisi,
              medali: medali,
              tinggi: tinggiBalokPodium(posisi) * kemajuan,
              waktu: waktu.value,
            ),
          ],
        );
        return Opacity(
          opacity: kemajuan,
          child: b?.onTap == null
              ? kolom
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: b!.onTap,
                  child: kolom,
                ),
        );
      },
    );
  }
}

/// Cincin medali di sekeliling avatar podium: gradien sapu (berputar untuk
/// juara) setebal 3/2, plus halo radial berdenyut untuk juara.
class _CincinPodium extends CustomPainter {
  _CincinPodium({
    required this.medali,
    required this.juara,
    required this.waktu,
    required this.denyut,
  });

  final Color medali;
  final bool juara;
  final double waktu, denyut;

  @override
  void paint(Canvas canvas, Size size) {
    final tebal = juara ? 3.0 : 2.0;
    final pusat = size.center(Offset.zero);
    if (juara) {
      final rHalo = size.shortestSide * 0.78;
      canvas.drawCircle(
        pusat,
        rHalo,
        Paint()
          ..shader = RadialGradient(
            colors: [
              medali.withValues(alpha: 0.20 + 0.25 * denyut),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: pusat, radius: rHalo)),
      );
    }
    canvas.save();
    canvas.translate(pusat.dx, pusat.dy);
    if (juara) canvas.rotate(waktu * 2 * math.pi);
    canvas.translate(-pusat.dx, -pusat.dy);
    final rect = Offset.zero & size;
    canvas.drawCircle(
      pusat,
      size.shortestSide / 2 - tebal / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tebal
        ..shader = SweepGradient(
          colors: [
            medali,
            medali.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0.95),
            medali.withValues(alpha: 0.18),
            medali,
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CincinPodium old) =>
      old.medali != medali ||
      old.juara != juara ||
      old.waktu != waktu ||
      old.denyut != denyut;
}

/// Balok podium: gradien medali 0.55 → 0.08, tepi atas 14, border gradien
/// 0.85 → transparan, kilau diagonal menyapu (fase beda per posisi),
/// angka posisi 22 Black putih 0.92 di atas (jarak 3).
class _BalokPodium extends StatelessWidget {
  const _BalokPodium({
    required this.posisi,
    required this.medali,
    required this.tinggi,
    required this.waktu,
  });

  final int posisi;
  final Color medali;
  final double tinggi, waktu;

  @override
  Widget build(BuildContext context) {
    const bentuk = BorderRadius.vertical(top: Radius.circular(14));
    return ClipRRect(
      borderRadius: bentuk,
      child: CustomPaint(
        foregroundPainter: _KilauBalok(
          posisi: posisi,
          waktu: waktu,
          medali: medali,
        ),
        child: Container(
          width: double.infinity,
          height: tinggi,
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 3),
          decoration: BoxDecoration(
            borderRadius: bentuk,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                medali.withValues(alpha: 0.55),
                medali.withValues(alpha: 0.08),
              ],
            ),
          ),
          child: Text(
            '$posisi',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _KilauBalok extends CustomPainter {
  _KilauBalok({
    required this.posisi,
    required this.waktu,
    required this.medali,
  });
  final int posisi;
  final double waktu;
  final Color medali;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height <= 0) return;
    final x =
        ((waktu + posisi * 0.23) % 1) * size.width * 2.2 - size.width * 0.6;
    final rect = Rect.fromLTWH(x - 40, 0, 80, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.22),
            Colors.transparent,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(rect),
    );
    // Border 1 gradien medali 0.85 → transparan (atas ke bawah).
    final bentuk = RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: const Radius.circular(14),
      topRight: const Radius.circular(14),
    );
    canvas.drawRRect(
      bentuk.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [medali.withValues(alpha: 0.85), Colors.transparent],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_KilauBalok old) =>
      old.posisi != posisi || old.waktu != waktu || old.medali != medali;
}
