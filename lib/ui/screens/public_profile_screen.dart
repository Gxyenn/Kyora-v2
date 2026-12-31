import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/clan.dart';
import '../../data/catalog_api.dart';
import '../../data/extra_models.dart';
import '../../data/models.dart';
import '../../data/moderasi.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/afinitas_orbit.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/clan_badge.dart';
import '../widgets/clan_ui.dart' show warnaTierClan;
import '../widgets/common.dart';
import '../widgets/gift_card.dart';
import '../widgets/ikon_tabler.dart';
import '../widgets/lencana_vip.dart';
import '../widgets/level.dart';
import '../widgets/mode_ringan.dart';
import '../widgets/profile_backdrop.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import '../widgets/warna_nama.dart';
import 'episode_open.dart';
import 'global_chat_screen.dart';
import 'profile_screen.dart' show ProfilSkeleton;
import 'profile_settings_screen.dart';
import 'settings_screen.dart';

/* ----------------------------------------------------- sistem desain profil ---- */

/// Token lokal profil publik: satu ritme untuk semua seksi, bukan gaya
/// per kartu. Komposisi: satu momen utama (avatar + cahaya soft),
/// permukaan lain tenang; tema warna tetap palet Kyora sebelumnya.
abstract final class _T {
  // Ritme jarak kelipatan 4/8.
  static const gapKecil = 4.0;
  static const gap = 8.0;
  static const gapIkon = 12.0; // ikon <-> teks
  static const gapSeksi = 12.0; // antar seksi
  static const padKartu = 16.0;

  // Radius hierarki.
  static const rUtama = 32.0;
  static const rPanel = 24.0;
  static const rBaris = 20.0;
  static const rPil = 50.0;

  // Skala teks.
  static const display = 30.0;
  static const judul = 15.0;
  static const angka = 20.0;
  static const isi = 14.0;
  static const label = 11.5;
  static const kecil = 11.0;

  // Ikon lingkaran baris list: satu ukuran di mana-mana.
  static const lingkaran = 40.0;
  static const ikon = 20.0;

  // Tint seragam: permukaan .10-.14, lingkaran ikon .18.
  static const tintPermukaan = .12;
  static const tintIkon = .18;

  static TextStyle gaya(
    double ukuran,
    Color warna,
    FontWeight berat, {
    double? tinggi,
    double? jarakHuruf,
  }) => TextStyle(
    color: warna,
    fontSize: ukuran,
    fontWeight: berat,
    height: tinggi,
    letterSpacing: jarakHuruf,
  );

  /// Permukaan tint tembus di atas kartu utama: sapuan diagonal halus
  /// .14 -> .10, tanpa tepi.
  static LinearGradient tint(Color warna) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      warna.withValues(alpha: .14),
      warna.withValues(alpha: .10),
    ],
  );

  /// Permukaan netral setara tint di atas latar gelap.
  static const tintNetral = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x1AFFFFFF), Color(0x0FFFFFFF)],
  );

  /// Panel seksi di atas latar halaman: tint dilebur ke warna latar
  /// sebelumnya, bukan warna baru.
  static LinearGradient panel(Color warna) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.alphaBlend(warna.withValues(alpha: tintPermukaan), K.latarAtas),
      K.latarTengah,
    ],
  );

  /// Cahaya soft lebar: alpha rendah, blur besar, jatuh pendek —
  /// terasa sebagai cahaya, bukan bayangan keras.
  static BoxShadow glow(Color warna, double alpha, double blur, double dy) =>
      BoxShadow(
        color: warna.withValues(alpha: alpha),
        blurRadius: blur,
        offset: Offset(0, dy),
      );

  static Widget lingkaranIkon(Widget ikon, Color warna) => Container(
    width: lingkaran,
    height: lingkaran,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: warna.withValues(alpha: tintIkon),
    ),
    child: Center(child: ikon),
  );
}

/* ---------------------------------------------------------- util profil ---- */

/// Waktu ringkas Kotlin `waktuRingkas`: "baru saja" / "5 mnt" / "3 jam" /
/// "2 hr"; kosong bila tidak diketahui.
String waktuRingkasProfil(int epochMs, {int? sekarangMs}) {
  if (epochMs <= 0) return '';
  final selisih =
      ((sekarangMs ?? DateTime.now().millisecondsSinceEpoch) - epochMs) ~/ 1000;
  if (selisih < 60) return 'baru saja';
  if (selisih < 3600) return '${selisih ~/ 60} mnt';
  if (selisih < 86400) return '${selisih ~/ 3600} jam';
  return '${selisih ~/ 86400} hr';
}

/// "5 mnt lalu" (tanpa "lalu" untuk "baru saja"), cermin `lalu` Kotlin.
String laluProfil(int epochMs, {int? sekarangMs}) {
  final t = waktuRingkasProfil(epochMs, sekarangMs: sekarangMs);
  return t.isEmpty || t == 'baru saja' ? t : '$t lalu';
}

/// Hari berjalan sejak [sejakMs] menurut pergantian hari kalender lokal
/// (hari pertama = 1), cermin `hitungHariSejak` Kotlin.
int hitungHariSejakProfil(int sejakMs, {int? sekarangMs}) {
  final kini = sekarangMs ?? DateTime.now().millisecondsSinceEpoch;
  if (sejakMs <= 0 || kini <= sejakMs) return 1;
  final a = DateTime.fromMillisecondsSinceEpoch(sejakMs);
  final b = DateTime.fromMillisecondsSinceEpoch(kini);
  final awal = DateTime(a.year, a.month, a.day);
  final akhir = DateTime(b.year, b.month, b.day);
  final selisih =
      (akhir.difference(awal).inMilliseconds + 43200000) ~/ 86400000;
  return selisih + 1 < 1 ? 1 : selisih + 1;
}

