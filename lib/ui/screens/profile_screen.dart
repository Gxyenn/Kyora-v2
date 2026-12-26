import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import '../widgets/profile_backdrop.dart';
import 'afinitas_screen.dart';
import 'detail_screen.dart';
import 'downloads_screen.dart';
import 'feedback_screen.dart';
import 'kyrstal_screen.dart';
import 'premium_screen.dart';
import 'system_screen.dart';
import 'update_screen.dart';
import 'onboarding_screen.dart';
import 'profile_settings_screen.dart';
import 'watch_screen.dart';
import '../kyora_icons.dart';
import '../widgets/verified_badge.dart';

/// Permukaan kartu profil — sama dengan `PERMUKAAN_PROFIL` & `ISIAN_PROFIL` Kotlin.
const Color _permukaanProfil = Color(0x0DFFFFFF);
const Color _isianProfil = Color(0x0AFFFFFF);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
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
    const modes = [
      ('anime', 'Anime', 'Katalog anime'),
      ('donghua', 'Donghua', 'Katalog donghua'),
      ('manga', 'Manga', 'Baca komik Jepang'),
      ('manhwa', 'Manhwa', 'Baca komik Korea'),
      ('manhua', 'Manhua', 'Baca komik China'),
    ];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mode konten',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              const Text(
                'Katalog dan menu utama mengikuti mode yang dipilih.',
                style: TextStyle(color: K.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              for (final m in modes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.$2),
                  subtitle: Text(
                    m.$3,
                    style: const TextStyle(color: K.muted, fontSize: 11.5),
                  ),
                  trailing: app.contentMode == m.$1
                      ? Icon(Icons.check_rounded, color: K.accent)
                      : null,
                  onTap: () async {
                    await app.setContentMode(m.$1);
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Mode ${m.$2} aktif.')),
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: K.sheetSurface,
      builder: (sheetCtx) => Consumer<AppState>(
        builder: (ctx, app, _) {
          final user = app.user;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      'Pengaturan',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      'Identitas profil, tema aksen, dan pemutar video.',
                      style: TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (user != null) ...[
                    _BarisMenu(
                      icon: KyoraIcons.edit,
                      title: 'Edit profil lengkap',
                      subtitle: 'Foto, banner, nama, bio, badge & bingkai',
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        openPage(context, const ProfileSettingsScreen());
                      },
                    ),
                    const SizedBox(height: 8),
                    _BarisMenu(
                      icon: KyoraIcons.accountCircle,
                      title: 'Nama profil',
                      subtitle: user.name,
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _rename();
                      },
                    ),
                    const SizedBox(height: 8),
                    _BarisMenu(
                      icon: Icons.alternate_email_rounded,
                      title: 'Username (@tag)',
                      subtitle: user.handle.isNotEmpty
                          ? '@${user.handle}'
                          : 'Belum diatur',
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _editHandle();
                      },
                    ),
                    const SizedBox(height: 8),
                    _BarisMenu(
                      icon: Icons.notes_rounded,
                      title: 'Bio profil',
                      subtitle: user.bio.isNotEmpty
                          ? user.bio
                          : 'Tambahkan bio singkat',
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _editBio();
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  _BarisMenu(
                    icon: Icons.palette_outlined,
                    title: 'Gaya aplikasi',
                    subtitle: 'Aksen aktif: ${K.aksen.nama}',
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _theme();
                    },
                  ),
                  const SizedBox(height: 8),
                  _BarisMenu(
                    icon: KyoraIcons.highQuality,
                    title: 'Kualitas default',
                    subtitle: app.quality,
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _quality();
                    },
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Lanjut otomatis',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Putar episode berikutnya otomatis',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.autoplay,
                      onChanged: app.setAutoplay,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Ketuk dua kali ±10 detik',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Ketuk kiri/kanan pemutar untuk lompat 10 detik',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.gestures,
                      onChanged: app.setGestures,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Judul English',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Tampilkan judul anime dalam bahasa Inggris bila tersedia',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.englishTitlesPref,
                      onChanged: app.setEnglishTitles,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Popup XP',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Tampilkan XP yang didapat setelah menonton',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.popupXp,
                      onChanged: app.setPopupXp,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Animasi naik level',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Perayaan saat levelmu naik',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.popupLevel,
                      onChanged: app.setPopupLevel,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Notifikasi',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Kabar episode baru, balasan komentar, dan pesan pribadi',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.notificationsEnabled,
                      onChanged: app.setNotificationsEnabled,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Notifikasi balasan',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Kabar balasan komentar, chat, dan tag saat aplikasi tertutup',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.replyPushEnabled,
                      onChanged: app.setReplyPushEnabled,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: SwitchListTile.adaptive(
                      title: const Text(
                        'Kurangi animasi',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Transisi layar lebih sederhana',
                        style: TextStyle(fontSize: 12, color: K.muted),
                      ),
                      value: app.reducedMotion,
                      onChanged: app.setReducedMotion,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _theme() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: K.sheetSurface,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gaya aplikasi',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Pilih aksen. Seluruh tampilan langsung mengikuti.',
              style: TextStyle(color: K.muted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final aksen in katalogAksen)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Builder(
                          builder: (context) {
                            final dipilih =
                                ThemeController.instance.value.id == aksen.id;
                            return Material(
                              color: dipilih ? K.pilihanBrush : K.surface,
                              borderRadius: BorderRadius.circular(16),
                              child: ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                leading: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        aksen.primaryColor,
                                        aksen.actionFromColor,
                                      ],
                                    ),
                                  ),
                                  child: Center(
                                    child: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: aksen.glowBottomColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                ),
                                title: Text(
                                  aksen.nama,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                trailing: dipilih
                                    ? Icon(
                                        KyoraIcons.checkCircle,
                                        color: K.accent,
                                        size: 20,
                                      )
                                    : null,
                                onTap: () {
                                  ThemeController.instance.select(aksen);
                                  Navigator.pop(sheetContext);
                                },
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  void _quality() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: K.sheetSurface,
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kualitas default',
              style: Theme.of(sheetCtx).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            for (final q in ['360p', '480p', '720p', '1080p'])
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                title: Text(q),
                trailing: context.read<AppState>().quality == q
                    ? Icon(Icons.check_rounded, color: K.accent)
                    : null,
                onTap: () {
                  context.read<AppState>().setQuality(q);
                  Navigator.pop(sheetCtx);
                },
              ),
            const SizedBox(height: 6),
            const Text(
              'Jika tidak tersedia, Kyora mencoba kualitas lainnya.',
              style: TextStyle(color: K.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );

  /// Port `AppInfoSheet` di `Sheets.kt` — tidak membocorkan nama penyedia/DB.
  void _showAppInfo() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: K.sheetSurface,
    builder: (sheetCtx) {
      const rows = [
        (KyoraIcons.info, 'Versi', AppConfig.appVersion),
        (KyoraIcons.person, 'Pengembang', 'Gxyenn'),
        (KyoraIcons.accountCircle, 'Masuk dengan', 'Akun Google'),
        (KyoraIcons.bookmarkBorder, 'Koleksi', 'Tersimpan di akunmu'),
      ];
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const KyoraFaceAvatar(size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tentang Kyora',
                          style: Theme.of(sheetCtx).textTheme.titleLarge,
                        ),
                        const Text(
                          'Nonton dengan nyaman di Android',
                          style: TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _isianProfil,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Icon(r.$1, size: 19, color: K.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            r.$2,
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          r.$3,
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
              const SizedBox(height: 10),
              const Text(
                'Seluruh video dialirkan langsung ke aplikasi. Aplikasi ini tidak menyimpan atau meng-host konten apa pun.',
                style: TextStyle(color: K.muted, fontSize: 11, height: 15 / 11),
              ),
            ],
          ),
        ),
      );
    },
  );

  Future<void> _confirmSignOut() async {
    final app = context.read<AppState>();
    if (app.busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Keluar dari akun?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Koleksi dan riwayatmu tetap tersimpan di akun, jadi tidak ada yang hilang. Untuk kembali, kamu perlu masuk lagi dengan Google.',
          style: TextStyle(color: K.muted, fontSize: 12.5, height: 18 / 12.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: K.muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: K.rose),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) await app.signOut();
  }

  Future<void> _rename() async {
    final app = context.read<AppState>();
    await _dialogInput(
      judul: 'Nama profil',
      awal: app.user?.name ?? '',
      label: 'Nama tampilan',
      bantuan: '3–24 karakter. Jeda perubahan mengikuti server.',
      maks: 24,
      onSimpan: app.rename,
    );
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

  Future<void> _editBio() async {
    final app = context.read<AppState>();
    await _dialogInput(
      judul: 'Bio profil',
      awal: app.user?.bio ?? '',
      label: 'Bio singkat',
      bantuan: 'Maksimal 160 karakter. Kosongkan untuk menghapus.',
      maks: 160,
      baris: 3,
      onSimpan: app.updateBio,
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
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(judul),
          content: TextField(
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
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      update(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await onSimpan(text.text);
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } catch (e) {
                        if (dialogContext.mounted) {
                          update(() {
                            error = friendlyError(e);
                            saving = false;
                          });
                        }
                      }
                    },
              child: Text(saving ? 'Menyimpan…' : 'Simpan'),
            ),
          ],
        ),
      ),
    );
    await Future<void>.delayed(K.motion);
    text.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final xp = app.userXp;
    return ListView(
      key: const PageStorageKey('profile'),
      padding: EdgeInsets.only(
        top: 10,
        bottom: 28 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (user != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _IdentityCard(
              user: user,
              xp: xp,
              bookmarkCount: app.bookmarks.length,
              watchedCount: app.history.map((e) => e.animeSlug).toSet().length,
              completedCount: app.history.where((e) => e.completed).length,
              onOpenSettings: _openSettings,
              onAturHandle: _editHandle,
              onOpenBookmarks: () =>
                  openPage(context, const CollectionScreen()),
              onOpenHistory: () =>
                  openPage(context, const CollectionScreen(history: true)),
            ),
          ),
          if (xp != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: KartuLevel(xp: user.isDeveloper ? xpEternal : xp),
            ),
          ],
          const SizedBox(height: 12),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _permukaanProfil,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              children: [
                _BarisMenu(
                  icon: KyoraIcons.edit,
                  title: 'Edit profil',
                  subtitle: 'Foto, banner, nama, bio, badge & bingkai',
                  onTap: () => openPage(context, const ProfileSettingsScreen()),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: KyoraIcons.bookmark,
                  title: 'Bookmark & riwayat',
                  subtitle:
                      '${app.bookmarks.length} disimpan · ${app.history.length} riwayat episode',
                  onTap: () => openPage(context, const CollectionScreen()),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: Icons.palette_outlined,
                  title: 'Gaya aplikasi',
                  subtitle: 'Aksen aktif: ${K.aksen.nama}',
                  onTap: _theme,
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: KyoraIcons.settings,
                  title: 'Pengaturan',
                  subtitle:
                      'Edit profil, kualitas ${app.quality}, lanjut otomatis',
                  onTap: _openSettings,
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: Icons.tune_rounded,
                  title: 'Mode konten',
                  subtitle:
                      'Aktif: ${app.appModeLabel} (anime, donghua, komik)',
                  onTap: _pilihModeKonten,
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Premium',
                  subtitle: user?.isPremium == true
                      ? 'Aktif · kelola langganan'
                      : 'Langganan, paket & pembayaran',
                  onTap: () => openPage(context, const PremiumScreen()),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: Icons.diamond_rounded,
                  title: 'Kyrstal & gacha',
                  subtitle: 'Border, warna nama & koleksi',
                  onTap: () => openPage(context, const KyrstalScreen()),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: Icons.favorite_rounded,
                  title: 'Afinitas',
                  subtitle: 'Pasangan, sahabat & keluarga',
                  onTap: () => openPage(context, const AfinitasScreen()),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: Icons.download_rounded,
                  title: 'Unduhan offline',
                  subtitle: 'Episode tersimpan di perangkat',
                  onTap: () => openPage(context, const DownloadsScreen()),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: Icons.system_update_rounded,
                  title: 'Perbarui aplikasi',
                  subtitle: 'Periksa rilis terbaru Kyora',
                  onTap: () => openPage(context, const UpdateScreen()),
                ),
                if (user != null &&
                    (user.isAdmin || user.isDeveloper || user.isOwner)) ...[
                  const SizedBox(height: 8),
                  _BarisMenu(
                    icon: Icons.admin_panel_settings_rounded,
                    title: 'Panel Admin',
                    subtitle: 'Premium, pengguna, filter & sistem',
                    onTap: () => openPage(context, const SystemScreen()),
                  ),
                ],
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: KyoraIcons.history,
                  title: _syncing ? 'Menyinkronkan…' : 'Sinkron akun',
                  subtitle: app.syncError ?? 'Tarik ulang koleksi & riwayat',
                  onTap: _syncing ? null : _sync,
                ),
                const SizedBox(height: 8),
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
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: KyoraIcons.campaign,
                  title: 'Kirim masukan',
                  subtitle: 'Laporan masalah atau saran untuk Developer',
                  onTap: () => openPage(context, const FeedbackScreen()),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: KyoraIcons.lock,
                  title: 'Kebijakan privasi',
                  subtitle: 'Cara Kyora menjaga datamu',
                  onTap: () => showPrivacySheet(context),
                ),
                const SizedBox(height: 8),
                _BarisMenu(
                  icon: KyoraIcons.info,
                  title: 'Tentang aplikasi',
                  subtitle: 'Versi dan info Kyora',
                  onTap: _showAppInfo,
                ),
                if (user != null) ...[
                  const SizedBox(height: 8),
                  _BarisMenu(
                    icon: KyoraIcons.logout,
                    title: 'Keluar',
                    subtitle: 'Keluar dari akun Google ini',
                    bahaya: true,
                    onTap: _confirmSignOut,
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

/// Kartu identitas utama — port `IdentityCard` di `ProfileScreen.kt`.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.user,
    required this.xp,
    required this.bookmarkCount,
    required this.watchedCount,
    required this.completedCount,
    required this.onOpenSettings,
    required this.onAturHandle,
    required this.onOpenBookmarks,
    required this.onOpenHistory,
  });

  final UserProfile user;
  final int? xp;
  final int bookmarkCount;
  final int watchedCount;
  final int completedCount;
  final VoidCallback onOpenSettings;
  final VoidCallback onAturHandle;
  final VoidCallback onOpenBookmarks;
  final VoidCallback onOpenHistory;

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
    final level = xp == null
        ? null
        : levelDariXp(user.isDeveloper ? xpEternal : xp!);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _permukaanProfil,
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          SizedBox(
            height: 230,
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
                // Pudar bawah 110 dp agar avatar menyatu lembut dengan sampul.
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    height: 110,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          K.latarTengah.withValues(alpha: 0.88),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: const Text(
                      'Profil',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: Semantics(
                    button: true,
                    label: 'Pengaturan',
                    child: GestureDetector(
                      onTap: onOpenSettings,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          KyoraIcons.settings,
                          color: Colors.white,
                          size: 18,
                        ),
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
                      size: 104,
                      frameId: user.avatarFrame,
                      badgeColor: warnaLencana,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    user.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (warnaLencana != null) ...[
                  const SizedBox(width: 6),
                  Icon(KyoraIcons.verified, color: warnaLencana, size: 19),
                ],
              ],
            ),
          ),
          const SizedBox(height: 2),
          InkWell(
            borderRadius: BorderRadius.circular(50),
            onTap: onAturHandle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(
                user.handle.isNotEmpty ? '@${user.handle}' : 'Atur @username',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: user.handle.isEmpty ? K.accent : K.muted,
                  fontSize: 12,
                  fontWeight: user.handle.isEmpty
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RoleTag(
                label: user.pangkat,
                styleCode: user.isDeveloper
                    ? user.devTagStyle
                    : user.adminTagStyle,
              ),
              if (xp != null)
                LencanaLevel(
                  xp: user.isDeveloper ? xpEternal : xp!,
                  besar: true,
                ),
            ],
          ),
          if (user.publicId.isNotEmpty) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                Clipboard.setData(ClipboardData(text: user.publicId));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('ID #${user.publicId} disalin.')),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  '#${user.publicId}',
                  style: const TextStyle(
                    color: K.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
          if (user.bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                user.bio,
                textAlign: TextAlign.center,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 13,
                  height: 18 / 13,
                ),
              ),
            ),
          ],
          if (user.createdAt > 0) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(KyoraIcons.calendarMonth, size: 13, color: K.muted),
                const SizedBox(width: 6),
                Text(
                  _teksBergabung(user.createdAt),
                  style: const TextStyle(color: K.muted, fontSize: 11),
                ),
              ],
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: _isianProfil,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  Row(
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
                  if (xp != null) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      child: Container(height: 1, color: _isianProfil),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _AngkaRingkas(nilai: '$level', label: 'LEVEL'),
                        ),
                        Expanded(
                          child: _AngkaRingkas(nilai: '$xp', label: 'EXP'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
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
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        nilai,
        style: const TextStyle(
          color: K.text,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: K.muted,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    ],
  );
}

