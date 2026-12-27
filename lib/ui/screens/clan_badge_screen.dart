import 'package:flutter/material.dart';

import '../theme.dart';
import '../kyora_icons.dart';
import '../widgets/clan_ui.dart';

// Urutan, nama, dan warna sama dengan ClanBanner.kt (satu style tiap 50 level).
const namaTingkatClan = [
  'Dasar',
  'Perisai',
  'Bintang',
  'Kristal',
  'Imperial',
  'Safir',
  'Zamrud',
  'Rubi',
  'Topaz',
  'Opal',
  'Kobalt',
  'Giok',
  'Amber',
  'Obsidian',
  'Aurora',
  'Nova',
  'Galaksi',
  'Petir',
  'Fajar',
  'Abadi',
];
const _warna = [
  0xFF64748B,
  0xFF38BDF8,
  0xFF7052E8,
  0xFFF59E0B,
  0xFFF43F5E,
  0xFF2563EB,
  0xFF10B981,
  0xFFE11D48,
  0xFFFB923C,
  0xFFA5B4FC,
  0xFF1D4ED8,
  0xFF34D399,
  0xFFD97706,
  0xFF64748B,
  0xFF2DD4BF,
  0xFFE879F9,
  0xFF8B5CF6,
  0xFFFACC15,
  0xFFFB7185,
  0xFFFDE68A,
];
const _romawi = ['I', 'II', 'III', 'IV', 'V'];

int _indeks(int level) => (level ~/ 50).clamp(0, 19);
int _awal(int i) => i == 0 ? 1 : i * 50;

/// Medali perisai: makin tinggi style, makin banyak ornamennya.
class MedaliClan extends StatelessWidget {
  const MedaliClan({super.key, required this.indeks, this.ukuran = 56});
  final int indeks;
  final double ukuran;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(ukuran), painter: _Medali(indeks));
}

class _Medali extends CustomPainter {
  _Medali(this.i);
  final int i;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final warna = Color(_warna[i]);
    Path poli(List<double> t) {
      final p = Path()..moveTo(t[0] * s, t[1] * s);
      for (var n = 2; n < t.length; n += 2) {
        p.lineTo(t[n] * s, t[n + 1] * s);
      }
      return p..close();
    }

    // Sayap mulai style Imperial, mahkota mulai Bintang.
    if (i >= 4) {
      final sayap = Paint()..color = Color.lerp(warna, Colors.white, .45)!;
      canvas.drawPath(poli([.24, .34, 0, .24, .1, .52, .26, .62]), sayap);
      canvas.drawPath(poli([.76, .34, 1, .24, .9, .52, .74, .62]), sayap);
    }
    final perisai = poli([.2, .22, .8, .22, .76, .68, .5, .94, .24, .68]);
    canvas.drawPath(
      perisai,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(warna, Colors.white, .3)!,
            Color.lerp(warna, Colors.black, .35)!,
          ],
        ).createShader(Offset.zero & size),
    );
    if (i >= 1) {
      canvas.drawPath(
        poli([.3, .32, .7, .32, .67, .64, .5, .81, .33, .64]),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * .03
          ..color = Colors.white70,
      );
    }
    canvas.drawPath(
      poli([.5, .38, .62, .52, .5, .7, .38, .52]),
      Paint()..color = Colors.white,
    );
    if (i >= 2) {
      canvas.drawPath(
        poli([.3, .2, .28, .02, .41, .12, .5, 0, .59, .12, .72, .02, .7, .2]),
        Paint()..color = const Color(0xFFF5B301),
      );
    }
  }

  @override
  bool shouldRepaint(_Medali old) => old.i != i;
}

/// Kartu badge aktif beserta progres ke style berikutnya.
class KartuBadgeClan extends StatelessWidget {
  const KartuBadgeClan({super.key, required this.level});
  final int level;

  @override
  Widget build(BuildContext context) {
    final i = _indeks(level);
    final warna = Color(_warna[i]);
    final berikut = i < 19 ? _awal(i + 1) : null;
    final peringkat = ((level - i * 50) ~/ 10).clamp(0, 4);
    // Blok tint tier badge (identitas), radius kartu 22.
    return Material(
      color: warna.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(K.radiusKartu),
      child: InkWell(
        borderRadius: BorderRadius.circular(K.radiusKartu),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ClanBadgeScreen(level: level),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              MedaliClan(indeks: i, ukuran: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${namaTingkatClan[i]} ${_romawi[peringkat]}',
                      style: KyoraTeks.judulSeksi,
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: berikut == null
                          ? 1
                          : (level - i * 50).clamp(0, 50) / 50,
                      color: warna,
                      backgroundColor: K.surface2,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(K.radiusPil),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      berikut == null
                          ? 'Style tertinggi sudah terbuka'
                          : '${namaTingkatClan[i + 1]} terbuka di Lv.$berikut',
                      style: KyoraTeks.caption,
                    ),
                  ],
                ),
              ),
              Icon(KyoraIcons.chevronRight, color: K.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Daftar semua style badge dan level pembukanya.
class ClanBadgeScreen extends StatelessWidget {
  const ClanBadgeScreen({super.key, required this.level});
  final int level;

  @override
  Widget build(BuildContext context) {
    final aktif = _indeks(level);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Badge clan')),
      body: LatarClan(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(
            K.paddingLayar(MediaQuery.sizeOf(context).width),
            8,
            K.paddingLayar(MediaQuery.sizeOf(context).width),
            K.ruangBawahAman,
          ),
          itemCount: 20,
          itemBuilder: (_, i) {
            final terbuka = level >= _awal(i);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                // Tier aktif: tint warna tier; lain surface1 (§8).
                color: i == aktif
                    ? Color(_warna[i]).withValues(alpha: .14)
                    : K.surface1,
                borderRadius: BorderRadius.circular(K.radiusBaris),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  minTileHeight: 56,
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  initiallyExpanded: i == aktif,
                  leading: Opacity(
                    opacity: terbuka ? 1 : .4,
                    child: MedaliClan(indeks: i, ukuran: 46),
                  ),
                  title: Text(namaTingkatClan[i], style: KyoraTeks.judulBaris),
                  subtitle: Text(
                    i == aktif
                        ? 'Aktif'
                        : terbuka
                        ? 'Terbuka'
                        : 'Terbuka di Lv.${_awal(i)}',
                    style: KyoraTeks.caption,
                  ),
                  children: [
                    for (var r = 0; r < 5; r++)
                      ListTile(
                        minTileHeight: 56,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        title: Text(
                          '${namaTingkatClan[i]} ${_romawi[r]}',
                          style: KyoraTeks.judulBaris,
                        ),
                        subtitle: Text(
                          'Mulai Lv.${(i * 50 + r * 10).clamp(1, 1000)}',
                          style: KyoraTeks.caption,
                        ),
                        trailing: Icon(
                          level >= i * 50 + r * 10
                              ? KyoraIcons.checkCircle
                              : KyoraIcons.lock,
                          size: 20,
                          color: level >= i * 50 + r * 10
                              ? K.successText
                              : K.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
