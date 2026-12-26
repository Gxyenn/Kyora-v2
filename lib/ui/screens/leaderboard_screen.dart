import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/papan_clan.dart';
import '../widgets/podium_papan.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';

/// Aksen papan Giveaway (hijau zamrud) — `WARNA_GIVEAWAY` Kotlin.
const _warnaGiveaway = Color(0xFF10B981);

/// Leaderboard komunitas — port `LeaderboardScreen.kt`.
/// Tiga papan: Giveaway (hari Premium dibagikan), Level (XP tontonan),
/// Clan (XP clan). Tanpa tombol kembali/segarkan/subjudul: judul ringkas
/// Kotlin (`KyoraPageTitle(ringkas = true, onBack = null)`), kembali lewat
/// tombol sistem, data disegarkan dari cache 120 detik / tarik-untuk-segar.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key, this.initialTab = 0});

  /// 0 = Giveaway, 1 = Level, 2 = Clan.
  final int initialTab;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late int _tab = widget.initialTab.clamp(0, 2);

  // Tiap papan memuat sendiri (Kotlin: LaunchedEffect per tab) dan datanya
  // disimpan supaya pindah tab tidak memuat ulang; cache segar 120 detik
  // (`UMUR_CACHE_LEADERBOARD_MS` Kotlin).
  // Cache bersama antar-pembukaan layar, seperti cache repo Kotlin yang
  // dipakai bersama banner Explore dan halaman Leaderboard.
  static List<GiveawayLeaderEntry> _cacheGiveaway = [];
  static List<LeaderLevelEntry> _cacheLevel = [];
  static DateTime? _cacheGiveawayPada, _cacheLevelPada;

  List<GiveawayLeaderEntry> get _giveaway => _cacheGiveaway;
  List<LeaderLevelEntry> get _level => _cacheLevel;
  DateTime? get _giveawayPada => _cacheGiveawayPada;
  DateTime? get _levelPada => _cacheLevelPada;
  bool _memuatGiveaway = false, _memuatLevel = false;
  String? _galatGiveaway, _galatLevel;

  static const _umurCache = Duration(milliseconds: 120000);

  @override
  void initState() {
    super.initState();
    _muat();
  }

  bool _segar(DateTime? pada) =>
      pada != null && DateTime.now().difference(pada) < _umurCache;

  Future<void> _muat({bool paksa = false}) async {
    final cloud = context.read<AppState>().cloud;
    if (_tab == 0) {
      if (!paksa && _segar(_giveawayPada)) return;
      setState(() {
        _memuatGiveaway = _giveaway.isEmpty;
        _galatGiveaway = null;
      });
      try {
        final rows = await cloud.leaderboardGiveaway();
        if (!mounted) return;
        setState(() {
          _cacheGiveaway = rows;
          _cacheGiveawayPada = DateTime.now();
        });
      } catch (e) {
        if (!mounted) return;
        if (_giveaway.isEmpty) {
          setState(() => _galatGiveaway = friendlyError(e));
        }
      } finally {
        if (mounted) setState(() => _memuatGiveaway = false);
      }
    } else if (_tab == 1) {
      if (!paksa && _segar(_levelPada)) return;
      setState(() {
        _memuatLevel = _level.isEmpty;
        _galatLevel = null;
      });
      try {
        final rows = await cloud.leaderboardLevel();
        if (!mounted) return;
        setState(() {
          _cacheLevel = rows;
          _cacheLevelPada = DateTime.now();
        });
      } catch (e) {
        if (!mounted) return;
        if (_level.isEmpty) setState(() => _galatLevel = friendlyError(e));
      } finally {
        if (mounted) setState(() => _memuatLevel = false);
      }
    }
    // Tab Clan: PapanClan memuat datanya sendiri.
  }

  void _pilihTab(int value) {
    if (value == _tab) return;
    setState(() => _tab = value);
    _muat();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // KyoraPageTitle ringkas: judul 26 ExtraBold, tanpa subjudul,
            // padding atas 6 bawah 10, mendatar 16.
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Text(
                'Leaderboard',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: K.text,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                spacing: 8,
                children: [
                  _PilTab(
                    label: 'Giveaway',
                    aktif: _tab == 0,
                    onTap: () => _pilihTab(0),
                  ),
                  _PilTab(
                    label: 'Level',
                    aktif: _tab == 1,
                    onTap: () => _pilihTab(1),
                  ),
                  _PilTab(
                    label: 'Clan',
                    aktif: _tab == 2,
                    onTap: () => _pilihTab(2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(child: _isi()),
          ],
        ),
      ),
    );
  }

  Widget _isi() => switch (_tab) {
    0 => _papanGiveaway(),
    1 => _papanLevel(),
    _ => const PapanClan(),
  };

  Widget _papanGiveaway() {
    if (_memuatGiveaway) return const _Memuat();
    if (_galatGiveaway != null) {
      return _Galat(onRetry: () => _muat(paksa: true));
    }
    if (_giveaway.isEmpty) {
      return const _PesanKeadaan(
        title: 'Belum ada giveaway',
        subtitle:
            'Bagikan hari Premium lewat giveaway atau gift untuk masuk peringkat.',
        icon: KyoraIcons.favorite,
      );
    }
    final urut = [..._giveaway]..sort((a, b) => a.rank.compareTo(b.rank));
    return RefreshIndicator(
      onRefresh: () => _muat(paksa: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
        children: [
          BannerTiga(
            key: const ValueKey('banner-giveaway'),
            label: 'GIVEAWAY',
            aksen: _warnaGiveaway,
            baris: [
              for (final e in urut)
                BarisPapan(
                  rank: e.rank,
                  nama: e.username,
                  avatar: e.avatarUrl,
                  nilai: '${formatRupiah(e.totalDays)} hari',
                  keterangan: '${formatRupiah(e.recipients)} penerima',
                  bingkai: e.avatarFrame,
                  centang: warnaCentang(
                    admin: e.role == 'admin',
                    tag: e.tag,
                    devTagStyle: e.devTagStyle,
                    adminTagStyle: e.adminTagStyle,
                  ),
                  bingkaiCentang: bingkaiCentangUntuk(
                    admin: e.role == 'admin',
                    tag: e.tag,
                    devTagStyle: e.devTagStyle,
                    adminTagStyle: e.adminTagStyle,
                  ),
                ),
            ],
          ),
          for (final e in urut.where((e) => tampilDiDaftarPeringkat(e.rank)))
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: _KartuPeringkat(
                rank: e.rank,
                nama: e.username,
                avatar: e.avatarUrl,
                publicId: e.publicId,
                bingkai: e.avatarFrame,
                centang: warnaCentang(
                  admin: e.role == 'admin',
                  tag: e.tag,
                  devTagStyle: e.devTagStyle,
                  adminTagStyle: e.adminTagStyle,
                ),
                bingkaiCentang: bingkaiCentangUntuk(
                  admin: e.role == 'admin',
                  tag: e.tag,
                  devTagStyle: e.devTagStyle,
                  adminTagStyle: e.adminTagStyle,
                ),
                tag: e.tag,
                gayaTag: e.role == 'admin' ? e.adminTagStyle : e.devTagStyle,
                nilai: '${formatRupiah(e.totalDays)} hari',
                satuan: '${formatRupiah(e.recipients)} penerima',
                info: '${e.giveawayCount}x giveaway/gift',
              ),
            ),
        ],
      ),
    );
  }

  Widget _papanLevel() {
    if (_memuatLevel) return const _Memuat();
    if (_galatLevel != null) return _Galat(onRetry: () => _muat(paksa: true));
    if (_level.isEmpty) {
      return const _PesanKeadaan(
        title: 'Belum ada penonton berlevel',
        subtitle: 'Tonton episode untuk mengumpulkan XP dan masuk peringkat.',
        icon: KyoraIcons.star,
      );
    }
    final urut = [..._level]..sort((a, b) => a.rank.compareTo(b.rank));
    return RefreshIndicator(
      onRefresh: () => _muat(paksa: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
        children: [
          BannerTiga(
            key: const ValueKey('banner-level'),
            label: 'LEVEL',
            aksen: K.accent,
            baris: [
              for (final e in urut)
                BarisPapan(
                  rank: e.rank,
                  nama: e.username,
                  avatar: e.avatarUrl,
                  nilai: 'Lv.${e.level}',
                  keterangan: '${formatRupiah(e.xp)} XP',
                  bingkai: e.avatarFrame,
                  centang: warnaCentang(
                    admin: e.role == 'admin',
                    tag: e.tag,
                    devTagStyle: e.devTagStyle,
                    adminTagStyle: e.adminTagStyle,
                  ),
                  bingkaiCentang: bingkaiCentangUntuk(
                    admin: e.role == 'admin',
                    tag: e.tag,
                    devTagStyle: e.devTagStyle,
                    adminTagStyle: e.adminTagStyle,
                  ),
                ),
            ],
          ),
          for (final e in urut.where((e) => tampilDiDaftarPeringkat(e.rank)))
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: _KartuPeringkat(
                rank: e.rank,
                nama: e.username,
                avatar: e.avatarUrl,
                publicId: e.publicId,
                bingkai: e.avatarFrame,
                centang: warnaCentang(
                  admin: e.role == 'admin',
                  tag: e.tag,
                  devTagStyle: e.devTagStyle,
                  adminTagStyle: e.adminTagStyle,
                ),
                bingkaiCentang: bingkaiCentangUntuk(
                  admin: e.role == 'admin',
                  tag: e.tag,
                  devTagStyle: e.devTagStyle,
                  adminTagStyle: e.adminTagStyle,
                ),
                tag: e.tag,
                gayaTag: e.role == 'admin' ? e.adminTagStyle : e.devTagStyle,
                nilai: 'Lv.${e.level}',
                satuan: '${formatRupiah(e.xp)} XP',
              ),
            ),
        ],
      ),
    );
  }
}

