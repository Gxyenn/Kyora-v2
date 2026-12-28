import 'package:flutter/material.dart';

import '../theme.dart';
import 'avatar_frame.dart';
import 'tag_user.dart';
import 'warna_nama.dart';

/// Podium papan peringkat bersama (Giveaway/Level/Clan), turunan tenang
/// dari `BannerTiga` Kyora Kotlin: info dan urutan kolom sama, permukaan
/// datar tanpa kilau/bintang/halo.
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

/// Tinggi balok podium per posisi.
double tinggiBalokPodium(int posisi) => switch (posisi) {
  1 => 56,
  2 => 42,
  _ => 32,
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
    this.userId = '',
  });

  final int rank;
  final String nama, avatar, nilai, keterangan, bingkai;

  /// Pemilik avatar, untuk gating GIF Google.
  final String userId;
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
    this.userId = '',
  });

  final String url, nama, bingkai, userId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final adaBingkai = frameById(bingkai) != null;
    if (!adaBingkai) {
      if (url.isNotEmpty) {
        // Lewat FramedAvatar supaya gating GIF Google sama di semua papan.
        return FramedAvatar(url: url, size: size, userId: userId);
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
        child: FramedAvatar(
          url: url,
          size: total,
          frameId: bingkai,
          userId: userId,
        ),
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

/// Tinggi podium kartu; tetap supaya halaman banner Explore dan kerangka
/// memuat selalu seukuran.
const double tinggiPodiumKartu = 240;

/// Tinggi tiap kartu per posisi.
double tinggiKartuPodium(int posisi) => switch (posisi) {
  1 => tinggiPodiumKartu,
  2 => 210,
  _ => 196,
};

/// Permukaan banner peringkat, sama di Explore dan halaman Leaderboard:
/// gradasi aksen, pendar lembut di belakang juara, dan taburan kilau.
class KartuBannerPapan extends StatelessWidget {
  const KartuBannerPapan({
    super.key,
    required this.aksen,
    required this.child,
  });

  final Color aksen;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(end: aksen),
    duration: const Duration(milliseconds: 420),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      child: child,
    ),
    builder: (context, warna, isi) {
      final w = warna ?? aksen;
      final bentuk = BorderRadius.circular(28);
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: bentuk,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(w.withValues(alpha: .34), K.sheetSurface),
              Color.alphaBlend(w.withValues(alpha: .08), K.sheetSurface),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: w.withValues(alpha: .18),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: bentuk,
          child: CustomPaint(painter: _PendarPanggung(w), child: isi),
        ),
      );
    },
  );
}

class _PendarPanggung extends CustomPainter {
  const _PendarPanggung(this.warna);
  final Color warna;

  /// Letak kilau (pecahan lebar, tinggi) dan jari-jarinya.
  static const _kilau = [
    (.07, .34, 2.6),
    (.17, .50, 1.6),
    (.31, .29, 2.0),
    (.69, .33, 1.6),
    (.83, .46, 2.4),
    (.94, .30, 1.8),
    (.90, .66, 1.4),
    (.08, .72, 1.4),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = Offset(size.width / 2, size.height * .46);
    final jari = size.width * .58;
    canvas.drawCircle(
      pusat,
      jari,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(warna, Colors.white, .25)!.withValues(alpha: .34),
            warna.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: pusat, radius: jari)),
    );
    // Kilau bintang empat sudut.
    final kuas = Paint()..color = Colors.white.withValues(alpha: .38);
    for (final (fx, fy, r) in _kilau) {
      final x = size.width * fx, y = size.height * fy;
      canvas.drawPath(
        Path()
          ..moveTo(x, y - r * 2)
          ..quadraticBezierTo(x, y, x + r * 2, y)
          ..quadraticBezierTo(x, y, x, y + r * 2)
          ..quadraticBezierTo(x, y, x - r * 2, y)
          ..quadraticBezierTo(x, y, x, y - r * 2)
          ..close(),
        kuas,
      );
    }
  }

  @override
  bool shouldRepaint(_PendarPanggung old) => old.warna != warna;
}

/// Panggung podium 2 · 1 · 3 yang naik bergantian saat muncul.
class PodiumKartu extends StatefulWidget {
  const PodiumKartu({super.key, required this.baris});
  final List<BarisPapan> baris;

  @override
  State<PodiumKartu> createState() => _PodiumKartuState();
}

class _PodiumKartuState extends State<PodiumKartu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _naik = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _naik.value = 1;
    } else if (_naik.value == 0) {
      _naik.forward();
    }
  }

  @override
  void dispose() {
    _naik.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: tinggiPodiumKartu,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      // Balok dirapatkan supaya terbaca sebagai satu panggung.
      spacing: 3,
      children: [
        for (final posisi in urutanKolomPodium)
          Expanded(
            flex: flexKolomPodium(posisi),
            child: _KartuJuara(
              baris: widget.baris.where((b) => b.rank == posisi).firstOrNull,
              posisi: posisi,
              naik: _naik,
            ),
          ),
      ],
    ),
  );
}

class _KartuJuara extends StatelessWidget {
  const _KartuJuara({
    required this.baris,
    required this.posisi,
    required this.naik,
  });

  final BarisPapan? baris;
  final int posisi;
  final Animation<double> naik;

