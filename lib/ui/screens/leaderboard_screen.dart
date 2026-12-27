import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../data/cache_swr.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/common.dart';
import '../widgets/kyora_komponen.dart';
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

class _LeaderboardScreenState extends State<LeaderboardScreen>
    with RestorationMixin {
  late final RestorableInt _tabR = RestorableInt(widget.initialTab.clamp(0, 2));
  int get _tab => _tabR.value;
  set _tab(int v) => _tabR.value = v;

  @override
  String? get restorationId => 'leaderboard';

  bool _sudahMuatAwal = false;

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_tabR, 'tab');
    // Muat awal di sini (bukan initState): nilai restorable baru boleh
    // dibaca setelah terdaftar, dan tab hasil restorasi yang dipakai.
    if (!_sudahMuatAwal) {
      _sudahMuatAwal = true;
      CacheStatisAkun.daftarkan(bersihkanCacheLeaderboard);
      _muat();
    }
  }

  @override
  void dispose() {
    _tabR.dispose();
    super.dispose();
  }

  // Tiap papan memuat sendiri (Kotlin: LaunchedEffect per tab) dan datanya
  // disimpan supaya pindah tab tidak memuat ulang; cache segar 120 detik
  // (`UMUR_CACHE_LEADERBOARD_MS` Kotlin).
  // Cache bersama antar-pembukaan layar, seperti cache repo Kotlin yang
  // dipakai bersama banner Explore dan halaman Leaderboard.
  static List<GiveawayLeaderEntry> _cacheGiveaway = [];
  static List<LeaderLevelEntry> _cacheLevel = [];
  static DateTime? _cacheGiveawayPada, _cacheLevelPada;

  /// Buang cache papan saat logout/ganti akun supaya papan akun lama
  /// tidak sempat tampil di akun berikutnya.
  static void bersihkanCacheLeaderboard() {
    _cacheGiveaway = [];
    _cacheLevel = [];
    _cacheGiveawayPada = null;
    _cacheLevelPada = null;
  }

  List<GiveawayLeaderEntry> get _giveaway => _cacheGiveaway;
  List<LeaderLevelEntry> get _level => _cacheLevel;
  DateTime? get _giveawayPada => _cacheGiveawayPada;
  DateTime? get _levelPada => _cacheLevelPada;
  bool _memuatGiveaway = false, _memuatLevel = false;
  String? _galatGiveaway, _galatLevel;

  static const _umurCache = Duration(milliseconds: 120000);

  bool _segar(DateTime? pada) =>
      pada != null && DateTime.now().difference(pada) < _umurCache;

  Future<void> _muat({bool paksa = false}) async {
    final cloud = context.read<AppState>().cloud;
    final uid = cloud.cacheUid;
    final generasi = cloud.cacheGenerasi;
    bool ruangSama() => cloud.ruangCacheSama(uid, generasi);
    if (_tab == 0) {
      if (!paksa && _segar(_giveawayPada)) return;
      setState(() {
        _memuatGiveaway = _giveaway.isEmpty;
        _galatGiveaway = null;
      });
      try {
        final rows = await cloud.leaderboardGiveaway();
        if (!mounted || !ruangSama()) return;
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
        if (!mounted || !ruangSama()) return;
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
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, K.space8, pad, K.space12),
              child: const Text(
                'Leaderboard',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: K.text,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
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
            // Tombol Donate Saweria (remote config `donation`): selalu tampil,
            // boleh ditekan tanpa login — dialog yang meminta masuk dulu.
            Padding(
              padding: EdgeInsets.fromLTRB(pad, K.space12, pad, 0),
              child: _TombolDonate(
                onTap: () {
                  final app = context.read<AppState>();
                  showDialog<void>(
                    context: context,
                    builder: (_) => _DialogDonasi(
                      publicId: app.user?.publicId ?? '',
                      email: app.user?.email ?? '',
                      masuk: app.user != null,
                      saweriaUrl: app.remoteConfig?.donation.saweriaUrl ?? '',
                    ),
                  );
                },
              ),
            ),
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
    if (_memuatGiveaway) return const _Memuat(info: true);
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
        padding: EdgeInsets.fromLTRB(
          KyoraDimensScope.of(context).paddingLayar,
          K.space16,
          KyoraDimensScope.of(context).paddingLayar,
          40,
        ),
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
                  userId: e.userId,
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
              padding: const EdgeInsets.only(top: K.space8),
              child: _KartuPeringkat(
                rank: e.rank,
                nama: e.username,
                avatar: e.avatarUrl,
                userId: e.userId,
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
        padding: EdgeInsets.fromLTRB(
          KyoraDimensScope.of(context).paddingLayar,
          K.space16,
          KyoraDimensScope.of(context).paddingLayar,
          40,
        ),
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
                  userId: e.userId,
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
              padding: const EdgeInsets.only(top: K.space8),
              child: _KartuPeringkat(
                rank: e.rank,
                nama: e.username,
                avatar: e.avatarUrl,
                userId: e.userId,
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

/// Pil pemilih papan: aktif = aksen 18% + teks foreground ExtraBold,
/// nonaktif = permukaan kartu + teks muted SemiBold; 12.5, padding 14/8.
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
    color: aktif ? K.accent.withValues(alpha: 0.18) : K.card,
    borderRadius: BorderRadius.circular(50),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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

/// Memuat: skeleton seukuran podium + kartu peringkat asli, dalam padding
/// daftar yang sama supaya isi tidak melompat saat data datang.
class _Memuat extends StatelessWidget {
  const _Memuat({this.info = false});
  final bool info;

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(pad, K.space16, pad, 40),
      children: [KyoraLeaderboardSkeleton(info: info)],
    );
  }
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

/// Kartu peringkat 4..100: permukaan kartu radius [K.radiusBaris],
/// padding 12, lencana angka 30, avatar berbingkai 42, nama 14.5 +
/// centang, baris #id + tag, nilai 14.5 ExtraBold + satuan 11.5 di kanan.
/// Tanpa sorot diri sendiri dan tanpa aksi ketuk, sama seperti Kotlin.
class _KartuPeringkat extends StatelessWidget {
  const _KartuPeringkat({
    required this.rank,
    required this.nama,
    required this.avatar,
    required this.userId,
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
  final String nama,
      avatar,
      userId,
      publicId,
      bingkai,
      tag,
      gayaTag,
      nilai,
      satuan;
  final Color? centang;
  final BingkaiTagUser? bingkaiCentang;
  final String? info;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      color: K.card,
      borderRadius: BorderRadius.circular(K.radiusBaris),
    ),
    child: Row(
      children: [
        LencanaPeringkat(rank, ukuran: 30),
        const SizedBox(width: K.space8),
        AvatarPapan(
          url: avatar,
          nama: nama,
          size: 42,
          bingkai: bingkai,
          userId: userId,
        ),
        const SizedBox(width: K.space8),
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
                fontSize: 14.5,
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
                    // Badge clan (bila diketahui): diketuk masuk clan-nya.
                    LencanaClanUser(userId, tinggi: 22),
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
                fontSize: 14.5,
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

/// Tombol Donate: kartu radius [K.radiusKartu] padding 12, ikon hati 44
/// radius 14 aksen 16%, judul 15 Bold + subjudul 12, pil "Buka" datar.
class _TombolDonate extends StatelessWidget {
  const _TombolDonate({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: K.card,
    borderRadius: BorderRadius.circular(K.radiusKartu),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: K.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(KyoraIcons.favorite, color: K.accent, size: 22),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Donate',
                    style: TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Dukung Kyora lewat Saweria',
                    style: TextStyle(color: K.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: K.action,
                borderRadius: BorderRadius.circular(50),
              ),
              child: const Text(
                'Buka',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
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

/// Popup wajib sebelum donasi (`DialogDonasi` Kotlin): tiga langkah bernomor
/// (salin ID Kyora, tempel di kolom nama Saweria, email yang sama). Tombol
/// buka Saweria aktif setelah centang persetujuan terisi dan `saweria_url`
/// sudah diisi admin; tanpa tautan tampil penanda "Donasi belum dibuka."
class _DialogDonasi extends StatefulWidget {
  const _DialogDonasi({
    required this.publicId,
    required this.email,
    required this.masuk,
    required this.saweriaUrl,
  });
  final String publicId, email, saweriaUrl;
  final bool masuk;

  @override
  State<_DialogDonasi> createState() => _DialogDonasiState();
}

class _DialogDonasiState extends State<_DialogDonasi> {
  bool _setuju = false;
  bool _tersalin = false;
  Timer? _timerTersalin;

  @override
  void dispose() {
    _timerTersalin?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final idKyora = widget.publicId;
    final adaTautan =
        widget.saweriaUrl.startsWith('http://') ||
        widget.saweriaUrl.startsWith('https://');
    final bisaBuka = widget.masuk && idKyora.isNotEmpty && adaTautan && _setuju;
    const merah = Color(0xFFFF6B9D);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: BoxDecoration(
          color: K.sheetSurface,
          borderRadius: BorderRadius.circular(28),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          merah.withValues(alpha: 0.40),
                          merah.withValues(alpha: 0.12),
                        ],
                      ),
                      border: Border.all(color: merah.withValues(alpha: 0.35)),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      KyoraIcons.favorite,
                      color: merah,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dukung Kyora',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Donasi lewat Saweria dan tampil di leaderboard',
                          style: TextStyle(
                            color: K.muted,
                            fontSize: 12,
                            height: 16 / 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (!widget.masuk)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: K.card,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'Masuk ke akun Kyora dulu supaya donasimu bisa tertaut ke leaderboard.',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 12.5,
                      height: 18 / 12.5,
                    ),
                  ),
                )
              else ...[
                _LangkahDonasi(1, 'Salin ID Kyora-mu', [
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                    decoration: BoxDecoration(
                      color: K.card,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            idKyora.isEmpty ? '—' : idKyora,
                            maxLines: 1,
                            style: const TextStyle(
                              color: K.text,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                        Material(
                          color: _tersalin
                              ? const Color(0xFF22C55E)
                              : K.aksiIsi,
                          borderRadius: BorderRadius.circular(50),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: idKyora.isEmpty
                                ? null
                                : () {
                                    Clipboard.setData(
                                      ClipboardData(text: idKyora),
                                    );
                                    setState(() => _tersalin = true);
                                    _timerTersalin?.cancel();
                                    _timerTersalin = Timer(
                                      const Duration(milliseconds: 1800),
                                      () {
                                        if (mounted) {
                                          setState(() => _tersalin = false);
                                        }
                                      },
                                    );
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              child: Text(
                                _tersalin ? 'Tersalin ✓' : 'Salin',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                const _LangkahDonasi(
                  2,
                  'Tempel di kolom nama/username pada form Saweria',
                  [],
                ),
                const SizedBox(height: 12),
                _LangkahDonasi(3, 'Pakai email yang sama dengan akunmu', [
                  Text(
                    _maskEmail(widget.email),
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Text(
                    'Bila email berbeda, donasi tidak tertaut ke leaderboard.',
                    style: TextStyle(
                      color: K.muted,
                      fontSize: 11.5,
                      height: 16 / 11.5,
                    ),
                  ),
                ]),
              ],
              const SizedBox(height: 14),
              const Text(
                'Pesan donasi bebas diisi dan akan tampil di kartu leaderboard publik.',
                style: TextStyle(
                  color: K.muted,
                  fontSize: 11.5,
                  height: 16 / 11.5,
                ),
              ),
              if (!adaTautan) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: K.gold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: const Text(
                    'Donasi belum dibuka.',
                    style: TextStyle(
                      color: K.gold,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              if (widget.masuk && idKyora.isNotEmpty) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: () => setState(() => _setuju = !_setuju),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Checkbox(
                          value: _setuju,
                          onChanged: (v) =>
                              setState(() => _setuju = v ?? false),
                          activeColor: K.accent,
                          side: const BorderSide(color: K.muted),
                        ),
                        const Expanded(
                          child: Text(
                            'Saya sudah menaruh ID Kyora di kolom nama dan memakai email akun yang sama.',
                            style: TextStyle(
                              color: K.muted,
                              fontSize: 11.5,
                              height: 16 / 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 10,
                    child: _TombolDialogDonasi(
                      label: 'Tutup',
                      warna: K.secondary,
                      aktif: true,
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 14,
                    child: _TombolDialogDonasi(
                      label: 'Buka Saweria',
                      warna: K.biruPopup,
                      aktif: bisaBuka,
                      onTap: () {
                        SystemControls.openUrl(widget.saweriaUrl);
                        Navigator.pop(context);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TombolDialogDonasi extends StatelessWidget {
  const _TombolDialogDonasi({
    required this.label,
    required this.warna,
    required this.aktif,
    required this.onTap,
  });
  final String label;
  final Color warna;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: warna.withValues(alpha: aktif ? 1 : 0.4),
    borderRadius: BorderRadius.circular(50),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: aktif ? onTap : null,
      child: SizedBox(
        height: 46,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: aktif ? 1 : 0.6),
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Satu langkah bernomor di popup donasi (`LangkahDonasi` Kotlin).
class _LangkahDonasi extends StatelessWidget {
  const _LangkahDonasi(this.nomor, this.judul, this.isi);
  final int nomor;
  final String judul;
  final List<Widget> isi;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: K.accent.withValues(alpha: 0.22),
          shape: BoxShape.circle,
        ),
        child: Text(
          '$nomor',
          style: TextStyle(
            color: K.accent,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                judul,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 18 / 13,
                ),
              ),
            ),
            ...isi,
          ],
        ),
      ),
    ],
  );
}

/// Samarkan email: `budi@gmail.com` → `bu***@gmail.com` (`maskEmail` Kotlin).
String _maskEmail(String email) {
  final bersih = email.trim();
  final at = bersih.indexOf('@');
  if (at <= 0) return bersih.isEmpty ? '—' : bersih;
  final lokal = bersih.substring(0, at);
  final domain = bersih.substring(at);
  final tampil = lokal.length >= 2 ? lokal.substring(0, 2) : lokal;
  return '${tampil.isEmpty ? '*' : tampil}***$domain';
}
