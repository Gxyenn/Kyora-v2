import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/cache_swr.dart';
import '../../data/clan.dart';
import '../../data/lencana_pengguna.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../screens/clan_screen.dart';
import '../theme.dart';
import 'clan_ui.dart';
import 'common.dart';
import 'podium_papan.dart';

/// Aksen banner clan (`WARNA_BANNER_CLAN` Kotlin).
const _merahBannerClan = Color(0xFFC0353A);

/// 20 style badge clan, style baru tiap 50 level (`URUTAN_TIER_CLAN` Kotlin).
const _urutanTierClan = [
  'bulat',
  'perisai',
  'bintang',
  'kristal',
  'mahkota',
  'safir',
  'zamrud',
  'rubi',
  'topaz',
  'opal',
  'kobalt',
  'giok',
  'amber',
  'obsidian',
  'aurora',
  'nova',
  'galaksi',
  'petir',
  'fajar',
  'abadi',
];
const _namaTingkatClan = [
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
const _warnaTingkatClan = [
  '#64748B',
  '#38BDF8',
  '#7052E8',
  '#F59E0B',
  '#F43F5E',
  '#2563EB',
  '#10B981',
  '#E11D48',
  '#FB923C',
  '#A5B4FC',
  '#1D4ED8',
  '#34D399',
  '#D97706',
  '#64748B',
  '#2DD4BF',
  '#E879F9',
  '#8B5CF6',
  '#FACC15',
  '#FB7185',
  '#FDE68A',
];

int indeksTingkatClan(int level) =>
    (level.clamp(1, 1 << 30) ~/ 50).clamp(0, _urutanTierClan.length - 1);

String tierDariLevelClan(int level) =>
    _urutanTierClan[indeksTingkatClan(level)];

String namaTingkatLevelClan(int level) =>
    _namaTingkatClan[indeksTingkatClan(level)];

/// Warna identitas clan: warna gacha terpasang, bila kosong warna tier level
/// (`parseWarnaHex(warnaHex, warnaFallbackTier)` Kotlin).
Color warnaBadgeClan(String warnaHex, int level) => warnaHexClan(
  warnaHex,
  warnaHexClan(
    _warnaTingkatClan[indeksTingkatClan(level)],
    const Color(0xFF64748B),
  ),
);

/// Hash String ala Java/Kotlin (`id.hashCode()`), untuk palet warna clan.
int hashJava(String s) {
  var h = 0;
  for (final unit in s.codeUnits) {
    h = (31 * h + unit) & 0xFFFFFFFF;
  }
  return h >= 0x80000000 ? h - 0x100000000 : h;
}

/// Warna clan cadangan dari id (`warnaClan` Kotlin).
Color warnaClanDariId(String id) {
  final palet = [
    K.accent,
    const Color(0xFF38BDF8),
    const Color(0xFF14B8A6),
    K.gold,
    const Color(0xFFF43F5E),
  ];
  return palet[hashJava(id) % palet.length];
}

/// Badge clan setinggi [tinggi] persis (PlatClan yang ada diskalakan pas).
Widget _badgeClan({
  required String tag,
  required int level,
  required String warnaHex,
  required String emblem,
  required double tinggi,
}) => SizedBox(
  height: tinggi,
  child: FittedBox(
    fit: BoxFit.scaleDown,
    child: PlatClan(
      tag: tag.trim().isEmpty ? 'CLAN' : tag,
      emblem: emblem.isEmpty ? tierDariLevelClan(level) : emblem,
      warna: warnaBadgeClan(warnaHex, level),
      warnaHex: warnaHex,
      tier: kodeTierClanDariLevel(level),
      level: level,
      tinggi: tinggi,
    ),
  ),
);

/// Banner podium tiga clan teratas; dipakai papan peringkat dan filter
/// Cari Clan. [utamakanAnggota] menukar nilai utama Level dengan Anggota.
class BannerClanTiga extends StatelessWidget {
  const BannerClanTiga({
    super.key,
    required this.clans,
    required this.onClan,
    this.judul,
    this.dasar,
    this.aksen = _merahBannerClan,
    this.utamakanAnggota = false,
  });

  final List<ClanLeaderEntry> clans;
  final ValueChanged<String> onClan;
  final String? judul, dasar;
  final Color aksen;
  final bool utamakanAnggota;

  @override
  Widget build(BuildContext context) => BannerTiga(
    label: 'CLAN',
    judul: judul,
    dasar: dasar,
    aksen: aksen,
    baris: [
      for (final c in clans)
        BarisPapan(
          rank: c.rank,
          nama: c.name,
          avatar: c.logoUrl,
          tagClan: c.tag,
          warnaTag: warnaHexClan(
            c.equippedColorHex,
            warnaClanDariId(c.clanId),
          ),
          nilai: utamakanAnggota
              ? '${c.memberCount} anggota'
              : 'Lv.${c.level}',
          keterangan: utamakanAnggota
              ? 'Lv.${c.level}'
              : '${c.memberCount} anggota',
          lencanaClan: _badgeClan(
            tag: c.tag,
            level: c.level,
            warnaHex: c.equippedColorHex,
            emblem: c.equippedEmblemIcon,
            tinggi: c.rank == 1 ? 42 : 34,
          ),
          onTap: () => onClan(c.clanId),
        ),
    ],
  );
}

/// Papan peringkat Clan — port `PapanClan` (`ClanPeringkat.kt`): metrik xp,
/// periode all, limit 50, banner podium TOP 3, baris peringkat 4 ke bawah,
/// dan bar mengambang "Clan kamu". Dipakai tab Clan Leaderboard dan layar
/// Peringkat Clan.
class PapanClan extends StatefulWidget {
  const PapanClan({
    super.key,
    this.kepala = const [],
    this.ganti,
    this.onClan,
    this.onClanKu,
  });

  /// Isi di atas banner (pencarian, filter, undangan).
  final List<Widget> kepala;

  /// Pengganti banner + daftar, mis. saat mencari.
  final List<Widget>? ganti;

  /// Ketuk clan / bar "Clan kamu"; bawaan membuka detail.
  final ValueChanged<String>? onClan;
  final VoidCallback? onClanKu;

  @override
  State<PapanClan> createState() => _PapanClanState();
}

class _PapanClanState extends State<PapanClan> {
  // Cache bersama ala ClanSiap Kotlin: papan langsung terisi dari data
  // terakhir, server ditanya lagi di belakang.
  static List<ClanLeaderEntry> _cacheItems = const [];
  static Clan? _cacheMyClan;

  /// Buang cache papan + clan sendiri saat logout/ganti akun — bar
  /// "Clan kamu" akun lama adalah bocor antar-akun yang paling kentara.
  static void bersihkanCachePapanClan() {
    _cacheItems = const [];
    _cacheMyClan = null;
  }

  List<ClanLeaderEntry> _items = _cacheItems;
  Clan? _myClan = _cacheMyClan;
  bool _loading = _cacheItems.isEmpty;
  String? _error;

  @override
  void initState() {
    super.initState();
    CacheStatisAkun.daftarkan(bersihkanCachePapanClan);
    _load();
  }

  Future<void> _load() async {
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
    bool ruangSama() => cloud.ruangCacheSama(uid, generasi);
    setState(() {
      _loading = _items.isEmpty;
      _error = null;
    });
    await Future.wait([
      () async {
        try {
          final rows = await cloud.leaderboardClan(
            metric: 'xp',
            period: 'all',
            limit: 50,
          );
          if (!mounted || !ruangSama()) return;
          setState(() {
            _items = _cacheItems = rows
              ..sort((a, b) => a.rank.compareTo(b.rank));
            _loading = false;
            _error = null;
          });
        } catch (e) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            if (_items.isEmpty) {
              final pesan = friendlyError(e);
              _error =
                  pesan.trim().isEmpty ||
                      pesan.toLowerCase().contains('belum siap')
                  ? 'Peringkat clan belum bisa dimuat. Coba lagi sebentar lagi.'
                  : pesan;
            }
          });
        }
      }(),
      () async {
        try {
          final mine = await cloud.myClan();
          if (mounted && ruangSama()) {
            setState(() => _myClan = _cacheMyClan = mine);
          }
        } catch (_) {
          // Bar clan sendiri opsional.
        }
      }(),
    ]);
  }

  void _open(String clanId) {
    if (clanId.isEmpty) return;
    if (widget.onClan != null) {
      widget.onClan!(clanId);
      return;
    }
    openPage(context, ClanDetailScreen(clanId: clanId));
  }

  @override
  Widget build(BuildContext context) {
    final myClan = _myClan;
    final urut = _items;
    final topTiga = urut.take(3).toList();
    final idBanner = topTiga.map((c) => c.clanId).toSet();
    final sisa = urut.where((c) => !idBanner.contains(c.clanId)).toList();
    final myRank = myClan == null
        ? null
        : urut.where((c) => c.clanId == myClan.id).firstOrNull?.rank;
    return Stack(
      children: [
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            KyoraDimensScope.of(context).paddingLayar,
            4,
            KyoraDimensScope.of(context).paddingLayar,
            myClan != null ? 96 : 24,
          ),
          children: [
            ...widget.kepala,
            if (widget.ganti != null)
              ...widget.ganti!
            else if (_loading)
              const _SkeletonClan()
            else if (_error != null)
              _KartuKeadaanClan(
                title: 'Leaderboard Gagal Dimuat',
                subtitle: _error!,
                actionLabel: 'Coba Lagi',
                onAction: _load,
              )
            else if (urut.isEmpty)
              const _KartuKeadaanClan(
                title: 'Belum Ada Peringkat',
                subtitle: 'Belum ada clan yang masuk papan peringkat saat ini.',
              )
            else ...[
              BannerClanTiga(
                key: const ValueKey('banner-clan'),
                clans: topTiga,
                onClan: _open,
              ),
              for (final c in sisa)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: BarisClanPeringkat(
                    clan: c,
                    onTap: () => _open(c.clanId),
                  ),
                ),
            ],
          ],
        ),
        if (myClan != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                0,
                14,
                12 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Material(
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        K.primary.withValues(alpha: .38),
                        const Color(0xFF1E1A36),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: InkWell(
                    onTap: widget.onClanKu ?? () => _open(myClan.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text(
                              myRank != null ? '#$myRank' : '★',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          _badgeClan(
                            tag: myClan.tag,
                            level: myClan.level,
                            warnaHex: myClan.warnaHex,
                            emblem: myClan.emblem,
                            tinggi: 33,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 2,
                              children: [
                                Text(
                                  'Clan kamu · ${myClan.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: K.text,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      'Lv ${myClan.level}',
                                      style: const TextStyle(
                                        color: K.gold,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Flexible(
                                      child: Text(
                                        ' · ${namaTingkatLevelClan(myClan.level)}',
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
                              ],
                            ),
                          ),
                          const Icon(
                            KyoraIcons.chevronRight,
                            color: Colors.white,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Baris clan berperingkat: plat pita sudut kiri membulat 18 ujung kanan
/// meruncing 16, garis aksen kiri, banner clan + semburat warna, badge 35,
/// nama 14.5, Lv emas + tingkat, anggota, dan EXP sebagai pil kaca kanan.
class BarisClanPeringkat extends StatelessWidget {
  const BarisClanPeringkat({
    super.key,
    required this.clan,
    required this.onTap,
  });

  final ClanLeaderEntry clan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = clan;
    final warna = warnaHexClan(c.equippedColorHex, warnaClanDariId(c.clanId));
    // Baris daftar mulai peringkat 4: warna angka muted, garis aksen warna
    // clan 70% (aturan 1–3 Kotlin tidak terpakai di daftar ini).
    return ClipPath(
      clipper: const _BentukPlatClan(),
      child: Material(
        color: const Color(0x0DFFFFFF),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned.fill(
                child: c.bannerUrl.isNotEmpty
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          Poster(c.bannerUrl, label: c.name),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xCC0D0B14),
                                  const Color(0x990D0B14),
                                  warna.withValues(alpha: 0.24),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              warna.withValues(alpha: 0.14),
                              warna.withValues(alpha: 0.04),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Center(
                  child: FractionallySizedBox(
                    heightFactor: 0.62,
                    child: Container(
                      width: 4,
                      decoration: BoxDecoration(
                        color: warna.withValues(alpha: 0.7),
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 26, 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${c.rank}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: K.muted,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _badgeClan(
                      tag: c.tag,
                      level: c.level,
                      warnaHex: c.equippedColorHex,
                      emblem: c.equippedEmblemIcon,
                      tinggi: 35,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Row(
                            children: [
                              Text(
                                'Lv ${c.level}',
                                style: const TextStyle(
                                  color: K.gold,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  ' · ${namaTingkatLevelClan(c.level)}',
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
                            '${c.memberCount} anggota',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 11,
                            ),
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
                        color: K.kartuTipis,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        '${formatRupiah(c.totalXp)} EXP',
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bentuk plat pita (`BentukPlatClan` Kotlin): radius kiri 18, potong
/// kanan 16 meruncing ke tengah.
class _BentukPlatClan extends CustomClipper<Path> {
  const _BentukPlatClan();

  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    final r = 18.0.clamp(0.0, h / 2);
    const potong = 16.0;
    return Path()
      ..moveTo(r, 0)
      ..lineTo(w - potong, 0)
      ..lineTo(w, h / 2)
      ..lineTo(w - potong, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
  }

  @override
  bool shouldReclip(_BentukPlatClan oldClipper) => false;
}

/// Skeleton daftar clan (`ClanSkeletonList(5)` Kotlin): 5 balok 74 radius
/// 20 berjarak 10, berdenyut 1.100 ms bolak-balik.
class _SkeletonClan extends StatefulWidget {
  const _SkeletonClan();

  @override
  State<_SkeletonClan> createState() => _SkeletonClanState();
}

class _SkeletonClanState extends State<_SkeletonClan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _denyut = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    lowerBound: 0.35,
    upperBound: 0.75,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _denyut.stop();
      _denyut.value = 0.75;
    } else if (!_denyut.isAnimating) {
      _denyut.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _denyut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: AnimatedBuilder(
      animation: _denyut,
      builder: (context, _) => Column(
        spacing: 10,
        children: [
          for (var i = 0; i < 5; i++)
            Container(
              height: 74,
              decoration: BoxDecoration(
                // WARNA_SKELETON 0x1AFFFFFF, alpha dikali denyut (min 0.6).
                color: const Color(0x1AFFFFFF).withValues(
                  alpha: (0x1A / 255) * _denyut.value.clamp(0.6, 1.0),
                ),
                borderRadius: BorderRadius.circular(22),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Kartu keadaan clan: kaca gradasi putih tipis radius 22 tanpa border,
/// ikon podium di lingkaran tint aksen, tombol pil tint aksen.
class _KartuKeadaanClan extends StatelessWidget {
  const _KartuKeadaanClan({
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title, subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .07),
            Colors.white.withValues(alpha: .03),
          ],
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: K.accent.withValues(alpha: 0.16),
            ),
            child: CustomPaint(
              size: const Size(26, 26),
              painter: _IkonPodium(K.accent),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: K.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: K.muted, fontSize: 12.5),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            Material(
              color: K.accent.withValues(alpha: .26),
              borderRadius: BorderRadius.circular(50),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 9,
                  ),
                  child: Text(
                    actionLabel!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Ikon podium bergaris (`ClanIcons.LeaderboardPodium` Kotlin, kanvas 24).
class _IkonPodium extends CustomPainter {
  _IkonPodium(this.warna);
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * s
      ..color = warna;
    for (final (x, y, w, h) in [
      (3.5, 13.5, 5.0, 6.0),
      (9.5, 8.5, 5.0, 11.0),
      (15.5, 11.5, 5.0, 8.0),
    ]) {
      canvas.drawRect(Rect.fromLTWH(x * s, y * s, w * s, h * s), garis);
    }
    final bintang = Path()
      ..moveTo(12 * s, 4 * s)
      ..lineTo(13 * s, 5.5 * s)
      ..lineTo(12 * s, 7 * s)
      ..lineTo(11 * s, 5.5 * s)
      ..close();
    canvas.drawPath(bintang, garis);
  }

  @override
  bool shouldRepaint(_IkonPodium old) => old.warna != warna;
}
