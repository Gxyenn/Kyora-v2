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
import '../widgets/clan_gaya.dart';
import '../widgets/papan_intip.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/clan_ui.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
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
              fontSize: 11,
              fontWeight: FontWeight.w700,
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
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
      ),
      child: Column(
        spacing: 2,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              nilai,
              style: const TextStyle(
                color: K.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: K.muted, fontSize: 11),
          ),
        ],
      ),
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
    final bentuk = BorderRadius.circular(GayaClan.radiusKartu);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: K.kartuTipis, borderRadius: bentuk),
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
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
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
                              height: 1.4,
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
                            height: 1.4,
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
                              fontWeight: FontWeight.w700,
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
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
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
      ),
    );
  }
}

/// Badge clan di baris anggota/kontributor: render langsung dari data clan
/// hero bila pemanggil meneruskannya (level persis), selain itu dari store
/// hasil seeding. Diketuk membuka clan-nya.
Widget _badgeBarisClan(String userId, Clan? clan, int? levelClan) {
  if (clan == null) {
    return LencanaClanUser(userId, tinggi: 24, sentuhMin: 24);
  }
  final level = levelClan ?? clan.levelBadge;
  return PlatClanKetuk(
    tag: clan.tag,
    emblem: clan.emblem,
    warna: warnaTierClan(indeksStyleClanDariLevel(level)),
    warnaHex: clan.warnaHex,
    tier: kodeTierClanDariLevel(level),
    level: level,
    tinggi: 24,
    sentuhMin: 24,
    clanId: clan.id,
    userId: userId,
  );
}

/// Dekorasi kartu baris anggota/kontributor, sama dengan kartu lain.
BoxDecoration _dekorKacaBarisClan() => GayaClan.kartu();

/// Pil Grade romawi dari total donasi (maks XXX).
Widget _pilGradeClan(int grade) {
  final warna = grade >= 20
      ? K.gold
      : grade >= 10
      ? K.accent
      : K.muted;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: warna.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      'Grade ${romawiGradeClan(grade)}',
      maxLines: 1,
      softWrap: false,
      style: TextStyle(color: warna, fontSize: 11, fontWeight: FontWeight.w800),
    ),
  );
}

/// Pil statistik kaca di kanan baris: ikon + angka ringkas.
Widget _pilStatistikClan(
  IconData ikon,
  Color warnaIkon,
  int nilai,
  String label,
) => Semantics(
  label: '$label ${ribuan(nilai)}',
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: K.kartuTipis,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 4,
      children: [
        Icon(ikon, size: 14, color: warnaIkon),
        Flexible(
          child: Text(
            ringkasAngkaClan(nilai),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  ),
);

/// Kolom dua pil statistik kanan baris: donasi Kyrstal + total XP.
Widget _kolomStatistikClan(int totalDonated, int totalXp) => SizedBox(
  width: 78,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      _pilStatistikClan(
        Icons.diamond_rounded,
        const Color(0xFF4FB8FF),
        totalDonated,
        'Donasi Kyrstal',
      ),
      _pilStatistikClan(
        KyoraIcons.star,
        K.gold,
        totalXp,
        'Total XP kontribusi',
      ),
    ],
  ),
);

/// Baris kontributor teratas: sejajar dengan baris anggota — avatar besar
/// dengan pil peringkat di bawahnya, badge clan + tag, pil Grade, dan pil
/// statistik donasi/total XP di kanan.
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
      decoration: _dekorKacaBarisClan(),
      child: InkWell(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 62,
                height: 68,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    FramedAvatar(
                      url: k.avatarUrl,
                      size: 58,
                      frameId: k.avatarFrame,
                      userId: k.userId,
                    ),
                    Positioned(
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: peringkat <= 3 ? K.gold : K.muted,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          '#$peringkat',
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            color: Color(0xFF171321),
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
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
                      fontSize: 14,
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          _badgeBarisClan(k.userId, clan, levelClan),
                          _tagUser(
                            developer: k.isDeveloper,
                            userRole: k.userRole,
                            tag: k.tag,
                            devTagStyle: k.devTagStyle,
                            adminTagStyle: k.adminTagStyle,
                            fontSize: 11,
                          ),
                        ],
                      ),
                    ),
                    _pilGradeClan(gradeClanDariDonasi(k.totalDonated)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _kolomStatistikClan(k.totalDonated, k.totalXp),
            ],
          ),
        ),
      ),
    );
  }
}

