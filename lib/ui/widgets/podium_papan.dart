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
  1 => 92,
  2 => 62,
  _ => 44,
};

/// Warna medali: emas, perak, perunggu.
Color warnaMedali(int posisi) => switch (posisi) {
  1 => K.gold,
  2 => const Color(0xFFC0C7D4),
  _ => const Color(0xFFE08A45),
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
    this.tagClan = '',
    this.warnaTag,
  });

  /// Tag clan untuk pil di bawah logo (papan Clan saja).
  final String tagClan;
  final Color? warnaTag;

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

/// Tinggi podium; tetap supaya kerangka memuat selalu seukuran.
const double tinggiPodiumKartu = 290;

/// Tinggi kolom (dari dasar) per posisi, dipakai kerangka memuat.
double tinggiKartuPodium(int posisi) => switch (posisi) {
  1 => tinggiPodiumKartu,
  2 => 232,
  _ => 210,
};

/// Permukaan banner peringkat, sama di Explore dan halaman Leaderboard:
/// kaca gelap bernuansa warna papan, garis tepi halus, dan pendar cahaya lembut.
class KartuBannerPapan extends StatelessWidget {
  const KartuBannerPapan({
    super.key,
    required this.aksen,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 14, 14, 14),
    this.sorot = false,
  });

  final Color aksen;
  final Widget child;
  final EdgeInsets padding;
  final bool sorot;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(end: aksen),
    duration: const Duration(milliseconds: 420),
    child: Padding(padding: padding, child: child),
    builder: (context, warna, isi) {
      final w = warna ?? aksen;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: w.withValues(alpha: .36)),
          boxShadow: [
            BoxShadow(
              color: w.withValues(alpha: .12),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(w.withValues(alpha: .30), K.latarAtas),
              Color.alphaBlend(w.withValues(alpha: .12), K.sheetSurface),
              Color.alphaBlend(w.withValues(alpha: .06), K.latarBawah),
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: CustomPaint(
            painter: _HiasanPapan(aksen: w, sorot: sorot),
            child: isi,
          ),
        ),
      );
    },
  );
}

class _HiasanPapan extends CustomPainter {
  const _HiasanPapan({required this.aksen, required this.sorot});
  final Color aksen;
  final bool sorot;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Pendar lembut di sudut atas-kiri mengikuti warna papan.
    final pendarAtas = Rect.fromCircle(
      center: Offset(w * .18, -h * .10),
      radius: w * .62,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [aksen.withValues(alpha: .22), aksen.withValues(alpha: 0)],
        ).createShader(pendarAtas),
    );
    if (sorot) {
      // Sorot panggung lembut untuk juara 1 di tengah.
      final panggung = Rect.fromCircle(
        center: Offset(w * .5, h * .28),
        radius: h * .68,
      );
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            colors: [
              K.gold.withValues(alpha: .16),
              aksen.withValues(alpha: .10),
              Colors.transparent,
            ],
            stops: const [0.0, 0.48, 1.0],
          ).createShader(panggung),
      );
      final cahaya = Path()
        ..moveTo(w * .40, 0)
        ..lineTo(w * .60, 0)
        ..lineTo(w * .74, h)
        ..lineTo(w * .26, h)
        ..close();
      canvas.drawPath(
        cahaya,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              K.gold.withValues(alpha: .14),
              aksen.withValues(alpha: .02),
            ],
          ).createShader(Offset.zero & size),
      );
    }
    final kerlip = Paint()..color = const Color(0x26FFFFFF);
    for (final (x, y, r) in const [
      (.15, .20, 4.0),
      (.84, .16, 4.5),
      (.64, .08, 3.5),
      (.91, .70, 3.2),
      (.08, .72, 3.0),
    ]) {
      final c = Offset(w * x, h * y);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
          ..close(),
        kerlip,
      );
    }
  }

  @override
  bool shouldRepaint(_HiasanPapan old) =>
      old.sorot != sorot || old.aksen != aksen;
}

