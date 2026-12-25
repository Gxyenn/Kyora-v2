import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _syncing = false;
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

  void _theme() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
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
                                        Icons.check_circle_rounded,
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

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return ListView(
      key: const PageStorageKey('profile'),
      padding: EdgeInsets.fromLTRB(pad, 20, pad, 28),
      children: [
        Text(
          'Ruang milikmu.',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Cerita favorit, selalu dekat.',
          style: TextStyle(color: K.muted, fontSize: 13),
        ),
        const SizedBox(height: 24),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: K.surface,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 86,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            K.bannerFrom.withValues(alpha: 0.85),
                            K.bannerTo.withValues(alpha: 0.18),
                            K.latarAtas,
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                    if (user?.background.isNotEmpty == true &&
                        user?.data['background_type'] != 'video')
                      Poster(user!.background, label: 'Latar profil'),
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: EdgeInsets.only(right: 20),
                        child: Text(
                          'Kyora',
                          style: TextStyle(
                            color: K.secondaryText,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: K.elevated,
                          backgroundImage: user?.avatar.isNotEmpty == true
                              ? NetworkImage(user!.avatar)
                              : null,
                          child: user?.avatar.isNotEmpty == true
                              ? null
                              : Icon(
                                  Icons.person_outline_rounded,
                                  size: 32,
                                  color: K.accent,
                                ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      user?.name ?? 'Nakama',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                  ),
                                  if (user?.isAdmin == true)
                                    const Padding(
                                      padding: EdgeInsets.only(left: 6),
                                      child: Icon(
                                        Icons.verified_rounded,
                                        color: K.admin,
                                        size: 19,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                user?.publicId.isNotEmpty == true
                                    ? 'ID ${user!.publicId}'
                                    : 'Anggota Kyora',
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit nama profil',
                          onPressed: _rename,
                          icon: const Icon(Icons.edit_outlined, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        user?.email ?? '',
                        style: const TextStyle(color: K.muted, fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Divider(height: 1),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _stat('${app.bookmarks.length}', 'Disimpan'),
                        ),
                        Container(width: 1, height: 32, color: K.border),
                        Expanded(
                          child: _stat(
                            '${app.history.map((e) => e.animeSlug).toSet().length}',
                            'Anime ditonton',
                          ),
                        ),
                        Container(width: 1, height: 32, color: K.border),
                        Expanded(
                          child: _stat(
                            '${app.history.where((e) => e.completed).length}',
                            'Episode selesai',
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
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => openPage(context, const CollectionScreen()),
                icon: const Icon(Icons.bookmarks_outlined, size: 19),
                label: const Text('Bookmark'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    openPage(context, const CollectionScreen(history: true)),
                icon: const Icon(Icons.history_rounded, size: 19),
                label: const Text('Riwayat'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 30),
        Text('Sesuai caramu', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        _panel(
          children: [
            ListTile(
              leading: Icon(Icons.palette_outlined, color: K.accent),
              title: const Text(
                'Gaya aplikasi',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Aksen aktif: ${K.aksen.nama}',
                style: const TextStyle(fontSize: 11, color: K.muted),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _theme,
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              leading: Icon(Icons.high_quality_outlined, color: K.accent),
              title: const Text(
                'Kualitas default',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                app.quality,
                style: const TextStyle(fontSize: 12, color: K.muted),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _quality,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile.adaptive(
              secondary: Icon(
                Icons.play_circle_outline_rounded,
                color: K.accent,
              ),
              title: const Text(
                'Lanjut otomatis',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Putar episode berikutnya',
                style: TextStyle(fontSize: 11, color: K.muted),
              ),
              value: app.autoplay,
              onChanged: app.setAutoplay,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile.adaptive(
              secondary: Icon(
                Icons.motion_photos_off_outlined,
                color: K.accent,
              ),
              title: const Text(
                'Kurangi animasi',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Transisi lebih sederhana',
                style: TextStyle(fontSize: 11, color: K.muted),
              ),
              value: app.reducedMotion,
              onChanged: app.setReducedMotion,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Akun & aplikasi', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        _panel(
          children: [
            ListTile(
              leading: const Icon(Icons.sync_rounded, color: K.success),
              title: Text(
                _syncing ? 'Menyinkronkan…' : 'Sinkronkan koleksi',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                app.syncError ?? 'Terhubung ke akun Kyora yang sama',
                style: const TextStyle(fontSize: 11, color: K.muted),
              ),
              trailing: _syncing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: _syncing ? null : _sync,
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              leading: Icon(Icons.cleaning_services_outlined, color: K.accent),
              title: const Text(
                'Bersihkan cache katalog',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Bookmark dan riwayat tetap aman',
                style: TextStyle(fontSize: 11, color: K.muted),
              ),
              onTap: () async {
                await app.catalog.clearCache();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cache katalog sudah dibersihkan.'),
                    ),
                  );
                }
              },
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              leading: Icon(Icons.info_outline_rounded, color: K.accent),
              title: const Text(
                'Tentang Kyora v2',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'Kyora v2',
                applicationVersion: '3.0.0 · Flutter',
                applicationIcon: Icon(
                  Icons.play_circle_outline_rounded,
                  color: K.accent,
                  size: 42,
                ),
                children: const [
                  Text(
                    'Dibuat untuk melanjutkan cerita.\n\nMenggunakan akun, katalog VelyDocs/Kuramanime, dan backend Kyora yang sama.\n\nOleh Gxyenn.',
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        OutlinedButton.icon(
          onPressed: app.busy
              ? null
              : () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Keluar dari Kyora?'),
                      content: const Text(
                        'Data yang sudah tersinkron tetap tersimpan di akunmu. Sesi dan salinan koleksi di perangkat ini akan dihapus.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Batal'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Keluar'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) await app.signOut();
                },
          icon: const Icon(Icons.logout_rounded, color: K.rose),
          label: const Text(
            'Keluar dari akun',
            style: TextStyle(color: K.rose),
          ),
        ),
        const SizedBox(height: 24),
        const Center(child: Brand(small: true)),
        const SizedBox(height: 8),
        const Center(
          child: Text(
            'Satu tempat. Seribu dunia.',
            style: TextStyle(color: K.muted, fontSize: 11),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _stat(String value, String label) => Column(
    children: [
      Text(
        value,
        style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(color: K.muted, fontSize: 10),
      ),
    ],
  );
  Widget _panel({required List<Widget> children}) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
  void _quality() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kualitas default',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            for (final q in ['360p', '480p', '720p', '1080p'])
              ListTile(
                title: Text(q),
                trailing: context.read<AppState>().quality == q
                    ? Icon(Icons.check_rounded, color: K.accent)
                    : null,
                onTap: () {
                  context.read<AppState>().setQuality(q);
                  Navigator.pop(context);
                },
              ),
            const Text(
              'Jika tidak tersedia, Kyora mencoba kualitas lainnya.',
              style: TextStyle(color: K.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );
  Future<void> _rename() async {
    final app = context.read<AppState>();
    final text = TextEditingController(text: app.user?.name);
    String? error;
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Nama panggilanmu'),
          content: TextField(
            controller: text,
            maxLength: 24,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Nama profil',
              helperText: '3–24 karakter. Jeda perubahan mengikuti server.',
              errorText: error,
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
                        await app.rename(text.text);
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
    // Wait for the closing route animation before releasing its text controller.
    await Future<void>.delayed(K.motion);
    text.dispose();
  }
}

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, this.history = false});
  final bool history;
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final items = history
        ? {
            for (final entry in app.history.reversed)
              entry.animeSlug: entry.anime,
          }.values.toList().reversed.toList()
        : app.bookmarks;
    return Scaffold(
      appBar: AppBar(
        title: Text(history ? 'Riwayat tontonan' : 'Bookmark kamu'),
      ),
      body: items.isEmpty
          ? StatusPanel(
              title: history
                  ? 'Cerita pertamamu menunggu'
                  : 'Belum ada cerita tersimpan',
              subtitle: history
                  ? 'Riwayat akan muncul setelah kamu mulai menonton.'
                  : 'Ketuk ikon bookmark di halaman anime favoritmu.',
              icon: history
                  ? Icons.history_rounded
                  : Icons.bookmark_border_rounded,
            )
          : AnimeGrid(
              items,
              onOpen: (anime) =>
                  openPage(context, DetailScreen(slug: anime.slug)),
            ),
    );
  }
}