const _bulanId = [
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

/// Tanggal singkat `d Mmm yyyy` (cermin `tanggalRingkas` Kotlin).
String tanggalRingkasProfil(int epochMs) {
  if (epochMs <= 0) return 'tidak diketahui';
  final d = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${d.day} ${_bulanId[d.month - 1]} ${d.year}';
}

/// Teks tag peringkat top-3 (cermin `TagPeringkatSemua` Kotlin): satu
/// pita; dua papan sekaligus digabung `TOP LV1/GV2`. Kosong di luar 1..3.
String teksTagPeringkatProfil(int levelRank, int giveawayRank) {
  final l = levelRank >= 1 && levelRank <= 3;
  final g = giveawayRank >= 1 && giveawayRank <= 3;
  if (l && g) return 'TOP LV$levelRank/GV$giveawayRank';
  if (l) return 'TOP LEVEL $levelRank';
  if (g) return 'TOP GIVEAWAY $giveawayRank';
  return '';
}

/// Isi komentar untuk kartu aktivitas: gift jadi teks gift, URL jadi
/// penanda `[gambar]` (cermin `KartuKomentar` Kotlin).
String isiKomentarProfil(String body) {
  if (body.trim().startsWith('#stk ')) return 'Mengirim stiker';
  if (body.trim().startsWith('#gift ')) return '🎁 Gift VIP';
  return body.replaceAll(RegExp(r'https?://\S+'), '[gambar]').trim();
}

/// "Episode 4" dari slug episode (cermin `labelEpisode` Kotlin).
String labelEpisodeProfil(String episodeSlug) {
  final m = RegExp(r'episode-(\d+)').firstMatch(episodeSlug);
  return m == null ? '' : 'Episode ${m.group(1)}';
}

/// Judul anime komentar; kosong dibuat dari slug (cermin `judulTampil`).
String judulKomentarProfil(ProfileComment c) {
  if (c.animeTitle.isNotEmpty) return c.animeTitle;
  var slug = c.animeSlug;
  if (slug.isEmpty) {
    final bagian = c.episodeSlug.split('__');
    slug = bagian.length >= 2 ? bagian[1] : bagian[0];
  }
  slug = slug.replaceAll(RegExp(r'-episode-\d+.*$'), '');
  return slug
      .split('-')
      .where((e) => e.isNotEmpty)
      .map((e) => '${e[0].toUpperCase()}${e.substring(1)}')
      .join(' ');
}

/// Profil publik pengguna — port `UserProfileScreen.kt` + aktivitas publik.
class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({super.key, required this.userId});
  final String userId;
  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  PublicProfile? _profile;
  ProfileActivity? _activity;
  FriendProfile? _friend;
  AffinityProfile? _affinity;

  /// Clan milik profil ini; dipakai agar badge sama persis dengan di layar clan.
  Clan? _clan;
  bool _loading = true, _busy = false;
  String? _error;
  int _tab = 0;
  int _jumlah = 8;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final app = context.read<AppState>();
    final cloud = app.cloud;
    try {
      final profile = await cloud.publicProfile(widget.userId);
      XpStore.minta(cloud, profile.id);
      ProfileActivity? activity;
      try {
        activity = (await cloud.profileActivity(
          profile.id,
          limit: 100,
        )).untukMode(app.contentMode, CatalogApi.modeSlug);
      } catch (_) {
        activity = null;
      }
      FriendProfile? friend;
      if (app.user?.id != profile.id) {
        try {
          friend = await cloud.friendProfile(profile.id);
        } catch (_) {}
      }
      AffinityProfile? affinity;
      try {
        affinity = await cloud.affinityProfile(widget.userId);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _activity = activity;
        _friend = friend;
        _affinity = affinity;
        _loading = false;
      });
      _muatClan(textOf(profile.data['clan_id']));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  /// Payload profil tidak membawa level clan, jadi diambil terpisah tanpa
  /// menahan tampilan profil.
  Future<void> _muatClan(String id) async {
    if (id.isEmpty) return;
    try {
      final view = await context.read<AppState>().cloud.clanDetail(id);
      if (mounted) setState(() => _clan = view.clan);
    } catch (_) {
      // Badge tetap tampil memakai tier dari profil.
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openChat(PublicProfile p) => openPage(
    context,
    GlobalChatScreen(
      peer: ChatPerson(
        id: p.id,
        name: p.displayName,
        avatar: p.avatarUrl,
        publicId: p.publicId,
      ),
    ),
    ringan: true,
  );

  void _bukaProfil(String userId) {
    if (userId.isNotEmpty) {
      openPage(context, PublicProfileScreen(userId: userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad - 8, 4, pad, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(KyoraIcons.arrowBack, color: K.text),
                  ),
                  const Expanded(
                    child: Text(
                      'Profil',
                      style: TextStyle(
                        color: K.text,
                        fontSize: _T.judul,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(child: _body(pad)),
          ],
        ),
      ),
    );
  }

  Widget _body(double pad) {
    if (_loading) return const ProfilSkeleton();
    if (_error != null) return StatusPanel(title: _error!, onRetry: _load);
    final p = _profile;
    if (p == null) return const StatusPanel(title: 'Profil tidak ditemukan');
    final app = context.read<AppState>();
    final self = app.user?.id == p.id;
    final hubungan = (_affinity?.visible ?? false)
        ? _affinity!.relationships
        : const <AffinityEntry>[];
    final pasangan = hubungan
        .where((e) => e.kind.wire == 'partner')
        .firstOrNull;
    final terakhir = (_activity?.visible ?? false)
        ? _activity!.history.firstOrNull
        : null;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
        children: [
          _MasukProfil(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          _kartuUtama(p, self: self, pasangan: pasangan, hubungan: hubungan),
          if (terakhir != null) ...[
            const SizedBox(height: _T.gapSeksi),
            _kartuTerakhir(terakhir),
          ],
          const SizedBox(height: _T.gapSeksi),
          _barisTab(),
          const SizedBox(height: _T.gapSeksi),
          if (_tab == 0) ...[
            _seksiAfinitas(p, self: self, hubungan: hubungan),
            if (self && p.email.isNotEmpty) ...[
              const SizedBox(height: _T.gapSeksi),
              Container(
                padding: const EdgeInsets.all(_T.padKartu),
                decoration: BoxDecoration(
                  gradient: _T.panel(K.accent),
                  borderRadius: BorderRadius.circular(_T.rPanel),
                ),
                child: Row(
                  children: [
                    _T.lingkaranIkon(
                      Icon(
                        Icons.mail_rounded,
                        color: K.accent,
                        size: _T.ikon,
                      ),
                      K.accent,
                    ),
                    const SizedBox(width: _T.gapIkon),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Email',
                            style: _T.gaya(_T.label, K.muted, FontWeight.w600),
                          ),
                          const SizedBox(height: _T.gapKecil),
                          Text(
                            p.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _T.gaya(_T.isi, K.text, FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ] else
            _seksiAktivitas(p),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /* ---------------------------------------------------------- kartu utama ---- */

  Widget _kartuUtama(
    PublicProfile p, {
    required bool self,
    required AffinityEntry? pasangan,
    required List<AffinityEntry> hubungan,
  }) {
    final app = context.read<AppState>();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(K.accent.withValues(alpha: .07), K.latarAtas),
            K.latarTengah,
          ],
          stops: const [0, .82],
        ),
        borderRadius: BorderRadius.circular(_T.rUtama),
        boxShadow: [_T.glow(K.accent, .16, 88, 10)],
      ),
      child: Stack(
        children: [
          // Sapuan cahaya diagonal sangat halus di seluruh kartu utama:
          // terang di kiri-atas, memudar panjang, sentuhan pink soft
          // di kanan-bawah. Tanpa tepi keras.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: .055),
                      Colors.transparent,
                      K.rose.withValues(alpha: .045),
                    ],
                    stops: const [0, .45, 1],
                  ),
                ),
              ),
            ),
          ),
          Column(
            children: [
              SizedBox(
                height: 238,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ProfileBackdrop(
                      url: p.backgroundUrl,
                      blur: p.backgroundBlur,
                      type: p.backgroundType,
                      scale: p.backgroundScale,
                      shiftX: p.backgroundShiftX,
                      shiftY: p.backgroundShiftY,
                      radius: 0,
                      pudarBawah: 190,
                    ),
                    // Backdrop melebur ke warna kartu, bukan berhenti sebagai
                    // foto kotak di atas permukaan lain.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                K.latarTengah.withValues(alpha: .34),
                                K.latarTengah,
                              ],
                              stops: const [.26, .64, 1],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Online tidak ditampilkan apa-apa; offline pil terakhir
                    // dilihat (persis Kotlin).
                    if (!p.online && waktuRingkasProfil(p.lastSeenAt).isNotEmpty)
                      Positioned(
                        left: _T.padKartu,
                        top: _T.padKartu,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _T.gapIkon,
                            vertical: _T.gap,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .45),
                            borderRadius: BorderRadius.circular(_T.rPil),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.circle, color: K.muted, size: 8),
                              const SizedBox(width: _T.gap),
                              Text(
                                'Terakhir dilihat ${laluProfil(p.lastSeenAt)}',
                                style: _T.gaya(
                                  _T.kecil,
                                  Colors.white,
                                  FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      right: _T.padKartu,
                      top: _T.padKartu,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (p.isPremium) const LencanaVip(),
                          if (_adaMenu(p, self: self)) ...[
                            if (p.isPremium) const SizedBox(width: _T.gap),
                            _tombolTitikTiga(p, self: self),
                          ],
                        ],
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          // Cahaya soft lebar di belakang frame: momen utama
                          // profil. Lebih besar dan terasa, tapi alpha rendah
                          // dan memudar panjang sampai hilang — meluber halus
                          // ke nama di bawahnya, tanpa tepi.
                          Positioned(
                            width: 330,
                            height: 330,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    (p.isAdmin || p.isDeveloper
                                            ? K.gold
                                            : K.accent)
                                        .withValues(alpha: .27),
                                    (p.isAdmin || p.isDeveloper
                                            ? K.gold
                                            : K.accent)
                                        .withValues(alpha: .13),
                                    (p.isAdmin || p.isDeveloper
                                            ? K.gold
                                            : K.accent)
                                        .withValues(alpha: .045),
                                    Colors.transparent,
                                  ],
                                  stops: const [0, .34, .64, 1],
                                ),
                              ),
                            ),
                          ),
                          // Pasangan cahaya pink soft, digeser kanan-atas
                          // supaya cahayanya berlapis, bukan satu lingkaran datar.
                          Positioned(
                            width: 250,
                            height: 250,
                            child: Transform.translate(
                              offset: const Offset(58, -20),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      K.rose.withValues(alpha: .17),
                                      K.rose.withValues(alpha: .06),
                                      Colors.transparent,
                                    ],
                                    stops: const [0, .45, 1],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          FramedAvatar(
                            url: p.avatarUrl,
                            size: 126,
                            frameId: p.avatarFrame,
                            userId: p.id,
                            badgeColor: p.isAdmin || p.isDeveloper
                                ? K.gold
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: _T.gapKecil),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _T.padKartu),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: NamaWarna(
                        p.displayName,
                        id: idWarnaNama(p.avatarFrame),
                        cadangan: K.text,
                        ukuran: _T.display,
                        fontWeight: FontWeight.w800,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (warnaCentang(
                          developer: p.isDeveloper || p.isOwner,
                          admin: p.isAdmin,
                          premium: p.isPremium,
                          tag: p.tag,
                          devTagStyle: p.devTagStyle,
                          adminTagStyle: p.adminTagStyle,
                        )
                        case final centang?) ...[
                      const SizedBox(width: _T.gap),
                      CentangUser(
                        warna: centang,
                        ukuran: 19,
                        bingkai: bingkaiCentangUntuk(
                          developer: p.isDeveloper || p.isOwner,
                          admin: p.isAdmin,
                          tag: p.tag,
                          devTagStyle: p.devTagStyle,
                          adminTagStyle: p.adminTagStyle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (p.handle.isNotEmpty || p.publicId.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: _T.gapKecil),
                  child: Text(
                    [
                      if (p.handle.isNotEmpty) '@${p.handle}',
                      if (p.publicId.isNotEmpty) '#${p.publicId}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: _T.gaya(_T.label, K.muted, FontWeight.w500),
                  ),
                ),
              const SizedBox(height: _T.gapSeksi),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _T.padKartu),
                child: _barisBadge(p),
              ),
              if (p.bio.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, _T.gapSeksi, 24, 0),
                  child: _bioSorot(p.bio),
                )
              else if (self)
                Padding(
                  padding: const EdgeInsets.only(top: _T.gapSeksi),
                  child: GestureDetector(
                    onTap: () => openPage(context, const ProfileSettingsScreen()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: _T.gapKecil,
                      ),
                      child: Text(
                        'Belum ada bio — ketuk untuk menambahkan',
                        style: _T.gaya(_T.label, K.muted, FontWeight.w500),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(_T.padKartu),
                child: Column(
                  children: [
                    if (pasangan != null) ...[
                      _kartuPasangan(p, pasangan),
                      const SizedBox(height: _T.gapSeksi),
                    ],
                    _panelStat(p, hubungan),
                    const SizedBox(height: _T.gapSeksi),
                    Row(
                      children: [
                        Expanded(
                          child: self
                              ? _tombolPenuh(
                                  'Pengaturan',
                                  Tabler.gerigi,
                                  () => openPage(
                                    context,
                                    const SettingsScreen(),
                                  ),
                                )
                              : _aksiTeman(p),
                        ),
                        if (!self && (app.user?.isPremium ?? false)) ...[
                          const SizedBox(width: _T.gapIkon),
                          _lingkaranGift(p),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool _bolehMute(PublicProfile p) {
    final app = context.read<AppState>();
    return bolehMutePengguna(
      akuAdmin: app.user?.isAdmin ?? false,
      akuDeveloper: app.user?.isDeveloper ?? false,
      akuPemilik: AppConfig.isOwner(app.user?.email ?? ''),
      targetAdmin: p.isAdmin,
      targetDeveloper: p.isDeveloper,
      targetPemilik: p.isOwner || AppConfig.isOwner(p.email),
    );
  }

  /// Menu titik tiga hanya tampil bila ada pilihan untuk sudut pandang ini.
  bool _adaMenu(PublicProfile p, {required bool self}) {
    if (self) return true;
    final app = context.read<AppState>();
    final f = _friend;
    return _bolehMute(p) ||
        (app.user?.isPremium ?? false) ||
        (f?.isFriend ?? false) ||
        (f?.canRequest ?? false);
  }

  Widget _tombolTitikTiga(PublicProfile p, {required bool self}) => Material(
    color: Colors.black.withValues(alpha: .45),
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _bukaMenu(p, self: self),
      child: const SizedBox(
        width: _T.lingkaran,
        height: _T.lingkaran,
        child: Center(
          child: Icon(
            Icons.more_horiz_rounded,
            color: Colors.white,
            size: _T.ikon,
          ),
        ),
      ),
    ),
  );

  Future<void> _bukaMenu(PublicProfile p, {required bool self}) async {
    final app = context.read<AppState>();
    final f = _friend;
    await showSheetHalus<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            _T.padKartu,
            _T.gapKecil,
            _T.padKartu,
            _T.padKartu,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _T.gaya(_T.judul, K.text, FontWeight.w800),
              ),
              const SizedBox(height: _T.gapSeksi),
              if (self) ...[
                _barisMenu(
                  Tabler.orang,
                  'Edit profil',
                  'Nama, bio, avatar, dan latar',
                  () {
                    Navigator.pop(sheet);
                    openPage(context, const ProfileSettingsScreen());
                  },
                ),
                _barisMenu(
                  Tabler.gerigi,
                  'Pengaturan',
                  'Akun dan preferensi aplikasi',
                  () {
                    Navigator.pop(sheet);
                    openPage(context, const SettingsScreen());
                  },
                ),
              ] else ...[
                if (f?.isFriend ?? false)
                  _barisMenu(
                    Tabler.kirim,
                    'Chat',
                    'Kirim pesan pribadi',
                    _busy
                        ? null
                        : () {
                            Navigator.pop(sheet);
                            _openChat(p);
                          },
                  ),
                if (f?.canRequest ?? false)
                  _barisMenu(
                    Tabler.orang,
                    'Tambah Teman',
                    'Kirim permintaan pertemanan',
                    _busy
                        ? null
                        : () {
                            Navigator.pop(sheet);
                            _act(
                              () => context
                                  .read<AppState>()
                                  .cloud
                                  .requestFriend(p.id),
                            );
                          },
                  ),
                if (app.user?.isPremium ?? false)
                  _barisMenu(
                    Tabler.kado,
                    'Kirim Gift VIP',
                    'Beri hadiah VIP untuk pengguna ini',
                    _busy
                        ? null
                        : () async {
                            Navigator.pop(sheet);
                            final sent = await showDialogHalus<bool>(
                              context: context,
                              builder: (_) => GiftDialog(
                                contextKind: 'profil',
                                fixedTarget: p.id,
                              ),
                            );
                            if (sent == true && mounted) {
                              message(context, 'Gift VIP terkirim.');
                            }
                          },
                  ),
                if (_bolehMute(p)) _BarisMute(profile: p),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _barisMenu(
    Tabler ikon,
    String label,
    String sub,
    VoidCallback? onTap,
  ) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(_T.rBaris),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _T.gap,
          vertical: _T.gapIkon,
        ),
        child: Row(
          children: [
            _T.lingkaranIkon(
              IkonTabler(ikon, size: _T.ikon, warna: K.text, aktif: false),
              K.accent,
            ),
            const SizedBox(width: _T.gapIkon),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: _T.gaya(_T.isi, K.text, FontWeight.w700),
                  ),
                  const SizedBox(height: _T.gapKecil),
                  Text(
                    sub,
                    style: _T.gaya(_T.label, K.muted, FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// Bio dengan mention `@handle` disorot aksen (cermin `TagMention.sorot`).
  Widget _bioSorot(String bio) {
    final spans = <TextSpan>[];
    var sisa = bio;
    final pola = RegExp(r'@[a-zA-Z0-9_]{2,30}');
    while (true) {
      final m = pola.firstMatch(sisa);
      if (m == null) {
        spans.add(TextSpan(text: sisa));
        break;
      }
      if (m.start > 0) spans.add(TextSpan(text: sisa.substring(0, m.start)));
      spans.add(
        TextSpan(
          text: m.group(0),
          style: TextStyle(color: K.chatAccent, fontWeight: FontWeight.w700),
        ),
      );
      sisa = sisa.substring(m.end);
    }
    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.center,
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      style: _T.gaya(_T.isi, K.text, FontWeight.w400, tinggi: 1.55),
    );
  }

  /// Baris badge: peran/clan/level, lalu tag peringkat; MEMBER fallback
  /// (cermin `RoleChips` Kotlin).
  Widget _barisBadge(PublicProfile p) {
    final peran = LencanaPeranUser(
      developer: p.isDeveloper || p.isOwner,
      admin: p.isAdmin,
      tag: p.tag,
      devTagStyle: p.devTagStyle,
      adminTagStyle: p.adminTagStyle,
      fontSize: _T.kecil,
      tampilkanSemua: true,
    );
    final punyaPeran =
        lencanaPeranUntuk(
          developer: p.isDeveloper || p.isOwner,
          admin: p.isAdmin,
          tag: p.tag,
          devTagStyle: p.devTagStyle,
          adminTagStyle: p.adminTagStyle,
          tampilkanSemua: true,
        ) !=
        null;
    final clanTag = textOf(p.data['clan_tag']);
    final tagPeringkat = teksTagPeringkatProfil(p.levelRank, p.giveawayRank);
    // Setinggi medali clan (tinggi plat 34 x 0,8) supaya sejajar.
    Widget besar(int xp) => SizedBox(
      height: 27,
      child: FittedBox(child: LencanaLevel(xp: xp)),
    );
    final levelChip = (p.isDeveloper || p.isOwner)
        ? besar(xpEternal)
        : ValueListenableBuilder<Map<String, int>>(
            valueListenable: XpStore.data,
            builder: (_, peta, _) {
              final xp = peta[p.id];
              return xp == null ? const SizedBox.shrink() : besar(xp);
            },
          );
    return Column(
      children: [
        ValueListenableBuilder(
          valueListenable: lencanaClan,
          builder: (_, peta, _) => Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: _T.gap,
            runSpacing: _T.gap,
            children: [
              if (punyaPeran)
                peran
              else if (clanTag.isEmpty && tagPeringkat.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _T.gapIkon,
                    vertical: _T.gapKecil,
                  ),
                  decoration: BoxDecoration(
                    color: K.muted.withValues(alpha: _T.tintPermukaan),
                    borderRadius: BorderRadius.circular(_T.rPil),
                  ),
                  child: Text(
                    'MEMBER',
                    style: _T.gaya(_T.kecil, K.muted, FontWeight.w900),
                  ),
                ),
              // Plat clan dari data profil (server tidak mengirim clan_name;
              // yang dikirim clan_id/tag/tier/color/emblem).
              if (clanTag.isNotEmpty)
                _platClan(p, clanTag)
              else if (peta.containsKey(p.id))
                LencanaClanUser(p.id, tinggi: 34),
              levelChip,
            ],
          ),
        ),
        if (clanTag.isNotEmpty && (_clan?.name ?? '').isNotEmpty) ...[
          const SizedBox(height: _T.gap),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _clan!.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _T.gaya(_T.isi, K.text, FontWeight.w700),
                ),
              ),
              const Icon(
                KyoraIcons.chevronRight,
                size: _T.ikon,
                color: K.muted,
              ),
            ],
          ),
        ],
        if (tagPeringkat.isNotEmpty) ...[
          const SizedBox(height: _T.gap),
          _chipPeringkat(p, tagPeringkat),
        ],
      ],
    );
  }

  /// Level asli clan menentukan style dan angka medali. Sebelum termuat,
  /// dipakai level awal dari kode tier profil.
  Widget _platClan(PublicProfile p, String tag) {
    final clan = _clan;
    final tier = textOf(p.data['clan_tier']);
    final level =
        clan?.levelBadge ?? levelAwalStyleClan(indeksStyleClanDariKode(tier));
    return PlatClanKetuk(
      tag: tag,
      emblem: textOf(p.data['clan_emblem'], tier),
      warna: warnaTierClan(indeksStyleClanDariLevel(level)),
      warnaHex: textOf(p.data['clan_color']),
      tier: clan == null ? tier : kodeTierClanDariLevel(level),
      level: level,
      tinggi: 34,
      clanId: textOf(p.data['clan_id']),
      userId: p.id,
    );
  }

  Widget _chipPeringkat(PublicProfile p, String teks) {
    final terbaik = [
      if (p.levelRank >= 1 && p.levelRank <= 3) p.levelRank,
      if (p.giveawayRank >= 1 && p.giveawayRank <= 3) p.giveawayRank,
    ].reduce((a, b) => a < b ? a : b);
    final warna = switch (terbaik) {
      1 => K.accent,
      2 => const Color(0xFF3B82F6),
      _ => const Color(0xFF94A3B8),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: _T.gapIkon,
        vertical: _T.gapKecil,
      ),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: _T.tintPermukaan),
        borderRadius: BorderRadius.circular(_T.rPil),
      ),
      child: Text(
        teks,
        style: _T.gaya(_T.kecil, warna, FontWeight.w700),
      ),
    );
  }

  Widget _kartuPasangan(PublicProfile p, AffinityEntry pasangan) {
    final pink = gayaAfinitas(AffinityKind.partner).$1;
    final sejak = pasangan.updatedAt > 0
        ? pasangan.updatedAt
        : pasangan.createdAt;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(_T.rPanel),
        onTap: () => _bukaProfil(pasangan.userId),
        child: Ink(
          padding: const EdgeInsets.all(_T.padKartu),
          decoration: BoxDecoration(
            // Pasangan cahaya pink soft: tint panel yang sama seperti
            // seksi lain, cahayanya yang membedakan.
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                pink.withValues(alpha: .14),
                K.rose.withValues(alpha: .12),
                pink.withValues(alpha: .10),
              ],
              stops: const [0, .55, 1],
            ),
            borderRadius: BorderRadius.circular(_T.rPanel),
            boxShadow: [_T.glow(pink, .20, 64, 8)],
          ),
          child: Row(
            children: [
              SizedBox(
                width: 90,
                height: 56,
                child: Stack(
                  children: [
                    FramedAvatar(url: p.avatarUrl, size: 54, userId: p.id),
                    Positioned(
                      left: 36,
                      child: FramedAvatar(
                        url: pasangan.avatarUrl,
                        size: 54,
                        userId: pasangan.userId,
                      ),
                    ),
                    Positioned(
                      left: 34,
                      bottom: 0,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [pink, K.rose],
                          ),
                          boxShadow: [
                            _T.glow(pink, .30, 30, 3),
                          ],
                        ),
                        child: const Icon(
                          KyoraIcons.favorite,
                          color: Colors.white,
                          size: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _T.gapIkon),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pasangan',
                      style: _T.gaya(_T.label, pink, FontWeight.w600),
                    ),
                    Text(
                      pasangan.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _T.gaya(
                        _T.judul,
                        K.text,
                        FontWeight.w800,
                        jarakHuruf: -.3,
                      ),
                    ),
                    if (sejak > 0)
                      Text(
                        'Sejak ${tanggalRingkasProfil(sejak)}',
                        style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
                      ),
                  ],
                ),
              ),
              if (sejak > 0)
                Column(
                  children: [
                    Text(
                      '${hitungHariSejakProfil(sejak)}',
                      style: _T.gaya(
                        _T.angka,
                        pink,
                        FontWeight.w800,
                        jarakHuruf: -.5,
                      ),
                    ),
                    Text(
                      'hari',
                      style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Dua kartu Teman/Hari Bergabung + kartu statistik 4 kolom berikon,
  /// gaya screenshot referensi; semua angka dari data existing.
  Widget _panelStat(PublicProfile p, List<AffinityEntry> hubungan) =>
      ValueListenableBuilder<Map<String, int>>(
        valueListenable: XpStore.data,
        builder: (_, peta, _) {
          final xp = (p.isDeveloper || p.isOwner) ? xpEternal : peta[p.id];
          return Column(
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _kartuInfo(
                        Icons.people_alt_rounded,
                        const Color(0xFF60A5FA),
                        p.friends < 0 ? '-' : _ringkas(p.friends),
                        'Teman',
                        '',
                      ),
                    ),
                    const SizedBox(width: _T.gapSeksi),
                    Expanded(
                      child: _kartuInfo(
                        Icons.calendar_month_rounded,
                        const Color(0xFF34D399),
                        p.createdAt > 0
                            ? '${hitungHariSejakProfil(p.createdAt)}'
                            : '-',
                        'Hari bergabung',
                        p.createdAt > 0
                            ? tanggalRingkasProfil(p.createdAt)
                            : '',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: _T.gapSeksi),
              Container(
                padding: const EdgeInsets.all(_T.padKartu),
                decoration: const BoxDecoration(
                  gradient: _T.tintNetral,
                  borderRadius: BorderRadius.all(
                    Radius.circular(_T.rPanel),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _stat(
                        Icons.military_tech_rounded,
                        K.gold,
                        xp == null ? '-' : '${levelDariXp(xp)}',
                        'Level',
                      ),
                    ),
                    Expanded(
                      child: _stat(
                        Icons.bolt_rounded,
                        const Color(0xFFA78BFA),
                        xp == null ? '-' : _ringkas(xp),
                        'Exp',
                      ),
                    ),
                    Expanded(
                      child: _stat(
                        Icons.chat_bubble_rounded,
                        const Color(0xFFFB923C),
                        _ringkas(p.comments),
                        'Komen',
                      ),
                    ),
                    Expanded(
                      child: _stat(
                        Icons.favorite_rounded,
                        const Color(0xFFFB7185),
                        (_affinity?.visible ?? false)
                            ? '${hubungan.length}'
                            : '-',
                        'Hubungan',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );

  Widget _kartuInfo(
    IconData ikon,
    Color warna,
    String nilai,
    String label,
    String sub,
  ) => Container(
    padding: const EdgeInsets.all(_T.padKartu),
    decoration: BoxDecoration(
      gradient: _T.tint(warna),
      borderRadius: BorderRadius.circular(_T.rPanel),
      boxShadow: [_T.glow(warna, .13, 52, 6)],
    ),
    child: Row(
      children: [
        _T.lingkaranIkon(Icon(ikon, color: warna, size: _T.ikon), warna),
        const SizedBox(width: _T.gapIkon),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nilai,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _T.gaya(
                  _T.angka,
                  K.text,
                  FontWeight.w800,
                  jarakHuruf: -.4,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _T.gaya(_T.label, K.muted, FontWeight.w600),
              ),
              if (sub.isNotEmpty)
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  /// 1499999999 → "1,5M" supaya panel stat tidak berantakan.
  String _ringkas(int n) {
    if (n < 10000) return '$n';
    String satu(double v) => v >= 100
        ? '${v.round()}'
        : v.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');
    if (n < 1000000) return '${satu(n / 1000)}K';
    if (n < 1000000000) return '${satu(n / 1000000)}M';
    return '${satu(n / 1000000000)}B';
  }

  Widget _stat(IconData ikon, Color warna, String nilai, String label) =>
      Column(
        children: [
          _T.lingkaranIkon(Icon(ikon, color: warna, size: _T.ikon), warna),
          const SizedBox(height: _T.gap),
          Text(
            nilai,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _T.gaya(
              _T.angka,
              K.text,
              FontWeight.w800,
              jarakHuruf: -.4,
            ),
          ),
          const SizedBox(height: _T.gapKecil),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _T.gaya(_T.label, K.muted, FontWeight.w600),
          ),
        ],
      );

  /* ------------------------------------------------------------- aksi teman ---- */

  /// Aksi teman dari `GET /friends/profile` (cermin `FriendProfileActions`).
  Widget _aksiTeman(PublicProfile p) {
    final f = _friend;
    if (f == null) {
      return Container(
        height: 56,
        decoration: BoxDecoration(
          gradient: _T.tintNetral,
          borderRadius: BorderRadius.circular(_T.rPil),
        ),
      );
    }
    if (f.isFriend) {
      return _tombolPenuh(
        'Chat dengan ${p.displayName}',
        Tabler.kirim,
        _busy ? null : () => _openChat(p),
      );
    }
    if (f.pendingKeluar && f.pair != null) {
      return _barisStatus(
        'Permintaan teman sudah dikirim.',
        K.muted,
        AffinityKind.friend,
        [
          _pilAksi(
            'Batalkan',
            K.muted.withValues(alpha: _T.tintPermukaan),
            K.text,
            _busy
                ? null
                : () => _act(
                    () => context.read<AppState>().cloud.cancelFriend(
                      f.pair!.requestId,
                    ),
                  ),
          ),
        ],
      );
    }
    if (f.pendingMasuk && f.pair != null) {
      return _barisStatus(
        '${p.displayName} mengajak berteman.',
        K.muted,
        AffinityKind.friend,
        [
          _pilAksi(
            'Terima',
            K.accent,
            Colors.white,
            _busy
                ? null
                : () => _act(
                    () => context.read<AppState>().cloud.decideFriend(
                      f.pair!.requestId,
                      true,
                    ),
                  ),
          ),
          const SizedBox(width: _T.gap),
          _pilAksi(
            'Tolak',
            K.muted.withValues(alpha: _T.tintPermukaan),
            K.text,
            _busy
                ? null
                : () => _act(
                    () => context.read<AppState>().cloud.decideFriend(
                      f.pair!.requestId,
                      false,
                    ),
                  ),
          ),
        ],
      );
    }
    if (f.canRequest) {
      return _tombolPenuh(
        'Tambah Teman',
        Tabler.orang,
        _busy
            ? null
            : () => _act(
                () => context.read<AppState>().cloud.requestFriend(p.id),
              ),
      );
    }
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: K.muted.withValues(alpha: _T.tintPermukaan),
        borderRadius: BorderRadius.circular(_T.rPil),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            const Icon(
              Icons.person_off_rounded,
              color: K.muted,
              size: _T.ikon,
            ),
            const SizedBox(width: _T.gapIkon),
            Expanded(
              child: Text(
                'Permintaan ditutup',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _T.gaya(_T.isi, K.muted, FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tombol lingkaran gift oranye (hanya penonton VIP, fungsi sama).
  Widget _lingkaranGift(PublicProfile p) => Container(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFBBF24), Color(0xFFF59E0B)],
      ),
      boxShadow: [
        BoxShadow(
          color: Color(0x4DF59E0B),
          blurRadius: 60,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
      onTap: _busy
          ? null
          : () async {
              final sent = await showDialogHalus<bool>(
                context: context,
                builder: (_) =>
                    GiftDialog(contextKind: 'profil', fixedTarget: p.id),
              );
              if (sent == true && mounted) {
                message(context, 'Gift VIP terkirim.');
              }
            },
      child: const SizedBox(
        width: 56,
        height: 56,
        child: Center(
          child: IkonTabler(Tabler.kado, size: _T.ikon, warna: Colors.white),
        ),
      ),
      ),
    ),
  );

  Widget _tombolPenuh(String label, Tabler ikon, VoidCallback? onTap) =>
      Container(
        height: 56,
        decoration: BoxDecoration(
          gradient: K.primaryBrush,
          borderRadius: BorderRadius.circular(_T.rPil),
          boxShadow: [_T.glow(K.action, .27, 68, 8)],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(_T.rPil),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            // Ikon tetap di kiri, teks ellipsis sebelum tepi kanan:
            // padding sama di kedua sisi, tidak mentok ujung tombol.
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  IkonTabler(ikon, size: _T.ikon),
                  const SizedBox(width: _T.gapIkon),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _T.gaya(
                        _T.isi,
                        Colors.white,
                        FontWeight.w800,
                        jarakHuruf: -.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  /* ------------------------------------------------------ terakhir + tab ---- */

  Widget _kartuTerakhir(WatchEntry r) {
    final judul = r.animeTitle.isNotEmpty
        ? r.animeTitle
        : r.animeSlug.replaceAll('-', ' ');
    final cocok = RegExp(
      r'(episode|chapter)-(\d+)',
    ).firstMatch(r.episodeSlug);
    final bab = cocok?.group(1) == 'chapter';
    final nomor = cocok?.group(2);
    final mode = context.read<AppState>().catalog.mode;
    final label = (mode == 'anime' || mode == 'donghua')
        ? 'TERAKHIR DITONTON'
        : 'TERAKHIR DIBACA';
    final waktu = laluProfil(r.updatedAt);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_T.rPanel),
        boxShadow: [_T.glow(K.accent, .15, 68, 8)],
      ),
      child: Material(
        borderRadius: BorderRadius.circular(_T.rPanel),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: _T.panel(K.accent),
            borderRadius: BorderRadius.circular(_T.rPanel),
          ),
        child: InkWell(
          onTap: () => openEpisodeSlug(
            context,
            r.episodeSlug,
            animeSlug: r.animeSlug,
            animeTitle: r.animeTitle,
          ),
          child: Padding(
            padding: const EdgeInsets.all(_T.padKartu),
            child: Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(_T.rBaris),
                    boxShadow: [_T.glow(Colors.black, .24, 44, 6)],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(_T.rBaris),
                    child: Poster(
                      r.poster,
                      width: 76,
                      height: 106,
                      label: judul,
                    ),
                  ),
                ),
                const SizedBox(width: _T.gapIkon),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        waktu.isEmpty
                            ? label
                            : '$label · ${waktu.toUpperCase()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _T.gaya(
                          _T.label,
                          K.accent,
                          FontWeight.w800,
                          jarakHuruf: .8,
                        ),
                      ),
                      const SizedBox(height: _T.gapKecil),
                      Text(
                        judul,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _T.gaya(
                          _T.judul,
                          K.text,
                          FontWeight.w800,
                          tinggi: 1.2,
                          jarakHuruf: -.3,
                        ),
                      ),
                      if (nomor != null) ...[
                        const SizedBox(height: _T.gap),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _T.gapIkon,
                            vertical: _T.gap,
                          ),
                          decoration: BoxDecoration(
                            gradient: K.primaryBrush,
                            borderRadius: BorderRadius.circular(_T.rPil),
                            boxShadow: [_T.glow(K.action, .25, 44, 4)],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                bab
                                    ? Icons.menu_book_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: _T.gapKecil),
                              Text(
                                bab ? 'Chapter $nomor' : 'Episode $nomor',
                                style: _T.gaya(
                                  _T.label,
                                  Colors.white,
                                  FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(
                  KyoraIcons.chevronRight,
                  size: _T.ikon,
                  color: K.muted,
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget _barisTab() => Container(
    padding: const EdgeInsets.all(_T.gapKecil),
    decoration: const BoxDecoration(
      gradient: _T.tintNetral,
      borderRadius: BorderRadius.all(Radius.circular(_T.rPil)),
    ),
    child: Row(
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _tab = i),
              child: AnimatedContainer(
                duration:
                    MediaQuery.disableAnimationsOf(context) ||
                        ModeRingan.aktifDi(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: _T.gapIkon),
                decoration: BoxDecoration(
                  gradient: _tab == i ? K.primaryBrush : null,
                  color: _tab == i ? null : Colors.transparent,
                  borderRadius: BorderRadius.circular(_T.rPil),
                  boxShadow: _tab == i
                      ? [_T.glow(K.action, .27, 52, 6)]
                      : null,
                ),
                child: Text(
                  const ['OVERVIEW', 'KOMENTAR', 'RIWAYAT'][i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _T.gaya(
                    _T.label,
                    _tab == i ? Colors.white : K.muted,
                    FontWeight.w800,
                    jarakHuruf: .5,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  /* ------------------------------------------------------------ afinitas ---- */

  Widget _seksiAfinitas(
    PublicProfile p, {
    required bool self,
    required List<AffinityEntry> hubungan,
  }) {
    final a = _affinity;
    final keterangan = switch (a) {
      null => 'Memuat hubungan…',
      _ when !a.visible => 'Afinitas disembunyikan oleh pemilik profil.',
      _ when hubungan.isEmpty && !self =>
        'Belum ada hubungan yang ditampilkan.',
      _ => null,
    };
    // Yang tampil full adalah orbit nyambungnya (semua slot, termasuk
    // yang kosong), bukan list di bawahnya.
    final tampilOrbit = a != null && a.visible;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: _T.padKartu),
      decoration: BoxDecoration(
        gradient: _T.panel(K.accent),
        borderRadius: BorderRadius.circular(_T.rPanel),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _T.padKartu),
            child: Row(
              children: [
                Text(
                  'Afinitas',
                  style: _T.gaya(
                    _T.judul,
                    K.text,
                    FontWeight.w800,
                    jarakHuruf: -.2,
                  ),
                ),
                if (hubungan.isNotEmpty) ...[
                  const Spacer(),
                  Text(
                    '${hubungan.length} hubungan',
                    style: _T.gaya(_T.label, K.muted, FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),
          BarisChipJenisAfinitas(hubungan),
          if (tampilOrbit)
            AfinitasOrbit(
              avatarUrl: p.avatarUrl,
              avatarFrame: p.avatarFrame,
              userId: p.id,
              aktif: hubungan,
              namaPusat: p.displayName,
              keterangan: keterangan,
              onBuka: (e) => _bukaProfil(e.userId),
              onTambah: (_) {},
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: _T.gapSeksi),
              child: Column(
                children: [
                  Center(
                    child: FramedAvatar(
                      url: p.avatarUrl,
                      size: 62,
                      frameId: p.avatarFrame,
                      userId: p.id,
                    ),
                  ),
                  const SizedBox(height: _T.gapKecil),
                  Text(
                    p.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _T.gaya(_T.isi, K.text, FontWeight.w700),
                  ),
                  if (keterangan != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        _T.padKartu,
                        _T.gapKecil,
                        _T.padKartu,
                        0,
                      ),
                      child: Text(
                        keterangan,
                        textAlign: TextAlign.center,
                        style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
                      ),
                    ),
                ],
              ),
            ),
          if (!self && a != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                _T.padKartu,
                _T.gapSeksi,
                _T.padKartu,
                0,
              ),
              child: _aksiAfinitas(p, a),
            ),
        ],
      ),
    );
  }

  /// Aksi pair afinitas — semua keadaan Kotlin UserProfileScreen:900-947.
  Widget _aksiAfinitas(PublicProfile p, AffinityProfile a) {
    final pair = a.pair;
    final cloud = context.read<AppState>().cloud;
    switch (aksiAfinitasPair(a, isSelf: false)) {
      case AksiAfinitasPair.terhubung:
        return _barisStatus(
          'Kalian terhubung sebagai ${pair!.kind.label.toLowerCase()}.',
          gayaAfinitas(pair.kind).$1,
          pair.kind,
          [
            _pilAksi(
              'Akhiri',
              K.rose.withValues(alpha: _T.tintPermukaan),
              K.rose,
              _busy ? null : () => _konfirmasiAkhiri(p, pair),
            ),
          ],
        );
      case AksiAfinitasPair.pendingBukanTeman:
        return _barisStatus(
          'Berteman dulu untuk melanjutkan permintaan Afinitas.',
          K.muted,
          pair!.kind,
          [
            if (pair.fromMe)
              _pilAksi(
                'Batalkan',
                K.muted.withValues(alpha: _T.tintPermukaan),
                K.text,
                _busy ? null : () => _act(() => cloud.cancelAffinity(pair.id)),
              )
            else
              _pilAksi(
                'Tolak',
                K.rose.withValues(alpha: _T.tintPermukaan),
                K.rose,
                _busy
                    ? null
                    : () => _act(
                        () => cloud.decideAffinity(pair.id, pair.kind, false),
                      ),
              ),
          ],
        );
      case AksiAfinitasPair.pendingKeluar:
        return _barisStatus(
          'Permintaan ${pair!.kind.label.toLowerCase()} sudah dikirim.',
          K.muted,
          pair.kind,
          [
            _pilAksi(
              'Batalkan',
              K.muted.withValues(alpha: _T.tintPermukaan),
              K.text,
              _busy ? null : () => _act(() => cloud.cancelAffinity(pair.id)),
            ),
          ],
        );
      case AksiAfinitasPair.pendingMasuk:
        return _barisStatus(
          '${p.displayName} mengajak ${pair!.kind.label.toLowerCase()}.',
          K.muted,
          pair.kind,
          [
            _pilAksi(
              'Terima',
              K.accent,
              Colors.white,
              _busy
                  ? null
                  : () => _act(
                      () => cloud.decideAffinity(pair.id, pair.kind, true),
                    ),
            ),
            const SizedBox(width: _T.gap),
            _pilAksi(
              'Tolak',
              K.rose.withValues(alpha: _T.tintPermukaan),
              K.rose,
              _busy
                  ? null
                  : () => _act(
                      () => cloud.decideAffinity(pair.id, pair.kind, false),
                    ),
            ),
          ],
        );
      case AksiAfinitasPair.jeda:
        return Text(
          'Permintaan baru ke orang ini tersedia setelah jeda 24 jam.',
          style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
        );
      // Sudah berteman: ajakan dikirim dari menu Afinitas, bukan di sini.
      case AksiAfinitasPair.bisaMinta:
        return const SizedBox.shrink();
      case AksiAfinitasPair.permintaanDimatikan:
        return Text(
          'Pengguna ini sedang tidak menerima permintaan afinitas.',
          style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
        );
      case AksiAfinitasPair.belumTeman:
        return Text(
          'Berteman dulu untuk meminta Afinitas.',
          style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
        );
      case AksiAfinitasPair.sembunyi:
      case AksiAfinitasPair.tidakAda:
        return const SizedBox.shrink();
    }
  }

  Future<void> _konfirmasiAkhiri(PublicProfile p, AffinityEntry pair) async {
    final yakin = await showDialogHalus<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: K.sheetSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_T.rPanel),
        ),
        title: const Text('Akhiri hubungan?'),
        content: Text(
          'Afinitas ${pair.kind.label.toLowerCase()} dengan '
          '${p.displayName} akan berakhir. Permintaan baru bisa dikirim '
          'setelah 24 jam.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Akhiri', style: TextStyle(color: K.rose)),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;
    await _act(() => context.read<AppState>().cloud.endAffinity(pair.id));
  }

  Widget _barisStatus(
    String teks,
    Color warnaTeks,
    AffinityKind kind,
    List<Widget> aksi,
  ) => Row(
    children: [
      _T.lingkaranIkon(
        IkonRelasiAfinitas(kind, ukuran: _T.ikon),
        gayaAfinitas(kind).$1,
      ),
      const SizedBox(width: _T.gapIkon),
      Expanded(
        child: Text(
          teks,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _T.gaya(_T.label, warnaTeks, FontWeight.w600),
        ),
      ),
      const SizedBox(width: _T.gapIkon),
      ...aksi,
    ],
  );

  Widget _pilAksi(String label, Color latar, Color teks, VoidCallback? onTap) =>
      Material(
        color: latar,
        borderRadius: BorderRadius.circular(_T.rPil),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _T.gapIkon,
              vertical: _T.gap,
            ),
            child: Text(
              label,
              maxLines: 1,
              style: _T.gaya(_T.label, teks, FontWeight.w700),
            ),
          ),
        ),
      );

  /* ------------------------------------------------------------ aktivitas ---- */

  Widget _seksiAktivitas(PublicProfile p) {
    final activity = _activity;
    if (activity == null) {
      return _kosongAktivitas(
        KyoraIcons.history,
        'Aktivitas belum bisa dimuat',
      );
    }
    if (!activity.visible) {
      return _kosongAktivitas(
        KyoraIcons.lock,
        '${p.displayName} menyembunyikan aktivitasnya',
      );
    }
    final komentar = _tab == 1;
    final total = komentar ? activity.comments.length : activity.history.length;
    if (total == 0) {
      return _kosongAktivitas(
        komentar ? KyoraIcons.chatBubble : KyoraIcons.history,
        komentar ? 'Belum ada komentar' : 'Belum ada riwayat tontonan',
      );
    }
    return Column(
      children: [
        if (komentar)
          for (final c in activity.comments.take(_jumlah)) _kartuKomentar(c)
        else
          for (final h in activity.history.take(_jumlah)) _kartuRiwayat(h),
        if (total > _jumlah)
          Material(
            color: Colors.white.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(_T.rPil),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() => _jumlah += 10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: _T.gapIkon),
                child: Center(
                  child: Text(
                    'Tampilkan lebih banyak',
                    style: _T.gaya(_T.isi, K.accent, FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _kosongAktivitas(IconData ikon, String teks) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(
      vertical: 24,
      horizontal: _T.padKartu,
    ),
    decoration: BoxDecoration(
      gradient: _T.panel(K.accent),
      borderRadius: BorderRadius.circular(_T.rPanel),
    ),
    child: Column(
      children: [
        _T.lingkaranIkon(
          Icon(ikon, size: _T.ikon, color: K.muted),
          K.muted,
        ),
        const SizedBox(height: _T.gapIkon),
        Text(
          teks,
          textAlign: TextAlign.center,
          style: _T.gaya(_T.isi, K.muted, FontWeight.w500),
        ),
      ],
    ),
  );

  Widget _kartuPoster({
    required String poster,
    required String judul,
    required String lencana,
    required VoidCallback onTap,
    required List<Widget> isi,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: _T.gapSeksi),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(_T.rBaris),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(gradient: _T.tintNetral),
        child: InkWell(
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 84,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Poster(poster, label: judul),
                      if (lencana.isNotEmpty)
                        Positioned(
                          left: _T.gap,
                          bottom: _T.gap,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: _T.gap,
                              vertical: _T.gapKecil,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .62),
                              borderRadius: BorderRadius.circular(_T.rPil),
                            ),
                            child: Text(
                              lencana,
                              style: _T.gaya(
                                _T.kecil,
                                Colors.white,
                                FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: _T.gapIkon),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: _T.padKartu),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          judul,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _T.gaya(
                            _T.judul,
                            K.text,
                            FontWeight.w700,
                            tinggi: 1.25,
                          ),
                        ),
                        const SizedBox(height: _T.gapKecil),
                        ...isi,
                      ],
                    ),
                  ),
                ),
                const Center(
                  child: Icon(
                    KyoraIcons.chevronRight,
                    size: _T.ikon,
                    color: K.muted,
                  ),
                ),
                const SizedBox(width: _T.padKartu),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _kartuKomentar(ProfileComment c) {
    final meta = [
      if (c.isReply) 'Membalas',
      if (labelEpisodeProfil(c.episodeSlug).isNotEmpty)
        labelEpisodeProfil(c.episodeSlug),
      if (laluProfil(c.createdAt).isNotEmpty) laluProfil(c.createdAt),
    ].join(' • ');
    return _kartuPoster(
      poster: c.poster,
      judul: judulKomentarProfil(c),
      lencana: '',
      onTap: () => openEpisodeSlug(
        context,
        c.episodeSlug,
        animeSlug: c.animeSlug,
        animeTitle: c.animeTitle,
        komentarId: c.id.isEmpty ? null : c.id,
      ),
      isi: [
        Text(
          meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _T.gaya(_T.label, K.muted, FontWeight.w500),
        ),
        const SizedBox(height: _T.gap),
        Text(
          isiKomentarProfil(c.body),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: _T.gaya(
            _T.isi,
            K.text.withValues(alpha: .9),
            FontWeight.w400,
            tinggi: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _kartuRiwayat(WatchEntry h) {
    final judul = h.animeTitle.isNotEmpty
        ? h.animeTitle
        : h.animeSlug.replaceAll('-', ' ').isNotEmpty
        ? h.animeSlug.replaceAll('-', ' ')
        : h.episodeSlug;
    final persen = '${(h.progress * 100).toInt()}%';
    final episode = h.episodeTitle.isNotEmpty
        ? h.episodeTitle
        : labelEpisodeProfil(h.episodeSlug);
    final meta = [
      if (episode.isNotEmpty) episode,
      if (laluProfil(h.updatedAt).isNotEmpty) laluProfil(h.updatedAt),
    ].join(' • ');
    return _kartuPoster(
      poster: h.poster,
      judul: judul,
      lencana: h.durationMs > 0 ? persen : '',
      onTap: () => openEpisodeSlug(
        context,
        h.episodeSlug,
        animeSlug: h.animeSlug,
        animeTitle: h.animeTitle,
      ),
      isi: [
        Text(
          meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _T.gaya(_T.label, K.muted, FontWeight.w500),
        ),
        if (h.durationMs > 0) ...[
          const SizedBox(height: _T.gapIkon),
          ClipRRect(
            borderRadius: BorderRadius.circular(_T.rPil),
            child: LinearProgressIndicator(
              value: h.progress,
              minHeight: 4,
              backgroundColor: K.hairline,
              color: K.accent,
            ),
          ),
          const SizedBox(height: _T.gapKecil),
          Text(
            '$persen ditonton',
            style: _T.gaya(_T.kecil, K.muted, FontWeight.w500),
          ),
        ],
      ],
    );
  }
}

/// Satu momen masuk profil: fade + naik sekali untuk seluruh isi.
/// Bukan animasi per seksi; hormati matikan animasi dan mode ringan.
class _MasukProfil extends StatefulWidget {
  const _MasukProfil({required this.child});
  final Widget child;

  @override
  State<_MasukProfil> createState() => _MasukProfilState();
}

class _MasukProfilState extends State<_MasukProfil>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  );
  bool _jalan = false;
  late final CurvedAnimation _kurva = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_jalan) return;
    _jalan = true;
    if (MediaQuery.disableAnimationsOf(context) ||
        ModeRingan.aktifDi(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _kurva.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _kurva,
      child: SlideTransition(
        position: _kurva.drive(
          Tween(begin: const Offset(0, .010), end: Offset.zero),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Baris moderasi mute di profil publik — port blok mute
/// `UserProfileScreen.kt` Kotlin: status dimuat saat tampil, ketuk saat
/// terkunci mencabut mute, ketuk saat bebas membuka dialog durasi.
class _BarisMute extends StatefulWidget {
  const _BarisMute({required this.profile});
  final PublicProfile profile;
  @override
  State<_BarisMute> createState() => _BarisMuteState();
}

class _BarisMuteState extends State<_BarisMute> {
  MuteInfo? _status;
  bool _proses = false;

  @override
  void initState() {
    super.initState();
    _muatStatus();
  }

  Future<void> _muatStatus() async {
    try {
      final info = await context.read<AppState>().cloud.muteStatus(
        userId: widget.profile.id,
      );
      if (mounted) setState(() => _status = info.aktif ? info : null);
    } catch (_) {
      // Persis Kotlin: gagal memuat status tidak menampilkan galat,
      // baris tetap menawarkan mute.
    }
  }

  void _toast(String teks) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));

  Future<void> _cabut() async {
    setState(() => _proses = true);
    try {
      await context.read<AppState>().cloud.unmuteUser(widget.profile.id);
      if (!mounted) return;
      setState(() => _status = null);
      _toast('Mute ${widget.profile.displayName} dicabut');
    } catch (e) {
      if (mounted) {
        _toast(e is AppFailure ? e.message : 'Gagal mencabut mute');
      }
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  Future<void> _bukaDialog() async {
    final hasil = await showDialogHalus<(int, String, String)>(
      context: context,
      builder: (_) => _DialogMute(nama: widget.profile.displayName),
    );
    if (hasil == null || !mounted) return;
    final (durasi, satuan, alasan) = hasil;
    setState(() => _proses = true);
    try {
      final info = await context.read<AppState>().cloud.muteUser(
        userId: widget.profile.id,
        duration: durasi,
        unit: satuan,
        reason: alasan,
      );
      if (!mounted) return;
      setState(() => _status = info);
      _toast('${widget.profile.displayName} di-mute ($durasi $satuan)');
    } catch (e) {
      if (mounted) {
        _toast(e is AppFailure ? e.message : 'Gagal me-mute pengguna');
      }
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final terkunci = _status?.aktif ?? false;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(_T.rBaris),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _proses ? null : (terkunci ? _cabut : _bukaDialog),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _T.gap,
            vertical: _T.gapIkon,
          ),
          child: Row(
            children: [
              _T.lingkaranIkon(
                const Icon(KyoraIcons.lock, color: K.rose, size: _T.ikon),
                K.rose,
              ),
              const SizedBox(width: _T.gapIkon),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      terkunci ? 'Buka Mute Akun' : 'Mute Akun',
                      style: _T.gaya(_T.isi, K.text, FontWeight.w700),
                    ),
                    const SizedBox(height: _T.gapKecil),
                    Text(
                      terkunci
                          ? 'Terkunci · sisa ${_status!.formatSisa()}'
                                '${_status!.reason.isNotEmpty ? ' · ${_status!.reason}' : ''}'
                          : 'Kunci komentar, chat pribadi, chat global & lainnya',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _T.gaya(_T.label, K.muted, FontWeight.w500),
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

/// Dialog durasi mute — port `DialogMutePengguna` Kotlin: pilihan cepat
/// 10m/1 Jam/1 Hari/7 Hari, durasi custom + satuan menit/jam/hari,
/// alasan opsional ≤200 karakter.
class _DialogMute extends StatefulWidget {
  const _DialogMute({required this.nama});
  final String nama;
  @override
  State<_DialogMute> createState() => _DialogMuteState();
}

class _DialogMuteState extends State<_DialogMute> {
  final _durasi = TextEditingController(text: '10');
  final _alasan = TextEditingController();
  String _satuan = 'menit';

  @override
  void dispose() {
    _durasi.dispose();
    _alasan.dispose();
    super.dispose();
  }

  int get _jumlah => int.tryParse(_durasi.text) ?? 0;
  bool get _valid => durasiMuteValid(_jumlah, _satuan);

  Widget _pil(String label, bool aktif, VoidCallback onTap, Color warna) =>
      Expanded(
        child: Material(
          color: aktif
              ? warna.withValues(alpha: _T.tintIkon)
              : Colors.white.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(_T.rPil),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: _T.gap),
              alignment: Alignment.center,
              child: Text(
                label,
                style: _T.gaya(
                  _T.label,
                  aktif ? K.text : K.muted,
                  FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.sheetSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_T.rPanel),
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        _T.padKartu,
        _T.padKartu,
        _T.padKartu,
        _T.gapSeksi,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _T.lingkaranIkon(
                const Icon(KyoraIcons.lock, color: K.rose, size: _T.ikon),
                K.rose,
              ),
              const SizedBox(width: _T.gapIkon),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mute ${widget.nama}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _T.gaya(_T.judul, K.text, FontWeight.w900),
                    ),
                    const SizedBox(height: _T.gapKecil),
                    Text(
                      'Kunci komentar, chat pribadi, chat global & lainnya',
                      style: _T.gaya(_T.label, K.muted, FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: _T.gapSeksi),
          Row(
            children: [
              for (final (label, nilai, satuan) in const [
                ('10m', '10', 'menit'),
                ('1 Jam', '1', 'jam'),
                ('1 Hari', '1', 'hari'),
                ('7 Hari', '7', 'hari'),
              ]) ...[
                _pil(
                  label,
                  _durasi.text == nilai && _satuan == satuan,
                  () => setState(() {
                    _durasi.text = nilai;
                    _satuan = satuan;
                  }),
                  K.rose,
                ),
                if (label != '7 Hari') const SizedBox(width: _T.gap),
              ],
            ],
          ),
          const SizedBox(height: _T.gapSeksi),
          TextField(
            controller: _durasi,
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final bersih = v.replaceAll(RegExp(r'[^0-9]'), '');
              final potong = bersih.length > 5
                  ? bersih.substring(0, 5)
                  : bersih;
              if (potong != v) {
                _durasi.value = TextEditingValue(
                  text: potong,
                  selection: TextSelection.collapsed(offset: potong.length),
                );
              }
              setState(() {});
            },
            decoration: InputDecoration(labelText: 'Durasi ($_satuan)'),
          ),
          const SizedBox(height: _T.gapSeksi),
          Row(
            children: [
              for (final (kode, label) in const [
                ('menit', 'Menit'),
                ('jam', 'Jam'),
                ('hari', 'Hari'),
              ]) ...[
                _pil(
                  label,
                  _satuan == kode,
                  () => setState(() => _satuan = kode),
                  K.accent,
                ),
                if (kode != 'hari') const SizedBox(width: _T.gap),
              ],
            ],
          ),
          const SizedBox(height: _T.gapSeksi),
          TextField(
            controller: _alasan,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Alasan (opsional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: _T.gapSeksi),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Batal', style: TextStyle(color: K.muted)),
              ),
              const SizedBox(width: _T.gap),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: K.rose,
                  disabledBackgroundColor: K.rose.withValues(alpha: .35),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(_T.rPil),
                  ),
                ),
                onPressed: _valid
                    ? () => Navigator.pop(context, (
                        _jumlah,
                        _satuan,
                        _alasan.text,
                      ))
                    : null,
                child: Text(
                  'Kunci (Mute)',
                  style: _T.gaya(_T.isi, Colors.white, FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