/// Baris anggota clan: kartu kaca berisi avatar besar dengan pil jabatan
/// menempel di bawahnya, nama + ID publik, badge clan + pil level, pil
/// Grade dari total donasi, dan pil statistik donasi/total XP di kanan.
class BarisAnggotaClan extends StatelessWidget {
  const BarisAnggotaClan({
    super.key,
    required this.member,
    required this.weeklyXp,
    required this.totalXp,
    required this.onTap,
    this.totalDonated = 0,
    this.trailing,
    this.clan,
    this.levelClan,
  });
  final ClanMember member;
  final int weeklyXp, totalXp, totalDonated;
  final VoidCallback onTap;
  final Widget? trailing;

  /// Clan pemilik baris ini + level tampilnya, untuk badge clan langsung.
  final Clan? clan;
  final int? levelClan;

  Widget _pilJabatan(String role) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
    decoration: BoxDecoration(
      color: warnaRoleClan(role),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      labelRoleClan(role).toUpperCase(),
      maxLines: 1,
      softWrap: false,
      style: const TextStyle(
        color: Color(0xFF171321),
        fontSize: 8.5,
        fontWeight: FontWeight.w800,
        letterSpacing: .3,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final m = member;
    final grade = gradeClanDariDonasi(totalDonated);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: _dekorKacaBarisClan(),
      child: InkWell(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 62,
                height: 68,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    FramedAvatar(
                      url: m.avatarUrl,
                      size: 58,
                      frameId: m.avatarFrame,
                      userId: m.userId,
                    ),
                    Positioned(bottom: 0, child: _pilJabatan(m.role)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Row(
                      spacing: 5,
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
                        if (m.publicId.isNotEmpty)
                          Flexible(
                            child: Text(
                              '#${m.publicId}',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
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
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          _badgeBarisClan(m.userId, clan, levelClan),
                          LencanaLevel(
                            xp: m.isDeveloper
                                ? xpEternal
                                : (m.level - 1) * xpPerLevel,
                          ),
                        ],
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          _pilGradeClan(grade),
                          _tagUser(
                            developer: m.isDeveloper,
                            userRole: m.userRole,
                            tag: m.tag,
                            devTagStyle: m.devTagStyle,
                            adminTagStyle: m.adminTagStyle,
                            fontSize: 11,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _kolomStatistikClan(totalDonated, totalXp),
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
    'Pemimpin clan. Hanya ada 1 Leader, yaitu Pemilik clan.',
    'Kontrol penuh: kelola identitas & pengaturan clan, atur semua role di bawahnya, review request join, undang, pengumuman, moderasi chat, kelola kas (gacha & beli slot anggota), jalankan nobar, dan kick anggota. Khusus Pemilik: pindah kepemimpinan dan hapus clan.',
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
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 1,
    ),
  );
  Widget kartu((String, String, String, Color) info, bool utama) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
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
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (info.$1 != 'member')
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: info.$4.withValues(alpha: .26),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  switch (info.$1) {
                    'leader' => 'Maks 1',
                    'vice' => 'Maks 10',
                    'admiral' => 'Maks 15',
                    _ => 'Maks 20',
                  },
                  style: TextStyle(
                    color: info.$4,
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
  return showSheetHalus<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: K.sheetSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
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
                        style: TextStyle(color: K.muted, fontSize: 12),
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
  Set<String> permissions = const {},
  bool isOwner = false,
  VoidCallback? onChanged,
}) {
  final cloud = context.read<AppState>().cloud;
  final saya = context.read<AppState>().user?.id;
  final bisaKelola =
      permissions.contains('kick_member') &&
      peringkatJabatanClan(roleSaya) > peringkatJabatanClan(member.role);
  final bisaUbahRole =
      permissions.contains('change_role') &&
      member.userId != saya &&
      (peringkatJabatanClan(roleSaya) > peringkatJabatanClan(member.role) ||
          (isOwner && member.role == 'leader'));
  void pesan(String teks) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));
    }
  }

  Future<bool> yakin(String judul) async =>
      await showKyoraDialog<bool>(
        context,
        judul: judul,
        labelKonfirmasi: 'Ya',
        bahaya: true,
      ) ??
      false;

  return showKyoraSheet<void>(
    context,
    tinggiMaks: .85,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 30),
        Center(
          child: FramedAvatar(
            url: member.avatarUrl,
            size: 84,
            frameId: member.avatarFrame,
            userId: member.userId,
          ),
        ),
        const SizedBox(height: 34),
        Text(
          member.name,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        if (member.username.isNotEmpty)
          Text(
            '@${member.username}',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: K.muted, fontSize: 12),
          ),
        const SizedBox(height: 8),
        Center(child: ChipRoleClan(member.role)),
        const SizedBox(height: 14),
        Row(
          spacing: 8,
          children: [
            AngkaIntip(
              'Kontribusi Kyrstal',
              '${kontribusi?.totalDonated ?? 0}',
              K.text,
            ),
            AngkaIntip('Bergabung', waktuRelatifClan(member.joinedAt), K.text),
          ],
        ),
        const SizedBox(height: 8),
        MenuKelolaClan(
          label: 'Lihat Profil',
          ikon: KyoraIcons.person,
          sub: 'Buka profil publik',
          onTap: () {
            Navigator.pop(sheet);
            openPage(context, PublicProfileScreen(userId: member.userId));
          },
        ),
        if (bisaUbahRole) ...[
          const SizedBox(height: 8),
          const JudulKelola('GANTI ROLE'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final target in roleBisaDiberikanClan(roleSaya))
                ChipPilihClan(
                  labelRoleClan(target),
                  aktif: member.role == target,
                  onTap: () async {
                    if (member.role == target) return;
                    Navigator.pop(sheet);
                    try {
                      await cloud.setClanRole(clanId, member.userId, target);
                      pesan('Role diperbarui');
                      onChanged?.call();
                    } catch (e) {
                      pesan(e is AppFailure ? e.message : 'Gagal');
                    }
                  },
                ),
            ],
          ),
        ],
        if (member.userId != saya) ...[
          const SizedBox(height: 8),
          MenuKelolaClan(
            label: 'Tambah Teman',
            ikon: Icons.person_add_rounded,
            sub: 'Kirim permintaan pertemanan',
            onTap: () async {
              Navigator.pop(sheet);
              try {
                await cloud.requestFriend(member.userId);
                pesan('Permintaan teman dikirim');
              } catch (e) {
                pesan(e is AppFailure ? e.message : 'Gagal');
              }
            },
          ),
        ],
        if (bisaKelola) ...[
          const SizedBox(height: 8),
          MenuKelolaClan(
            label: 'Blacklist dari Clan',
            ikon: KyoraIcons.lock,
            sub: 'Dikeluarkan & tak bisa gabung sampai dicabut',
            bahaya: true,
            onTap: () async {
              if (!await yakin(
                'Blacklist ${member.name}? Dia dikeluarkan dan tidak bisa bergabung lagi sampai blacklist dicabut.',
              )) {
                return;
              }
              try {
                await cloud.call(
                  'POST',
                  '/clan/$clanId/blacklist',
                  body: {'user_id': member.userId, 'reason': ''},
                );
                pesan('${member.name} diblacklist');
                onChanged?.call();
                if (sheet.mounted) Navigator.pop(sheet);
              } catch (e) {
                pesan(e is AppFailure ? e.message : 'Gagal');
              }
            },
          ),
          const SizedBox(height: 8),
          MenuKelolaClan(
            label: 'Keluarkan dari Clan',
            ikon: KyoraIcons.lock,
            sub: 'Butuh konfirmasi',
            bahaya: true,
            onTap: () async {
              if (!await yakin('Keluarkan ${member.name} dari clan?')) {
                return;
              }
              try {
                final pending = await cloud.kickClanMember(
                  clanId,
                  member.userId,
                );
                pesan(
                  pending
                      ? 'Permintaan kick dikirim untuk ditinjau Leader'
                      : 'Anggota dikeluarkan',
                );
                onChanged?.call();
                if (sheet.mounted) Navigator.pop(sheet);
              } catch (e) {
                pesan(e is AppFailure ? e.message : 'Gagal');
              }
            },
          ),
        ],
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Aktivitas: filter kategori + pencarian + label Indonesia
// ---------------------------------------------------------------------------

