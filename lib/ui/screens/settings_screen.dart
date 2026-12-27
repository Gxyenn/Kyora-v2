import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import 'premium_screen.dart';
import 'profile_settings_screen.dart';

const Color _permukaan = Color(0x16FFFFFF);
const Color _isian = Color(0x12FFFFFF);

/// Halaman Pengaturan — port `SettingsScreen.kt`: susunan, ikon, dan
/// kebijakan bahasa persis Kotlin (judul bagian campuran Inggris/Indonesia
/// apa adanya, keterangan mengikuti layar aslinya).
///
/// Deviasi tercatat (ekstra Flutter dipertahankan): pemilih aksen
/// "Gaya aplikasi" dan sakelar "Kurangi animasi" tidak ada di Kotlin.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user;
    final xp = app.userXp;
    // Status Premium di kartu ini persis Kotlin: premiumUntil saja,
    // bukan premiumAccess (admin/Developer/owner tidak ikut).
    final premiumAktif =
        (user?.premiumUntil ?? 0) > DateTime.now().millisecondsSinceEpoch;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 120),
          children: [
            if (user != null) ...[
              Material(
                color: _permukaan,
                borderRadius: BorderRadius.circular(28),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(15),
                  leading: FramedAvatar(
                    url: user.avatar,
                    size: 56,
                    frameId: user.avatarFrame,
                    userId: user.id,
                  ),
                  title: Text(
                    user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: const Text('Edit foto, nama, dekorasi'),
                  trailing: const Icon(KyoraIcons.chevronRight),
                  onTap: () => openPage(context, const ProfileSettingsScreen()),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _Bagian(
              icon: KyoraIcons.star,
              judul: 'Gaya aplikasi',
              keterangan: 'Pilih aksen warna — berlaku di seluruh aplikasi',
              isi: [
                // Kisi dua kolom sama lebar.
                LayoutBuilder(
                  builder: (context, batas) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in katalogAksen)
                        SizedBox(
                          width: (batas.maxWidth - 8) / 2,
                          child: _PilihanAksen(
                            nama: a.nama,
                            warna: a.primaryColor,
                            terpilih: K.aksen.id == a.id,
                            onTap: () => ThemeController.instance.select(
                              a,
                              preferences: app.preferences,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            _Bagian(
              icon: KyoraIcons.highQuality,
              judul: 'Kualitas default',
              keterangan: 'Used when a video starts playing',
              isi: [
                Row(
                  children: [
                    for (final q in const ['360p', '480p', '720p', '1080p'])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Material(
                            color: q == app.quality ? K.accent : _isian,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => app.setQuality(q),
                              child: SizedBox(
                                height: 52,
                                child: Center(
                                  child: Text(
                                    q,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            _Bagian(
              icon: KyoraIcons.playCircle,
              judul: 'Gestur Kyora',
              keterangan: 'Kendali saat menonton',
              isi: [
                _Sakelar(
                  'Screen gestures',
                  'Swipe for brightness and volume, double tap to skip 10 seconds',
                  app.gestures,
                  app.setGestures,
                ),
                _Sakelar(
                  'Play next episode',
                  'Continue automatically when a video ends',
                  app.autoplay,
                  app.setAutoplay,
                ),
                _Sakelar(
                  'English titles',
                  'Tampilkan judul anime dalam bahasa Inggris bila tersedia',
                  app.englishTitlesPref,
                  app.setEnglishTitles,
                ),
                _Sakelar(
                  'Kurangi animasi',
                  'Transisi layar lebih sederhana',
                  app.reducedMotion,
                  app.setReducedMotion,
                ),
              ],
            ),
            _Bagian(
              icon: KyoraIcons.verified,
              judul: 'Kyora Premium',
              keterangan: premiumAktif
                  ? 'Active — 3× XP, blue check'
                  : 'From Rp5.000 / month · 3× XP, blue check',
              isi: [
                _Aksi(
                  premiumAktif ? 'View / extend Premium' : 'Buy Premium',
                  () => openPage(context, const PremiumScreen()),
                ),
              ],
            ),
            _Bagian(
              icon: KyoraIcons.verified,
              judul: 'Level & XP',
              keterangan: '100 XP per minute watched, 1.000 XP per level',
              isi: [
                if (xp != null) ...[
                  KartuLevel(xp: (user?.isDeveloper ?? false) ? xpEternal : xp),
                  const SizedBox(height: 10),
                ],
                _Aksi(
                  'See tiers and level progress',
                  () => tampilkanPopupLevel(
                    context,
                    (user?.isDeveloper ?? false) ? xpEternal : (xp ?? 0),
                  ),
                ),
                const SizedBox(height: 8),
                _Sakelar(
                  'XP popup',
                  'Show the XP you earned after leaving the player',
                  app.popupXp,
                  app.setPopupXp,
                ),
                _Sakelar(
                  'Level up animation',
                  'Perayaan saat levelmu naik',
                  app.popupLevel,
                  app.setPopupLevel,
                ),
              ],
            ),
            if (user != null) _Privasi(key: ValueKey(user.id), id: user.id),
            _Bagian(
              icon: KyoraIcons.notif,
              judul: 'Notifikasi',
              keterangan: 'Kyora news in your phone notifications',
              isi: [
                _Sakelar(
                  'Notifications',
                  'New episodes, comment replies, and private messages. '
                      'Global Chat is not included',
                  app.notificationsEnabled,
                  // Satu sakelar gabungan seperti Kotlin, terikat izin sistem.
                  (v) => app.setNotificationsEnabled(v),
                ),
                if (!PushService.instance.izinDiberikan)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Notification permission is not given yet. Turn on the switch to ask for it.',
                      style: TextStyle(
                        color: K.rose,
                        fontSize: 11,
                        height: 15 / 11,
                      ),
                    ),
                  ),
                if (user != null &&
                    (user.isAdmin || user.isDeveloper) &&
                    PushService.instance.izinDiberikan)
                  _Aksi('Send test notification', () async {
                    final pesan = ScaffoldMessenger.of(context);
                    String hasil;
                    try {
                      hasil = await app.cloud.kirimNotifikasiUji() > 0
                          ? 'Terkirim — cek panel notifikasi HP-mu.'
                          : 'Not sent yet. Reopen the app and try again.';
                    } catch (_) {
                      hasil = 'Cannot reach the server. Try again later.';
                    }
                    pesan.showSnackBar(SnackBar(content: Text(hasil)));
                  }),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Privasi extends StatefulWidget {
  const _Privasi({super.key, required this.id});

  final String id;

  @override
  State<_Privasi> createState() => _PrivasiState();
}

class _PrivasiState extends State<_Privasi> {
  bool? _publik;
  bool _sibuk = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() => _galat = null);
    try {
      final a = await context.read<AppState>().cloud.profileActivity(widget.id);
      if (mounted) setState(() => _publik = a.isPublic);
    } catch (_) {
      if (mounted) setState(() => _galat = 'Failed to load privacy settings.');
    }
  }

  Future<void> _ubah(bool baru) async {
    setState(() {
      _publik = baru;
      _sibuk = true;
      _galat = null;
    });
    try {
      await context.read<AppState>().cloud.setActivityPublic(baru);
    } catch (_) {
      if (mounted) {
        setState(() {
          _publik = !baru;
          _galat = 'Failed to save. Try again.';
        });
      }
    }
    if (mounted) setState(() => _sibuk = false);
  }

  @override
  Widget build(BuildContext context) {
    final publik = _publik;
    return _Bagian(
      icon: KyoraIcons.lock,
      judul: 'Privasi',
      keterangan: 'Choose what others can see on your profile',
      isi: [
        if (publik != null)
          _Sakelar(
            'Public activity',
            publik
                ? 'Others can see your comments and watch history'
                : 'Only you can see your comments and watch history',
            publik,
            _sibuk ? null : _ubah,
          )
        else if (_galat == null)
          const Text('Loading…', style: TextStyle(color: K.muted, fontSize: 12))
        else
          _Aksi('Try again', _muat),
        if (_galat != null)
          Text(_galat!, style: const TextStyle(color: K.rose, fontSize: 11)),
      ],
    );
  }
}

class _PilihanAksen extends StatelessWidget {
  const _PilihanAksen({
    required this.nama,
    required this.warna,
    required this.terpilih,
    required this.onTap,
  });

  final String nama;
  final Color warna;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: terpilih,
    child: Material(
      color: terpilih ? K.accent.withValues(alpha: .16) : _isian,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                CircleAvatar(radius: 7, backgroundColor: warna),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (terpilih)
                  Icon(KyoraIcons.checkCircle, size: 16, color: K.accent),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Bagian extends StatelessWidget {
  const _Bagian({
    required this.icon,
    required this.judul,
    required this.keterangan,
    required this.isi,
  });

  final IconData icon;
  final String judul, keterangan;
  final List<Widget> isi;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: K.glassGradient,
      color: _permukaan,
      borderRadius: BorderRadius.circular(K.radiusKartu),
      boxShadow: K.bayanganLembut,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: K.primaryBrush,
                borderRadius: BorderRadius.circular(14),
                boxShadow: K.bayanganAksen,
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    keterangan,
                    style: const TextStyle(color: K.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...isi,
      ],
    ),
  );
}

class _Sakelar extends StatelessWidget {
  const _Sakelar(this.judul, this.keterangan, this.aktif, this.onChanged);

  final String judul, keterangan;
  final bool aktif;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: _isian,
      borderRadius: BorderRadius.circular(22),
      child: SwitchListTile.adaptive(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          judul,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          keterangan,
          style: const TextStyle(color: K.muted, fontSize: 12),
        ),
        value: aktif,
        onChanged: onChanged,
      ),
    ),
  );
}

class _Aksi extends StatelessWidget {
  const _Aksi(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _isian,
    borderRadius: BorderRadius.circular(22),
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(label),
      trailing: const Icon(KyoraIcons.chevronRight, color: K.muted),
      onTap: onTap,
    ),
  );
}
