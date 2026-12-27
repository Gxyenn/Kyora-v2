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

/// Banner podium tiga teratas: permukaan kartu datar (`K.card` + hairline,
/// radius [K.radiusKartu]), satu aksen pada chip label, podium 2 · 1 · 3.
/// Tanpa gradien/glow/kilau berputar — hierarki dari ukuran avatar, bobot
/// teks, dan tinggi balok. Tinggi mengikuti isi (font besar tidak terpotong).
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

class _BannerTigaState extends State<BannerTiga>
    with SingleTickerProviderStateMixin {
  // Balok naik sekali saat pertama muncul (540 ms EaseOutCubic, jeda per
  // kolom); tidak ada animasi berulang lain di banner.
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
  Widget build(BuildContext context) {
    final aksen = widget.aksen;
    final top = [...widget.baris]..sort((a, b) => a.rank.compareTo(b.rank));
    final tiga = top.take(3).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(
        K.space16,
        K.space16,
        K.space16,
        K.space12,
      ),
      decoration: BoxDecoration(
        // Cahaya aksen dari belakang juara.
        gradient: RadialGradient(
          center: const Alignment(0, -.35),
          radius: 1,
          colors: [Color.alphaBlend(aksen.withValues(alpha: .26), K.card), K.card],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: aksen.withValues(alpha: .18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                  color: aksen.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  widget.label,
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
          const SizedBox(height: K.space16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: K.space8,
            children: [
              for (final posisi in urutanKolomPodium)
                Expanded(
                  flex: flexKolomPodium(posisi),
                  child: _KolomPodium(
                    baris: tiga.where((b) => b.rank == posisi).firstOrNull,
                    posisi: posisi,
                    naik: _naik,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KolomPodium extends StatelessWidget {
  const _KolomPodium({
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
    final medali = warnaPeringkat(posisi);
    final juara = posisi == 1;
    final ukuranAvatar = juara ? 60.0 : 48.0;
    return AnimatedBuilder(
      animation: naik,
      builder: (context, _) {
        final eased = Curves.easeOutCubic.transform(naik.value);
        final kemajuan = kemajuanPodium(eased, posisi);
        final kolom = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (juara && b != null)
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: CustomPaint(size: Size(26, 16), painter: MahkotaJuara()),
              ),
            if (b?.lencanaClan case final lencana?)
              SizedBox(
                height: ukuranAvatar + 8,
                width: double.infinity,
                child: Center(
                  child: OverflowBox(maxWidth: double.infinity, child: lencana),
                ),
              )
            else
              // Ring medali statis: juara penuh 2.5, lainnya 2 pada 55%.
              Container(
                width: ukuranAvatar + 8,
                height: ukuranAvatar + 8,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: juara ? medali : medali.withValues(alpha: 0.55),
                    width: juara ? 2.5 : 2,
                  ),
                  boxShadow: [
                    if (juara)
                      BoxShadow(
                        color: medali.withValues(alpha: .5),
                        blurRadius: 22,
                        blurStyle: BlurStyle.outer,
                      ),
                  ],
                ),
                child: b != null
                    ? AvatarPapan(
                        url: b.avatar,
                        nama: b.nama,
                        size: ukuranAvatar,
                        bingkai: b.bingkai,
                        userId: b.userId,
                      )
                    : Container(
                        width: ukuranAvatar,
                        height: ukuranAvatar,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: K.muted.withValues(alpha: 0.14),
                        ),
                      ),
              ),
            const SizedBox(height: K.space8),
            NamaBercentangPapan(
              nama: b?.nama ?? '—',
              centang: b?.centang,
              bingkaiCentang: b?.bingkaiCentang,
              frameId: b?.bingkai ?? '',
              fontSize: juara ? 13.5 : 12.5,
              tengah: true,
            ),
            const SizedBox(height: 2),
            Text(
              b?.nilai ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: juara ? K.text : K.secondaryText,
                fontSize: juara ? 12.5 : 11.5,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            if (b != null && b.keterangan.isNotEmpty)
              Text(
                b.keterangan,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 10.5,
                  height: 1.3,
                ),
              ),
            const SizedBox(height: K.space8),
            _BalokPodium(
              posisi: posisi,
              medali: medali,
              tinggi: tinggiBalokPodium(posisi) * kemajuan,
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

/// Balok podium datar: isian medali tipis (juara 18%, lainnya 12%/10%),
/// garis atas 2 warna medali, angka posisi 20 Black warna medali.
/// Tanpa gradien dan kilau menyapu.
class _BalokPodium extends StatelessWidget {
  const _BalokPodium({
    required this.posisi,
    required this.medali,
    required this.tinggi,
  });

  final int posisi;
  final Color medali;
  final double tinggi;

  @override
  Widget build(BuildContext context) {
    const bentuk = BorderRadius.vertical(top: Radius.circular(12));
    final alphaIsi = switch (posisi) {
      1 => 0.18,
      2 => 0.12,
      _ => 0.10,
    };
    return ClipRRect(
      borderRadius: bentuk,
      child: Container(
        width: double.infinity,
        height: tinggi,
        color: medali.withValues(alpha: alphaIsi),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 2,
              child: ColoredBox(
                color: medali.withValues(alpha: posisi == 1 ? 0.9 : 0.55),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.topCenter,
                child: Text(
                  '$posisi',
                  style: TextStyle(
                    color: medali,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
