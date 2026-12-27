import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../kyora_icons.dart';
import '../theme.dart';
import 'clan_emblem_data.dart';
import 'clan_ui.dart' show bacaPath;
import 'kyora_komponen.dart';

/// Komponen + logika bersama gacha personal (Border/Warna Nama) dan gacha
/// clan, disalin dari `GachaUi.kt`, `KyrstalScreen.kt`, `ClanGacha.kt`,
/// `components/Kyrstal.kt`, dan `GayaWarnaClan.kt` Kyora Kotlin.

// ---------------------------------------------------------------------------
// Raritas personal: kode server basic/langka/super/epik/legendaris/mythic/
// imortal (`warnaRaritas` Kotlin).
// ---------------------------------------------------------------------------

const warnaRaritasGacha = <String, Color>{
  'basic': Color(0xFF9CA3C7),
  'langka': Color(0xFF4ADE80),
  'super': Color(0xFF5EA8FF),
  'epik': Color(0xFFB06BFF),
  'legendaris': Color(0xFFFFC53D),
  'mythic': Color(0xFFFF4D6D),
  'imortal': Color(0xFF7DF9FF),
};

const labelRaritasGacha = <String, String>{
  'basic': 'Basic',
  'langka': 'Langka',
  'super': 'Super Langka',
  'epik': 'Epik',
  'legendaris': 'Legendaris',
  'mythic': 'Mythic',
  'imortal': 'Imortal',
};

/// Urutan tingkat (ordinal `RaritasBorder` Kotlin); kode tak dikenal = Basic.
int urutanRaritasKode(String kode) => switch (kode.trim().toLowerCase()) {
  'langka' => 1,
  'super' => 2,
  'epik' => 3,
  'legendaris' => 4,
  'mythic' => 5,
  'imortal' => 6,
  _ => 0,
};

Color warnaRaritasKode(String kode) =>
    warnaRaritasGacha[kode.trim().toLowerCase()] ?? warnaRaritasGacha['basic']!;

String labelRaritasKode(String kode) =>
    labelRaritasGacha[kode.trim().toLowerCase()] ?? 'Basic';

/// Tingkat warna nama dari awalan id katalog (`vb`/`ve`/`vl`).
String raritasWarnaNama(String id) => switch (id.trim().toLowerCase()) {
  final s when s.startsWith('ve') => 'epik',
  final s when s.startsWith('vl') => 'legendaris',
  _ => 'basic',
};

/// Tingkat border dari awalan id katalog gacha (`kb`/`ke`/`kl`/`mh`/`gm`/`gi`).
String raritasBorderGacha(String id) => switch (id.trim().toLowerCase()) {
  final s when s.startsWith('ke') => 'epik',
  final s when s.startsWith('kl') => 'legendaris',
  final s when s.startsWith('mh') || s.startsWith('gm') => 'mythic',
  final s when s.startsWith('gi') => 'imortal',
  _ => 'basic',
};

// ---------------------------------------------------------------------------
// Raritas clan: kode C/R/E/L/M/I (`warnaRarity`/`labelRarity` Kotlin).
// ---------------------------------------------------------------------------

Color warnaRarityClan(String rarity) => switch (rarity.trim().toUpperCase()) {
  'R' => const Color(0xFF4ADE80),
  'E' => const Color(0xFFB06BFF),
  'L' => const Color(0xFFFFC53D),
  'M' => const Color(0xFFFF4D6D),
  'I' => const Color(0xFF7DF9FF),
  _ => const Color(0xFF9CA3C7),
};

String labelRarityClan(String rarity) => switch (rarity.trim().toUpperCase()) {
  'C' => 'Basic',
  'R' => 'Langka',
  'E' => 'Epik',
  'L' => 'Legendaris',
  'M' => 'Mythic',
  'I' => 'Imortal',
  _ => rarity,
};

int urutanRarityClan(String rarity) => switch (rarity.trim().toUpperCase()) {
  'I' => 6,
  'M' => 5,
  'L' => 4,
  'E' => 3,
  'R' => 2,
  _ => 1,
};

// ---------------------------------------------------------------------------
// Angka, harga, pity, jeda reveal.
// ---------------------------------------------------------------------------

/// Format angka gaya Indonesia: 2700 → "2.700" (`formatAngka` Kotlin).
String formatAngkaGacha(int n) {
  final negatif = n < 0;
  final digit = '${n.abs()}';
  final hasil = digit.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return negatif ? '-$hasil' : hasil;
}

/// Label harga tombol summon personal: Gratis / "2K" / angka berformat.
String labelHargaSummon(int harga, {bool bebas = false}) {
  if (bebas) return 'Gratis';
  if (harga >= 1000 && harga % 1000 == 0) return '${harga ~/ 1000}K';
  return formatAngkaGacha(harga);
}

