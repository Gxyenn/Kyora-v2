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

/// Baris daftar clan datar menyatu latar: peringkat, plat badge, nama,
/// Lv emas + tingkat, anggota/min level, pil status kanan — tanpa kartu.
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
          child: Row(
            children: [
              if (nomor != null) ...[
                SizedBox(
                  width: 22,
                  child: Text(
                    '$nomor',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: nomor! <= 3 ? K.gold : K.muted,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
                tinggi: 38,
              ),
              const SizedBox(width: 12),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          'Lv ${clan.level}',
                          style: const TextStyle(
                            color: K.gold,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            ' · ${namaTingkatClanDariLevel(clan.level)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11.5,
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
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: pilWarna.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  pilLabel,
                  style: TextStyle(
                    color: pilWarna,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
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
