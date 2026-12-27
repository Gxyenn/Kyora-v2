import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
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
import 'settings_screen.dart';
import 'watch_screen.dart';
import '../kyora_icons.dart';
import '../widgets/tag_user.dart';
import '../widgets/verified_badge.dart';
import '../widgets/warna_nama.dart';

/// Permukaan kartu profil — sama dengan `PERMUKAAN_PROFIL` Kotlin.
const Color _permukaanProfil = Color(0x0DFFFFFF);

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(app.syncError ?? 'Koleksi dan riwayat sudah diperbarui.'),
      ),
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
        Widget baris(
          IconData ikon,
          String label,
          String? nilai, [
          VoidCallback? onTap,
        ]) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: K.card,
            borderRadius: BorderRadius.circular(K.radiusBarisC),
            child: InkWell(
              borderRadius: BorderRadius.circular(K.radiusBarisC),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: K.tinggiBarisMenu),
                padding: const EdgeInsets.symmetric(
                  horizontal: K.paddingLayarC,
                  vertical: K.space12,
                ),
                child: Row(
                  children: [
                    Icon(ikon, size: K.ikonMenu, color: K.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: K.bodyC.copyWith(
                          color: nilai == null ? K.text : K.muted,
                        ),
                      ),
                    ),
                    if (nilai != null)
                      Text(nilai, style: K.bodyC)
                    else
                      const Icon(
                        KyoraIcons.chevronRight,
                        size: K.ikonKecil,
                        color: K.muted,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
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
            for (final r in rows) baris(r.$1, r.$2, r.$3),
            if (social != null && !social.isEmpty) ...[
              const SizedBox(height: K.space8),
              const Text('Ikuti Kyora', style: K.labelGrupC),
              const SizedBox(height: 8),
              for (final tautan in social.entries)
                baris(
                  KyoraIcons.openInNew,
                  tautan.title,
                  null,
                  () => SystemControls.openUrl(tautan.url),
                ),
            ],
            const SizedBox(height: K.space8),
            const Text(
              'Seluruh video dialirkan langsung ke aplikasi. Aplikasi ini tidak menyimpan atau meng-host konten apa pun.',
              style: K.captionC,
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
          return TextField(
            controller: text,
            maxLength: maks,
            maxLines: baris,
            autofocus: true,
            decoration: InputDecoration(
              labelText: label,
              helperText: bantuan,
              helperMaxLines: 2,
              errorText: error,
              errorMaxLines: 3,
            ),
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
    final isStaff =
        user != null && (user.isAdmin || user.isDeveloper || user.isOwner);
    return ListView(
      key: const PageStorageKey('profile'),
      restorationId: 'profile',
      padding: EdgeInsets.fromLTRB(
        K.paddingLayarC,
        K.space12,
        K.paddingLayarC,
        K.space24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (user == null) ...[
                  Semantics(
                    header: true,
                    child: Text(
                      'Profil',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  const SizedBox(height: K.space12),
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
                    onOpenSettings: _openSettings,
                  ),
                  if (xp != null) ...[
                    const SizedBox(height: K.space8),
                    // KartuLevel widget bersama (radius 22 di level.dart,
                    // juga dipakai Settings): di Profile dipotong ke radius
                    // permukaan yang sama dengan kartu lain, 18.
                    ClipRRect(
                      borderRadius: BorderRadius.circular(K.radiusBarisC),
                      child: KartuLevel(xp: user.isDeveloper ? xpEternal : xp),
                    ),
                  ],
                  const SizedBox(height: K.space16),
                ],
                // Menu berkelompok menurut maksudnya — aktivitas,
                // pengelolaan staf, aplikasi — supaya tidak satu daftar
                // panjang campur aduk. Keluar berdiri sendiri di bawah.
                _BagianProfil(
                  judul: 'Aktivitas',
                  items: [
                    _BarisMenu(
                      icon: KyoraIcons.download,
                      title: 'Unduhan',
                      subtitle: 'Simpan episode untuk ditonton offline',
                      onTap: () => openPage(context, const DownloadsScreen()),
                    ),
                    if (user != null)
                      _BarisMenu(
                        icon: KyoraIcons.history,
                        title: _syncing ? 'Menyinkronkan…' : 'Sinkron akun',
                        subtitle:
                            app.syncError ?? 'Tarik ulang koleksi & riwayat',
                        memuat: _syncing,
                        onTap: _syncing ? null : _sync,
                      ),
                  ],
                ),
                if (user != null &&
                    (AppConfig.isOwner(user.email) || isStaff)) ...[
                  const SizedBox(height: K.space16),
                  _BagianProfil(
                    judul: 'Pengelolaan',
                    items: [
                      if (AppConfig.isOwner(user.email))
                        _BarisMenu(
                          icon: KyoraIcons.verified,
                          title: 'Panel Transaksi',
                          subtitle: 'Verifikasi & monitoring Premium',
                          onTap: () =>
                              openPage(context, const PanelTrxScreen()),
                        ),
                      if (isStaff)
                        _BarisMenu(
                          icon: KyoraIcons.campaign,
                          title: 'Masukan pengguna',
                          subtitle: 'Kotak masuk saran & laporan bug',
                          onTap: () => openPage(context, const SystemScreen()),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: K.space16),
                _BagianProfil(
                  judul: 'Aplikasi',
                  items: [
                    _BarisMenu(
                      icon: KyoraIcons.deleteSweep,
                      title: _cacheCleared ? 'Cache bersih' : 'Bersihkan cache',
                      subtitle: 'Kosongkan cache gambar & data',
                      onTap: () async {
                        await app.catalog.clearCache();
                        if (!context.mounted) return;
                        setState(() => _cacheCleared = true);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Cache katalog sudah dibersihkan.'),
                          ),
                        );
                      },
                    ),
                    _BarisMenu(
                      icon: KyoraIcons.send,
                      title: 'Kirim masukan',
                      subtitle: 'Lapor bug atau saran fitur',
                      onTap: () => openPage(context, const FeedbackScreen()),
                    ),
                    _BarisMenu(
                      icon: KyoraIcons.lock,
                      title: 'Kebijakan privasi',
                      subtitle: 'Cara Kyora menjaga datamu',
                      onTap: () => showPrivacySheet(context),
                    ),
                    _BarisMenu(
                      icon: KyoraIcons.info,
                      title: 'Tentang aplikasi',
                      subtitle: 'Versi dan info Kyora',
                      onTap: _showAppInfo,
                    ),
                  ],
                ),
                if (user != null) ...[
                  const SizedBox(height: K.space16),
                  _BagianProfil(
                    items: [
                      _BarisMenu(
                        icon: KyoraIcons.logout,
                        title: 'Keluar',
                        subtitle: 'Keluar dari akun Google ini',
                        bahaya: true,
                        onTap: _confirmSignOut,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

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
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.black.withValues(alpha: .38),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: Colors.white, size: K.ikonMenu),
        ),
      ),
    ),
  );
}

/// Kartu identitas utama — port `IdentityCard` di `ProfileScreen.kt`.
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
    final hari = DateTime.now().difference(tgl).inDays.clamp(0, 999999) + 1;
    return 'Bergabung ${tgl.day} ${bulan[tgl.month - 1]} ${tgl.year} · $hari hari';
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

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _permukaanProfil,
        borderRadius: BorderRadius.circular(K.radiusBarisC),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 152,
            width: double.infinity,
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
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: Row(
                    children: [
                      _PilKaca(
                        tooltip: 'Ganti mode',
                        icon: KyoraIcons.tukar,
                        onTap: onGantiMode,
                      ),
                      const SizedBox(width: 8),
                      _PilKaca(
                        tooltip: 'Pengaturan',
                        icon: KyoraIcons.settings,
                        onTap: onOpenSettings,
                      ),
                    ],
                  ),
                ),
                // Pudar bawah agar avatar menyatu lembut dengan sampul.
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    height: 72,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          // Warna akhir = permukaan kartu di atas latar,
                          // supaya tidak ada garis sambungan di bawah avatar.
                          Color.alphaBlend(_permukaanProfil, K.latarTengah),
                        ],
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FramedAvatar(
                      url: user.avatar,
                      size: 88,
                      frameId: user.avatarFrame,
                      badgeColor: warnaLencana,
                      userId: user.id,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: K.space8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.paddingLayarC),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: NamaWarna(
                    user.name,
                    id: idWarnaNama(user.avatarFrame),
                    cadangan: K.text,
                    ukuran: 20,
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
          const SizedBox(height: K.space4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.paddingLayarC),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(50),
                    onTap: onAturHandle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        user.handle.isNotEmpty
                            ? '@${user.handle}'
                            : 'Atur @username',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: K.captionC.copyWith(
                          color: user.handle.isEmpty ? K.accent : K.muted,
                          fontWeight: user.handle.isEmpty
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
                if (user.publicId.isNotEmpty) ...[
                  const Text('·', style: K.captionC),
                  Flexible(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: user.publicId));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('ID #${user.publicId} disalin.'),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          '#${user.publicId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: K.captionC.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: K.space8),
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
            const SizedBox(height: K.space8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: K.paddingLayarC),
              child: Text(
                user.bio,
                textAlign: TextAlign.center,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                // Bio teks baca: ukuran body C, bobot diturunkan agar
                // tidak seberat judul baris.
                style: K.bodyC.copyWith(
                  fontWeight: FontWeight.w500,
                  height: 20 / 14,
                ),
              ),
            ),
          ],
          if (user.createdAt > 0) ...[
            const SizedBox(height: K.space8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: K.paddingLayarC),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    KyoraIcons.calendarMonth,
                    size: 14,
                    color: K.muted,
                  ),
                  const SizedBox(width: K.space4),
                  Flexible(
                    child: Text(
                      _teksBergabung(user.createdAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: K.captionC,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: K.space12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: K.paddingLayarC),
            child: Divider(height: 1, thickness: 1, color: K.hairlineSoft),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              K.paddingLayarC,
              K.space12,
              K.paddingLayarC,
              K.space16,
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenBookmarks,
                    child: _AngkaRingkas(
                      nilai: '$bookmarkCount',
                      label: 'BOOKMARK',
                    ),
                  ),
                ),
                const _GarisStatistik(),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenHistory,
                    child: _AngkaRingkas(
                      nilai: '$watchedCount',
                      label: 'RIWAYAT',
                    ),
                  ),
                ),
                const _GarisStatistik(),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenHistory,
                    child: _AngkaRingkas(
                      nilai: '$completedCount',
                      label: 'SELESAI',
                    ),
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
  const _AngkaRingkas({required this.nilai, required this.label});
  final String nilai;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          nilai,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: K.sectionC,
        ),
        const SizedBox(height: K.space4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: K.labelGrupC,
        ),
      ],
    ),
  );
}

