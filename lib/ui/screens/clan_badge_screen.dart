import 'package:flutter/material.dart';

import '../../data/lencana_pengguna.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';

/// Nama 20 style badge clan (satu style tiap 50 level), sama dengan
/// `NAMA_TINGKAT_CLAN` ClanBanner.kt.
const namaTingkatClan = namaTierClan;

/// Medali perisai ringkas per style; preview utama memakai [PlatClan].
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
    final warna = warnaTierClan(i);
    // Tingkat ornamen mentok di 4 (Imperial), persis badge Kotlin.
    final tingkat = i.clamp(0, 4);
    Path poli(List<double> t) {
      final p = Path()..moveTo(t[0] * s, t[1] * s);
      for (var n = 2; n < t.length; n += 2) {
        p.lineTo(t[n] * s, t[n + 1] * s);
      }
      return p..close();
    }

    // Sayap emas mulai tingkat 4, mahkota mulai tingkat 2.
    if (tingkat >= 4) {
      final sayap = Paint()..color = const Color(0xFFF5B301);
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
    if (tingkat >= 1) {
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
    if (tingkat >= 2) {
      canvas.drawPath(
        poli([.3, .2, .28, .02, .41, .12, .5, 0, .59, .12, .72, .02, .7, .2]),
        Paint()..color = const Color(0xFFF5B301),
      );
    }
  }

  @override
  bool shouldRepaint(_Medali old) => old.i != i;
}

/// Kartu badge aktif beserta progres ke style berikutnya. [tag], [emblem],
/// dan [warnaHex] adalah identitas clan terpasang untuk preview persis;
/// kosong berarti preview memakai tag `CLAN` + emblem/warna tier.
class KartuBadgeClan extends StatelessWidget {
  const KartuBadgeClan({
    super.key,
    required this.level,
    this.tag = '',
    this.emblem = '',
    this.warnaHex = '',
  });
  final int level;
  final String tag, emblem, warnaHex;