/// Sayap daun emas di kiri-kanan avatar juara 1.
class _SayapJuara extends CustomPainter {
  const _SayapJuara();

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = size.center(Offset.zero);
    final r = size.height / 2;
    final cat = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFFDE68A).withValues(alpha: .88),
          const Color(0xFFD97706).withValues(alpha: .62),
        ],
      ).createShader(Offset.zero & size);
    for (final arah in const [-1.0, 1.0]) {
      for (var i = 0; i < 3; i++) {
        final y = pusat.dy - r * .42 + i * r * .44;
        final panjang = r * (1.52 - i * .18);
        canvas.drawPath(
          Path()
            ..moveTo(pusat.dx + arah * r * .55, y)
            ..quadraticBezierTo(
              pusat.dx + arah * r * 1.06,
              y + r * .05,
              pusat.dx + arah * panjang,
              y - r * .28,
            )
            ..quadraticBezierTo(
              pusat.dx + arah * r * 1.20,
              y + r * .38,
              pusat.dx + arah * r * .55,
              y + r * .38,
            )
            ..close(),
          cat,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SayapJuara old) => false;
}

/// Panggung podium 2 · 1 · 3 yang naik bergantian saat muncul.
class PodiumKartu extends StatefulWidget {
  const PodiumKartu({super.key, required this.baris, this.aksen});
  final List<BarisPapan> baris;
  final Color? aksen;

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
      spacing: K.space8,
      children: [
        for (final posisi in urutanKolomPodium)
          Expanded(
            flex: flexKolomPodium(posisi),
            child: _KartuJuara(
              baris: widget.baris.where((b) => b.rank == posisi).firstOrNull,
              posisi: posisi,
              naik: _naik,
              aksen: widget.aksen ?? K.accent,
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
    required this.aksen,
  });

  final BarisPapan? baris;
  final int posisi;
  final Animation<double> naik;
  final Color aksen;

  Widget? _potret(BarisPapan? b, double ukuran) {
    if (b == null) return null;
    // Clan tanpa logo memakai plat badge-nya.
    if (b.lencanaClan != null && b.avatar.isEmpty) {
      return OverflowBox(maxWidth: double.infinity, child: b.lencanaClan);
    }
    final juara = posisi == 1;
    final medali = warnaMedali(posisi);
    final berbingkai = frameById(b.bingkai) != null;
    final foto = AvatarPapan(
      url: b.avatar,
      nama: b.nama,
      size: ukuran,
      bingkai: b.bingkai,
      userId: b.userId,
    );
    // Bingkai pengguna sudah membawa mahkota/sayap sendiri.
    if (berbingkai) {
      if (!juara) return Center(child: foto);
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          foto,
          Positioned(
            top: -4,
            child: CustomPaint(
              size: Size(ukuran * .44, ukuran * .24),
              painter: const MahkotaJuara(),
            ),
          ),
        ],
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        if (juara)
          CustomPaint(
            size: Size(ukuran * 1.62, ukuran),
            painter: const _SayapJuara(),
          ),
        Container(
          padding: EdgeInsets.all(juara ? 3.2 : 2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(medali, Colors.white, .32)!,
                medali,
                Color.lerp(medali, Colors.black, .28)!,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: medali.withValues(alpha: juara ? .36 : .20),
                blurRadius: juara ? 14 : 8,
              ),
            ],
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: K.sheetSurface,
            ),
            child: Padding(padding: const EdgeInsets.all(1.5), child: foto),
          ),
        ),
        if (juara)
          Positioned(
            top: 2,
            child: CustomPaint(
              size: Size(ukuran * .56, ukuran * .28),
              painter: const MahkotaJuara(),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = baris;
    final juara = posisi == 1;
    final medali = warnaMedali(posisi);
    final ukuran = juara ? 66.0 : 50.0;
    final isi = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: juara ? ukuran * 1.56 : ukuran * 1.32,
          width: double.infinity,
          child: _potret(b, ukuran),
        ),
        if (b != null && b.tagClan.isNotEmpty && b.avatar.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2.5),
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                (b.warnaTag ?? medali).withValues(alpha: .32),
                K.sheetSurface,
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: (b.warnaTag ?? medali).withValues(alpha: .50),
              ),
            ),
            child: Text(
              b.tagClan,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
              ),
            ),
          ),
          const SizedBox(height: 5),
        ],
        NamaBercentangPapan(
          nama: b?.nama ?? '—',
          centang: b?.centang,
          bingkaiCentang: b?.bingkaiCentang,
          frameId: b?.bingkai ?? '',
          fontSize: juara ? 13.5 : 12,
          tengah: true,
        ),
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
          decoration: BoxDecoration(
            color: juara
                ? K.gold.withValues(alpha: .16)
                : const Color(0x16FFFFFF),
            borderRadius: BorderRadius.circular(50),
            border: Border.all(
              color: juara
                  ? K.gold.withValues(alpha: .38)
                  : const Color(0x22FFFFFF),
            ),
          ),
          child: Text(
            b?.nilai ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: juara ? const Color(0xFFFDE68A) : K.text,
              fontSize: juara ? 14 : 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (b != null && b.keterangan.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            b.keterangan,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.secondaryText,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
    final dasarBalok = Color.alphaBlend(
      aksen.withValues(alpha: .14),
      K.sheetSurface,
    );
    final balok = Container(
      height: tinggiBalokPodium(posisi),
      width: double.infinity,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(
          top: BorderSide(color: medali.withValues(alpha: .72), width: 2.5),
          left: BorderSide(color: medali.withValues(alpha: .72), width: 0.7),
          right: BorderSide(color: medali.withValues(alpha: .72), width: 0.7),
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              medali.withValues(alpha: juara ? .30 : .20),
              dasarBalok,
            ),
            Color.alphaBlend(
              medali.withValues(alpha: .05),
              K.latarBawah.withValues(alpha: .92),
            ),
          ],
        ),
      ),
      child: Container(
        width: juara ? 40 : 32,
        height: juara ? 40 : 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: medali.withValues(alpha: .16),
          border: Border.all(color: medali.withValues(alpha: .42)),
        ),
        child: Text(
          '$posisi',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: Color.lerp(medali, Colors.white, .22),
            fontSize: juara ? 20 : 16,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
    final kolom = Column(
      children: [
        Expanded(
          // Font besar mengecilkan isi, bukan meluber keluar kolom.
          child: LayoutBuilder(
            builder: (context, c) => Align(
              alignment: Alignment.bottomCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(width: c.maxWidth, child: isi),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        balok,
      ],
    );
    return AnimatedBuilder(
      animation: naik,
      child: b?.onTap == null
          ? kolom
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: b!.onTap,
              child: kolom,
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

/// Judul banner per papan.
String judulBannerPapan(String label) => switch (label) {
  'CLAN' => 'Clan Teratas',
  'GIVEAWAY' => 'Giveaway Teratas',
  _ => 'Level Teratas',
};

/// Keterangan urutan per papan.
String dasarBannerPapan(String label) =>
    label == 'GIVEAWAY' ? 'Peringkat Hari' : 'Peringkat Level';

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
    sorot: true,
    padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 28,
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.gold.withValues(alpha: .16),
                  border: Border.all(color: K.gold.withValues(alpha: .35)),
                ),
                child: const CustomPaint(
                  size: Size(14, 10),
                  painter: MahkotaJuara(),
                ),
              ),
              const SizedBox(width: K.space8),
              Expanded(
                child: Text(
                  judulBannerPapan(label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: K.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .2,
                  ),
                ),
              ),
              const SizedBox(width: K.space8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: aksen.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(color: aksen.withValues(alpha: .38)),
                ),
                child: Text(
                  dasarBannerPapan(label),
                  maxLines: 1,
                  style: TextStyle(
                    color: Color.lerp(aksen, Colors.white, .72),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: K.space8),
        PodiumKartu(baris: baris, aksen: aksen),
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
      ..moveTo(w * .10, h)
      ..lineTo(0, h * .24)
      ..lineTo(w * .30, h * .58)
      ..lineTo(w * .50, h * .04)
      ..lineTo(w * .70, h * .58)
      ..lineTo(w, h * .24)
      ..lineTo(w * .90, h)
      ..close();
    canvas.drawPath(
      bentuk,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFEF08A), Color(0xFFF59E0B)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(MahkotaJuara oldDelegate) => false;
}