class _GarisStatistik extends StatelessWidget {
  const _GarisStatistik();
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 30, color: K.hairlineSoft);
}

class _BagianProfil extends StatelessWidget {
  const _BagianProfil({this.judul, required this.items});

  final String? judul;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (judul != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            K.paddingLayarC,
            0,
            K.paddingLayarC,
            K.space8,
          ),
          child: Semantics(
            header: true,
            child: Text(judul!, style: K.labelGrupC),
          ),
        ),
      Material(
        color: _permukaanProfil,
        borderRadius: BorderRadius.circular(K.radiusBarisC),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i != 0)
                // Inset sejajar judul: padding 16 + ikon 20 + gap 12.
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: K.paddingLayarC + K.ikonMenu + K.space12,
                  endIndent: K.paddingLayarC,
                  color: K.hairline,
                ),
              items[i],
            ],
          ],
        ),
      ),
    ],
  );
}

class _BarisMenu extends StatelessWidget {
  const _BarisMenu({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.bahaya = false,
    this.memuat = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool bahaya;
  final bool memuat;

  @override
  Widget build(BuildContext context) {
    // Ikon polos netral; aksen tidak dipakai di menu, merah hanya destruktif.
    final warnaIkon = bahaya ? K.rose : K.muted;
    return Material(
      // Tint bahaya memenuhi baris; radius dipotong permukaan grup.
      color: bahaya ? K.rose.withValues(alpha: 0.09) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: K.tinggiBarisMenu),
          padding: const EdgeInsets.symmetric(
            horizontal: K.paddingLayarC,
            vertical: K.space12,
          ),
          child: Row(
            children: [
              Icon(icon, color: warnaIkon, size: K.ikonMenu),
              const SizedBox(width: K.space12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: K.judulBarisC.copyWith(
                        color: bahaya ? K.rose : K.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: K.captionC,
                    ),
                  ],
                ),
              ),
              if (memuat) ...[
                const SizedBox(width: K.space8),
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ] else if (onTap != null && !bahaya) ...[
                const SizedBox(width: K.space8),
                const Icon(
                  KyoraIcons.chevronRight,
                  color: K.muted,
                  size: K.ikonKecil,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kerangka muat profil: geometri sama dengan kartu identitas asli
/// (sampul 152, avatar 88, nama, handle, statistik) + baris menu C,
/// supaya isi tidak melompat saat data tiba.
class ProfilSkeleton extends StatelessWidget {
  const ProfilSkeleton({super.key, this.barisMenu = 3});
  final int barisMenu;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        K.paddingLayarC,
        K.space12,
        K.paddingLayarC,
        K.space24,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _permukaanProfil,
                    borderRadius: BorderRadius.circular(K.radiusBarisC),
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 152,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const Skeleton(height: 152, radius: 0),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Container(
                                  width: 88,
                                  height: 88,
                                  decoration: const BoxDecoration(
                                    color: K.latarTengah,
                                    shape: BoxShape.circle,
                                  ),
                                  padding: const EdgeInsets.all(4),
                                  child: const Skeleton(height: 80, radius: 40),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: K.space8),
                      const Skeleton(height: 20, width: 160, radius: 8),
                      const SizedBox(height: K.space8),
                      const Skeleton(height: 12, width: 110, radius: 6),
                      const SizedBox(height: K.space12),
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: K.paddingLayarC,
                        ),
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: K.hairlineSoft,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(
                          K.paddingLayarC,
                          K.space12,
                          K.paddingLayarC,
                          K.space16,
                        ),
                        child: Row(
                          children: [
                            Expanded(child: _AngkaSkeleton()),
                            _GarisStatistik(),
                            Expanded(child: _AngkaSkeleton()),
                            _GarisStatistik(),
                            Expanded(child: _AngkaSkeleton()),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: K.space16),
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    K.paddingLayarC,
                    0,
                    K.paddingLayarC,
                    K.space8,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Skeleton(height: 15, width: 72, radius: 6),
                  ),
                ),
                Material(
                  color: _permukaanProfil,
                  borderRadius: BorderRadius.circular(K.radiusBarisC),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < barisMenu; i++) ...[
                        if (i != 0)
                          const Divider(
                            height: 1,
                            thickness: 1,
                            indent: K.paddingLayarC + K.ikonMenu + K.space12,
                            endIndent: K.paddingLayarC,
                            color: K.hairline,
                          ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: K.tinggiBarisMenu,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: K.paddingLayarC,
                              vertical: K.space12,
                            ),
                            child: Row(
                              children: [
                                Skeleton(height: 20, width: 20, radius: 6),
                                SizedBox(width: K.space12),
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
      Skeleton(height: 16, width: 36, radius: 6),
      SizedBox(height: K.space4),
      Skeleton(height: 12, width: 56, radius: 5),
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
    final hasil = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _DialogKoleksi(
        judul: judul,
        isi: isi,
        tombol: [
          (
            label: 'Cancel',
            latar: K.secondary,
            teks: K.muted,
            bold: false,
            hasil: false,
          ),
          (
            label: 'Delete',
            latar: K.destructiveDeep,
            teks: Colors.white,
            bold: true,
            hasil: true,
          ),
        ],
      ),
    );
    return hasil == true;
  }

  Future<void> _deleteGroup(HistoryGroup grup) async {
    final app = context.read<AppState>();
    final kata = app.appModeLabel.toLowerCase();
    final yes = await _confirmHapus(
      'Delete this $kata from history?',
      'History of “${grup.lanjut.animeTitle}” will be removed from Library '
          'and from the History tab in your profile Activity. '
          'Your level and XP stay the same.',
    );
    if (!yes || !mounted) return;
    await app.deleteHistoryAnime(grup.animeSlug);
  }

  Future<void> _deleteSelected() async {
    final app = context.read<AppState>();
    final yes = await _confirmHapus(
      'Delete ${_selected.length} history items?',
      'The selected history will be removed from Library and your '
          'profile Activity. Your level and XP stay the same.',
    );
    if (!yes || !mounted) return;
    await app.deleteHistoryAnimes({..._selected});
    if (mounted) _exitSelection();
  }

  /// Popup tahan-lama pada kartu riwayat: pilih beberapa, atau hapus
  /// yang ini.
  Future<void> _popupAksi(HistoryGroup grup) async {
    final hasil = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (dialog) => _DialogKoleksi(
        judul: grup.lanjut.animeTitle,
        anak: Column(
          spacing: 8,
          children: [
            _BarisAksiRiwayat(
              icon: KyoraIcons.checkCircle,
              label: 'Select',
              warna: K.text,
              onTap: () => Navigator.pop(dialog, 'pilih'),
            ),
            _BarisAksiRiwayat(
              icon: KyoraIcons.deleteSweep,
              label: 'Delete this history',
              warna: K.rose,
              onTap: () => Navigator.pop(dialog, 'hapus'),
            ),
          ],
        ),
        tombol: [
          (
            label: 'Close',
            latar: K.biruPopup,
            teks: K.muted,
            bold: false,
            hasil: 'tutup',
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
      // Memuat: kerangka kartu daftar, bukan pesan kosong.
      return bookmark
          ? ListView(children: const [AnimeListSkeleton(tepi: 13)])
          : ListView.separated(
              padding: EdgeInsets.symmetric(
                horizontal: KyoraDimensScope.of(context).paddingLayar,
              ),
              itemCount: 5,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, _) => const Skeleton(height: 168, radius: 22),
            );
    }
    if (app.syncError != null) {
      return _StateMessageKoleksi(
        title: 'Belum bisa memuat',
        subtitle: 'Periksa internetmu, lalu coba lagi.',
        icon: KyoraIcons.cloudOff,
        actionLabel: 'Coba Lagi',
        onAction: () => context.read<AppState>().sync(lengkapiBookmark: true),
      );
    }
    return bookmark
        ? _StateMessageKoleksi(
            title: 'No bookmarks yet',
            subtitle:
                'Mark ${app.appModeLabel.toLowerCase()} with the Save '
                'button on the detail page.',
            icon: KyoraIcons.bookmarkBorder,
          )
        : _StateMessageKoleksi(
            title: 'No history yet',
            subtitle: '${app.appModeLabel} you watch will show up here.',
            icon: KyoraIcons.history,
          );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final dimens = KyoraDimensScope.of(context);
    final pad = dimens.paddingLayar;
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
              // Judul ringkas: "Library" saja, tanpa keterangan jumlah.
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 10),
                child: Row(
                  children: [
                    if (!widget.embedded) ...[
                      GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: K.kartuTipis,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            KyoraIcons.arrowBack,
                            size: 18,
                            color: K.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        'Library',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: K.text,
                          fontSize: widget.embedded ? 26 : 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Tab bersih tanpa garis: hanya latar lembut yang terpilih.
              Container(
                decoration: BoxDecoration(
                  color: K.kartuTipis,
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  spacing: 4,
                  children: [
                    _TabKoleksi(
                      label: 'Bookmark',
                      icon: KyoraIcons.bookmark,
                      selected: !_history,
                      onTap: () {
                        _exitSelection();
                        setState(() => _history = false);
                      },
                    ),
                    _TabKoleksi(
                      label: 'History',
                      icon: KyoraIcons.history,
                      selected: _history,
                      onTap: () => setState(() => _history = true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        Expanded(
          child: !_history
              ? (items.isEmpty
                    ? _keadaanKosong(app, bookmark: true)
                    : ListView.separated(
                        restorationId: widget.embedded
                            ? 'library-bookmark'
                            : null,
                        padding: EdgeInsets.only(bottom: ruangBawah),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final anime = items[i];
                          // Daftar melebar penuh; kartu berjarak tepi 13.
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 13),
                            child: AnimeListRow(
                              anime: anime,
                              onTap: () => openPage(
                                context,
                                DetailScreen(slug: anime.slug),
                              ),
                            ),
                          );
                        },
                      ))
              : (groups.isEmpty
                    ? _keadaanKosong(app, bookmark: false)
                    : Column(
                        children: [
                          Expanded(
                            child: ListView.separated(
                              padding: EdgeInsets.fromLTRB(
                                pad,
                                0,
                                pad,
                                _selecting ? 12 : ruangBawah,
                              ),
                              itemCount: groups.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, i) {
                                final grup = groups[i];
                                return _KartuRiwayat(
                                  grup: grup,
                                  membuka: _opening == grup.lanjut.episodeSlug,
                                  selecting: _selecting,
                                  selected: _selected.contains(grup.animeSlug),
                                  onTap: () => _selecting
                                      ? _toggleSelected(grup.animeSlug)
                                      : _openHistory(grup.lanjut),
                                  onLongPress: () {
                                    HapticFeedback.heavyImpact();
                                    if (_selecting) {
                                      setState(
                                        () => _selected.add(grup.animeSlug),
                                      );
                                    } else {
                                      _popupAksi(grup);
                                    }
                                  },
                                );
                              },
                            ),
                          ),
                          if (_selecting)
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                pad,
                                0,
                                pad,
                                ruangBawah,
                              ),
                              child: _BarPilihRiwayat(
                                jumlah: _selected.length,
                                semuaTerpilih:
                                    _selected.length == groups.length,
                                onSemua: () {
                                  setState(() {
                                    if (_selected.length == groups.length) {
                                      _selected.clear();
                                      _selecting = false;
                                    } else {
                                      _selected
                                        ..clear()
                                        ..addAll(
                                          groups.map((g) => g.animeSlug),
                                        );
                                    }
                                  });
                                },
                                onBatal: _exitSelection,
                                onHapus: () {
                                  if (_selected.isNotEmpty) _deleteSelected();
                                },
                              ),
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

/// Tab Koleksi tanpa garis: latar gradien lembut saat terpilih,
/// transparan saat tidak.
class _TabKoleksi extends StatelessWidget {
  const _TabKoleksi({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dimens = KyoraDimensScope.of(context);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: dimens.tabTinggiMin),
          decoration: BoxDecoration(
            gradient: selected ? K.primaryBrush : null,
            borderRadius: BorderRadius.circular(13),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: selected ? Colors.white : K.muted),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : K.muted,
                    fontSize: dimens.tabFontSp,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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

/// Kartu riwayat satu anime — port `HistoryRow` Kotlin: poster penuh
/// sampai tepi kiri (lebar 138, tinggi min 168), lencana persen, judul,
/// episode lanjut, bilah progres, tombol putar/penanda pilih.
class _KartuRiwayat extends StatelessWidget {
  const _KartuRiwayat({
    required this.grup,
    required this.membuka,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });
  final HistoryGroup grup;
  final bool membuka;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final entry = grup.lanjut;
    final persen = (entry.progress * 100).toInt();
    return Material(
      color: selected ? K.accent.withValues(alpha: 0.20) : K.kartuTipis,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: membuka && !selecting ? null : onTap,
        onLongPress: onLongPress,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 138,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 168),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (entry.poster.isEmpty)
                        Container(
                          color: K.borderFill.withValues(alpha: 0.25),
                          child: const Center(
                            child: Icon(
                              KyoraIcons.brokenImage,
                              size: 18,
                              color: K.muted,
                            ),
                          ),
                        )
                      else
                        Poster(
                          entry.poster,
                          width: 138,
                          label: entry.animeTitle,
                        ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 34,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.72),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 5,
                        bottom: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$persen%',
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.animeTitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: K.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          height: 22 / 17,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        entry.episodeTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: K.muted, fontSize: 14),
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(50),
                        child: SizedBox(
                          height: 5,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: K.borderFill),
                              FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: entry.progress.clamp(0, 1),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: K.primaryBrush,
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        '$persen% ditonton',
                        style: const TextStyle(color: K.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: selecting
                      ? SizedBox(
                          width: 46,
                          height: 46,
                          child: Center(
                            child: selected
                                ? const _CentangGradien(ukuran: 28)
                                : Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.12,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                          ),
                        )
                      : Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: K.accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: membuka
                              ? const Center(
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : Icon(
                                  KyoraIcons.playArrow,
                                  size: 24,
                                  color: K.accent,
                                  semanticLabel: 'Lanjutkan',
                                ),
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

/// Centang lingkaran gradien penanda terpilih (`CentangGradien` Kotlin).
class _CentangGradien extends StatelessWidget {
  const _CentangGradien({required this.ukuran});
  final double ukuran;

  @override
  Widget build(BuildContext context) => Container(
    width: ukuran,
    height: ukuran,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(colors: [K.violetSoft, K.violet, K.violetDeep]),
      boxShadow: [
        BoxShadow(color: K.accent.withValues(alpha: 0.5), blurRadius: 8),
      ],
    ),
    child: CustomPaint(painter: _CentangPainter()),
  );
}

class _CentangPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cat = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.54)
      ..lineTo(size.width * 0.44, size.height * 0.70)
      ..lineTo(size.width * 0.74, size.height * 0.34);
    canvas.drawPath(path, cat);
  }

  @override
  bool shouldRepaint(_CentangPainter oldDelegate) => false;
}

/// Baris aksi pada popup tahan-lama riwayat.
class _BarisAksiRiwayat extends StatelessWidget {
  const _BarisAksiRiwayat({
    required this.icon,
    required this.label,
    required this.warna,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color warna;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: K.panelIsi,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: warna),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: warna,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Bar mode pilih: jumlah terpilih, Semua, Batal, dan Hapus. Hanya
/// tampil saat memilih.
class _BarPilihRiwayat extends StatelessWidget {
  const _BarPilihRiwayat({
    required this.jumlah,
    required this.semuaTerpilih,
    required this.onSemua,
    required this.onBatal,
    required this.onHapus,
  });
  final int jumlah;
  final bool semuaTerpilih;
  final VoidCallback onSemua;
  final VoidCallback onBatal;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: K.kartuTipis,
      borderRadius: BorderRadius.circular(22),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Row(
      spacing: 6,
      children: [
        Expanded(
          child: Text(
            '$jumlah selected',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: K.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Flexible(
          child: TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onSemua,
            child: Text(
              semuaTerpilih ? 'Unselect all' : 'Select all',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: K.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Flexible(
          child: TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onBatal,
            child: const Text(
              'Cancel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: K.muted, fontSize: 12.5),
            ),
          ),
        ),
        GestureDetector(
          onTap: onHapus,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: K.rose,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Placeholder daftar kosong/galat — port `StateMessage` Kotlin.
class _StateMessageKoleksi extends StatelessWidget {
  const _StateMessageKoleksi({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.actionLabel,
    this.onAction,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
    child: Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: K.kartuTipis,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(icon, size: 24, color: K.muted),
        ),
        const SizedBox(height: 14),
        Text(
          title,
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
          GestureDetector(
            onTap: onAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                gradient: K.primaryBrush,
                borderRadius: BorderRadius.circular(12),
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
        ],
      ],
    ),
  );
}

/// Dialog Koleksi — permukaan `KyoraAlertDialog` Kotlin: radius 28,
/// drag handle, judul 15 bold, isi 12/17 redup, tombol pil min 48.
class _DialogKoleksi extends StatelessWidget {
  const _DialogKoleksi({
    required this.judul,
    this.isi,
    this.anak,
    required this.tombol,
  });
  final String judul;
  final String? isi;
  final Widget? anak;
  final List<
    ({String label, Color latar, Color teks, bool bold, Object? hasil})
  >
  tombol;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: K.sheetSurface,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.all(24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 10),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              judul,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: K.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (isi != null)
              Text(
                isi!,
                style: const TextStyle(
                  color: K.muted,
                  fontSize: 12,
                  height: 17 / 12,
                ),
              ),
            ?anak,
            const SizedBox(height: 20),
            Row(
              spacing: 10,
              children: [
                for (final t in tombol)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, t.hasil),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: t.latar,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          t.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: t.teks,
                            fontSize: 13,
                            fontWeight: t.bold
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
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