/// Satu baris menu seragam 68 dp — port `BarisMenu` & `KotakIkon` di `ProfileScreen.kt`.
class _BarisMenu extends StatelessWidget {
  const _BarisMenu({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.bahaya = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool bahaya;

  @override
  Widget build(BuildContext context) {
    final warnaIkon = bahaya ? K.rose : K.accent;
    return Material(
      color: _isianProfil,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: warnaIkon.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: warnaIkon, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(KyoraIcons.chevronRight, color: K.muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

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

class _CollectionScreenState extends State<CollectionScreen> {
  late bool _history = widget.history;
  String? _opening;
  String? _busySlug;
  bool _selecting = false;
  final Set<String> _selected = <String>{};

  void _exitSelection() {
    if (!_selecting && _selected.isEmpty) return;
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _toggleSelected(WatchEntry entry) {
    setState(() {
      if (!_selected.add(entry.episodeSlug)) {
        _selected.remove(entry.episodeSlug);
      }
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

  Future<bool> _confirm(String title, String body, String action) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action, style: const TextStyle(color: K.rose)),
          ),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _removeBookmark(Anime anime) async {
    if (_busySlug != null) return;
    final yes = await _confirm(
      'Hapus bookmark?',
      '“${anime.title}” akan dihapus dari koleksimu.',
      'Hapus',
    );
    if (!yes || !mounted) return;
    setState(() => _busySlug = anime.slug);
    try {
      await context.read<AppState>().removeBookmark(anime);
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _busySlug = null);
    }
  }

  Future<void> _deleteHistory(WatchEntry entry) async {
    final yes = await _confirm(
      'Hapus riwayat episode ini?',
      'Riwayat “${entry.animeTitle}” — ${entry.episodeTitle.isEmpty ? 'Episode' : entry.episodeTitle} '
          'akan dihapus dari Library dan Aktivitas. Level dan XP tidak berubah.',
      'Hapus',
    );
    if (!yes || !mounted) return;
    try {
      await context.read<AppState>().deleteHistoryEpisode(entry);
      if (mounted && _selected.remove(entry.episodeSlug)) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Future<void> _deleteSelected(List<WatchEntry> history) async {
    final targets = history
        .where((e) => _selected.contains(e.episodeSlug))
        .toList();
    if (targets.isEmpty) return;
    final yes = await _confirm(
      'Hapus ${targets.length} riwayat episode?',
      'Riwayat episode yang dipilih akan dihapus dari Library dan Aktivitas. '
          'Level dan XP tidak berubah.',
      'Hapus',
    );
    if (!yes || !mounted) return;
    final app = context.read<AppState>();
    try {
      for (final entry in targets) {
        await app.deleteHistoryEpisode(entry);
      }
      if (mounted) _exitSelection();
    } catch (e) {
      if (mounted) message(context, e);
    }
  }

  Future<void> _clearHistory() async {
    final yes = await _confirm(
      'Hapus semua riwayat?',
      'Seluruh riwayat tontonan akan dihapus dari akun ini. '
          'Level dan XP tidak berubah.',
      'Hapus semua',
    );
    if (!yes || !mounted) return;
    await context.read<AppState>().clearHistory();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pad = KyoraDimensScope.of(context).paddingLayar;
    final history = app.history;
    final items = app.bookmarks;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.embedded)
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 16, pad, 8),
            child: Text(
              'Koleksi',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
          child: Row(
            children: [
              _TabPil(
                label: 'Bookmark (${app.bookmarks.length})',
                aktif: !_history,
                onTap: () {
                  _exitSelection();
                  setState(() => _history = false);
                },
              ),
              const SizedBox(width: 8),
              _TabPil(
                label: 'Riwayat (${history.length})',
                aktif: _history,
                onTap: () => setState(() => _history = true),
              ),
              const Spacer(),
              if (_history && history.isNotEmpty) ...[
                if (_selecting)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (_selected.length == history.length) {
                          _selected.clear();
                          _selecting = false;
                        } else {
                          _selected
                            ..clear()
                            ..addAll(history.map((e) => e.episodeSlug));
                        }
                      });
                    },
                    child: Text(
                      _selected.length == history.length
                          ? 'Batal semua'
                          : 'Pilih semua',
                      style: const TextStyle(fontSize: 12),
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'Mode pilih',
                    onPressed: () => setState(() => _selecting = true),
                    icon: Icon(
                      KyoraIcons.checkCircle,
                      color: K.muted,
                      size: 20,
                    ),
                  ),
                IconButton(
                  tooltip: 'Hapus semua riwayat',
                  onPressed: _clearHistory,
                  icon: Icon(KyoraIcons.deleteSweep, color: K.rose, size: 20),
                ),
              ],
            ],
          ),
        ),
        if (_history && history.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(pad + 4, 0, pad + 4, 8),
            child: Text(
              _selecting
                  ? 'Ketuk episode untuk memilih.'
                  : 'Ketuk untuk lanjut menonton, tahan untuk memilih.',
              style: const TextStyle(color: K.muted, fontSize: 11.5),
            ),
          )
        else if (!_history && items.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(pad + 4, 0, pad + 4, 8),
            child: const Text(
              'Tahan kartu untuk menghapus bookmark.',
              style: TextStyle(color: K.muted, fontSize: 11.5),
            ),
          ),
        Expanded(
          child: _history
              ? (history.isEmpty
                    ? const StatusPanel(
                        title: 'Belum ada riwayat tontonan',
                        subtitle:
                            'Riwayat akan muncul setelah kamu mulai menonton.',
                        icon: KyoraIcons.history,
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          2,
                          pad,
                          28 + MediaQuery.paddingOf(context).bottom,
                        ),
                        itemCount: history.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final entry = history[i];
                          final selected = _selected.contains(
                            entry.episodeSlug,
                          );
                          return _KartuRiwayat(
                            entry: entry,
                            membuka: _opening == entry.episodeSlug,
                            selecting: _selecting,
                            selected: selected,
                            onTap: () => _selecting
                                ? _toggleSelected(entry)
                                : _openHistory(entry),
                            onLongPress: () {
                              if (_selecting) {
                                _toggleSelected(entry);
                              } else {
                                setState(() {
                                  _selecting = true;
                                  _selected.add(entry.episodeSlug);
                                });
                              }
                            },
                            onDelete: () => _deleteHistory(entry),
                          );
                        },
                      ))
              : (items.isEmpty
                    ? const StatusPanel(
                        title: 'Belum ada anime tersimpan',
                        subtitle:
                            'Ketuk ikon bookmark di halaman anime favoritmu.',
                        icon: KyoraIcons.bookmarkBorder,
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          2,
                          pad,
                          28 + MediaQuery.paddingOf(context).bottom,
                        ),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final anime = items[i];
                          return GestureDetector(
                            onLongPress: () => _removeBookmark(anime),
                            child: AnimeListRow(
                              anime: anime,
                              onTap: () => openPage(
                                context,
                                DetailScreen(slug: anime.slug),
                              ),
                            ),
                          );
                        },
                      )),
        ),
        if (_history && _selecting)
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selected.length} dipilih',
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _exitSelection,
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: K.rose,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _selected.isEmpty
                        ? null
                        : () => _deleteSelected(history),
                    icon: const Icon(KyoraIcons.deleteSweep, size: 17),
                    label: Text('Hapus (${_selected.length})'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: Text(_history ? 'Riwayat tontonan' : 'Bookmark kamu'),
      ),
      body: body,
    );
  }
}

