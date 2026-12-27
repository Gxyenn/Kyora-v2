import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../../data/lencana_pengguna.dart';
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
  tier: kodeTierClanDariLevel(c.levelBadge),
  level: c.level,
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
              color: warnaHexClan(c.warnaHex).withValues(alpha: .7),
              child: Text(
                c.tag.toUpperCase(),
                style: const TextStyle(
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
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
            const SizedBox(height: 8),
            Container(
              height: [88.0, 60.0, 42.0][i],
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: warna[i].withValues(alpha: .25),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
              ),
              child: Text(
                '${i + 1}',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: warna[i],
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
    padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2AAE9C), Color(0xFF0C3B36)],
      ),
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      children: [
        const Text(
          'Clan Teratas',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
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
      'invite_only' => ('Undangan', const Color(0xFFB794F6)),
      'approval' => ('Persetujuan', emasClan),
      _ => ('Terbuka', K.success),
    };
    return InkWell(
      onTap: onTap,
      child: KartuClan(
        padding: 12,
        child: Row(
          children: [
            if (nomor != null)
              SizedBox(
                width: 28,
                child: Text(
                  '$nomor',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            SizedBox(
              width: 92,
              child: FittedBox(
                child: PlatClan(
                  tag: clan.tag,
                  emblem: clan.emblem,
                  warna: warnaHexClan(clan.warnaHex),
                  warnaHex: clan.warnaHex,
                  tier: kodeTierClanDariLevel(clan.levelBadge),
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
                    style: const TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            TagChip(label: label, warna: warna),
          ],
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
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(color: warna, fontSize: 11, fontWeight: FontWeight.w800),
    ),
  );
}