  @override
  Widget build(BuildContext context) {
    final b = baris;
    final juara = posisi == 1;
    // Emas, perak, perunggu: langsung terbaca sebagai urutan juara.
    final medali = switch (posisi) {
      1 => K.gold,
      2 => const Color(0xFFC0C7D4),
      _ => const Color(0xFFE08A45),
    };
    final ukuran = juara ? 70.0 : 54.0;
    // Bingkai avatar sering membawa mahkota sendiri; mahkota tambahan hanya
    // untuk juara tanpa bingkai supaya tidak bertumpuk.
    final pakaiMahkota =
        juara && b?.lencanaClan == null && frameById(b?.bingkai ?? '') == null;
    final isi = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pakaiMahkota) ...[
          const CustomPaint(size: Size(30, 18), painter: MahkotaJuara()),
          const SizedBox(height: 3),
        ],
        // Ruang lebih di sekeliling avatar untuk hiasan bingkai.
        SizedBox(
          height: ukuran + 26,
          width: double.infinity,
          child: Center(
            child: b?.lencanaClan != null
                ? OverflowBox(maxWidth: double.infinity, child: b?.lencanaClan)
                : Container(
                    width: ukuran + 8,
                    height: ukuran + 8,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: medali, width: 2.5),
                      boxShadow: [
                        BoxShadow(
                          color: medali.withValues(alpha: juara ? .55 : .30),
                          blurRadius: juara ? 22 : 12,
                          blurStyle: BlurStyle.outer,
                        ),
                      ],
                    ),
                    child: b == null
                        ? null
                        : AvatarPapan(
                            url: b.avatar,
                            nama: b.nama,
                            size: ukuran,
                            bingkai: b.bingkai,
                            userId: b.userId,
                          ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        NamaBercentangPapan(
          nama: b?.nama ?? '—',
          centang: b?.centang,
          bingkaiCentang: b?.bingkaiCentang,
          frameId: b?.bingkai ?? '',
          fontSize: juara ? 13.5 : 12,
          tengah: true,
        ),
        const SizedBox(height: 2),
        Text(
          b?.nilai ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: medali,
            fontSize: juara ? 16 : 13,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (b != null && b.keterangan.isNotEmpty)
          Text(
            b.keterangan,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: K.muted, fontSize: 10),
          ),
      ],
    );
    final kartu = SizedBox(
      height: tinggiKartuPodium(posisi),
      child: Column(
        children: [
          // Font besar mengecilkan isi, bukan meluber keluar kolom.
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomCenter,
                child: SizedBox(width: c.maxWidth, child: isi),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _BalokPodium(posisi: posisi, warna: medali),
        ],
      ),
    );
    return AnimatedBuilder(
      animation: naik,
      child: b?.onTap == null
          ? kartu
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: b!.onTap,
              child: kartu,
            ),
      builder: (context, anak) {
        final k = kemajuanPodium(
          Curves.easeOutCubic.transform(naik.value),
          posisi,
        );
        return Opacity(
          opacity: k,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - k)),
            child: anak,
          ),
        );
      },
    );
  }
}

/// Balok podium: bidang atas miring dan muka depan dengan angka peringkat.
class _BalokPodium extends StatelessWidget {
  const _BalokPodium({required this.posisi, required this.warna});
  final int posisi;
  final Color warna;

  static const double _atas = 10;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: tinggiBalokPodium(posisi) + _atas,
    width: double.infinity,
    child: CustomPaint(
      painter: _PelukisBalok(warna, _atas),
      child: Padding(
        padding: const EdgeInsets.only(top: _atas),
        child: Center(
          child: Text(
            '$posisi',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: Colors.white,
              fontSize: posisi == 1 ? 32 : 22,
              height: 1,
              fontWeight: FontWeight.w900,
              shadows: [Shadow(color: warna, blurRadius: 14)],
            ),
          ),
        ),
      ),
    ),
  );
}

class _PelukisBalok extends CustomPainter {
  const _PelukisBalok(this.warna, this.atas);
  final Color warna;
  final double atas;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w * .10, 0)
        ..lineTo(w * .90, 0)
        ..lineTo(w, atas)
        ..lineTo(0, atas)
        ..close(),
      Paint()..color = Color.lerp(warna, Colors.white, .35)!,
    );
    final muka = Rect.fromLTRB(0, atas, w, h);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        muka,
        bottomLeft: const Radius.circular(10),
        bottomRight: const Radius.circular(10),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            warna.withValues(alpha: .75),
            warna.withValues(alpha: .10),
          ],
        ).createShader(muka),
    );
  }

  @override
  bool shouldRepaint(_PelukisBalok old) =>
      old.warna != warna || old.atas != atas;
}

/// Banner tiga teratas di halaman Leaderboard.
class BannerTiga extends StatelessWidget {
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
  Widget build(BuildContext context) => KartuBannerPapan(
    aksen: aksen,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 22,
          child: Row(
            children: [
              const Text(
                'TOP 3',
                style: TextStyle(
                  color: K.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: K.space8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: aksen.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: aksen,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: K.space12),
        PodiumKartu(baris: baris),
      ],
    ),
  );
}

/// Mahkota emas di atas juara 1.
class MahkotaJuara extends CustomPainter {
  const MahkotaJuara();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final bentuk = Path()
      ..moveTo(w * .08, h)
      ..lineTo(0, h * .2)
      ..lineTo(w * .3, h * .55)
      ..lineTo(w * .5, 0)
      ..lineTo(w * .7, h * .55)
      ..lineTo(w, h * .2)
      ..lineTo(w * .92, h)
      ..close();
    canvas.drawPath(
      bentuk,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDE68A), Color(0xFFF59E0B)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(MahkotaJuara oldDelegate) => false;
}
