import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/cloud_api.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import 'public_profile_screen.dart';
import '../kyora_icons.dart';

/// Warna chip peran (`RoleBadgeChip` Kotlin).
Color warnaRoleClan(String role) => switch (role.toLowerCase()) {
  'leader' => const Color(0xFFF5C451),
  'vice' => const Color(0xFFA78BFA),
  'admiral' => const Color(0xFFFB923C),
  'officer' => const Color(0xFF38BDF8),
  _ => const Color(0xFF94A3B8),
};

IconData _ikonRoleClan(String role) => switch (role.toLowerCase()) {
  'leader' => Icons.workspace_premium_rounded,
  'vice' => Icons.shield_rounded,
  'admiral' => Icons.anchor_rounded,
  'officer' => KyoraIcons.star,
  _ => KyoraIcons.person,
};

/// Chip peran: pil radius 50, latar warna 16%, ikon 13, teks 10.5 tebal.
class ChipRoleClan extends StatelessWidget {
  const ChipRoleClan(this.role, {super.key});
  final String role;

  @override
  Widget build(BuildContext context) {
    final warna = warnaRoleClan(role);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_ikonRoleClan(role), size: 13, color: warna),
          const SizedBox(width: 4),
          Text(
            labelRoleClan(role),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: warna,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

Widget _namaUser({
  required String nama,
  required bool developer,
  required String userRole,
  required String tag,
  required String devTagStyle,
  required String adminTagStyle,
  required String avatarFrame,
  required bool premium,
  required double fontSize,
}) => NamaBercentangUser(
  nama: nama,
  centang: warnaCentang(
    developer: developer,
    admin: userRole == 'admin',
    premium: premium,
    tag: tag,
    devTagStyle: devTagStyle,
    adminTagStyle: adminTagStyle,
  ),
  bingkai: bingkaiCentangUntuk(
    developer: developer,
    admin: userRole == 'admin',
    tag: tag,
    devTagStyle: devTagStyle,
    adminTagStyle: adminTagStyle,
  ),
  avatarFrame: avatarFrame,
  warna: K.text,
  fontSize: fontSize,
  fontWeight: FontWeight.w700,
);

Widget _tagUser({
  required bool developer,
  required String userRole,
  required String tag,
  required String devTagStyle,
  required String adminTagStyle,
  required double fontSize,
}) => LencanaPeranUser(
  developer: developer,
  admin: userRole == 'admin',
  tag: tag,
  devTagStyle: devTagStyle,
  adminTagStyle: adminTagStyle,
  fontSize: fontSize,
);

/// Hero clan (`HeroClanCard` Kotlin): cover 92 + gradasi, plat, statistik
/// level/anggota/XP mingguan/peringkat, avatar kontributor teratas, progress.
class HeroClan extends StatefulWidget {
  const HeroClan({super.key, required this.profil, this.onTap});
  final ClanProfile profil;
  final VoidCallback? onTap;

  @override
  State<HeroClan> createState() => _HeroClanState();
}

class _HeroClanState extends State<HeroClan> {
  bool _penuh = false, _terpotong = false;

  @override
  void initState() {
    super.initState();
    _seedKontributor();
  }

  @override
  void didUpdateWidget(HeroClan old) {
    super.didUpdateWidget(old);
    if (old.profil != widget.profil) _seedKontributor();
  }

  /// Seed badge kontributor teratas dari data hero yang sudah ada, supaya
  /// badge mereka di chat clan tidak kosong. Dijadwalkan sesudah frame
  /// karena store memberi tahu pendengar di pohon widget.
  void _seedKontributor() {
    final p = widget.profil;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      seedLencanaAnggotaClan(
        p.clan,
        p.topContributors.map((k) => k.userId),
        level: p.clan.unlockAll ? p.clan.levelBadge : p.level,
      );
    });
  }

