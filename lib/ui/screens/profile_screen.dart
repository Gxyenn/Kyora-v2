import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/mode_sheet.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/clan_badge.dart';
import '../widgets/level.dart';
import '../widgets/profile_backdrop.dart';
import 'detail_screen.dart';
import 'feedback_screen.dart';
import 'downloads_screen.dart';
import 'panel_trx_screen.dart';
import 'system_screen.dart';
import 'onboarding_screen.dart';
import 'profile_settings_screen.dart';
import 'settings_screen.dart';
import 'watch_screen.dart';
import '../kyora_icons.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import '../widgets/warna_nama.dart';

/// Profil (redesign ui-konsisten): header blok warna banner + scrim
/// §2.3, avatar menumpang tepi banner tanpa ter-clip (§7.6), statistik
/// bermakna tabular, dan SEMUA menu daftar kartu §8
/// ([KyoraListGroup]/[KyoraListRow]: grup label 11.5 muted, kartu
/// surface1 radius 18, baris min 56 padding 16x12, ikon 20, judul 14
/// SemiBold, subjudul muted maks 2 baris, satu trailing, divider
/// sejajar judul, antargrup 16, maks lebar 600 di tengah).

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  StateSetter? _perbaruiDialogInput;
  bool _syncing = false;
  bool _cacheCleared = false;

  Future<void> _sync() async {
    setState(() => _syncing = true);
    await context.read<AppState>().sync();
    if (!mounted) return;
    setState(() => _syncing = false);
    final app = context.read<AppState>();
    tampilkanToastKyora(
      context,
      app.syncError ?? 'Koleksi dan riwayat sudah diperbarui.',
      ikon: app.syncError == null
          ? KyoraIcons.checkCircle
          : KyoraIcons.cloudOff,
      warna: app.syncError == null ? K.success : K.warning,
    );
  }

  Future<void> _pilihModeKonten() async {
    final app = context.read<AppState>();
    final pilih = await pilihMode(context, app.contentMode);
    if (pilih != null) await app.setContentMode(pilih);
  }

  void _openSettings() => openPage(context, const SettingsScreen());

  /// Sheet informasi aplikasi — port `AppInfoSheet` Kotlin: baris info,
  /// tautan sosial pemilik dari remote config ("Ikuti Kyora", hanya bila
  /// diisi), dan catatan hukum singkat.
  void _showAppInfo() {
    final social = context.read<AppState>().remoteConfig?.social;
    showKyoraSheet<void>(
      context,
      tinggiMaks: 0.8,
      builder: (sheetCtx) {
        const rows = [
          (KyoraIcons.info, 'Versi', AppConfig.appVersion),
          (KyoraIcons.person, 'Pengembang', 'Gxyenn'),
          (KyoraIcons.accountCircle, 'Masuk dengan', 'Akun Google'),
          (KyoraIcons.bookmark, 'Koleksi', 'Tersimpan di akunmu'),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KyoraSheetHeader(
              judul: 'Tentang Kyora',
              subjudul: 'Nonton dan baca di Android',
              ikon: KyoraIcons.info,
              onClose: () => Navigator.pop(sheetCtx),
            ),
            KyoraListGroup(
              baris: [
                for (final r in rows)
                  KyoraListRow(
                    judul: r.$2,
                    ikon: r.$1,
                    jenis: KyoraJenisBaris.info,
                    nilai: r.$3,
                  ),
              ],
            ),
            if (social != null && !social.isEmpty)
              KyoraListGroup(
                label: 'Ikuti Kyora',
                baris: [
                  for (final tautan in social.entries)
                    KyoraListRow(
                      judul: tautan.title,
                      ikon: KyoraIcons.openInNew,
                      onTap: () => SystemControls.openUrl(tautan.url),
                    ),
                ],
              ),
            Text(
              'Seluruh video dialirkan langsung ke aplikasi. Aplikasi ini tidak menyimpan atau meng-host konten apa pun.',
              style: KyoraTeks.caption,
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmSignOut() async {
    final app = context.read<AppState>();
    if (app.busy) return;
    final confirmed = await showKyoraDialog<bool>(
      context,
      judul: 'Keluar dari akun?',
      isi:
          'Koleksi dan riwayatmu tetap tersimpan di akun, jadi tidak ada yang hilang. Untuk kembali, kamu perlu masuk lagi dengan Google.',
      labelKonfirmasi: 'Keluar',
      bahaya: true,
    );
    if (confirmed == true) await app.signOut();
  }

  Future<void> _editHandle() async {
    final app = context.read<AppState>();
    await _dialogInput(
      judul: 'Atur @username',
      awal: app.user?.handle ?? '',
      label: 'Username tanpa @',
      bantuan:
          '3–20 karakter huruf kecil (a–z) dan angka. Ganti maks 1×/7 hari.',
      maks: 20,
      onSimpan: app.setHandle,
    );
  }

  Future<void> _dialogInput({
    required String judul,
    required String awal,
    required String label,
    required String bantuan,
    required int maks,
    int baris = 1,
    required Future<void> Function(String) onSimpan,
  }) async {
    final text = TextEditingController(text: awal);
    String? error;
    var saving = false;
    await showKyoraDialog<void>(
      context,
      judul: judul,
      anak: StatefulBuilder(
        builder: (context, update) {
          // Simpan dijalankan tombol konfirmasi Kyora; galat tampil di
          // kolom lewat update yang didaftarkan di sini.
          _perbaruiDialogInput = update;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KyoraKolom(
                controller: text,
                label: label,
                maxLength: maks,
                minLines: baris,
                maxLines: baris,
                autofocus: true,
                galat: error,
              ),
              const SizedBox(height: 8),
              Text(bantuan, style: KyoraTeks.caption),
            ],
          );
        },
      ),
      labelKonfirmasi: 'Simpan',
      onKonfirmasi: () async {
        if (saving) return;
        saving = true;
        error = null;
        _perbaruiDialogInput?.call(() {});
        try {
          await onSimpan(text.text);
          if (mounted) Navigator.of(context).pop();
        } catch (e) {
          error = friendlyError(e);
          saving = false;
          _perbaruiDialogInput?.call(() {});
        }
      },
    );
    await Future<void>.delayed(K.motion);
    text.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final xp = app.userXp;
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final isStaff =
        user != null && (user.isAdmin || user.isDeveloper || user.isOwner);
    return ListView(
      key: const PageStorageKey('profile'),
      restorationId: 'profile',
      padding: EdgeInsets.fromLTRB(
        pad,
        12,
        pad,
        28 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            // Maks lebar pengaturan/form §4: 600, di tengah.
            constraints: const BoxConstraints(maxWidth: K.lebarMaksPengaturan),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (user == null) ...[
                  Semantics(
                    header: true,
                    child: Text('Profil', style: KyoraTeks.headline),
                  ),
                  const SizedBox(height: 16),
                ],
                if (user != null) ...[
                  _IdentityCard(
                    user: user,
                    xp: xp,
                    bookmarkCount: app.bookmarksMode.length,
                    watchedCount: app.historyMode
                        .map((e) => e.animeSlug)
                        .toSet()
                        .length,
                    completedCount: app.historyMode
                        .where((e) => e.completed)
                        .length,
                    onAturHandle: _editHandle,
                    onOpenBookmarks: () =>
                        openPage(context, const CollectionScreen()),
                    onOpenHistory: () => openPage(
                      context,
                      const CollectionScreen(history: true),
                    ),
                    onGantiMode: _pilihModeKonten,
                    onEditProfil: () =>
                        openPage(context, const ProfileSettingsScreen()),
                    onOpenSettings: _openSettings,
                  ),
                  if (xp != null) ...[
                    const SizedBox(height: 12),
                    KartuLevel(xp: user.isDeveloper ? xpEternal : xp),
                  ],
                  const SizedBox(height: 16),
                ],
                // Menu berkelompok menurut maksudnya — aktivitas,
                // pengelolaan staf, aplikasi — daftar kartu §8.
                // Keluar = destruktif, grup sendiri paling bawah.
                KyoraListGroup(
                  label: 'Aktivitas',
                  baris: [
                    KyoraListRow(
                      judul: 'Unduhan',
                      ikon: KyoraIcons.download,
                      onTap: () => openPage(context, const DownloadsScreen()),
                    ),
                    if (user != null)
                      KyoraListRow(
                        judul: _syncing ? 'Menyinkronkan…' : 'Sinkron akun',
                        subjudul:
                            app.syncError ?? 'Tarik ulang koleksi & riwayat',
                        ikon: KyoraIcons.refresh,
                        jenis: KyoraJenisBaris.aksi,
                        trailing: _syncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : null,
                        onTap: _syncing ? null : _sync,
                      ),
                  ],
                ),
                if (user != null && (AppConfig.isOwner(user.email) || isStaff))
                  KyoraListGroup(
                    label: 'Pengelolaan',
                    baris: [
                      if (AppConfig.isOwner(user.email))
                        KyoraListRow(
                          judul: 'Panel Transaksi',
                          subjudul: 'Verifikasi & monitoring Premium',
                          ikon: KyoraIcons.verified,
                          onTap: () =>
                              openPage(context, const PanelTrxScreen()),
                        ),
                      if (isStaff)
                        KyoraListRow(
                          judul: 'Masukan pengguna',
                          subjudul: 'Kotak masuk saran & laporan bug',
                          ikon: KyoraIcons.campaign,
                          onTap: () => openPage(context, const SystemScreen()),
                        ),
                    ],
                  ),
                KyoraListGroup(
                  label: 'Aplikasi',
                  baris: [
                    KyoraListRow(
                      judul: _cacheCleared ? 'Cache bersih' : 'Bersihkan cache',
                      ikon: KyoraIcons.deleteSweep,
                      jenis: KyoraJenisBaris.aksi,
                      onTap: () async {
                        await app.catalog.clearCache();
                        if (!context.mounted) return;
                        setState(() => _cacheCleared = true);
                        tampilkanToastKyora(
                          context,
                          'Cache katalog sudah dibersihkan.',
                          ikon: KyoraIcons.checkCircle,
                          warna: K.success,
                        );
                      },
                    ),
                    KyoraListRow(
                      judul: 'Kirim masukan',
                      ikon: KyoraIcons.send,
                      onTap: () => openPage(context, const FeedbackScreen()),
                    ),
                    KyoraListRow(
                      judul: 'Kebijakan privasi',
                      ikon: KyoraIcons.lock,
                      onTap: () => showPrivacySheet(context),
                    ),
                    KyoraListRow(
                      judul: 'Tentang aplikasi',
                      subjudul: 'Versi ${AppConfig.appVersion}',
                      ikon: KyoraIcons.info,
                      onTap: _showAppInfo,
                    ),
                  ],
                ),
                if (user != null)
                  KyoraListGroup(
                    jarakBawah: 0,
                    baris: [
                      KyoraListRow(
                        judul: 'Keluar',
                        ikon: KyoraIcons.logout,
                        jenis: KyoraJenisBaris.merusak,
                        onTap: _confirmSignOut,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Tombol ikon di atas banner: putih di atas mediaScrim 60% (§2.3),
/// target 40, ikon 20.
class _PilKaca extends StatelessWidget {
  const _PilKaca({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: tooltip,
    child: KyoraClickable(
      tight: true,
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusPil),
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: K.mediaScrim,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    ),
  );
}

/// Kartu identitas utama: banner blok warna (gambar user di bawah
/// scrim gradien ≥60% di zona bawah, §2.3), avatar menumpang tepi
/// bawah banner tanpa ter-clip bingkainya (§7.6), nama/handle/lencana,
/// bio, statistik bermakna (tabular), lalu tombol utama Edit profil +
/// sekunder Pengaturan (§7.1, satu utama per area).
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.user,
    required this.xp,
    required this.bookmarkCount,
    required this.watchedCount,
    required this.completedCount,
    required this.onAturHandle,
    required this.onOpenBookmarks,
    required this.onOpenHistory,
    required this.onGantiMode,
    required this.onEditProfil,
    required this.onOpenSettings,
  });

  final UserProfile user;
  final int? xp;
  final int bookmarkCount;
  final int watchedCount;
  final int completedCount;
  final VoidCallback onAturHandle;
  final VoidCallback onOpenBookmarks;
  final VoidCallback onOpenHistory;
  final VoidCallback onGantiMode;
  final VoidCallback onEditProfil;
  final VoidCallback onOpenSettings;

  String _teksBergabung(int epochMs) {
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
    final tgl = DateTime.fromMillisecondsSinceEpoch(epochMs);
    return 'Bergabung ${tgl.day} ${bulan[tgl.month - 1]} ${tgl.year}';
  }

  @override
  Widget build(BuildContext context) {
    final warnaLencana = warnaCentang(
      developer: user.isDeveloper,
      admin: user.isAdmin,
      premium: user.isPremium,
      tag: user.tag,
      devTagStyle: user.devTagStyle,
      adminTagStyle: user.adminTagStyle,
    );

    return KyoraSurface(
      level: KyoraSurfaceLevel.surface1,
      borderRadius: BorderRadius.circular(K.radiusKartu),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          // Banner 176 + avatar 96 menumpang 48 ke bawah; Stack tidak
          // memotong (clip none) supaya bingkai avatar utuh.
          SizedBox(
            height: 176 + 48,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 176,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(K.radiusKartu),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ProfileBackdrop(
                          url: user.background,
                          blur: user.backgroundBlur,
                          type: user.backgroundType,
                          scale: user.backgroundScale,
                          shiftX: user.backgroundShiftX,
                          shiftY: user.backgroundShiftY,
                          radius: 0,
                        ),
                        // Scrim §2.3/§7.6: gradien hitam mencapai 60%
                        // (mediaScrim) di zona bawah tempat avatar duduk.
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [0.45, 1],
                              colors: [Colors.transparent, K.mediaScrim],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: _PilKaca(
                    tooltip: 'Ganti mode',
                    icon: KyoraIcons.tukar,
                    onTap: onGantiMode,
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FramedAvatar(
                    url: user.avatar,
                    size: 96,
                    frameId: user.avatarFrame,
                    badgeColor: warnaLencana,
                    userId: user.id,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: NamaWarna(
                    user.name,
                    id: idWarnaNama(user.avatarFrame),
                    cadangan: K.textPrimary,
                    ukuran: 22,
                    fontWeight: FontWeight.w800,
                    textAlign: TextAlign.center,
                  ),
                ),
                if (warnaLencana != null) ...[
                  const SizedBox(width: 6),
                  CentangUser(
                    warna: warnaLencana,
                    ukuran: 19,
                    bingkai: bingkaiCentangUntuk(
                      developer: user.isDeveloper,
                      admin: user.isAdmin,
                      tag: user.tag,
                      devTagStyle: user.devTagStyle,
                      adminTagStyle: user.adminTagStyle,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(K.radiusPil),
                  onTap: onAturHandle,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Text(
                      user.handle.isNotEmpty
                          ? '@${user.handle}'
                          : 'Atur @username',
                      style: TextStyle(
                        color: user.handle.isEmpty ? K.accentText : K.textMuted,
                        fontSize: 12.5,
                        fontWeight: user.handle.isEmpty
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                if (user.publicId.isNotEmpty)
                  InkWell(
                    borderRadius: BorderRadius.circular(K.radiusPil),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: user.publicId));
                      tampilkanToastKyora(
                        context,
                        'ID #${user.publicId} disalin.',
                        ikon: KyoraIcons.contentCopy,
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Text(
                        '· #${user.publicId}',
                        style: TextStyle(
                          color: K.textMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          fontFeatures: KyoraTeks.fiturAngkaTabular,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LencanaPeranUser(
                developer: user.isDeveloper,
                admin: user.isAdmin,
                tag: user.tag,
                devTagStyle: user.devTagStyle,
                adminTagStyle: user.adminTagStyle,
                fontSize: 11,
                tampilkanSemua: true,
              ),
              LencanaClanUser(user.id),
            ],
          ),
          if (user.bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                user.bio,
                textAlign: TextAlign.center,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: KyoraTeks.bodyKecil.copyWith(
                  color: K.textPrimary,
                  height: 18 / 13,
                ),
              ),
            ),
          ],
          if (user.createdAt > 0) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(KyoraIcons.calendarMonth, size: 14, color: K.textMuted),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _teksBergabung(user.createdAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KyoraTeks.caption,
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Statistik bermakna saja, dipisah divider (bukan kartu di
          // dalam kartu §1.1); angka tabular §5.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _AngkaRingkas(
                      nilai: '$bookmarkCount',
                      label: 'Bookmark',
                      onTap: onOpenBookmarks,
                    ),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: K.divider),
                  Expanded(
                    child: _AngkaRingkas(
                      nilai: '$watchedCount',
                      label: 'Riwayat',
                      onTap: onOpenHistory,
                    ),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: K.divider),
                  Expanded(
                    child: _AngkaRingkas(
                      nilai: '$completedCount',
                      label: 'Selesai',
                      onTap: onOpenHistory,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: KyoraTombol(
                    label: 'Edit profil',
                    ikon: KyoraIcons.edit,
                    lebarPenuh: true,
                    onTap: onEditProfil,
                  ),
                ),
                Expanded(
                  child: KyoraTombol(
                    label: 'Pengaturan',
                    ikon: KyoraIcons.settings,
                    jenis: KyoraJenisTombol.sekunder,
                    lebarPenuh: true,
                    onTap: onOpenSettings,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AngkaRingkas extends StatelessWidget {
  const _AngkaRingkas({
    required this.nilai,
    required this.label,
    required this.onTap,
  });
  final String nilai;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label $nilai',
    child: KyoraClickable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.radiusBaris),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              nilai,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: K.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                fontFeatures: KyoraTeks.fiturAngkaTabular,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: K.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Kerangka muat profil: geometri sama dengan kartu identitas asli
/// (banner 176, avatar 96 menumpang, nama, handle, statistik) + grup
/// daftar §8 (label, kartu radius 18, baris 56 ikon 20), supaya isi
/// tidak melompat saat data tiba.
class ProfilSkeleton extends StatelessWidget {
  const ProfilSkeleton({super.key, this.barisMenu = 3});
  final int barisMenu;

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: K.lebarMaksPengaturan),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KyoraSurface(
                  level: KyoraSurfaceLevel.surface1,
                  borderRadius: BorderRadius.circular(K.radiusKartu),
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 176 + 48,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: 176,
                              child: Skeleton(height: 176, radius: 0),
                            ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  color: K.backgroundMiddle,
                                  shape: BoxShape.circle,
                                ),
                                padding: const EdgeInsets.all(4),
                                child: const Skeleton(height: 88, radius: 44),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Skeleton(height: 24, width: 160, radius: 8),
                      const SizedBox(height: 10),
                      const Skeleton(height: 14, width: 110, radius: 7),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        child: Row(
                          children: [
                            for (var i = 0; i < 3; i++) ...[
                              if (i > 0) const SizedBox(width: 16),
                              const Expanded(child: _AngkaSkeleton()),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Skeleton(height: 14, width: 72, radius: 6),
                  ),
                ),
                KyoraSurface(
                  level: KyoraSurfaceLevel.surface1,
                  borderRadius: BorderRadius.circular(K.radiusBaris),
                  child: Column(
                    children: [
                      for (var i = 0; i < barisMenu; i++) ...[
                        if (i > 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 48),
                            child: Divider(
                              height: 1,
                              thickness: 1,
                              color: K.divider,
                            ),
                          ),
                        const SizedBox(
                          height: 56,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Skeleton(height: 20, width: 20, radius: 6),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Skeleton(
                                        height: 14,
                                        width: 130,
                                        radius: 6,
                                      ),
                                      SizedBox(height: 6),
                                      Skeleton(
                                        height: 12,
                                        width: 180,
                                        radius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AngkaSkeleton extends StatelessWidget {
  const _AngkaSkeleton();
  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Skeleton(height: 20, width: 36, radius: 6),
      SizedBox(height: 6),
      Skeleton(height: 11, width: 56, radius: 5),
    ],
  );
}

/// Tab **Koleksi** — Bookmark dan Riwayat disatukan, port `LibraryScreen`
/// Kotlin: judul "Library", tab segmented Bookmark/History, riwayat satu
/// kartu per anime (wakilnya episode lanjut), tahan-lama membuka popup
/// Pilih/Hapus, mode pilih dengan bar bawah. Saat tampil, koleksi
/// ditarik dari server dulu (lokal tetap tampil selama menunggu).
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({
    super.key,
    this.history = false,
    this.embedded = false,
  });
  final bool history;
  final bool embedded;

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen>
    with RestorationMixin {
  // Tab Library direstorasi (libraryTab rememberSaveable Kotlin).
  late final RestorableBool _historyR = RestorableBool(widget.history);
  bool get _history => _historyR.value;
  set _history(bool v) => _historyR.value = v;

  @override
  String? get restorationId =>
      widget.embedded ? 'library' : 'collection-pushed';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_historyR, 'history');
  }

  @override
  void dispose() {
    _historyR.dispose();
    super.dispose();
  }

  String? _opening;
  bool _memuatAwal = true;
  bool _selecting = false;
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await context.read<AppState>().sync(lengkapiBookmark: true);
      if (mounted) setState(() => _memuatAwal = false);
    });
  }

  void _exitSelection() {
    if (!_selecting && _selected.isEmpty) return;
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _toggleSelected(String animeSlug) {
    setState(() {
      if (!_selected.add(animeSlug)) _selected.remove(animeSlug);
      if (_selected.isEmpty) _selecting = false;
    });
  }

  Future<void> _openHistory(WatchEntry entry) async {
    if (_opening != null) return;
    setState(() => _opening = entry.episodeSlug);
    try {
      final detail = await context.read<AppState>().catalog.detail(
        entry.animeSlug,
      );
      if (!mounted) return;
      final episode = detail.episodes
          .where((e) => e.slug == entry.episodeSlug)
          .firstOrNull;
      if (episode == null) {
        message(context, 'Episode ini sudah tidak tersedia di katalog.');
        return;
      }
      await openPage(
        context,
        WatchScreen(detail: detail, initialEpisode: episode),
      );
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  /// Konfirmasi hapus riwayat (satu anime atau terpilih). Level/XP tidak
  /// ikut terhapus.
  Future<bool> _confirmHapus(String judul, String isi) async {
    final hasil = await showKyoraDialog<bool>(
      context,
      judul: judul,
      isi: isi,
      labelBatal: 'Batal',
      labelKonfirmasi: 'Hapus',
      bahaya: true,
      ikon: KyoraIcons.deleteSweep,
    );
    return hasil == true;
  }

  Future<void> _deleteGroup(HistoryGroup grup) async {
    final app = context.read<AppState>();
    final kata = app.appModeLabel.toLowerCase();
    final yes = await _confirmHapus(
      'Hapus $kata ini dari riwayat?',
      'Riwayat “${grup.lanjut.animeTitle}” dihapus dari Library dan tab '
          'Riwayat di Aktivitas profilmu. Level dan XP tetap sama.',
    );
    if (!yes || !mounted) return;
    await app.deleteHistoryAnime(grup.animeSlug);
  }

  Future<void> _deleteSelected() async {
    final app = context.read<AppState>();
    final yes = await _confirmHapus(
      'Hapus ${_selected.length} riwayat?',
      'Riwayat terpilih dihapus dari Library dan Aktivitas profilmu. '
          'Level dan XP tetap sama.',
    );
    if (!yes || !mounted) return;
    await app.deleteHistoryAnimes({..._selected});
    if (mounted) _exitSelection();
  }

  /// Popup tahan-lama pada baris riwayat: pilih beberapa, atau hapus
  /// yang ini. Popup modal fondasi, baris aksi bersama.
  Future<void> _popupAksi(HistoryGroup grup) async {
    final hasil = await showKyoraDialog<String>(
      context,
      judul: grup.lanjut.animeTitle,
      labelBatal: null,
      anak: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KyoraBarisAksi(
            ikon: KyoraIcons.checkCircle,
            judul: 'Pilih',
            onTap: () => Navigator.pop(context, 'pilih'),
          ),
          const SizedBox(height: 8),
          KyoraBarisAksi(
            ikon: KyoraIcons.deleteSweep,
            judul: 'Hapus riwayat ini',
            bahaya: true,
            onTap: () => Navigator.pop(context, 'hapus'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (hasil == 'pilih') {
      setState(() {
        _selecting = true;
        _selected
          ..clear()
          ..add(grup.animeSlug);
      });
    } else if (hasil == 'hapus') {
      await _deleteGroup(grup);
    }
  }

  Widget _keadaanKosong(AppState app, {required bool bookmark}) {
    if (_memuatAwal || app.koleksiSyncing) {
      // Memuat: kerangka baris §8 segeometri daftar.
      return ListView(
        padding: EdgeInsets.symmetric(
          horizontal: K.paddingLayar(MediaQuery.sizeOf(context).width),
        ),
        children: [
          for (var i = 0; i < 5; i++) ...[
            KyoraSkeleton(height: 80, radius: K.radiusBaris),
            const SizedBox(height: 8),
          ],
        ],
      );
    }
    if (app.syncError != null) {
      return StatusPanel(
        title: 'Belum bisa memuat',
        subtitle: 'Periksa internetmu, lalu coba lagi.',
        icon: KyoraIcons.cloudOff,
        onRetry: () => context.read<AppState>().sync(lengkapiBookmark: true),
      );
    }
    return bookmark
        ? StatusPanel(
            title: 'Belum ada bookmark',
            subtitle:
                'Tandai ${app.appModeLabel.toLowerCase()} dengan tombol '
                'Simpan di halaman detail.',
            icon: KyoraIcons.bookmarkBorder,
          )
        : StatusPanel(
            title: 'Belum ada riwayat',
            subtitle: '${app.appModeLabel} yang kamu tonton tampil di sini.',
            icon: KyoraIcons.history,
          );
  }

  /// Satu bookmark = baris §8: poster 40×56, judul, meta ringkas
  /// (episode/status/skor/genre), chevron. Sinopsis ada di detail.
  KyoraListRow _barisBookmark(Anime anime) {
    final eps = anime.totalEpisodes.trim().isNotEmpty
        ? anime.totalEpisodes.trim()
        : episodeBadgeText(anime.episode);
    final meta = [
      if (eps != null && eps.isNotEmpty)
        eps.toLowerCase().contains('eps') ? eps : '$eps Eps',
      if (anime.status.trim().isNotEmpty) anime.status.trim(),
      if (anime.score.trim().isNotEmpty) 'Skor ${formatScore(anime.score)}',
      ...anime.genres.take(2),
    ].join(' · ');
    return KyoraListRow(
      judul: judul(anime),
      subjudul: meta.isEmpty ? null : meta,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(K.radiusPoster),
        child: Poster(anime.poster, width: 40, height: 56, label: judul(anime)),
      ),
      leadingLebar: 40,
      jenis: KyoraJenisBaris.navigasi,
      onTap: () => openPage(context, DetailScreen(slug: anime.slug)),
    );
  }

  /// Satu riwayat = baris §8: poster 40×56, episode lanjut, persen
  /// tabular + cincin progres/putar di trailing, terpilih accentTint
  /// + centang saat mode pilih. Tahan lama membuka popup aksi.
  KyoraListRow _barisRiwayat(HistoryGroup grup) {
    final entry = grup.lanjut;
    final persen = (entry.progress * 100).toInt();
    final membuka = _opening == entry.episodeSlug;
    final selected = _selected.contains(grup.animeSlug);
    return KyoraListRow(
      judul: entry.animeTitle,
      subjudul: entry.episodeTitle,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(K.radiusPoster),
        child: entry.poster.isEmpty
            ? Container(
                width: 40,
                height: 56,
                color: K.surface2,
                child: Icon(
                  KyoraIcons.brokenImage,
                  size: 18,
                  color: K.accentText,
                ),
              )
            : Poster(
                entry.poster,
                width: 40,
                height: 56,
                label: entry.animeTitle,
              ),
      ),
      leadingLebar: 40,
      jenis: KyoraJenisBaris.aksi,
      terpilih: _selecting && selected,
      onTap: membuka && !_selecting
          ? null
          : () => _selecting
                ? _toggleSelected(grup.animeSlug)
                : _openHistory(entry),
      onLongPress: () {
        HapticFeedback.heavyImpact();
        if (_selecting) {
          setState(() => _selected.add(grup.animeSlug));
        } else {
          _popupAksi(grup);
        }
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$persen% ditonton',
            maxLines: 1,
            style: KyoraTeks.caption.copyWith(
              fontSize: 11,
              fontFeatures: KyoraTeks.fiturAngkaTabular,
            ),
          ),
          const SizedBox(width: 8),
          if (_selecting)
            Icon(
              selected ? KyoraIcons.checkCircle : KyoraIcons.bookmarkBorder,
              size: 24,
              color: selected ? K.accentText : K.textMuted,
            )
          else
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: K.surface2,
                shape: BoxShape.circle,
              ),
              child: membuka
                  ? Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: K.accentText,
                        ),
                      ),
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(
                            value: entry.progress.clamp(0, 1),
                            strokeWidth: 3,
                            color: K.accent,
                            backgroundColor: K.surface3,
                          ),
                        ),
                        Icon(
                          KyoraIcons.playArrow,
                          size: 18,
                          color: K.accentText,
                          semanticLabel: 'Lanjutkan',
                        ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }

  /// Bar mode pilih permukaan bar: jumlah, pilih semua, batal, hapus.
  /// Membungkus di layar sempit/font besar, tidak terpotong.
  Widget _barPilih(int totalGrup) => KyoraSurface(
    level: KyoraSurfaceLevel.bar,
    borderRadius: BorderRadius.circular(K.radiusKartu),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${_selected.length} terpilih',
          maxLines: 1,
          style: KyoraTeks.judulBaris.copyWith(
            fontFeatures: KyoraTeks.fiturAngkaTabular,
          ),
        ),
        KyoraTombol(
          label: _selected.length == totalGrup
              ? 'Batal pilih semua'
              : 'Pilih semua',
          jenis: KyoraJenisTombol.teks,
          onTap: () {
            setState(() {
              if (_selected.length == totalGrup) {
                _selected.clear();
                _selecting = false;
              } else {
                _selected
                  ..clear()
                  ..addAll(
                    context.read<AppState>().historyByAnime.map(
                      (g) => g.animeSlug,
                    ),
                  );
              }
            });
          },
        ),
        KyoraTombol(
          label: 'Batal',
          jenis: KyoraJenisTombol.sekunder,
          onTap: _exitSelection,
        ),
        KyoraTombol(
          label: 'Hapus',
          jenis: KyoraJenisTombol.bahaya,
          onTap: _selected.isEmpty ? null : _deleteSelected,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = K.paddingLayar(MediaQuery.sizeOf(context).width);
    final ruangBawah = MediaQuery.paddingOf(context).bottom;
    final groups = app.historyByAnime;
    final items = app.bookmarksMode;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 10),
                child: Row(
                  children: [
                    if (!widget.embedded) ...[
                      KyoraTombolIkon(
                        ikon: KyoraIcons.arrowBack,
                        label: 'Kembali',
                        ukuran: 44,
                        ukuranIkon: 20,
                        onTap: () => Navigator.maybePop(context),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        'Library',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KyoraTeks.headline,
                      ),
                    ),
                  ],
                ),
              ),
              // Tab dalam §9: trek surface1, terpilih surface3, label saja.
              KyoraTabDalam(
                label: const ['Bookmark', 'History'],
                terpilih: _history ? 1 : 0,
                onPilih: (i) {
                  if (i == 0) _exitSelection();
                  setState(() => _history = i == 1);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        Expanded(
          child: !_history
              ? (items.isEmpty
                    ? _keadaanKosong(app, bookmark: true)
                    : ListView(
                        restorationId: widget.embedded
                            ? 'library-bookmark'
                            : null,
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          0,
                          pad,
                          ruangBawah + 16,
                        ),
                        children: [
                          KyoraListGroup(
                            jarakBawah: 0,
                            baris: [
                              for (final anime in items) _barisBookmark(anime),
                            ],
                          ),
                        ],
                      ))
              : (groups.isEmpty
                    ? _keadaanKosong(app, bookmark: false)
                    : Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding: EdgeInsets.fromLTRB(
                                pad,
                                0,
                                pad,
                                _selecting ? 12 : ruangBawah + 16,
                              ),
                              children: [
                                KyoraListGroup(
                                  jarakBawah: 0,
                                  baris: [
                                    for (final grup in groups)
                                      _barisRiwayat(grup),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (_selecting)
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                pad,
                                0,
                                pad,
                                ruangBawah + 12,
                              ),
                              child: _barPilih(groups.length),
                            ),
                        ],
                      )),
        ),
      ],
    );

    final isi = PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitSelection();
      },
      child: body,
    );
    if (widget.embedded) return isi;
    return Scaffold(body: SafeArea(bottom: false, child: isi));
  }
}
