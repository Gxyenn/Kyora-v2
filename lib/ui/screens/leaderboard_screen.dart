import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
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
import '../widgets/papan_intip.dart';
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

  /// Dibuat saat build pertama, sesudah tab hasil restorasi terdaftar.
  late final PageController _halaman = PageController(initialPage: _tab);

  @override
  void dispose() {
    _halaman.dispose();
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
      setState(() => _galatGiveaway = null);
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
      }
    } else if (_tab == 1) {
      if (!paksa && _segar(_levelPada)) return;
      setState(() => _galatLevel = null);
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
      }
    }
    // Tab Clan: PapanClan memuat datanya sendiri.
  }

  void _pilihTab(int value) {
    if (!_halaman.hasClients) return;
    _halaman.animateToPage(
      value,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _halamanBerganti(int value) {
    if (value == _tab) return;
    setState(() => _tab = value);
    _muat();
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final saya = context.watch<AppState>().user?.id ?? '';
    final bisaKembali = Navigator.canPop(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                bisaKembali ? 6 : pad,
                K.space8,
                pad,
                K.space8,
              ),
              child: Row(
                children: [
                  if (bisaKembali)
                    IconButton(
                      tooltip: 'Kembali',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(KyoraIcons.arrowBack, color: K.text),
                    ),
                  const Expanded(
                    child: Text(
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
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: _TabPapan(aktif: _tab, onPilih: _pilihTab),
            ),
            Expanded(
              child: PageView(
                controller: _halaman,
                onPageChanged: _halamanBerganti,
                children: [
                  _papanGiveaway(saya),
                  _papanLevel(saya),
                  const PapanClan(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _papanGiveaway(String saya) {
    if (_galatGiveaway != null) {
      return _Galat(onRetry: () => _muat(paksa: true));
    }
    if (_giveawayPada == null) return const _Memuat(info: true);
    if (_giveaway.isEmpty) {
      return const _PesanKeadaan(
        title: 'Belum ada giveaway',
        subtitle:
            'Bagikan hari Premium lewat giveaway atau gift untuk masuk peringkat.',
        icon: KyoraIcons.favorite,
      );
    }
    return _daftar(
      kunci: 'banner-giveaway',
      label: 'GIVEAWAY',
      aksen: _warnaGiveaway,
      saya: saya,
      data: [
        for (final e in _giveaway)
          _Data(
            rank: e.rank,
            userId: e.userId,
            publicId: e.publicId,
            nama: e.username,
            avatar: e.avatarUrl,
            bingkai: e.avatarFrame,
            admin: e.role == 'admin',
            tag: e.tag,
            devTagStyle: e.devTagStyle,
            adminTagStyle: e.adminTagStyle,
            nilai: '${formatRupiah(e.totalDays)} hari',
            satuan: '${formatRupiah(e.recipients)} penerima',
            info: '${e.giveawayCount}x gift',
          ),
      ],
    );
  }

  Widget _papanLevel(String saya) {
    if (_galatLevel != null) return _Galat(onRetry: () => _muat(paksa: true));
    if (_levelPada == null) return const _Memuat();
    if (_level.isEmpty) {
      return const _PesanKeadaan(
        title: 'Belum ada penonton berlevel',
        subtitle: 'Tonton episode untuk mengumpulkan XP dan masuk peringkat.',
        icon: KyoraIcons.star,
      );
    }
    return _daftar(
      kunci: 'banner-level',
      label: 'LEVEL',
      aksen: K.accent,
      saya: saya,
      data: [
        for (final e in _level)
          _Data(
            rank: e.rank,
            userId: e.userId,
            publicId: e.publicId,
            nama: e.username,
            avatar: e.avatarUrl,
            bingkai: e.avatarFrame,
            admin: e.role == 'admin',
            tag: e.tag,
            devTagStyle: e.devTagStyle,
            adminTagStyle: e.adminTagStyle,
            nilai: 'Lv.${e.level}',
            satuan: '${formatRupiah(e.xp)} XP',
          ),
      ],
    );
  }

  /// Podium, daftar 4..100, dan posisi sendiri yang menempel di bawah.
  Widget _daftar({
    required String kunci,
    required String label,
    required Color aksen,
    required String saya,
    required List<_Data> data,
  }) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final urut = [...data]..sort((a, b) => a.rank.compareTo(b.rank));
    final milikku = saya.isEmpty
        ? null
        : urut.where((d) => d.userId == saya).firstOrNull;
    void intip(_Data d) => intipPeringkat(
      context,
      userId: d.userId,
      nama: d.nama,
      avatar: d.avatar,
      rank: d.rank,
      papan: label.toLowerCase(),
      nilai: d.nilai,
      keterangan: d.satuan,
      bingkai: d.bingkai,
      centang: d.centang,
      bingkaiCentang: d.bingkaiCentang,
    );

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _muat(paksa: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(pad, K.space16, pad, 40),
              children: [
                BannerTiga(
                  key: ValueKey(kunci),
                  label: label,
                  aksen: aksen,
                  baris: [
                    for (final d in urut)
                      BarisPapan(
                        rank: d.rank,
                        nama: d.nama,
                        avatar: d.avatar,
                        userId: d.userId,
                        nilai: d.nilai,
                        keterangan: d.satuan,
                        bingkai: d.bingkai,
                        centang: d.centang,
                        bingkaiCentang: d.bingkaiCentang,
                        onTap: () => intip(d),
                      ),
                  ],
                ),
                for (final d in urut.where(
                  (d) => tampilDiDaftarPeringkat(d.rank),
                ))
                  Padding(
                    padding: const EdgeInsets.only(top: K.space8),
                    child: _KartuPeringkat(
                      data: d,
                      aktif: d.userId == saya,
                      onTap: () => intip(d),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (milikku != null)
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
              child: _KartuPeringkat(
                data: milikku,
                aktif: true,
                onTap: () => intip(milikku),
              ),
            ),
          ),
      ],
    );
  }
}

/// Satu pengguna di papan Giveaway/Level.
class _Data {
  const _Data({
    required this.rank,
    required this.userId,
    required this.publicId,
    required this.nama,
    required this.avatar,
    required this.bingkai,
    required this.admin,
    required this.tag,
    required this.devTagStyle,
    required this.adminTagStyle,
    required this.nilai,
    required this.satuan,
    this.info,
  });

  final int rank;
  final String userId, publicId, nama, avatar, bingkai;
  final bool admin;
  final String tag, devTagStyle, adminTagStyle, nilai, satuan;
  final String? info;

  Color? get centang => warnaCentang(
    admin: admin,
    tag: tag,
    devTagStyle: devTagStyle,
    adminTagStyle: adminTagStyle,
  );

  BingkaiTagUser? get bingkaiCentang => bingkaiCentangUntuk(
    admin: admin,
    tag: tag,
    devTagStyle: devTagStyle,
    adminTagStyle: adminTagStyle,
  );
}

/// Pemilih papan selebar layar dengan penanda yang meluncur.
class _TabPapan extends StatelessWidget {
  const _TabPapan({required this.aktif, required this.onPilih});

  final int aktif;
  final ValueChanged<int> onPilih;

  static const _label = ['Giveaway', 'Level', 'Clan'];

  @override
  Widget build(BuildContext context) {
    final aksen = warnaPapan(aktif);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: K.card,
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: K.hairlineSoft),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment(aktif - 1.0, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / 3,
              heightFactor: 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                decoration: BoxDecoration(
                  color: aksen.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(color: aksen.withValues(alpha: .40)),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < _label.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onPilih(i),
                    child: Center(
                      child: Text(
                        _label[i],
                        style: TextStyle(
                          color: i == aktif
                              ? Color.lerp(aksen, Colors.white, .80)
                              : K.muted,
                          fontSize: 13,
                          fontWeight: i == aktif
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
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

/// Kartu peringkat: sejajar dengan baris anggota clan — kartu kaca tanpa
/// garis tepi, angka peringkat, avatar berbingkai, nama + ID publik,
/// badge clan + tag, dan skor sebagai pil kaca di kanan.
/// Diketuk membuka lembar intip; [aktif] menandai baris milik sendiri.
class _KartuPeringkat extends StatelessWidget {
  const _KartuPeringkat({
    required this.data,
    required this.aktif,
    required this.onTap,
  });

  final _Data data;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gayaTag = data.admin ? data.adminTagStyle : data.devTagStyle;
    final bentuk = BorderRadius.circular(22);
    return Container(
      decoration: BoxDecoration(
        borderRadius: bentuk,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: aktif
              ? [
                  K.accent.withValues(alpha: .20),
                  K.accent.withValues(alpha: .08),
                ]
              : [
                  Colors.white.withValues(alpha: .07),
                  Colors.white.withValues(alpha: .03),
                ],
        ),
      ),
      child: InkWell(
        borderRadius: bentuk,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              // Kolom tetap: angka peringkat semua baris sejajar.
              SizedBox(
                width: 26,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${data.rank}',
                    style: const TextStyle(
                      color: K.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AvatarPapan(
                url: data.avatar,
                nama: data.nama,
                size: 52,
                bingkai: data.bingkai,
                userId: data.userId,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Row(
                      spacing: 5,
                      children: [
                        Flexible(
                          child: NamaBercentangPapan(
                            nama: data.nama,
                            centang: data.centang,
                            bingkaiCentang: data.bingkaiCentang,
                            frameId: data.bingkai,
                            fontSize: 14.5,
                          ),
                        ),
                        if (data.publicId.isNotEmpty)
                          Flexible(
                            child: Text(
                              '#${data.publicId}',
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
                      ],
                    ),
                    // Tinggi tetap: semua baris sama tinggi, ada badge atau tidak.
                    SizedBox(
                      height: 26,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          spacing: 5,
                          children: [
                            // Badge clan (bila diketahui): diketuk masuk clan-nya.
                            LencanaClanUser(data.userId, tinggi: 26, sentuhMin: 26),
                            // Pita tag rakitan bebas (delegasi TagUserBanner).
                            if (data.tag.trim().isNotEmpty)
                              RoleTag(label: data.tag, styleCode: gayaTag),
                            if (data.info != null)
                              Text(
                                data.info!,
                                maxLines: 1,
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Skor sebagai pil kaca, satuan di bawahnya; lebar tetap
              // supaya kolom kanan rata dan nama terpotong seragam.
              SizedBox(
                width: 92,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 5,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: K.kartuTipis,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          data.nilai,
                          maxLines: 1,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        data.satuan,
                        maxLines: 1,
                        style: const TextStyle(color: K.muted, fontSize: 10.5),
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