class _KartuRiwayat extends StatelessWidget {
  const _KartuRiwayat({
    required this.entry,
    required this.membuka,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onDelete,
  });
  final WatchEntry entry;
  final bool membuka;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onDelete;

  String _posisi() {
    final total = entry.durationMs;
    if (total <= 0) return '';
    final sisa = (total - entry.positionMs).clamp(0, total) ~/ 1000;
    final menit = sisa ~/ 60;
    final detik = (sisa % 60).toString().padLeft(2, '0');
    return 'Sisa $menit:$detik';
  }

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? K.accent.withValues(alpha: 0.14) : K.surface,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: membuka && !selecting ? null : onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            if (selecting)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Opacity(
                  opacity: selected ? 1 : 0.35,
                  child: Icon(
                    KyoraIcons.checkCircle,
                    color: selected ? K.accent : K.muted,
                    size: 22,
                  ),
                ),
              ),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Poster(
                    entry.poster,
                    width: 64,
                    height: 88,
                    label: entry.animeTitle,
                  ),
                  if (membuka)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  else
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .52),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        KyoraIcons.playArrow,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.animeTitle.isEmpty ? 'Tanpa judul' : entry.animeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entry.episodeTitle.isEmpty ? 'Episode' : entry.episodeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(50),
                    child: LinearProgressIndicator(
                      value: entry.progress,
                      minHeight: 4,
                      backgroundColor: K.elevated,
                      color: K.accent,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        entry.completed
                            ? 'Selesai'
                            : (_posisi().isEmpty
                                  ? '${(entry.progress * 100).round()}%'
                                  : _posisi()),
                        style: const TextStyle(
                          color: K.muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onDelete,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            KyoraIcons.deleteSweep,
                            size: 17,
                            color: K.rose,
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
    ),
  );
}

class _TabPil extends StatelessWidget {
  const _TabPil({
    required this.label,
    required this.aktif,
    required this.onTap,
  });
  final String label;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: aktif ? K.primaryBrush : null,
        color: aktif ? null : const Color(0x12FFFFFF),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: aktif ? Colors.white : K.muted,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}