/// Tombol summon aktif hanya bila saldo cukup (atau tak terbatas) & tak sibuk.
bool bisaSummon({
  required int saldo,
  required int harga,
  bool takTerbatas = false,
  bool sibuk = false,
}) => !sibuk && (takTerbatas || saldo >= harga);

/// Progres pity 0..1, aman untuk batas 0/negatif.
double progresPity(int n, int maks) =>
    maks <= 0 ? 0 : (n / maks).clamp(0.0, 1.0);

/// Persen gaya Kotlin `persen()`: 2 desimal, nol/koma ekor dibuang, koma desimal.
String persenGacha(double x) {
  var s = x.toStringAsFixed(2).replaceAll('.', ',');
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.endsWith(',')) s = s.substring(0, s.length - 1);
  return s;
}

/// Jeda antar kartu hasil personal (KyrstalScreen): makin langka makin lama.
Duration jedaRevealPersonal(String kode) => switch (kode.trim().toLowerCase()) {
  'imortal' => const Duration(milliseconds: 2200),
  'mythic' => const Duration(milliseconds: 1500),
  'legendaris' => const Duration(milliseconds: 1100),
  'epik' => const Duration(milliseconds: 700),
  _ => const Duration(milliseconds: 260),
};

/// Jeda antar kartu hasil clan (ClanGacha).
Duration jedaRevealClan(String rarity) => switch (rarity.trim().toUpperCase()) {
  'I' => const Duration(milliseconds: 2000),
  'M' => const Duration(milliseconds: 1600),
  'L' => const Duration(milliseconds: 1100),
  'E' => const Duration(milliseconds: 680),
  _ => const Duration(milliseconds: 260),
};

// ---------------------------------------------------------------------------
// Ikon Kyrstal: kristal prisma biru-ungu-magenta (`IkonKyrstal` Kotlin).
// ---------------------------------------------------------------------------

class IkonKyrstal extends StatelessWidget {
  const IkonKyrstal({super.key, this.ukuran = 20});
  final double ukuran;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(ukuran), painter: const _KyrstalPainter());
}

class _KyrstalPainter extends CustomPainter {
  const _KyrstalPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Offset p(double x, double y) => Offset(x * w, y * h);
    Path jalur(List<double> xy) {
      final path = Path()..moveTo(xy[0] * w, xy[1] * h);
      for (var i = 2; i < xy.length; i += 2) {
        path.lineTo(xy[i] * w, xy[i + 1] * h);
      }
      return path..close();
    }

    void isi(List<double> xy, Color atas, Color bawah) {
      canvas.drawPath(
        jalur(xy),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [atas, bawah],
          ).createShader(Offset.zero & size),
      );
    }

    canvas.drawCircle(
      p(.5, .55),
      w * .62,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0x997052E8), Colors.transparent],
        ).createShader(Rect.fromCircle(center: p(.5, .55), radius: w * .62)),
    );
    isi(
      [.14, .40, .34, .58, .34, .88, .10, .68],
      const Color(0xFFB8A6FF),
      const Color(0xFF432CA8),
    );
    isi(
      [.88, .46, .68, .60, .66, .88, .92, .70],
      const Color(0xFF7052E8),
      const Color(0xFF432CA8),
    );
    isi([.50, .02, .27, .30, .37, .38], Colors.white, const Color(0xFFD9CFFF));
    isi(
      [.50, .02, .37, .38, .63, .38],
      const Color(0xFFF2EEFF),
      const Color(0xFFB8A6FF),
    );
    isi(
      [.50, .02, .73, .30, .63, .38],
      const Color(0xFFD9CFFF),
      const Color(0xFF8368F0),
    );
    isi(
      [.27, .30, .37, .38, .37, .80, .27, .70],
      const Color(0xFFA48EFF),
      const Color(0xFF4C33B8),
    );
    isi(
      [.37, .38, .63, .38, .63, .80, .50, .98, .37, .80],
      const Color(0xFF7052E8),
      const Color(0xFF3C2699),
    );
    isi(
      [.63, .38, .73, .30, .73, .70, .63, .80],
      const Color(0xFF6344DC),
      const Color(0xFF2B1A78),
    );
    canvas.drawPath(
      jalur([.50, .02, .73, .30, .73, .70, .50, .98, .27, .70, .27, .30]),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(w * .028, .8)
        ..color = Colors.white.withValues(alpha: .7),
    );
    canvas.drawLine(
      p(.43, .45),
      p(.43, .70),
      Paint()
        ..strokeWidth = w * .045
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: .8),
    );
    final c = p(.82, .18), j = w * .17;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - j)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + j, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + j)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - j, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - j)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_KyrstalPainter old) => false;
}