/// Pil pemilih papan: aktif = aksen 22% + teks foreground ExtraBold,
/// nonaktif = permukaan kartu + teks muted SemiBold; 12.5, padding 16/7.
class _PilTab extends StatelessWidget {
  const _PilTab({
    required this.label,
    required this.aktif,
    required this.onTap,
  });

  final String label;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: aktif ? K.accent.withValues(alpha: 0.22) : const Color(0x0DFFFFFF),
    borderRadius: BorderRadius.circular(50),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Text(
          label,
          style: TextStyle(
            color: aktif ? K.text : K.muted,
            fontSize: 12.5,
            fontWeight: aktif ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

/// Indikator memuat (`LoadingDots` Kotlin): wajah Kyora 34 di tengah.
class _Memuat extends StatelessWidget {
  const _Memuat();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: 22),
      child: KyoraFaceLoading(size: 34),
    ),
  );
}

/// Keadaan galat (`ErrorState` Kotlin): pesan teknis tidak ditampilkan.
class _Galat extends StatelessWidget {
  const _Galat({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _PesanKeadaan(
    title: 'Belum bisa memuat',
    subtitle: 'Periksa internetmu, lalu coba lagi.',
    icon: KyoraIcons.cloudOff,
    actionLabel: 'Coba Lagi',
    onAction: onRetry,
  );
}

/// Pesan keadaan kosong/galat (`StateMessage` Kotlin).
class _PesanKeadaan extends StatelessWidget {
  const _PesanKeadaan({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.actionLabel,
    this.onAction,
  });

  final String title, subtitle;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0x0DFFFFFF),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(icon, color: K.muted, size: 24),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: K.text,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: K.muted, fontSize: 11.5),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 16),
          Material(
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                gradient: K.primaryBrush,
                borderRadius: BorderRadius.circular(12),
              ),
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
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Kartu peringkat 4..100 (`KartuPeringkat` Kotlin): permukaan kartu radius
/// 18, padding 12, lencana angka 32, avatar berbingkai 46, nama 15 +
/// centang, baris #id + tag, nilai 15 ExtraBold + satuan 11.5 di kanan.
/// Tanpa sorot diri sendiri dan tanpa aksi ketuk, sama seperti Kotlin.
class _KartuPeringkat extends StatelessWidget {
  const _KartuPeringkat({
    required this.rank,
    required this.nama,
    required this.avatar,
    required this.publicId,
    required this.bingkai,
    required this.centang,
    this.bingkaiCentang,
    required this.tag,
    required this.gayaTag,
    required this.nilai,
    required this.satuan,
    this.info,
  });

