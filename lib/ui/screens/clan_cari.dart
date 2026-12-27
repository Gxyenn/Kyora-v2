import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';

const filterClan = [
  ('level', 'Level'),
  ('members', 'Anggota'),
  ('open', 'Terbuka'),
  ('new', 'Baru'),
];

Widget _medali(Clan c, double ukuran) => MedaliEmblem(
  emblem: c.emblem,
  warna: warnaHexClan(c.warnaHex),
  ukuran: ukuran,
  mahkota: true,
);

/// Podium tiga clan teratas.
class PodiumClan extends StatelessWidget {
  const PodiumClan(this.clans, {super.key, required this.onTap});
  final List<Clan> clans;
  final ValueChanged<Clan> onTap;

  Widget _kolom(int i) {
    if (i >= clans.length) return const Expanded(child: SizedBox());
    final c = clans[i];
    final warna = [emasClan, const Color(0xFFCBD5E1), const Color(0xFFD98236)];
    return Expanded(
      child: InkWell(
        onTap: () => onTap(c),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _medali(c, i == 0 ? 84 : 62),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                // Blok warna clan solid, teks onColor (§2.3).
                color: warnaHexClan(c.warnaHex),
                borderRadius: BorderRadius.circular(K.radiusPil),
              ),
              child: Text(
                c.tag.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: onColor(warnaHexClan(c.warnaHex)),
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              c.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              'Lv ${c.level}',
              style: TextStyle(
                color: warna[i],
                fontSize: i == 0 ? 22 : 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              '${ribuan(c.memberCount)}/${ribuan(c.maxMembers)}',
              style: TextStyle(fontSize: 11, color: K.textMuted),
            ),
            const SizedBox(height: 8),
            Container(
              height: [88.0, 60.0, 42.0][i],
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                // Balok podium blok warna solid + angka onColor (§2.3).
                color: warna[i],
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
              ),
              child: Text(
                '${i + 1}',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: onColor(warna[i]),
                  fontFeatures: KyoraTeks.fiturAngkaTabular,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    decoration: BoxDecoration(
      // Banner podium: glow aksen maks 8% di atas surface1.
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          K.accent.withValues(alpha: K.glowMaks),
          K.surface1,
        ],
      ),
      borderRadius: BorderRadius.circular(K.radiusKartu),
    ),
    child: Column(
      children: [
        Text('Clan Teratas', style: KyoraTeks.judulSeksi),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [_kolom(1), _kolom(0), _kolom(2)],
        ),
      ],
    ),
  );
}

/// Baris daftar: nomor, plat clan, info, dan status gabung.
class BarisClan extends StatelessWidget {
  const BarisClan(this.clan, {super.key, this.nomor, required this.onTap});
  final Clan clan;
  final int? nomor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, warna) = switch (clan.membershipType) {
      'invite_only' => ('Undangan', K.info),
      'approval' => ('Persetujuan', emasClan),
      _ => ('Terbuka', K.success),
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusBaris),
      child: KartuClan(
        padding: 0,
        radius: K.radiusBaris,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (nomor != null)
                SizedBox(
                  width: 28,
                  child: Text(
                    '$nomor',
                    style: TextStyle(
                      color: K.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      fontFeatures: KyoraTeks.fiturAngkaTabular,
                    ),
                  ),
                ),
              SizedBox(
                width: 92,
                child: FittedBox(
                  child: PlatClan(
                    tag: clan.tag,
                    emblem: clan.emblem,
                    warna: warnaHexClan(clan.warnaHex),
                    level: clan.level,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      clan.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Lv ${clan.level}',
                      style: const TextStyle(
                        color: emasClan,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${ribuan(clan.memberCount)}/${ribuan(clan.maxMembers)} · Min. Lv ${ribuan(clan.minLevel)}',
                      style: TextStyle(color: K.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: TagChip(label: label, warna: warna),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip({super.key, required this.label, required this.warna});
  final String label;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: warna.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(K.radiusPil),
    ),
    child: Text(
      label,
      maxLines: 1,
      style: TextStyle(
        color: K.teksMakna(warna),
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}
