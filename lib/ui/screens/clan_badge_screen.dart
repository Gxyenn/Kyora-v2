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

/// Baris datar badge aktif beserta progres ke style berikutnya. [tag], [emblem],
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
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
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: berikut == null
                          ? 1
                          : (level - i * 50).clamp(0, 50) / 50,
                      color: warna,
                      backgroundColor: Colors.white.withValues(alpha: .06),
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      berikut == null
                          ? 'Style tertinggi sudah terbuka'
                          : '${namaTingkatClan[i + 1]} terbuka di Lv.$berikut',
                      style: const TextStyle(color: K.muted, fontSize: 12),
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
      appBar: AppBar(title: const Text('Badge clan')),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: 21,
        itemBuilder: (_, n) {
          if (n == 0) {
            // Badge aktif terpasang: kepala datar, plat besar di tengah.
            return Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: PlatClan(
                      tag: tag,
                      emblem: emblem,
                      warna: warnaAktif,
                      warnaHex: warnaHex,
                      tier: kodeTierClan[aktif],
                      level: level,
                      tinggi: 72,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${namaTingkatClan[aktif]} '
                    '${romawiPeringkatClan(peringkatBadgeClanDariLevel(level))}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Clan Lv.$level/1000',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: K.muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'STYLE & PERINGKAT',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .8,
                    ),
                  ),
                ],
              ),
            );
          }
          final i = n - 1;
          final terbuka = level >= levelAwalStyleClan(i);
          return Material(
            color: i == aktif
                ? K.accent.withValues(alpha: .14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: const EdgeInsets.symmetric(horizontal: 8),
              childrenPadding: const EdgeInsets.only(bottom: 8),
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
              title: Text(
                namaTingkatClan[i],
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                i == aktif
                    ? 'Aktif'
                    : terbuka
                    ? 'Terbuka'
                    : 'Terkunci · Lv.${levelAwalStyleClan(i)}',
                style: TextStyle(
                  color: i == aktif
                      ? K.success
                      : terbuka
                      ? K.accent
                      : K.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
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
    final aktif =
        i == indeksStyleClanDariLevel(level) &&
        r + 1 == peringkatBadgeClanDariLevel(level);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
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
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Mulai Clan Lv.$lvMulai',
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: aktif
                  ? K.success.withValues(alpha: .15)
                  : terbuka
                  ? K.accent.withValues(alpha: .15)
                  : Colors.white.withValues(alpha: .05),
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              aktif
                  ? 'Aktif'
                  : terbuka
                  ? 'Terbuka'
                  : 'Terkunci',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: aktif
                    ? K.success
                    : terbuka
                    ? K.accent
                    : K.muted,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