/// Kapsul saldo: ikon Kyrstal + jumlah (`KapsulKyrstal` Kotlin).
class KapsulKyrstal extends StatelessWidget {
  const KapsulKyrstal({
    super.key,
    required this.saldo,
    this.takTerbatas = false,
  });
  final int saldo;
  final bool takTerbatas;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 36),
    padding: const EdgeInsets.fromLTRB(8, 5, 14, 5),
    decoration: BoxDecoration(
      color: K.surface2,
      borderRadius: BorderRadius.circular(K.radiusPil),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const IkonKyrstal(ukuran: 22),
        const SizedBox(width: 6),
        Text(
          takTerbatas ? '∞' : formatAngkaGacha(saldo),
          style: TextStyle(
            color: K.textPrimary,
            fontSize: takTerbatas ? 16 : 13,
            fontWeight: FontWeight.w800,
            fontFeatures: KyoraTeks.fiturAngkaTabular,
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Kartu saldo, tombol hadiah, tombol summon, tab, header koleksi (GachaUi.kt).
// ---------------------------------------------------------------------------

/// Tombol ikon kado untuk membuka daftar hadiah; dipakai semua halaman gacha.
class TombolHadiah extends StatelessWidget {
  const TombolHadiah({super.key, required this.aksen, required this.onClick});
  final Color aksen;
  final VoidCallback onClick;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Lihat hadiah',
    child: GestureDetector(
      onTap: onClick,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: aksen.withValues(alpha: .18),
          borderRadius: BorderRadius.circular(K.radiusInput),
        ),
        child: Icon(KyoraIcons.gift, color: K.teksMakna(aksen), size: 22),
      ),
    ),
  );
}

/// Kartu saldo Kyrstal: ikon berpendar, angka besar, tombol daftar hadiah.
class KartuSaldoKyr extends StatelessWidget {
  const KartuSaldoKyr({
    super.key,
    required this.saldo,
    required this.takTerbatas,
    required this.aksen,
    required this.onHadiah,
  });
  final int saldo;
  final bool takTerbatas;
  final Color aksen;
  final VoidCallback onHadiah;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      // Glow aksen gacha maks 8% di atas surface1.
      gradient: LinearGradient(
        colors: [
          aksen.withValues(alpha: K.glowMaks),
          K.surface1,
        ],
      ),
      borderRadius: BorderRadius.circular(K.radiusKartu),
    ),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: aksen.withValues(alpha: .16),
            shape: BoxShape.circle,
          ),
          child: const IkonKyrstal(ukuran: 26),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Saldo Kyrstal', style: KyoraTeks.caption),
              Text(
                takTerbatas ? '∞' : formatAngkaGacha(saldo),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: K.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  fontFeatures: KyoraTeks.fiturAngkaTabular,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        TombolHadiah(aksen: aksen, onClick: onHadiah),
      ],
    ),
  );
}

/// Tombol summon personal. [utama] = 10x: blok aksen solid + teks
/// onColor (§2.3); selain itu surface2. Pil min48, tanpa kilau/shimmer.
class TombolSummon extends StatelessWidget {
  const TombolSummon({
    super.key,
    required this.label,
    required this.utama,
    required this.harga,
    required this.bebas,
    required this.aktif,
    required this.aksen,
    required this.onClick,
  });
  final String label;
  final bool utama, bebas, aktif;
  final int harga;
  final Color aksen;
  final VoidCallback onClick;

  @override
  Widget build(BuildContext context) {
    final latar = !aktif
        ? K.surface2
        : utama
        ? aksen
        : K.surface2;
    final teks = !aktif
        ? K.textMuted
        : utama
        ? onColor(aksen)
        : K.textPrimary;
    final isi = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(K.radiusPil),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: teks,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 1),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const IkonKyrstal(ukuran: 13),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  labelHargaSummon(harga, bebas: bebas),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: teks,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: KyoraTeks.fiturAngkaTabular,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      enabled: aktif,
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(K.radiusPil),
        child: GestureDetector(onTap: aktif ? onClick : null, child: isi),
      ),
    );
  }
}

/// Tombol summon clan: 10x blok aksen solid + teks onColor, harga di pil
/// onColor tembus; 1x surface2. Nonaktif surface2 + teks muted.
class TombolSummonClan extends StatelessWidget {
  const TombolSummonClan({
    super.key,
    required this.label,
    required this.emas,
    required this.harga,
    required this.aktif,
    required this.aksen,
    required this.onClick,
  });
  final String label;
  final bool emas, aktif;
  final int harga;
  final Color aksen;
  final VoidCallback onClick;

  @override
  Widget build(BuildContext context) {
    final latar = !aktif
        ? K.surface2
        : emas
        ? aksen
        : K.surface2;
    final teks = !aktif
        ? K.textMuted
        : emas
        ? onColor(aksen)
        : K.textPrimary;
    final isi = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(K.radiusPil),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: teks,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: teks.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(K.radiusPil),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const IkonKyrstal(ukuran: 15),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    formatAngkaGacha(harga),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: teks,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: KyoraTeks.fiturAngkaTabular,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      enabled: aktif,
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(K.radiusPil),
        child: GestureDetector(onTap: aktif ? onClick : null, child: isi),
      ),
    );
  }
}