Future<void> tampilAktivitasClan(BuildContext context, String clanId) =>
    showSheetHalus<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: PanelAktivitasClan(clanId: clanId),
        ),
      ),
    );

/// Panel log aktivitas (`ActivityLogPanel` Kotlin) untuk tab Kelola.
class PanelAktivitasClan extends StatefulWidget {
  const PanelAktivitasClan({super.key, required this.clanId});
  final String clanId;
  @override
  State<PanelAktivitasClan> createState() => _AktivitasClanState();
}

class _AktivitasClanState extends State<PanelAktivitasClan> {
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
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (kode, label) in kategoriAktivitasClan)
              ChipPilihClan(
                label,
                aktif: _kategori == kode,
                onTap: () {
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
          decoration: InputDecoration(
            hintText: 'Cari pelaku atau target...',
            hintStyle: const TextStyle(color: K.muted, fontSize: 13),
            filled: true,
            fillColor: Colors.white.withValues(alpha: .05),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        Expanded(
          child: _memuat
              ? const Align(
                  alignment: Alignment.topLeft,
                  child: Text(
                    'Memuat log...',
                    style: TextStyle(color: K.muted, fontSize: 13),
                  ),
                )
              : _galat != null
              ? Align(
                  alignment: Alignment.topLeft,
                  child: Text(
                    _galat!,
                    style: const TextStyle(color: K.destructive, fontSize: 13),
                  ),
                )
              : _items.isEmpty
              ? const Align(
                  alignment: Alignment.topCenter,
                  child: KosongKelola('Belum ada aktivitas yang cocok.'),
                )
              : ListView.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final a = _items[i];
                    return KartuKelola(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${labelAktivitasClan(a.actionType)} · ${a.summary}',
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 13,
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
  final hasil = await showDialogHalus<bool>(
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(28)),
      ),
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
              fontWeight: FontWeight.w700,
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
                    labelStyle: const TextStyle(color: K.muted, fontSize: 13),
                    errorText: _kurang ? '' : null,
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: .05),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        GayaClan.radiusKontrol,
                      ),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        GayaClan.radiusKontrol,
                      ),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        GayaClan.radiusKontrol,
                      ),
                      borderSide: BorderSide.none,
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        GayaClan.radiusKontrol,
                      ),
                      borderSide: BorderSide.none,
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        GayaClan.radiusKontrol,
                      ),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TombolKecilClan(
                'Reset',
                latar: Colors.white.withValues(alpha: .10),
                onTap: () => setState(_jumlah.clear),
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
                          fontWeight: FontWeight.w700,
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
                  TombolKecilClan(
                    'Klaim',
                    latar: K.gold.withValues(alpha: .26),
                    teks: K.gold,
                    onTap: _sibuk ? () {} : _klaim,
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

// ---------------------------------------------------------------------------
// Komponen bersama hub clan (ClanUiKit/ClanSubScreens/ClanBanner Kotlin)
// ---------------------------------------------------------------------------

/// Segmented tab pill (`SegmentedTabClan` Kotlin): track kaca, pil ungu
/// meluncur membal (spring damping .72 stiffness 380), tinggi 38 + pad 4.
class SegmentedTabClan extends StatelessWidget {
  const SegmentedTabClan({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
  });
  final List<(String, String)> items;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final aktif = items.indexWhere((e) => e.$1 == selected).clamp(0, 99);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(50),
      ),
      child: LayoutBuilder(
        builder: (_, c) {
          final lebar = c.maxWidth / items.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 380),
                curve: const _SpringCurve(),
                left: lebar * aktif,
                width: lebar,
                height: 38,
                child: Container(
                  decoration: BoxDecoration(
                    color: K.accent.withValues(alpha: .26),
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    SizedBox(
                      width: lebar,
                      height: 38,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(50),
                        onTap: () => onSelect(items[i].$1),
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 220),
                            style: TextStyle(
                              color: i == aktif ? Colors.white : K.muted,
                              fontSize: 11,
                              fontWeight: i == aktif
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                            ),
                            child: Text(
                              items[i].$2,
                              maxLines: 1,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Kurva membal ringan meniru spring Compose (damping .72).
class _SpringCurve extends Curve {
  const _SpringCurve();
  @override
  double transformInternal(double t) {
    // easeOutBack moderat: overshoot kecil lalu menetap.
    const s = 1.2;
    final u = t - 1;
    return 1 + u * u * ((s + 1) * u + s);
  }
}

/// Tombol pill lebar 50 (`TombolPilLebar` Kotlin); nonaktif redup 32%.
class TombolPilLebarClan extends StatelessWidget {
  const TombolPilLebarClan(
    this.label, {
    super.key,
    required this.ikon,
    this.aktif = true,
    required this.onTap,
  });
  final String label;
  final IconData ikon;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warna = aktif ? Colors.white : Colors.white.withValues(alpha: .6);
    return Material(
      color: K.accent.withValues(alpha: aktif ? .26 : .10),
      borderRadius: BorderRadius.circular(50),
      child: InkWell(
        borderRadius: BorderRadius.circular(50),
        onTap: aktif ? onTap : null,
        child: SizedBox(
          height: 50,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(ikon, size: 18, color: warna),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: warna,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol pill kecil (`TombolKecil` Kotlin): min tinggi 40, pad 14/10.
class TombolKecilClan extends StatelessWidget {
  const TombolKecilClan(
    this.label, {
    super.key,
    this.latar,
    this.teks = Colors.white,
    this.lebarPenuh = false,
    required this.onTap,
  });
  final String label;
  final Color? latar;
  final Color teks;
  final bool lebarPenuh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: latar ?? K.accent.withValues(alpha: .26),
    borderRadius: BorderRadius.circular(50),
    child: InkWell(
      borderRadius: BorderRadius.circular(50),
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: lebarPenuh ? 48 : 40),
        width: lebarPenuh ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: teks,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

/// Chip pilihan (`ChipPilih` Kotlin): min tinggi 32, animasi warna 220ms.
class ChipPilihClan extends StatelessWidget {
  const ChipPilihClan(
    this.label, {
    super.key,
    required this.aktif,
    required this.onTap,
  });
  final String label;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    constraints: const BoxConstraints(minHeight: 32),
    decoration: BoxDecoration(
      color: aktif ? K.accent.withValues(alpha: .26) : K.kartuTipis,
      borderRadius: BorderRadius.circular(50),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(50),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Center(
          widthFactor: 1,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: TextStyle(
              color: aktif ? Colors.white : K.muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
            child: Text(label, maxLines: 1, softWrap: false),
          ),
        ),
      ),
    ),
  );
}

/// Skeleton daftar clan (`ClanSkeletonList` Kotlin): baris 74 radius 22.
class ClanSkeletonList extends StatelessWidget {
  const ClanSkeletonList({super.key, this.rows = 4});
  final int rows;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 10,
    children: [
      for (var i = 0; i < rows; i++)
        Container(
          height: 74,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: _dekorKacaBarisClan(),
          child: const Row(
            children: [
              Skeleton(width: 46, height: 46, radius: 15),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Skeleton(width: 130, height: 13, radius: 6),
                    SizedBox(height: 9),
                    Skeleton(width: 90, height: 10, radius: 5),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Kartu keadaan kosong/error (`ClanStateCard` Kotlin).
class ClanStateCard extends StatelessWidget {
  const ClanStateCard({
    super.key,
    required this.ikon,
    required this.judul,
    required this.subjudul,
    this.aksiLabel,
    this.onAksi,
  });
  final IconData ikon;
  final String judul, subjudul;
  final String? aksiLabel;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 12),
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
    decoration: _dekorKacaBarisClan(),
    child: Column(
      children: [
        Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: K.accent.withValues(alpha: .14),
            shape: BoxShape.circle,
          ),
          child: Icon(ikon, size: 20, color: K.accent),
        ),
        const SizedBox(height: 12),
        Text(
          judul,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: K.text,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subjudul,
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
        if (aksiLabel != null && onAksi != null) ...[
          const SizedBox(height: 14),
          TombolKecilClan(aksiLabel!, onTap: onAksi!),
        ],
      ],
    ),
  );
}

/// Banner info (`BannerInfoClan` Kotlin).
class BannerInfoClan extends StatelessWidget {
  const BannerInfoClan(this.teks, {super.key});
  final String teks;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: _dekorKacaBarisClan(),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(KyoraIcons.info, size: 18, color: K.accent),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            teks,
            style: TextStyle(
              color: K.text.withValues(alpha: .86),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Baris menu kelola (`MenuKelola` Kotlin): ikon 34 radius 13, chevron.
class MenuKelolaClan extends StatelessWidget {
  const MenuKelolaClan({
    super.key,
    required this.label,
    required this.ikon,
    required this.sub,
    this.bahaya = false,
    required this.onTap,
  });
  final String label, sub;
  final IconData ikon;
  final bool bahaya;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final warna = bahaya ? K.destructive : K.accent;
    return Container(
      decoration: bahaya
          ? BoxDecoration(
              color: K.destructive.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
            )
          : _dekorKacaBarisClan(),
      child: InkWell(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: warna.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
                ),
                child: Icon(ikon, size: 18, color: warna),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: bahaya ? K.destructive : K.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      sub,
                      style: const TextStyle(
                        color: K.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(KyoraIcons.chevronRight, size: 18, color: K.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner clan ringkas (`BannerClanProfil` Kotlin): cover 80, badge 41,
/// stat Level/Anggota/Total EXP.
class BannerClanProfil extends StatelessWidget {
  const BannerClanProfil({super.key, required this.clan, this.onTap});
  final Clan clan;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final level = clan.level;
    final aksen = warnaHexClan(
      clan.warnaHex,
      warnaTierClan(indeksStyleClanDariLevel(clan.levelBadge)),
    );
    final kebijakan = switch (clan.joinPolicy) {
      'invite' => 'Undangan',
      'approval' => 'Persetujuan',
      _ => 'Terbuka',
    };
    Widget stat(String nilai, String label) => Expanded(
      child: Column(
        children: [
          Text(
            nilai,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: .6,
            ),
          ),
        ],
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(GayaClan.radiusKartu),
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
        onTap: onTap,
        child: Column(
          children: [
            if (clan.bannerUrl.isNotEmpty)
              SizedBox(
                height: 80,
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
                spacing: 12,
                children: [
                  Row(
                    children: [
                      PlatClan(
                        tag: clan.tag,
                        emblem: clan.emblem,
                        warna: aksen,
                        warnaHex: clan.warnaHex,
                        tier: kodeTierClanDariLevel(level),
                        level: level,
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
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    ' · ${namaTingkatClanDariLevel(level)} · $kebijakan',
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
                  Row(
                    spacing: 6,
                    children: [
                      stat('Lv $level', 'Level'),
                      stat('${clan.memberCount}/${clan.maxMembers}', 'Anggota'),
                      stat(ribuan(clan.totalXp), 'Total EXP'),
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

/// Teks hadiah harian dari payload `daily-reward` (dipindah dari clan_home).
String teksHadiahHarianClan(Json h) {
  final xp = intOf(h['reward_xp']);
  return 'Klaim harian +${ribuan(intOf(h['reward_kyrstal']))} Kyrstal'
      '${xp > 0 ? ' · +${ribuan(xp)} XP' : ''}';
}

// ---------------------------------------------------------------------------
// Clan Saya (`ClanSayaBeranda` ClanBeranda.kt)
// ---------------------------------------------------------------------------

class ClanSayaBeranda extends StatefulWidget {
  const ClanSayaBeranda({
    super.key,
    required this.me,
    required this.onOpenDetail,
    required this.onOpenKelola,
    required this.onChanged,
  });
  final ClanMe me;
  final VoidCallback onOpenDetail, onOpenKelola, onChanged;
  @override
  State<ClanSayaBeranda> createState() => _ClanSayaBerandaState();
}

class _ClanSayaBerandaState extends State<ClanSayaBeranda> {
  ClanProfile? _profil;
  Json? _harian;
  List<ClanMember> _anggota = const [];
  Map<String, ClanContribution> _kontribusi = const {};
  bool _memuat = true, _mengklaim = false;
  String? _galat;

  Clan get _clan => widget.me.clan!;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    final cloud = context.read<AppState>().cloud;
    final id = _clan.id;
    String? galat;
    ClanProfile? profil;
    Json? harian;
    var kontribusi = <String, ClanContribution>{};
    final anggota = <ClanMember>[];
    await Future.wait([
      () async {
        try {
          profil = await cloud.clanProfile(id);
        } catch (e) {
          galat = e is AppFailure ? e.message : 'Gagal memuat clan.';
        }
      }(),
      () async {
        try {
          harian = await cloud.clanDailyReward(id);
        } catch (_) {}
      }(),
      () async {
        try {
          kontribusi = await cloud.clanKontribusiAnggota(id);
        } catch (_) {}
      }(),
      () async {
        try {
          var kursor = '';
          do {
            final hal = await cloud.clanMembers(id, cursor: kursor);
            anggota.addAll(hal.items);
            kursor = hal.nextCursor;
          } while (kursor.isNotEmpty);
        } catch (_) {}
      }(),
    ]);
    if (!mounted) return;
    final terlihat = <String>{};
    final daftar = [
      for (final m in anggota)
        if (terlihat.add(m.userId)) m,
    ];
    final cAktif = profil?.clan ?? _clan;
    seedLencanaAnggotaClan(
      cAktif,
      daftar.map((m) => m.userId),
      level: cAktif.unlockAll
          ? cAktif.levelBadge
          : (profil?.level ?? cAktif.level),
    );
    setState(() {
      _profil = profil;
      _harian = harian;
      _kontribusi = kontribusi;
      _anggota = daftar;
      _galat = galat;
      _memuat = false;
    });
  }

  Future<void> _klaim(Json st) async {
    if (_mengklaim) return;
    setState(() => _mengklaim = true);
    final pesan = ScaffoldMessenger.of(context);
    try {
      await context.read<AppState>().cloud.clanClaimDailyReward(_clan.id);
      pesan.showSnackBar(
        SnackBar(
          content: Text(
            'Hadiah harian +${intOf(st['reward_kyrstal'])} Kyrstal diklaim!',
          ),
        ),
      );
      await _muat();
      widget.onChanged();
    } catch (e) {
      pesan.showSnackBar(
        SnackBar(content: Text(e is AppFailure ? e.message : 'Gagal klaim')),
      );
    }
    if (mounted) setState(() => _mengklaim = false);
  }

  Widget _shortcut(String label, IconData ikon, VoidCallback onTap) => Expanded(
    child: Material(
      color: K.kartuTipis,
      borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: [
              Icon(ikon, size: 20, color: K.accent),
              Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _kartuHarian(Json st, int level) {
    final diklaim = st['claimed'] == true;
    final tunggu = intOf(st['claim_wait_seconds']);
    return KartuKelola(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (diklaim ? K.success : K.gold).withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(GayaClan.radiusKontrol),
                ),
                child: Icon(
                  KyoraIcons.gift,
                  size: 20,
                  color: diklaim ? K.success : K.gold,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hadiah Harian Clan (Lv.$level)',
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      diklaim
                          ? 'Sudah diklaim hari ini · kembali besok'
                          : tunggu > 0
                          ? 'Baru bergabung · bisa klaim ${teksSisaWaktuKlaimClan(tunggu)} lagi'
                          : '+${ribuan(intOf(st['reward_kyrstal']))} Kyrstal · +${ribuan(intOf(st['reward_xp']))} XP',
                      style: const TextStyle(color: K.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (diklaim)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: K.success.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: const Text(
                    'Terklaim',
                    style: TextStyle(
                      color: K.success,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else if (tunggu > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: K.muted.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: const Text(
                    'Terkunci',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                TombolKecilClan(
                  _mengklaim ? '…' : 'Klaim',
                  latar: K.gold.withValues(alpha: .26),
                  teks: K.gold,
                  onTap: () => _klaim(st),
                ),
            ],
          ),
          if (_galat != null)
            InkWell(
              onTap: _muat,
              child: Text(
                '$_galat · Ketuk untuk muat ulang',
                style: const TextStyle(color: K.gold, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clan = _clan;
    final profil = _profil;
    final level = profil?.level ?? clan.level;
    final bisaKelola =
        peringkatJabatanClan(widget.me.role) >= peringkatJabatanClan('officer');
    final online = _anggota.where((m) => m.online).length;
    // Profil belum datang: hero dari data clan saya (Kotlin memakai
    // ClanProfileData kosong setara: progress 0, XP 0).
    final tampil =
        profil ??
        ClanProfile.fromJson({
          'clan': {
            'id': clan.id,
            'name': clan.name,
            'tag': clan.tag,
            'description': clan.description,
            'logo_url': clan.logoUrl,
            'banner_url': clan.bannerUrl,
            'membership_type': clan.membershipType,
            'join_policy': clan.joinPolicy,
            'level': clan.level,
            'member_count': clan.memberCount,
            'max_members': clan.maxMembers,
            'min_level': clan.minLevel,
            'equipped_emblem_icon': clan.emblem,
            'equipped_color_hex': clan.warnaHex,
            'unlock_all': clan.unlockAll,
            'badge_level': clan.badgeLevel,
            'total_xp': clan.totalXp,
          },
          'member_count': clan.memberCount,
          'progression': {'level': clan.level},
          'wallet': <String, dynamic>{},
        });
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        HeroClan(profil: tampil, onTap: widget.onOpenDetail),
        const SizedBox(height: GayaClan.jarak),
        Row(
          spacing: GayaClan.jarak,
          children: [
            _shortcut('Donasi', Icons.account_balance_wallet_rounded, () async {
              final ok = await tampilDialogDonasiClan(
                context,
                clanId: clan.id,
                statusHarian: _harian,
              );
              if (ok && mounted) {
                await _muat();
                widget.onChanged();
              }
            }),
            _shortcut(
              bisaKelola ? 'Kelola' : 'Menu',
              Icons.hub_rounded,
              widget.onOpenKelola,
            ),
          ],
        ),
        if (_harian != null) ...[
          const SizedBox(height: GayaClan.jarak),
          _kartuHarian(_harian!, level),
        ],
        const SizedBox(height: GayaClan.jarak),
        Row(
          children: [
            const Expanded(child: JudulKelola('ANGGOTA CLAN')),
            Text(
              '${_anggota.length}/${clan.maxMembers}'
              '${online > 0 ? ' · $online online' : ''}',
              style: const TextStyle(color: K.muted, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: GayaClan.jarak),
        if (_memuat)
          const ClanSkeletonList(rows: 3)
        else if (_anggota.isEmpty)
          const KosongKelola('Belum ada anggota.')
        else
          for (final m in urutAnggotaClan(_anggota, _kontribusi))
            BarisAnggotaClan(
              member: m,
              weeklyXp: _kontribusi[m.userId]?.weeklyXp ?? 0,
              totalXp: _kontribusi[m.userId]?.totalXp ?? 0,
              totalDonated: _kontribusi[m.userId]?.totalDonated ?? 0,
              clan: clan,
              levelClan: clan.unlockAll ? clan.levelBadge : level,
              onTap: () => tampilSheetAnggotaClan(
                context,
                clanId: clan.id,
                member: m,
                kontribusi: _kontribusi[m.userId],
                roleSaya: widget.me.role,
                permissions: widget.me.permissions,
                isOwner: widget.me.isOwner,
                onChanged: () async {
                  await _muat();
                  widget.onChanged();
                },
              ),
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Komponen UI bersama panel Kelola Clan: judul bagian, kartu aksen, dan
// keadaan kosong yang konsisten. Semua warna mengikuti aksen aktif (K.*)
// sehingga otomatis menyesuaikan saat pengguna mengganti warna aplikasi.
// ---------------------------------------------------------------------------

/// Judul kecil bagian di panel Kelola (huruf kapital, muted, rapat).
class JudulKelola extends StatelessWidget {
  const JudulKelola(this.teks, {super.key});
  final String teks;

  @override
  Widget build(BuildContext context) => Text(
    teks,
    style: const TextStyle(
      color: K.muted,
      fontSize: 12,
      fontWeight: FontWeight.w800,
      letterSpacing: .8,
    ),
  );
}

/// Kartu bagian Kelola: kaca gradasi putih tipis, tanpa garis tepi.
class KartuKelola extends StatelessWidget {
  const KartuKelola({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: GayaClan.kartu(),
    child: child,
  );
}

/// Satu bagian Kelola: judul, keterangan, lalu isi di dalam satu kartu.
class BagianKelola extends StatelessWidget {
  const BagianKelola(
    this.judul, {
    super.key,
    this.keterangan,
    this.children = const [],
  });
  final String judul;
  final String? keterangan;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => KartuKelola(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: GayaClan.jarak,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              judul,
              style: const TextStyle(
                color: K.text,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (keterangan != null)
              Text(
                keterangan!,
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
          ],
        ),
        ...children,
      ],
    ),
  );
}

/// Baris "label — nilai" rata kiri-kanan.
class BarisInfoClan extends StatelessWidget {
  const BarisInfoClan(this.label, this.nilai, {super.key});
  final String label, nilai;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Text(label, style: const TextStyle(color: K.muted, fontSize: 13)),
      Expanded(
        child: Text(
          nilai,
          textAlign: TextAlign.end,
          style: const TextStyle(
            color: K.text,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

/// Keadaan kosong ringkas di panel Kelola: ikon dalam lingkaran aksen + pesan.
class KosongKelola extends StatelessWidget {
  const KosongKelola(this.pesan, {super.key, this.ikon = Icons.inbox_rounded});
  final String pesan;
  final IconData ikon;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
    decoration: GayaClan.kartu(),
    child: Column(
      spacing: 8,
      children: [
        Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: K.accent.withValues(alpha: .14),
            shape: BoxShape.circle,
          ),
          child: Icon(ikon, size: 20, color: K.accent),
        ),
        Text(
          pesan,
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.muted, fontSize: 13, height: 1.4),
        ),
      ],
    ),
  );
}
