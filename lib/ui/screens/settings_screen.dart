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

/// Kartu KacaTipis, isian di atasnya KacaSedang (DESIGN.md §2 Glass).
const Color _permukaan = K.kacaTipis;
const Color _isian = K.kacaSedang;

/// Halaman Pengaturan — port `SettingsScreen.kt`: susunan dan ikon sama;
/// copy diseragamkan Bahasa Indonesia (DESIGN.md §8).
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
          padding: EdgeInsets.fromLTRB(
            KyoraDimensScope.of(context).paddingLayar,
            16,
            KyoraDimensScope.of(context).paddingLayar,
            K.ruangBawahAman + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (user != null) ...[
              Material(
                color: _permukaan,
                borderRadius: BorderRadius.circular(K.radiusKartu),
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
                  subtitle: const Text('Ubah foto, nama, dan dekorasi'),
                  trailing: Icon(KyoraIcons.chevronRight, color: K.accent),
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in katalogAksen)
                      ChoiceChip(
                        avatar: CircleAvatar(
                          radius: 7,
                          backgroundColor: a.primaryColor,
                        ),
                        label: Text(a.nama),
                        selected: K.aksen.id == a.id,
                        onSelected: (_) => ThemeController.instance.select(
                          a,
                          preferences: app.preferences,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            _Bagian(
              icon: KyoraIcons.highQuality,
              judul: 'Kualitas default',
              keterangan: 'Dipakai saat video mulai diputar',
              isi: [
                Row(
                  children: [
                    for (final q in const ['360p', '480p', '720p', '1080p'])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Material(
                            color: q == app.quality ? K.action : _isian,
                            borderRadius: BorderRadius.circular(50),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(50),
                              onTap: () => app.setQuality(q),
                              child: SizedBox(
                                height: 52,
                                child: Center(
                                  child: Text(
                                    q,
                                    style: TextStyle(
                                      color: q == app.quality
                                          ? Colors.white
                                          : K.secondaryText,
                                      fontSize: 13,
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
                  'Gestur layar',
                  'Geser untuk kecerahan dan volume, ketuk dua kali untuk lompat 10 detik',
                  app.gestures,
                  app.setGestures,
                ),
                _Sakelar(
                  'Putar episode berikutnya',
                  'Lanjut otomatis saat video selesai',
                  app.autoplay,
                  app.setAutoplay,
                ),
                _Sakelar(
                  'Judul bahasa Inggris',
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
                  ? 'Aktif — XP 3×, centang biru'
                  : 'Mulai Rp5.000 / bulan · XP 3×, centang biru',
              isi: [
                _Aksi(
                  premiumAktif ? 'Lihat / perpanjang Premium' : 'Beli Premium',
                  () => openPage(context, const PremiumScreen()),
                ),
              ],
            ),
            _Bagian(
              icon: KyoraIcons.verified,
              judul: 'Level & XP',
              keterangan: '100 XP per menit menonton, 1.000 XP per level',
              isi: [
                if (xp != null) ...[
                  KartuLevel(xp: (user?.isDeveloper ?? false) ? xpEternal : xp),
                  const SizedBox(height: 10),
                ],
                _Aksi(
                  'Lihat tier dan progres level',
                  () => tampilkanPopupLevel(
                    context,
                    (user?.isDeveloper ?? false) ? xpEternal : (xp ?? 0),
                  ),
                ),
                const SizedBox(height: 8),
                _Sakelar(
                  'Popup XP',
                  'Tampilkan XP yang didapat setelah keluar pemutar',
                  app.popupXp,
                  app.setPopupXp,
                ),
                _Sakelar(
                  'Animasi naik level',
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
              keterangan: 'Kabar Kyora di notifikasi HP-mu',
              isi: [
                _Sakelar(
                  'Notifikasi',
                  'Episode baru, balasan komentar, dan pesan pribadi. '
                      'Obrolan Global tidak termasuk',
                  app.notificationsEnabled,
                  // Satu sakelar gabungan seperti Kotlin, terikat izin sistem.
                  (v) => app.setNotificationsEnabled(v),
                ),
                if (!PushService.instance.izinDiberikan)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Izin notifikasi belum diberikan. Nyalakan sakelar untuk memintanya.',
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
                  _Aksi('Kirim notifikasi uji', () async {
                    final pesan = ScaffoldMessenger.of(context);
                    String hasil;
                    try {
                      hasil = await app.cloud.kirimNotifikasiUji() > 0
                          ? 'Terkirim — cek panel notifikasi HP-mu.'
                          : 'Belum terkirim. Buka ulang aplikasi dan coba lagi.';
                    } catch (_) {
                      hasil = 'Server tidak terjangkau. Coba lagi nanti.';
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
      if (mounted) setState(() => _galat = 'Gagal memuat pengaturan privasi.');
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
          _galat = 'Gagal menyimpan. Coba lagi.';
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
      keterangan: 'Pilih yang bisa dilihat orang di profilmu',
      isi: [
        if (publik != null)
          _Sakelar(
            'Aktivitas publik',
            publik
                ? 'Orang lain bisa melihat komentar dan riwayat tontonmu'
                : 'Hanya kamu yang bisa melihat komentar dan riwayat tontonmu',
            publik,
            _sibuk ? null : _ubah,
          )
        else if (_galat == null)
          const Text('Memuat…', style: TextStyle(color: K.muted, fontSize: 12))
        else
          _Aksi('Coba lagi', _muat),
        if (_galat != null)
          Text(_galat!, style: const TextStyle(color: K.rose, fontSize: 11)),
      ],
    );
  }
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
      color: _permukaan,
      borderRadius: BorderRadius.circular(K.radiusKartu),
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
                color: K.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: K.accent, size: 23),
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
                      fontSize: 16,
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
      borderRadius: BorderRadius.circular(K.radiusBaris),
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
    borderRadius: BorderRadius.circular(K.radiusBaris),
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(label),
      trailing: Icon(KyoraIcons.chevronRight, color: K.accent),
      onTap: onTap,
    ),
  );
}