/// Pilihan jenis gacha di Toko Kyrstal: Border atau Warna Nama.
class TabJenisGacha extends StatelessWidget {
  const TabJenisGacha({super.key, required this.pilih, required this.onPilih});
  final int pilih;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) => KyoraTabDalam(
    label: const ['Border', 'Warna Nama'],
    terpilih: pilih,
    onPilih: onPilih,
  );
}

/// Header koleksi: judul, penghitung `dimiliki/total`, tautan Refresh.
class HeaderKoleksi extends StatelessWidget {
  const HeaderKoleksi({
    super.key,
    required this.judul,
    required this.jumlah,
    required this.total,
    required this.aksen,
    required this.onRefresh,
  });
  final String judul;
  final int jumlah, total;
  final Color aksen;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Flexible(
          child: Text(
            judul,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KyoraTeks.judulSeksi,
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(
            color: aksen.withValues(alpha: .16),
            borderRadius: BorderRadius.circular(K.radiusPil),
          ),
          child: Text(
            '$jumlah/$total',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: K.teksMakna(aksen),
              fontSize: 12,
              fontWeight: FontWeight.w900,
              fontFeatures: KyoraTeks.fiturAngkaTabular,
            ),
          ),
        ),
        const Spacer(),
        GestureDetector(
          onTap: onRefresh,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(KyoraIcons.refresh, color: K.teksMakna(aksen), size: 16),
                const SizedBox(width: 4),
                Text(
                  'Refresh',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: K.teksMakna(aksen),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Baris aksi gacha clan (Riwayat): surface1 min56, ikon + judul/sub.
class KartuAksiGacha extends StatelessWidget {
  const KartuAksiGacha({
    super.key,
    required this.judul,
    required this.sub,
    required this.aksen,
    required this.onClick,
  });
  final String judul, sub;
  final Color aksen;
  final VoidCallback onClick;

  @override
  Widget build(BuildContext context) => Material(
    color: K.surface1,
    borderRadius: BorderRadius.circular(K.radiusBaris),
    child: InkWell(
      onTap: onClick,
      borderRadius: BorderRadius.circular(K.radiusBaris),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(KyoraIcons.history, color: K.teksMakna(aksen), size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KyoraTeks.judulBaris,
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: K.teksMakna(aksen),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Icon(KyoraIcons.chevronRight, size: 18, color: K.textMuted),
          ],
        ),
      ),
    ),
  );
}

/// Chip pity kecil di pojok banner altar clan.
class ChipPityKecil extends StatelessWidget {
  const ChipPityKecil({super.key, required this.teks, required this.warna});
  final String teks;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Color.alphaBlend(
        warna.withValues(alpha: .16),
        const Color(0x880B0914),
      ),
      borderRadius: BorderRadius.circular(K.radiusPil),
    ),
    child: Text(
      teks,
      maxLines: 1,
      style: TextStyle(
        color: K.teksMakna(warna),
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Popup hasil/riwayat: permukaan gacha + spring masuk (PopupKristal/Altar).
// ---------------------------------------------------------------------------

/// Skala spring Compose `spring(dampingRatio, stiffness)` dari [awal] ke 1.
class SpringMasuk extends StatefulWidget {
  const SpringMasuk({
    super.key,
    required this.awal,
    required this.dampingRatio,
    required this.stiffness,
    this.flip = false,
    required this.child,
  });
  final double awal, dampingRatio, stiffness;
  final bool flip;
  final Widget child;

  @override
  State<SpringMasuk> createState() => _SpringMasukState();
}

class _SpringMasukState extends State<SpringMasuk>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: widget.awal,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == widget.awal) {
      _c.animateWith(
        SpringSimulation(
          SpringDescription.withDampingRatio(
            mass: 1,
            stiffness: widget.stiffness,
            ratio: widget.dampingRatio,
          ),
          widget.awal,
          1,
          0,
        ),
      );
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final v = _c.value;
      final matriks = Matrix4.identity()
        ..setEntry(3, 2, .001)
        ..scaleByDouble(v, v, 1, 1);
      if (widget.flip) matriks.rotateY((1 - v) * math.pi / 2);
      return Transform(
        alignment: Alignment.center,
        transform: matriks,
        child: child,
      );
    },
    child: widget.child,
  );
}