  @override
  Widget build(BuildContext context) {
    final i = indeksStyleClanDariLevel(level);
    final warna = warnaHexClan(warnaHex, warnaTierClan(i));
    final berikut = i < 19 ? levelAwalStyleClan(i + 1) : null;
    final peringkat = peringkatBadgeClanDariLevel(level);
    return FotoTekan(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ClanBadgeScreen(
            level: level,
            tag: tag,
            emblem: emblem,
            warnaHex: warnaHex,
          ),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(warna.withValues(alpha: .32), Foto.kartu),
              Foto.kartu,
            ],
          ),
          borderRadius: BorderRadius.circular(Foto.radiusKartu),
          border: Border.all(color: warna.withValues(alpha: .45)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              PlatClan(
                tag: tag,
                emblem: emblem,
                warna: warna,
                warnaHex: warnaHex,
                tier: kodeTierClan[i],
                level: level,
                tinggi: 48,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${namaTingkatClan[i]} ${romawiPeringkatClan(peringkat)}',
                      style: Foto.nama(20),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: berikut == null
                          ? 1
                          : (level - i * 50).clamp(0, 50) / 50,
                      color: warna,
                      minHeight: 9,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      berikut == null
                          ? 'Gaya tertinggi sudah terbuka'
                          : '${namaTingkatClan[i + 1]} terbuka di Lv.$berikut',
                      style: const TextStyle(color: K.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const Icon(KyoraIcons.chevronRight, color: K.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Daftar semua style badge dan level pembukanya, dengan preview plat
/// memakai tag asli clan per style (tinggi 36) dan per peringkat I–V
/// (tinggi 34), persis `KelolaBadge` ClanKelola.kt. [emblem]/[warnaHex]
/// terpasang hanya dipakai preview badge aktif di kepala layar; preview
/// style/peringkat memakai emblem + warna tier-nya sendiri.
class ClanBadgeScreen extends StatelessWidget {
  const ClanBadgeScreen({
    super.key,
    required this.level,
    this.tag = '',
    this.emblem = '',
    this.warnaHex = '',
  });
  final int level;
  final String tag, emblem, warnaHex;

  @override
  Widget build(BuildContext context) {
    final aktif = indeksStyleClanDariLevel(level);
    final warnaAktif = warnaHexClan(warnaHex, warnaTierClan(aktif));
    return Scaffold(
      backgroundColor: K.background,
      appBar: AppBar(title: Text('Badge Clan', style: Foto.judul(26))),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: 21,
        itemBuilder: (_, n) {
          if (n == 0) {
            // Badge aktif terpasang (Kotlin: tinggi 62 di kartu Kelola).
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(
                      warnaAktif.withValues(alpha: .38),
                      Foto.kartu,
                    ),
                    Color.alphaBlend(K.gold.withValues(alpha: .16), Foto.kartu),
                    Foto.kartu,
                  ],
                ),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: warnaAktif.withValues(alpha: .50)),
                boxShadow: [
                  BoxShadow(
                    color: warnaAktif.withValues(alpha: .35),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                children: [
                  PlatClan(
                    tag: tag,
                    emblem: emblem,
                    warna: warnaAktif,
                    warnaHex: warnaHex,
                    tier: kodeTierClan[aktif],
                    level: level,
                    tinggi: 72,
                  ),
                  const SizedBox(height: 12),
                  const FotoLabel('Badge aktif', warna: K.gold),
                  const SizedBox(height: 4),
                  Text(
                    '${namaTingkatClan[aktif]} '
                    '${romawiPeringkatClan(peringkatBadgeClanDariLevel(level))}'
                    ' · Clan Lv.$level/1000',
                    textAlign: TextAlign.center,
                    style: Foto.nama(20),
                  ),
                ],
              ),
            );
          }
          final i = n - 1;
          final terbuka = level >= levelAwalStyleClan(i);
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: i == aktif
                  ? Color.alphaBlend(
                      warnaTierClan(i).withValues(alpha: .24),
                      Foto.kartu,
                    )
                  : Foto.kartu,
              borderRadius: BorderRadius.circular(Foto.radiusDalam),
              border: Border.all(
                color: i == aktif
                    ? warnaTierClan(i).withValues(alpha: .55)
                    : Foto.garis,
              ),
            ),
            child: ExpansionTile(
              shape: const Border(),
              initiallyExpanded: i == aktif,
              leading: Opacity(
                opacity: terbuka ? 1 : .4,
                child: PlatClan(
                  tag: tag,
                  emblem: kodeTierClan[i],
                  warna: warnaTierClan(i),
                  warnaHex: warnaTierClanHex[i],
                  tier: kodeTierClan[i],
                  level: levelAwalStyleClan(i),
                  tinggi: 36,
                ),
              ),
              title: Text(namaTingkatClan[i], style: Foto.nama(17)),
              subtitle: Text(
                i == aktif
                    ? 'Aktif'
                    : terbuka
                    ? 'Terbuka'
                    : 'Terbuka di Lv.${levelAwalStyleClan(i)}',
              ),
              children: [for (var r = 0; r < 5; r++) _barisPeringkat(i, r)],
            ),
          );
        },
      ),
    );
  }

  Widget _barisPeringkat(int i, int r) {
    // Awal peringkat persis Kotlin: Dasar I di Lv.1 lalu tiap 10 level.
    final awalStyle = i == 0 ? 0 : levelAwalStyleClan(i);
    final lvMulai = levelAwalStyleClan(i) > awalStyle + r * 10
        ? levelAwalStyleClan(i)
        : awalStyle + r * 10;
    final terbuka = level >= lvMulai;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Opacity(
            opacity: terbuka ? 1 : .4,
            child: PlatClan(
              tag: tag,
              emblem: kodeTierClan[i],
              warna: warnaTierClan(i),
              warnaHex: warnaTierClanHex[i],
              tier: kodeTierClan[i],
              level: lvMulai,
              tinggi: 34,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${namaTingkatClan[i]} ${romawiPeringkatClan(r + 1)}',
                  style: Foto.nama(15),
                ),
                Text(
                  'Mulai Clan Lv.$lvMulai',
                  style: const TextStyle(color: K.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Icon(
            terbuka ? KyoraIcons.checkCircle : KyoraIcons.lock,
            size: 18,
            color: terbuka ? K.success : K.muted,
          ),
        ],
      ),
    );
  }
}
