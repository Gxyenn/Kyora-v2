import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../../data/lencana_pengguna.dart';
import '../theme.dart';
import '../widgets/clan_aliran.dart';
import '../widgets/clan_gaya.dart';
import '../widgets/clan_ui.dart';

const filterClan = [
  ('level', 'Level'),
  ('members', 'Anggota'),
  ('open', 'Terbuka'),
  ('new', 'Baru'),
];

/// Baris daftar clan: kartu kaca sejajar baris anggota, nomor 24, badge 35,
/// nama 14.5, Lv emas + tingkat, anggota/min level, pil status kanan.
/// Pil hanya penanda: diketuk membuka detail (gabung dari detail).
class BarisClan extends StatelessWidget {
  const BarisClan(
    this.clan, {
    super.key,
    this.nomor,
    this.milikku = false,
    required this.onTap,
  });
  final Clan clan;
  final int? nomor;
  final bool milikku;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final penuh = clan.memberCount >= clan.maxMembers;
    final (label, warna) = switch (true) {
      _ when penuh => ('Penuh', K.destructive),
      _ when clan.joinPolicy == 'invite' => ('Undangan', K.accent),
      _ when clan.joinPolicy == 'approval' => ('Persetujuan', K.gold),
      _ => ('Terbuka', K.success),
    };
    final pilLabel = milikku ? 'Clanmu' : label;
    final pilWarna = milikku ? K.accent : warna;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .07),
            Colors.white.withValues(alpha: .03),
          ],
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (nomor != null) ...[
                SizedBox(
                  width: 24,
                  child: Text(
                    '$nomor',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      // Tiga teratas: emas, perak, perunggu.
                      color: switch (nomor) {
                        1 => K.gold,
                        2 => const Color(0xFFCBD5E1),
                        3 => const Color(0xFFD9995B),
                        _ => K.text,
                      },
                      fontSize: (nomor ?? 9) <= 3 ? 18 : 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              PlatClan(
                tag: clan.tag,
                emblem: clan.emblem,
                warna: warnaHexClan(
                  clan.warnaHex,
                  warnaTierClan(indeksStyleClanDariLevel(clan.levelBadge)),
                ),
                warnaHex: clan.warnaHex,
                tier: kodeTierClanDariLevel(clan.levelBadge),
                level: clan.levelBadge,
                tinggi: 35,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      clan.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          'Lv ${clan.level}',
                          style: const TextStyle(
                            color: K.gold,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            ' · ${namaTingkatClanDariLevel(clan.level)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${clan.memberCount}/${clan.maxMembers}'
                      '${clan.minLevel > 1 ? ' · Min. Lv ${clan.minLevel}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: pilWarna.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  pilLabel,
                  style: TextStyle(
                    color: pilWarna,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris "Clan kamu" yang menempel di bawah daftar.
class BarisClanKu extends StatelessWidget {
  const BarisClanKu(
    this.clan, {
    super.key,
    required this.posisi,
    required this.onTap,
  });
  final Clan clan;

  /// Urutan di daftar level; 0 bila tidak diketahui.
  final int posisi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warna = warnaHexClan(
      clan.warnaHex,
      warnaTierClan(indeksStyleClanDariLevel(clan.levelBadge)),
    );
    final bentuk = BorderRadius.circular(GayaClan.radiusKartu);
    return Material(
      color: K.sheetSurface,
      borderRadius: bentuk,
      clipBehavior: Clip.antiAlias,
      child: AliranWarnaClan(
        warna: warna,
        asal: const Alignment(-.6, 0),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              spacing: 12,
              children: [
                if (posisi > 0)
                  Text(
                    '#$posisi',
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                PlatClan(
                  tag: clan.tag,
                  emblem: clan.emblem,
                  warna: warna,
                  warnaHex: clan.warnaHex,
                  tier: kodeTierClanDariLevel(clan.levelBadge),
                  level: clan.levelBadge,
                  tinggi: 35,
                  hidup: true,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Clan kamu · ${clan.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Lv ${clan.level} · ${namaTingkatClanDariLevel(clan.level)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.gold, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