/// Popup gacha: permukaan modal fondasi + strip aksen/raritas solid di
/// kepala, radius popup, margin luar 24. Dismiss lewat X kanan atas.
class PopupGacha extends StatelessWidget {
  const PopupGacha({
    super.key,
    required this.judul,
    required this.aksen,
    required this.ikon,
    required this.onTutup,
    this.skalaAwal = .8,
    this.dampingRatio = .5,
    this.tinggiMaks = 440,
    this.jarakIkonJudul = 4,
    required this.child,
  });
  final String judul;
  final Color aksen;
  final Widget ikon;
  final VoidCallback onTutup;
  final double skalaAwal, dampingRatio, tinggiMaks;
  final double jarakIkonJudul;
  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    child: SpringMasuk(
      awal: skalaAwal,
      dampingRatio: dampingRatio,
      stiffness: 350,
      // Permukaan modal fondasi; strip aksen/raritas solid di kepala.
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: KyoraSurface(
          level: KyoraSurfaceLevel.modal,
          borderRadius: BorderRadius.circular(K.radiusPopup),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 6, color: aksen),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(width: 40),
                        Expanded(child: Center(child: ikon)),
                        KyoraTombolTutup(onTap: onTutup),
                      ],
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: jarakIkonJudul, bottom: 12),
                      child: Text(
                        judul,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KyoraTeks.judulPopup,
                      ),
                    ),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: tinggiMaks),
                        child: SingleChildScrollView(child: child),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Kartu satu hasil: tint raritas + strip raritas solid di kepala,
/// radius 16, masuk spring + flip.
class KartuHasilGacha extends StatelessWidget {
  const KartuHasilGacha({
    super.key,
    required this.warna,
    this.dampingRatio = .45,
    this.paddingHorizontal = 4,
    required this.child,
  });
  final Color warna;
  final double dampingRatio, paddingHorizontal;
  final Widget child;

  @override
  Widget build(BuildContext context) => SpringMasuk(
    awal: 0,
    dampingRatio: dampingRatio,
    stiffness: 300,
    flip: true,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(color: warna.withValues(alpha: .14)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 4, color: warna),
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: 10,
                horizontal: paddingHorizontal,
              ),
              child: child,
            ),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Daftar hadiah layar penuh (DaftarHadiahBorder/Warna/Clan Kotlin).
// ---------------------------------------------------------------------------

