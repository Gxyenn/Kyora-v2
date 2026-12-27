import 'package:flutter/material.dart';

import '../../data/clan.dart';
import '../../data/lencana_pengguna.dart';
import '../theme.dart';
import '../widgets/clan_ui.dart';

/// Chip filter daftar clan. Kunci tetap kunci server/urutan lama; label
/// mengikuti bahasa desain: terkuat (level), terbanyak (anggota), terbuka,
/// terbaru. Data mingguan clan tidak dikirim endpoint daftar, jadi tidak
/// ada chip "aktif minggu ini" yang mengarang urutan.
const filterClan = [
  ('level', 'Terkuat'),
  ('members', 'Terbanyak'),
  ('open', 'Terbuka'),
  ('new', 'Terbaru'),
];

/// Baris daftar clan: kartu solid besar radius 30, nomor peringkat besar,
/// ikon lingkaran gradasi warna clan bercahaya, nama 18 w800, lencana clan
/// berwarna, meta Lv/anggota, dan EXP total ungu. Pil status hanya penanda:
/// diketuk membuka detail (gabung dari detail).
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
    final penuh = clan.memberCount >= clan.maxMembers && clan.maxMembers > 0;
    final (label, warna) = switch (true) {
      _ when penuh => ('Penuh', K.destructive),
      _ when clan.joinPolicy == 'invite' => ('Undangan', K.accent),
      _ when clan.joinPolicy == 'approval' => ('Persetujuan', K.gold),
      _ => ('Terbuka', K.success),
    };
    final pilLabel = milikku ? 'Clanmu' : label;
    final pilWarna = milikku ? K.accent : warna;
    final warnaClan = warnaHexClan(
      clan.warnaHex,
      warnaTierClan(indeksStyleClanDariLevel(clan.levelBadge)),
    );
    final juara = nomor != null && nomor! <= 3;
    return FotoTekan(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          color: milikku
              ? Color.alphaBlend(K.accent.withValues(alpha: .16), Foto.kartu)
              : Foto.kartu,
          borderRadius: BorderRadius.circular(Foto.radiusKartu),
          border: Border.all(
            color: milikku ? K.accent.withValues(alpha: .55) : Foto.garis,
          ),
        ),
        child: Column(
          spacing: 12,
          children: [
            Row(
              children: [
                if (nomor != null) ...[
                  SizedBox(
                    width: 34,
                    child: Text(
                      '$nomor',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: Foto.angka(22, juara ? K.gold : K.muted),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(warnaClan, Colors.white, .28)!,
                        warnaClan,
                        Color.lerp(warnaClan, Colors.black, .30)!,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: warnaClan.withValues(alpha: .45),
                        blurRadius: 18,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.shield_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        clan.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Foto.nama(18),
                      ),
                      Row(
                        children: [
                          Text(
                            'Lv ${clan.level}',
                            style: const TextStyle(
                              color: K.gold,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              ' · ${namaTingkatClanDariLevel(clan.level)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Foto.meta(12.5),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${clan.memberCount}/${clan.maxMembers} anggota'
                        '${clan.minLevel > 1 ? ' · Min. Lv ${clan.minLevel}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Foto.meta(12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Flexible(
                  child: PlatClan(
                    tag: clan.tag,
                    emblem: clan.emblem,
                    warna: warnaClan,
                    warnaHex: clan.warnaHex,
                    tier: kodeTierClanDariLevel(clan.levelBadge),
                    level: clan.levelBadge,
                    tinggi: 28,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          ribuan(clan.totalXp),
                          maxLines: 1,
                          style: Foto.angka(20, K.accent),
                        ),
                      ),
                      const FotoLabel('EXP total'),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: pilWarna.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    pilLabel,
                    maxLines: 1,
                    style: TextStyle(
                      color: pilWarna,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