  Widget _stat(String nilai, String label) => Expanded(
    child: Column(
      children: [
        Text(
          nilai,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: K.text,
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          style: const TextStyle(color: K.muted, fontSize: 10),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.profil;
    final clan = p.clan;
    final level = p.level;
    final levelTampil = clan.unlockAll ? clan.levelBadge : level;
    // Warna gacha menang; cadangannya warna tier level, bukan aksen tema.
    final aksen = warnaHexClan(
      clan.warnaHex,
      warnaTierClan(indeksStyleClanDariLevel(levelTampil)),
    );
    final policy = switch (clan.joinPolicy) {
      'invite' => 'Undangan',
      'approval' => 'Persetujuan',
      _ => 'Terbuka',
    };
    final xpLabel = level >= 1000
        ? 'Level maksimum tercapai'
        : '${ribuan(p.xp)} / ${ribuan(p.nextLevelXp)} EXP ke Lv ${level + 1}';
    final bentuk = BorderRadius.circular(24);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: bentuk,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            aksen.withValues(alpha: .16),
            aksen.withValues(alpha: .05),
            K.kartuTipis,
          ],
        ),
      ),
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (clan.bannerUrl.isNotEmpty)
              SizedBox(
                height: 92,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      clan.bannerUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x1F000000), Color(0xCC12101F)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Row(
                    children: [
                      PlatClan(
                        tag: clan.tag,
                        emblem: clan.emblem,
                        warna: aksen,
                        warnaHex: clan.warnaHex,
                        tier: kodeTierClanDariLevel(levelTampil),
                        level: levelTampil,
                        tinggi: 41,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text(
                              clan.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.text,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Row(
                              children: [
                                Text(
                                  'Lv $level',
                                  style: const TextStyle(
                                    color: K.gold,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    ' · ${namaTingkatClanDariLevel(level)} · $policy',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: K.muted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (clan.description.isNotEmpty) ...[
                    LayoutBuilder(
                      builder: (_, c) {
                        final tp = TextPainter(
                          text: TextSpan(
                            text: clan.description,
                            style: TextStyle(
                              color: K.text.withValues(alpha: .78),
                              fontSize: 12,
                              height: 17 / 12,
                            ),
                          ),
                          maxLines: 2,
                          textDirection: Directionality.of(context),
                        )..layout(maxWidth: c.maxWidth);
                        final potong = tp.didExceedMaxLines;
                        if (potong != _terpotong) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) setState(() => _terpotong = potong);
                          });
                        }
                        return Text(
                          clan.description,
                          maxLines: _penuh ? null : 2,
                          overflow: _penuh
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: TextStyle(
                            color: K.text.withValues(alpha: .78),
                            fontSize: 12,
                            height: 17 / 12,
                          ),
                        );
                      },
                    ),
                    if (_terpotong || _penuh)
                      InkWell(
                        borderRadius: BorderRadius.circular(50),
                        onTap: () => setState(() => _penuh = !_penuh),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            _penuh ? 'Sembunyikan' : 'Lihat semua',
                            style: TextStyle(
                              color: K.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                  Row(
                    spacing: 6,
                    children: [
                      _stat('Lv $level', 'Level'),
                      _stat('${p.memberCount}/${clan.maxMembers}', 'Anggota'),
                      _stat(ribuan(p.weeklyXp), 'Minggu ini'),
                      _stat(
                        p.weeklyRank == null ? '—' : '#${p.weeklyRank}',
                        'Peringkat',
                      ),
                    ],
                  ),
                  if (p.topContributors.isNotEmpty)
                    Row(
                      children: [
                        for (final k in p.topContributors.take(3)) ...[
                          FramedAvatar(
                            url: k.avatarUrl,
                            size: 30,
                            frameId: k.avatarFrame,
                            userId: k.userId,
                          ),
                          const SizedBox(width: 4),
                        ],
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Text(
                            'Kontributor clan',
                            style: TextStyle(
                              color: K.muted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(50),
                    child: LinearProgressIndicator(
                      value: p.progress,
                      minHeight: 5,
                      color: K.accent,
                      backgroundColor: Colors.white.withValues(alpha: .10),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          xpLabel,
                          style: const TextStyle(color: K.muted, fontSize: 11),
                        ),
                      ),
                      Text(
                        '+${ribuan(p.weeklyXp)} minggu ini',
                        style: TextStyle(
                          color: aksen,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Badge clan di baris anggota/kontributor: render langsung dari data clan
/// hero bila pemanggil meneruskannya (level persis), selain itu dari store
/// hasil seeding. Diketuk membuka clan-nya.
Widget _badgeBarisClan(String userId, Clan? clan, int? levelClan) {
  if (clan == null) {
    return LencanaClanUser(userId, tinggi: 30, sentuhMin: 30);
  }
  final level = levelClan ?? clan.levelBadge;
  return PlatClanKetuk(
    tag: clan.tag,
    emblem: clan.emblem,
    warna: warnaTierClan(indeksStyleClanDariLevel(level)),
    warnaHex: clan.warnaHex,
    tier: kodeTierClanDariLevel(level),
    level: level,
    tinggi: 30,
    sentuhMin: 30,
    clanId: clan.id,
    userId: userId,
  );
}

/// Baris kontributor teratas (`BarisKontributorClan` Kotlin).
class BarisKontributorClan extends StatelessWidget {
  const BarisKontributorClan({
    super.key,
    required this.peringkat,
    required this.kontributor,
    required this.onTap,
    this.clan,
    this.levelClan,
  });
  final int peringkat;
  final ClanContributor kontributor;
  final VoidCallback onTap;

  /// Clan pemilik baris ini + level tampilnya, untuk badge clan langsung.
  final Clan? clan;
  final int? levelClan;

  @override
  Widget build(BuildContext context) {
    final k = kontributor;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(20),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: Text(
                  '#$peringkat',
                  style: TextStyle(
                    color: peringkat <= 3 ? K.gold : K.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              FramedAvatar(
                url: k.avatarUrl,
                size: 44,
                frameId: k.avatarFrame,
                userId: k.userId,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    _namaUser(
                      nama: k.name,
                      developer: k.isDeveloper,
                      userRole: k.userRole,
                      tag: k.tag,
                      devTagStyle: k.devTagStyle,
                      adminTagStyle: k.adminTagStyle,
                      avatarFrame: k.avatarFrame,
                      premium: k.premium,
                      fontSize: 13.5,
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _tagUser(
                          developer: k.isDeveloper,
                          userRole: k.userRole,
                          tag: k.tag,
                          devTagStyle: k.devTagStyle,
                          adminTagStyle: k.adminTagStyle,
                          fontSize: 9.5,
                        ),
                        _badgeBarisClan(k.userId, clan, levelClan),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${ribuan(k.totalDonated)} Kyrstal',
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris anggota (`BarisAnggotaClan` Kotlin): avatar 46, nama 14 + titik
/// online + Lv, chip peran + tag user, bio 1 baris, XP minggu/total kanan.
class BarisAnggotaClan extends StatelessWidget {
  const BarisAnggotaClan({
    super.key,
    required this.member,
    required this.weeklyXp,
    required this.totalXp,
    required this.onTap,
    this.trailing,
    this.clan,
    this.levelClan,
  });
  final ClanMember member;
  final int weeklyXp, totalXp;
  final VoidCallback onTap;
  final Widget? trailing;

  /// Clan pemilik baris ini + level tampilnya, untuk badge clan langsung.
  final Clan? clan;
  final int? levelClan;

  @override
  Widget build(BuildContext context) {
    final m = member;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(20),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              FramedAvatar(
                url: m.avatarUrl,
                size: 46,
                frameId: m.avatarFrame,
                userId: m.userId,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: _namaUser(
                            nama: m.name,
                            developer: m.isDeveloper,
                            userRole: m.userRole,
                            tag: m.tag,
                            devTagStyle: m.devTagStyle,
                            adminTagStyle: m.adminTagStyle,
                            avatarFrame: m.avatarFrame,
                            premium: m.premium,
                            fontSize: 14,
                          ),
                        ),
                        if (m.online)
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: K.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                        Text(
                          'Lv.${ribuan(m.level)}',
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            color: K.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChipRoleClan(m.role),
                        _tagUser(
                          developer: m.isDeveloper,
                          userRole: m.userRole,
                          tag: m.tag,
                          devTagStyle: m.devTagStyle,
                          adminTagStyle: m.adminTagStyle,
                          fontSize: 10.5,
                        ),
                        _badgeBarisClan(m.userId, clan, levelClan),
                      ],
                    ),
                    if (m.bio.isNotEmpty)
                      Text(
                        m.bio.replaceAll('\n', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.muted, fontSize: 11),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 2,
                children: [
                  Text(
                    weeklyXp > 0
                        ? '+${ringkasAngkaClan(weeklyXp)}'
                        : ringkasAngkaClan(totalXp),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: weeklyXp > 0 ? K.accent : K.text,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    weeklyXp > 0 ? 'XP minggu' : 'Total XP',
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(color: K.muted, fontSize: 9.5),
                  ),
                ],
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// "2 jam lalu" dari timestamp ISO server (`waktuRelatifIso` Kotlin).
String waktuRelatifClan(String iso, {DateTime? sekarang}) {
  final t = DateTime.tryParse(iso);
  if (t == null) {
    return iso.isEmpty ? 'baru saja' : iso.take(16).replaceAll('T', ' ');
  }
  final selisih = (sekarang ?? DateTime.now()).difference(t);
  if (selisih.inMinutes < 1) return 'baru saja';
  if (selisih.inMinutes < 60) return '${selisih.inMinutes} menit lalu';
  if (selisih.inHours < 24) return '${selisih.inHours} jam lalu';
  if (selisih.inDays < 30) return '${selisih.inDays} hari lalu';
  return tanggalClan(iso);
}

/// Tanggal Indonesia "27 Des 2026" dari ISO.
String tanggalClan(String iso) {
  final t = DateTime.tryParse(iso);
  if (t == null) return iso.take(10);
  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final lokal = t.toLocal();
  return '${lokal.day} ${bulan[lokal.month - 1]} ${lokal.year}';
}

extension on String {
  String take(int n) => length <= n ? this : substring(0, n);
}

// ---------------------------------------------------------------------------
// Sheet info peran (ClanRoleInfo.kt)
// ---------------------------------------------------------------------------

const _infoRoleClan = <(String, String, String, Color)>[
  (
    'leader',
    'Pemimpin clan. Ada 2 slot Leader: 1 Pemilik dan 1 Leader tambahan yang diangkat Pemilik.',
    'Kontrol penuh: kelola identitas & pengaturan clan, atur semua role di bawahnya, review request join, undang, pengumuman, moderasi chat, kelola kas (gacha & beli slot anggota), jalankan nobar, dan kick anggota. Khusus Pemilik: angkat/turunkan Leader tambahan, pindah Pemilik, dan hapus clan.',
    Color(0xFFF5C451),
  ),
  (
    'vice',
    'Tangan kanan Leader. Menjaga clan tetap jalan meskipun Leader lagi sibuk.',
    'Ubah identitas clan, atur Admiral/Officer/Member, review request join, undang, pengumuman (boleh disematkan), moderasi chat, kick role di bawahnya, tarik gacha & pasang emblem, dan bantu buka nobar.',
    Color(0xFF7C6CF0),
  ),
  (
    'admiral',
    'Pengurus senior yang ikut mengawasi ritme member dan aktivitas clan.',
    'Atur Officer dan Member, review request join, undang, pengumuman (boleh disematkan), moderasi chat, kick role di bawahnya, plus kontrol penuh saat nobar berjalan.',
    Color(0xFFFB923C),
  ),
  (
    'officer',
    'Pengurus harian. Menyambut member baru dan menjaga suasana chat & event tetap hidup.',
    'Review request join, undang, pasang pengumuman, moderasi chat, kick Member, dan mulai / kontrol nobar. Belum bisa mengatur role.',
    Color(0xFF38BDF8),
  ),
  (
    'member',
    'Anggota utama clan. Fokus ikut aktivitas, donate, dan naik XP bareng.',
    'Donate ke treasury, klaim daily clan, gabung Nobar & Clan Chat, ikut nobar, dan bantu kontribusi clan naik level.',
    Color(0xFF94A3B8),
  ),
];

Future<void> tampilInfoRoleClan(BuildContext context, String? roleSaya) {
  final milik = _infoRoleClan.firstWhere(
    (r) => r.$1 == (roleSaya ?? 'member'),
    orElse: () => _infoRoleClan.last,
  );
  final lainnya = [
    for (final r in _infoRoleClan)
      if (r.$1 != milik.$1) r,
  ];
  Widget label(String teks) => Text(
    teks,
    style: const TextStyle(
      color: K.muted,
      fontSize: 11.5,
      fontWeight: FontWeight.w900,
      letterSpacing: 1,
    ),
  );
  Widget kartu((String, String, String, Color) info, bool utama) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          info.$4.withValues(alpha: utama ? .28 : .16),
          info.$4.withValues(alpha: utama ? .10 : .05),
        ],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                labelRoleClan(info.$1),
                style: const TextStyle(
                  color: K.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (info.$1 == 'leader')
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: info.$4,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: const Text(
                  '2 slot Leader',
                  style: TextStyle(
                    color: Color(0xFF241A00),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
        Text(
          info.$2,
          style: const TextStyle(
            color: K.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 20 / 14,
          ),
        ),
        Text(
          info.$3,
          style: const TextStyle(color: K.muted, fontSize: 13, height: 19 / 13),
        ),
      ],
    ),
  );
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: K.sheetSurface,
    builder: (_) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            const Row(
              children: [
                Icon(KyoraIcons.info, color: K.muted),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Role Clan',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Pembagian peran untuk bantu mengelola clan.',
                        style: TextStyle(color: K.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            label('ROLE DIPILIH'),
            const SizedBox(height: 12),
            kartu(milik, true),
            const SizedBox(height: 12),
            label('URUTAN ROLE LAINNYA'),
            for (final r in lainnya) ...[
              const SizedBox(height: 12),
              kartu(r, false),
            ],
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Sheet anggota lengkap + laporan donasi (SheetAksiAnggota + getDonations)
// ---------------------------------------------------------------------------

Future<void> tampilSheetAnggotaClan(
  BuildContext context, {
  required String clanId,
  required ClanMember member,
  ClanContribution? kontribusi,
  String? roleSaya,
}) {
  final cloud = context.read<AppState>().cloud;
  final saya = context.read<AppState>().user?.id;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: K.sheetSurface,
    builder: (sheet) => SafeArea(
      child: FutureBuilder<ClanDonationReport?>(
        future: cloud
            .clanDonations(clanId)
            .then<ClanDonationReport?>((r) => r, onError: (Object _) => null),
        builder: (_, snap) {
          final donasi = snap.data?.untuk(member.userId);
          final totalDonasi =
              donasi?.totalDonated ?? kontribusi?.totalDonated ?? 0;
          Widget baris(String label, String nilai) => Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: K.muted, fontSize: 12.5),
                ),
              ),
              Text(
                nilai,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          );
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Text(
                member.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Kontribusi ${ribuan(totalDonasi)} Kyrstal',
                style: const TextStyle(color: K.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FramedAvatar(
                    url: member.avatarUrl,
                    size: 48,
                    frameId: member.avatarFrame,
                    userId: member.userId,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        _namaUser(
                          nama: member.name,
                          developer: member.isDeveloper,
                          userRole: member.userRole,
                          tag: member.tag,
                          devTagStyle: member.devTagStyle,
                          adminTagStyle: member.adminTagStyle,
                          avatarFrame: member.avatarFrame,
                          premium: member.premium,
                          fontSize: 14,
                        ),
                        if (member.username.isNotEmpty)
                          Text(
                            '@${member.username}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 13,
                            ),
                          ),
                        Text(
                          member.joinedAt.isEmpty
                              ? 'Tanggal gabung tidak diketahui'
                              : 'Bergabung ${waktuRelatifClan(member.joinedAt)} · ${tanggalClan(member.joinedAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChipRoleClan(member.role),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Lv.${ribuan(member.level)}',
                    style: const TextStyle(
                      color: K.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (member.online)
                    const Text(
                      '· Online',
                      style: TextStyle(color: K.success, fontSize: 11),
                    ),
                  _tagUser(
                    developer: member.isDeveloper,
                    userRole: member.userRole,
                    tag: member.tag,
                    devTagStyle: member.devTagStyle,
                    adminTagStyle: member.adminTagStyle,
                    fontSize: 10.5,
                  ),
                ],
              ),
              if (member.bio.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  member.bio,
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: K.kartuTipis,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  spacing: 8,
                  children: [
                    baris(
                      'Kontribusi XP total',
                      '${ribuan(kontribusi?.totalXp ?? 0)} XP',
                    ),
                    baris(
                      'XP minggu ini',
                      '${ribuan(kontribusi?.weeklyXp ?? 0)} XP',
                    ),
                    baris(
                      'XP hari ini',
                      '${ribuan(kontribusi?.dailyXp ?? 0)} XP',
                    ),
                    const Divider(height: 8),
                    if (snap.connectionState != ConnectionState.done)
                      baris('Laporan donasi', 'memuat…')
                    else if (donasi == null)
                      baris('Total donasi', '${ribuan(totalDonasi)} Kyrstal')
                    else ...[
                      baris(
                        'Donasi hari ini',
                        '${ribuan(donasi.todayDonated)} Kyrstal',
                      ),
                      baris(
                        'Donasi minggu ini',
                        '${ribuan(donasi.weekDonated)} Kyrstal',
                      ),
                      baris(
                        'Total donasi',
                        '${ribuan(donasi.totalDonated)} Kyrstal',
                      ),
                      if (donasi.grade > 0)
                        baris('Grade donasi', '${donasi.grade}'),
                      if (donasi.targetKyrstal > 0)
                        baris(
                          'Target harian',
                          '${ribuan(donasi.targetKyrstal)} Kyrstal · ${donasi.targetMet ? 'tercapai' : 'belum tercapai'}',
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(KyoraIcons.person),
                title: const Text('Lihat Profil'),
                subtitle: const Text('Buka profil publik'),
                onTap: () {
                  Navigator.pop(sheet);
                  openPage(context, PublicProfileScreen(userId: member.userId));
                },
              ),
              if (member.userId != saya)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_add_rounded),
                  title: const Text('Tambah Teman'),
                  subtitle: const Text('Kirim permintaan pertemanan'),
                  onTap: () async {
                    final pesan = ScaffoldMessenger.of(context);
                    Navigator.pop(sheet);
                    try {
                      await cloud.requestFriend(member.userId);
                      pesan.showSnackBar(
                        const SnackBar(
                          content: Text('Permintaan teman dikirim'),
                        ),
                      );
                    } catch (e) {
                      pesan.showSnackBar(
                        SnackBar(
                          content: Text(e is AppFailure ? e.message : 'Gagal'),
                        ),
                      );
                    }
                  },
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(KyoraIcons.info),
                title: const Text('Info Role'),
                subtitle: Text(labelRoleClan(member.role)),
                onTap: () => tampilInfoRoleClan(sheet, member.role),
              ),
            ],
          );
        },
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Aktivitas: filter kategori + pencarian + label Indonesia
// ---------------------------------------------------------------------------

Future<void> tampilAktivitasClan(BuildContext context, String clanId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      builder: (_) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: _AktivitasClan(clanId: clanId),
        ),
      ),
    );

class _AktivitasClan extends StatefulWidget {
  const _AktivitasClan({required this.clanId});
  final String clanId;
  @override
  State<_AktivitasClan> createState() => _AktivitasClanState();
}

class _AktivitasClanState extends State<_AktivitasClan> {
  String _kategori = '', _query = '';
  List<ClanActivity> _items = const [];
  bool _memuat = true;
  String? _galat;
  Timer? _tunda;
  int _permintaan = 0;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _tunda?.cancel();
    super.dispose();
  }

  Future<void> _muat() async {
    final n = ++_permintaan;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final items = await context.read<AppState>().cloud.clanActivity(
        widget.clanId,
        category: _kategori,
        query: _query,
      );
      if (!mounted || n != _permintaan) return;
      setState(() {
        _items = items;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted || n != _permintaan) return;
      setState(() {
        _galat = e is AppFailure ? e.message : 'Gagal memuat log.';
        _memuat = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text('Aktivitas clan', style: Theme.of(context).textTheme.titleLarge),
        Wrap(
          spacing: 6,
          children: [
            for (final (kode, label) in kategoriAktivitasClan)
              ChoiceChip(
                label: Text(label),
                selected: _kategori == kode,
                onSelected: (_) {
                  _kategori = kode;
                  _muat();
                },
              ),
          ],
        ),
        TextField(
          onChanged: (v) {
            _query = v;
            _tunda?.cancel();
            _tunda = Timer(const Duration(milliseconds: 350), _muat);
          },
          decoration: const InputDecoration(
            hintText: 'Cari pelaku atau target...',
            prefixIcon: Icon(KyoraIcons.search),
          ),
        ),
        Expanded(
          child: _memuat
              ? const Center(child: CircularProgressIndicator())
              : _galat != null
              ? StatusPanel(title: _galat!, onRetry: _muat)
              : _items.isEmpty
              ? const Text(
                  'Belum ada aktivitas yang cocok.',
                  style: TextStyle(color: K.muted, fontSize: 13.5),
                )
              : ListView.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final a = _items[i];
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: K.kartuTipis,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${labelAktivitasClan(a.actionType)} · ${a.summary}',
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${a.actorName.isEmpty ? 'Sistem' : a.actorName} · ${waktuRelatifClan(a.createdAt)}',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Dialog donasi (DonasiDialog Kotlin)
// ---------------------------------------------------------------------------

/// `true` bila donasi/klaim berhasil (pemanggil memuat ulang beranda).
Future<bool> tampilDialogDonasiClan(
  BuildContext context, {
  required String clanId,
  Json? statusHarian,
}) async {
  final cloud = context.read<AppState>().cloud;
  final hasil = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _DialogDonasi(clanId: clanId, statusHarian: statusHarian, cloud: cloud),
  );
  return hasil == true;
}

class _DialogDonasi extends StatefulWidget {
  const _DialogDonasi({
    required this.clanId,
    required this.statusHarian,
    required this.cloud,
  });
  final String clanId;
  final Json? statusHarian;
  final CloudApi cloud;
  @override
  State<_DialogDonasi> createState() => _DialogDonasiState();
}

class _DialogDonasiState extends State<_DialogDonasi> {
  final _jumlah = TextEditingController();
  KyrstalInfo? _info;
  bool _sibuk = false;

  int get _amt => int.tryParse(_jumlah.text) ?? 0;
  bool get _kurang => donasiClanKurang(
    _amt,
    _info?.saldo,
    takTerbatas: _info?.takTerbatas == true,
  );

  @override
  void initState() {
    super.initState();
    widget.cloud.kyrstalInfo().then((KyrstalInfo info) {
      if (mounted) setState(() => _info = info);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _jumlah.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (_sibuk ||
        !donasiClanSah(
          _amt,
          _info?.saldo,
          takTerbatas: _info?.takTerbatas == true,
        )) {
      return;
    }
    setState(() => _sibuk = true);
    final pesan = ScaffoldMessenger.of(context);
    try {
      await widget.cloud.donateClan(widget.clanId, _amt);
      pesan.showSnackBar(
        SnackBar(content: Text('Donasi ${ribuan(_amt)} Kyrstal berhasil!')),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      pesan.showSnackBar(
        SnackBar(content: Text(e is AppFailure ? e.message : 'Gagal')),
      );
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _klaim() async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    final pesan = ScaffoldMessenger.of(context);
    try {
      await widget.cloud.clanClaimDailyReward(widget.clanId);
      pesan.showSnackBar(
        const SnackBar(content: Text('Hadiah harian diklaim!')),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      pesan.showSnackBar(
        SnackBar(content: Text(e is AppFailure ? e.message : 'Gagal')),
      );
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final st = widget.statusHarian;
    final tunggu = st == null ? 0 : intOf(st['claim_wait_seconds']);
    final diklaim = st?['claimed'] == true;
    return AlertDialog(
      title: const Text('Donasi Kyrstal ke Clan'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            'Kyrstal kamu saat ini: ${info == null
                ? 'memuat…'
                : info.takTerbatas
                ? 'Tak terbatas'
                : ribuan(info.saldo)}',
            style: const TextStyle(
              color: K.gold,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _jumlah,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(12),
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Jumlah Kyrstal',
                    errorText: _kurang ? '' : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: K.secondary,
                  foregroundColor: K.text,
                  shape: const StadiumBorder(),
                ),
                onPressed: () => setState(_jumlah.clear),
                child: const Text('Reset'),
              ),
            ],
          ),
          Text(
            _kurang
                ? 'Kyrstal kamu tidak cukup.'
                : _amt > 0
                ? '+${ribuan(xpDonasiClan(_amt))} EXP clan (1 Kyrstal = 10 XP).'
                : 'Masukkan jumlah Kyrstal yang ingin didonasikan.',
            style: TextStyle(
              color: _kurang ? K.destructive : K.accent,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (st != null)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Klaim harian (1x/hari)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        diklaim
                            ? 'Sudah diklaim hari ini'
                            : tunggu > 0
                            ? 'Baru bergabung · bisa klaim ${tunggu >= 3600 ? '${tunggu ~/ 3600} jam ${((tunggu % 3600) + 59) ~/ 60} menit' : '${((tunggu % 3600) + 59) ~/ 60} menit'} lagi'
                            : '+${ribuan(intOf(st['reward_kyrstal']))} Kyrstal (naik sesuai Lv.${intOf(st['clan_level'], 1)})',
                        style: const TextStyle(color: K.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                if (!diklaim && tunggu <= 0)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: K.gold.withValues(alpha: .22),
                      foregroundColor: K.gold,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _sibuk ? null : _klaim,
                    child: const Text('Klaim'),
                  ),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _sibuk ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed:
              _sibuk ||
                  !donasiClanSah(
                    _amt,
                    info?.saldo,
                    takTerbatas: info?.takTerbatas == true,
                  )
              ? null
              : _kirim,
          child: const Text('Kirim'),
        ),
      ],
    );
  }
}