/// Kepala daftar hadiah: judul + X tutup kanan atas (§5/§7).
class KepalaHadiah extends StatelessWidget {
  const KepalaHadiah({
    super.key,
    required this.judul,
    required this.warnaTutup,
    required this.onTutup,
  });
  final String judul;
  final Color warnaTutup;
  final VoidCallback onTutup;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        Expanded(
          child: Text(
            judul,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: K.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'Tutup',
          child: Material(
            color: K.surface2,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTutup,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  KyoraIcons.close,
                  color: K.teksMakna(warnaTutup),
                  size: 18,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Chip tingkat raritas di daftar hadiah.
class ChipTingkatHadiah extends StatelessWidget {
  const ChipTingkatHadiah({
    super.key,
    required this.label,
    required this.warna,
    required this.pilih,
    required this.onClick,
    this.alphaBiasa = .12,
  });
  final String label;
  final Color warna;
  final bool pilih;
  final VoidCallback onClick;
  final double alphaBiasa;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: pilih,
    label: label,
    child: GestureDetector(
      onTap: onClick,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          // Terpilih: blok raritas solid + teks onColor (§2.3).
          color: pilih ? warna : warna.withValues(alpha: alphaBiasa),
          borderRadius: BorderRadius.circular(K.radiusPil),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: pilih ? onColor(warna) : K.teksMakna(warna),
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
  );
}

/// Rangka daftar hadiah layar penuh: latar gelap, kepala, chip tingkat
/// bergulir, subjudul, lalu [isi] (grid) mengisi sisa layar.
class LayarHadiahGacha extends StatelessWidget {
  const LayarHadiahGacha({
    super.key,
    required this.judul,
    required this.latar,
    required this.warnaTutup,
    required this.onTutup,
    required this.chips,
    required this.subjudul,
    required this.isi,
  });
  final String judul, subjudul;
  final Color latar, warnaTutup;
  final VoidCallback onTutup;
  final List<Widget> chips;
  final Widget isi;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: latar,
    insetPadding: EdgeInsets.zero,
    child: SafeArea(
      child: Column(
        children: [
          KepalaHadiah(judul: judul, warnaTutup: warnaTutup, onTutup: onTutup),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (var i = 0; i < chips.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  chips[i],
                ],
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(subjudul, style: KyoraTeks.caption),
            ),
          ),
          Expanded(child: isi),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Visual item gacha clan: emblem berbentuk atau bola warna (OrbWarnaClan).
// ---------------------------------------------------------------------------

/// Gaya gradasi warna clan Legendaris/Mythic per hex (`GayaWarnaClan.kt`).
class _GayaWarnaClan {
  const _GayaWarnaClan(
    this.warna,
    this.durasiMs, {
    this.denyut = false,
    this.kilau = Colors.white,
  });
  final List<Color> warna;
  final int durasiMs;
  final bool denyut;
  final Color kilau;
}

const _daftarGayaWarna = <String, _GayaWarnaClan>{
  '#FFC933': _GayaWarnaClan(
    [
      Color(0xFF8A5A00),
      Color(0xFFFFC933),
      Color(0xFFFFF3B0),
      Color(0xFFFFC933),
      Color(0xFFB87800),
    ],
    3400,
    kilau: Color(0xFFFFFBE0),
  ),
  '#FFA726': _GayaWarnaClan([
    Color(0xFFFFD54A),
    Color(0xFFFF8F1F),
    Color(0xFFE0243C),
    Color(0xFFFF8F1F),
    Color(0xFFFFD54A),
  ], 3600),
  '#3D7BFF': _GayaWarnaClan(
    [
      Color(0xFF0B2A8A),
      Color(0xFF3D7BFF),
      Color(0xFFB8E6FF),
      Color(0xFF3D7BFF),
      Color(0xFF0B2A8A),
    ],
    3400,
    kilau: Color(0xFFE6F6FF),
  ),
  '#1FD18B': _GayaWarnaClan([
    Color(0xFF04654A),
    Color(0xFF1FD18B),
    Color(0xFFFFE08A),
    Color(0xFF1FD18B),
    Color(0xFF04654A),
  ], 3500),
  '#FF3355': _GayaWarnaClan(
    [
      Color(0xFF6E0720),
      Color(0xFFFF3355),
      Color(0xFFFFB3C0),
      Color(0xFFFF3355),
      Color(0xFF6E0720),
    ],
    3200,
    kilau: Color(0xFFFFE3E8),
  ),
  '#A66BFF': _GayaWarnaClan([
    Color(0xFF3B1486),
    Color(0xFFA66BFF),
    Color(0xFFE9D5FF),
    Color(0xFFA66BFF),
    Color(0xFF3B1486),
  ], 3600),
  '#CFE3FF': _GayaWarnaClan([
    Color(0xFF7C8BA6),
    Color(0xFFCFE3FF),
    Color(0xFFFFFFFF),
    Color(0xFFCFE3FF),
    Color(0xFF7C8BA6),
  ], 3000),
  '#F4A58A': _GayaWarnaClan([
    Color(0xFFB4553F),
    Color(0xFFF4A58A),
    Color(0xFFFFE3D6),
    Color(0xFFF4A58A),
    Color(0xFFB4553F),
  ], 3600),
  '#3CF2C5': _GayaWarnaClan([
    Color(0xFF0EA37F),
    Color(0xFF3CF2C5),
    Color(0xFF6A8CFF),
    Color(0xFFB66BFF),
    Color(0xFF3CF2C5),
  ], 4000),
  '#D9A441': _GayaWarnaClan(
    [
      Color(0xFF14110C),
      Color(0xFF5B4216),
      Color(0xFFD9A441),
      Color(0xFFFFE08A),
      Color(0xFF14110C),
    ],
    3800,
    kilau: Color(0xFFFFE8A8),
  ),
  '#6FE3F2': _GayaWarnaClan([
    Color(0xFF1580A0),
    Color(0xFF6FE3F2),
    Color(0xFFFFFFFF),
    Color(0xFF6FE3F2),
    Color(0xFF1580A0),
  ], 3200),
  '#FF7A59': _GayaWarnaClan([
    Color(0xFFFFB347),
    Color(0xFFFF7A59),
    Color(0xFFE040A0),
    Color(0xFF7B3FE4),
    Color(0xFFFF7A59),
  ], 4000),
  '#FFBF00': _GayaWarnaClan([
    Color(0xFF735600),
    Color(0xFFFFBF00),
    Color(0xFFFFE9A6),
    Color(0xFFFFBF00),
    Color(0xFF735600),
  ], 3200),
  '#1565FF': _GayaWarnaClan([
    Color(0xFF092D73),
    Color(0xFF1565FF),
    Color(0xFFADC9FF),
    Color(0xFF1565FF),
    Color(0xFF092D73),
  ], 3350),
  '#D6002A': _GayaWarnaClan([
    Color(0xFF600013),
    Color(0xFFD6002A),
    Color(0xFFF1A6B4),
    Color(0xFFD6002A),
    Color(0xFF600013),
  ], 3500),
  '#00B87A': _GayaWarnaClan([
    Color(0xFF005337),
    Color(0xFF00B87A),
    Color(0xFFA6E6D0),
    Color(0xFF00B87A),
    Color(0xFF005337),
  ], 3650),
  '#8A2BE2': _GayaWarnaClan([
    Color(0xFF3E1366),
    Color(0xFF8A2BE2),
    Color(0xFFD6B5F5),
    Color(0xFF8A2BE2),
    Color(0xFF3E1366),
  ], 3800),
  '#7B2FFF': _GayaWarnaClan(
    [
      Color(0xFF2A0B6E),
      Color(0xFF7B2FFF),
      Color(0xFFE040FB),
      Color(0xFF22D3EE),
      Color(0xFF7B2FFF),
    ],
    2400,
    denyut: true,
  ),
  '#FF4D2E': _GayaWarnaClan(
    [
      Color(0xFF1A0505),
      Color(0xFFE0200F),
      Color(0xFFFF6A00),
      Color(0xFFFFD24A),
      Color(0xFFE0200F),
    ],
    2200,
    denyut: true,
    kilau: Color(0xFFFFE08A),
  ),
  '#FF4DA6': _GayaWarnaClan(
    [
      Color(0xFFFF4DA6),
      Color(0xFFFFB020),
      Color(0xFF4ADE80),
      Color(0xFF38BDF8),
      Color(0xFFA855F7),
      Color(0xFFFF4DA6),
    ],
    2600,
    denyut: true,
  ),
  '#FFF1A8': _GayaWarnaClan(
    [
      Color(0xFFFFFFFF),
      Color(0xFFFFE680),
      Color(0xFFFFB020),
      Color(0xFF7DF9FF),
      Color(0xFFFFFFFF),
    ],
    2400,
    denyut: true,
  ),
  '#00F0FF': _GayaWarnaClan(
    [
      Color(0xFF0A2A8F),
      Color(0xFF00F0FF),
      Color(0xFFFFFFFF),
      Color(0xFFFF2BD6),
      Color(0xFF00F0FF),
    ],
    2000,
    denyut: true,
  ),
  '#FFB000': _GayaWarnaClan(
    [
      Color(0xFF08050A),
      Color(0xFF3A2300),
      Color(0xFFFFB000),
      Color(0xFFFFF2B0),
      Color(0xFF08050A),
    ],
    2600,
    denyut: true,
    kilau: Color(0xFFFFF2B0),
  ),
  '#B8F2FF': _GayaWarnaClan(
    [
      Color(0xFFFF8AD8),
      Color(0xFFB8F2FF),
      Color(0xFFFFF59E),
      Color(0xFF9FFFC6),
      Color(0xFFC4A8FF),
      Color(0xFFFF8AD8),
    ],
    2400,
    denyut: true,
  ),
  '#FF6B35': _GayaWarnaClan(
    [
      Color(0xFFC1121F),
      Color(0xFFFF6B35),
      Color(0xFFFFD60A),
      Color(0xFFFFFFFF),
      Color(0xFFFF6B35),
    ],
    2200,
    denyut: true,
    kilau: Color(0xFFFFF3B0),
  ),
};

/// Bola warna item "Warna" gacha clan: gradasi mengalir + aura berdenyut
/// untuk hex Legendaris/Mythic, bola gradasi statis untuk warna biasa.
class OrbWarnaClan extends StatefulWidget {
  const OrbWarnaClan({
    super.key,
    required this.warna,
    required this.hex,
    required this.ukuran,
  });
  final Color warna;
  final String hex;
  final double ukuran;

  @override
  State<OrbWarnaClan> createState() => _OrbWarnaClanState();
}

class _OrbWarnaClanState extends State<OrbWarnaClan>
    with SingleTickerProviderStateMixin {
  _GayaWarnaClan? get _gaya =>
      _daftarGayaWarna[widget.hex.trim().toUpperCase()];

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _gaya?.durasiMs ?? 3000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_gaya == null || MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => CustomPaint(
      size: Size.square(widget.ukuran),
      painter: _OrbPainter(widget.warna, _gaya, _c.value),
    ),
  );
}

class _OrbPainter extends CustomPainter {
  const _OrbPainter(this.warna, this.gaya, this.fase);
  final Color warna;
  final _GayaWarnaClan? gaya;
  final double fase;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final pusat = Offset(size.width / 2, size.height / 2);
    final g = gaya;
    if (g == null) {
      canvas.drawCircle(
        pusat,
        r,
        Paint()..color = warna.withValues(alpha: .24),
      );
      canvas.drawCircle(
        pusat,
        r * .64,
        Paint()
          ..shader = RadialGradient(
            colors: [Colors.white.withValues(alpha: .65), warna],
          ).createShader(Rect.fromCircle(center: pusat, radius: r * .64)),
      );
      return;
    }
    final denyut = g.denyut ? (math.sin(fase * 2 * math.pi) * .5 + .5) : 0.0;
    final aksen = g.warna[g.warna.length ~/ 2];
    canvas.drawCircle(
      pusat,
      r,
      Paint()..color = aksen.withValues(alpha: .20 + .18 * denyut),
    );
    canvas.drawCircle(
      pusat,
      r * .86,
      Paint()..color = aksen.withValues(alpha: .12),
    );
    final rb = r * (.68 + .04 * denyut);
    final kiri = pusat.dx - rb, panjang = rb * 2;
    final geser = fase * panjang * 2;
    canvas.drawCircle(
      pusat,
      rb,
      Paint()
        ..shader = LinearGradient(colors: g.warna, tileMode: TileMode.mirror)
            .createShader(
              Rect.fromLTWH(kiri + geser, pusat.dy - rb, panjang, rb * 2),
            ),
    );
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: pusat, radius: rb)),
    );
    canvas.drawCircle(
      Offset(pusat.dx - rb * .34, pusat.dy - rb * .38),
      rb * .7,
      Paint()
        ..shader =
            RadialGradient(
              colors: [Colors.white.withValues(alpha: .55), Colors.transparent],
            ).createShader(
              Rect.fromCircle(
                center: Offset(pusat.dx - rb * .34, pusat.dy - rb * .38),
                radius: rb * .7,
              ),
            ),
    );
    canvas.restore();
    final kedip = math.sin((fase * 2 + .25) * math.pi * 2) * .5 + .5;
    canvas.drawCircle(
      Offset(pusat.dx + rb * .55, pusat.dy - rb * .5),
      r * .07,
      Paint()..color = g.kilau.withValues(alpha: .35 + .6 * kedip),
    );
    canvas.drawCircle(
      Offset(pusat.dx - rb * .5, pusat.dy + rb * .55),
      r * .05,
      Paint()..color = g.kilau.withValues(alpha: .95 - .6 * kedip),
    );
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.warna != warna || old.gaya != gaya || old.fase != fase;
}

/// Bentuk emblem badge clan: kotak radius 28% ukuran, latar warna alpha .18,
/// gambar emblem 72% (`BentukBadgeClan` Kotlin; kode `b_/e_/l_/m_` memakai
/// gambar katalog emblem yang sama).
class BentukBadgeClan extends StatelessWidget {
  const BentukBadgeClan({
    super.key,
    required this.tier,
    required this.warna,
    this.ukuran = 56,
  });
  final String tier;
  final Color warna;
  final double ukuran;

  @override
  Widget build(BuildContext context) => Container(
    width: ukuran,
    height: ukuran,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: warna.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(ukuran * .28),
    ),
    child: CustomPaint(
      size: Size.square(ukuran * .72),
      painter: _EmblemPainter(tier.trim().toLowerCase(), warna),
    ),
  );
}

class _EmblemPainter extends CustomPainter {
  const _EmblemPainter(this.kode, this.warna);
  final String kode;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    // Bentuk tier level tanpa gambar katalog: perisai/bintang/kristal/mahkota.
    final data = gambarEmblem[kode];
    if (data == null) {
      final s = size.width;
      final path = switch (kode) {
        'perisai' =>
          Path()
            ..moveTo(s * .5, s * .04)
            ..lineTo(s * .88, s * .18)
            ..lineTo(s * .82, s * .58)
            ..lineTo(s * .5, s * .96)
            ..lineTo(s * .18, s * .58)
            ..lineTo(s * .12, s * .18)
            ..close(),
        'bintang' => _bintang(s),
        'kristal' =>
          Path()
            ..moveTo(s * .5, s * .02)
            ..lineTo(s * .82, s * .34)
            ..lineTo(s * .5, s * .98)
            ..lineTo(s * .18, s * .34)
            ..close(),
        'mahkota' =>
          Path()
            ..moveTo(s * .08, s * .82)
            ..lineTo(s * .16, s * .30)
            ..lineTo(s * .36, s * .56)
            ..lineTo(s * .5, s * .16)
            ..lineTo(s * .64, s * .56)
            ..lineTo(s * .84, s * .30)
            ..lineTo(s * .92, s * .82)
            ..close(),
        _ => Path()..addOval(Offset.zero & size),
      };
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(warna, Colors.white, .45)!, warna],
          ).createShader(Offset.zero & size),
      );
      return;
    }
    canvas.save();
    canvas.scale(size.width / 24);
    canvas.drawPath(
      bacaPath(data),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(warna, Colors.white, .55)!, warna],
        ).createShader(const Rect.fromLTWH(0, 0, 24, 24)),
    );
    canvas.restore();
  }

  Path _bintang(double s) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? s * .48 : s * .2;
      final a = -math.pi / 2 + i * math.pi / 5;
      final titik = Offset(s / 2 + math.cos(a) * r, s / 2 + math.sin(a) * r);
      if (i == 0) {
        path.moveTo(titik.dx, titik.dy);
      } else {
        path.lineTo(titik.dx, titik.dy);
      }
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_EmblemPainter old) =>
      old.kode != kode || old.warna != warna;
}

/// Visual satu item gacha clan: emblem berbentuk, atau bola warna.
class VisualItemGachaClan extends StatelessWidget {
  const VisualItemGachaClan({
    super.key,
    required this.kind,
    this.hex = '',
    required this.icon,
    required this.warnaItem,
    required this.ukuran,
  });
  final String kind, hex, icon;
  final Color warnaItem;
  final double ukuran;

  @override
  Widget build(BuildContext context) => kind == 'warna'
      ? OrbWarnaClan(warna: warnaItem, hex: hex, ukuran: ukuran)
      : BentukBadgeClan(
          tier: icon.isEmpty ? 'perisai' : icon,
          warna: warnaItem,
          ukuran: ukuran,
        );
}