  final int rank;
  final String nama, avatar, publicId, bingkai, tag, gayaTag, nilai, satuan;
  final Color? centang;
  final BingkaiTagUser? bingkaiCentang;
  final String? info;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0x0DFFFFFF),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        LencanaPeringkat(rank, ukuran: 32),
        const SizedBox(width: 10),
        AvatarPapan(url: avatar, nama: nama, size: 46, bingkai: bingkai),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              NamaBercentangPapan(
                nama: nama,
                centang: centang,
                bingkaiCentang: bingkaiCentang,
                frameId: bingkai,
                fontSize: 15,
              ),
              // BarisBadge Kotlin: #id dan tag sebaris, jarak 5, atas 1.
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Wrap(
                  spacing: 5,
                  runSpacing: 1.5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (publicId.isNotEmpty)
                      Text(
                        '#$publicId',
                        maxLines: 1,
                        style: const TextStyle(
                          color: K.muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    // Pita tag rakitan bebas (RoleTag delegasi TagUserBanner).
                    if (tag.trim().isNotEmpty)
                      RoleTag(label: tag, styleCode: gayaTag),
                  ],
                ),
              ),
              if (info case final teks?)
                Text(
                  teks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: K.muted, fontSize: 10.5),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              nilai,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: K.text,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              satuan,
              textAlign: TextAlign.end,
              style: const TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ],
        ),
      ],
    ),
  );
}
