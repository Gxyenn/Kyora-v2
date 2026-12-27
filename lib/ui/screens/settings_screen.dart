import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/push_service.dart';
import '../../state/app_state.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import '../widgets/avatar_frame.dart';
import '../widgets/common.dart';
import '../widgets/level.dart';
import '../widgets/profile_backdrop.dart';
import 'premium_screen.dart';
import 'profile_settings_screen.dart';

Color get _permukaan => kartuFoto;
Color get _isian => kartuFotoLembut;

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
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            HeaderFoto(
              judul: 'Pengaturan',
              subjudul: 'Profil, tampilan, dan preferensimu',
              onKembali: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
                children: [
                  if (user != null) ...[
                    KartuFoto(
                      padding: const EdgeInsets.all(20),
                      label: 'Edit profil',
                      onTap: () =>
                          openPage(context, const ProfileSettingsScreen()),
                      child: Row(
                        children: [
                          FramedAvatar(
                            url: user.avatar,
                            size: 72,
                            frameId: user.avatarFrame,
                            userId: user.id,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: K.text,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  user.email.isNotEmpty
                                      ? emailTersamarFoto(user.email)
                                      : 'Edit foto, nama, dan dekorasi',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: mutedFoto,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            KyoraIcons.chevronRight,
                            color: mutedFoto,
                            size: 24,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  _Bagian(
                    icon: KyoraIcons.star,
                    warna: K.accent,
                    judul: 'Gaya aplikasi',
                    keterangan:
                        'Pilih aksen warna — berlaku di seluruh aplikasi',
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
                    warna: K.admin,
                    judul: 'Kualitas default',
                    keterangan: 'Dipakai saat video mulai diputar',
                    isi: [
                      Row(
                        children: [
                          for (final q in const [
                            '360p',
                            '480p',
                            '720p',
                            '1080p',
                          ])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: Material(
                                  color: q == app.quality ? K.action : _isian,
                                  borderRadius: BorderRadius.circular(50),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(50),
                                    onTap: () => app.setQuality(q),
                                    child: SizedBox(
                                      height: 54,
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
                    warna: K.success,
                    judul: 'Gestur Kyora',
                    keterangan: 'Kendali saat menonton',
                    isi: [
                      _Sakelar(
                        'Gestur layar',
                        'Geser untuk kecerahan & volume, ketuk dua kali untuk lompat 10 detik',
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
                    warna: K.gold,
                    judul: 'Kyora Premium',
                    keterangan: premiumAktif
                        ? 'Aktif — XP 3×, centang biru'
                        : 'Mulai Rp5.000/bulan · XP 3×, centang biru',
                    isi: [
                      _Aksi(
                        premiumAktif
                            ? 'Lihat / perpanjang Premium'
                            : 'Beli Premium',
                        () => openPage(context, const PremiumScreen()),
                      ),
                    ],
                  ),
                  _Bagian(
                    icon: KyoraIcons.verified,
                    warna: K.accent,
                    judul: 'Level & XP',
                    keterangan: '100 XP per menit menonton, 1.000 XP per level',
                    isi: [
                      if (xp != null) ...[
                        KartuLevel(
                          xp: (user?.isDeveloper ?? false) ? xpEternal : xp,
                        ),
                        const SizedBox(height: 10),
                      ],
                      _Aksi(
                        'Lihat tier & progres level',
                        () => tampilkanPopupLevel(
                          context,
                          (user?.isDeveloper ?? false) ? xpEternal : (xp ?? 0),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _Sakelar(
                        'Popup XP',
                        'Tampilkan XP yang kamu dapat setelah keluar pemutar',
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
                  if (user != null)
                    _Privasi(key: ValueKey(user.id), id: user.id),
                  _Bagian(
                    icon: KyoraIcons.notif,
                    warna: oranyeGift,
                    judul: 'Notifikasi',
                    keterangan: 'Kabar Kyora di notifikasi HP kamu',
                    isi: [
                      _Sakelar(
                        'Notifikasi',
                        'Episode baru, balasan komentar, dan pesan pribadi. '
                            'Chat Global tidak termasuk',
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
                                : 'Belum terkirim. Buka lagi aplikasi lalu coba lagi.';
                          } catch (_) {
                            hasil =
                                'Tidak bisa menjangkau server. Coba lagi nanti.';
                          }
                          pesan.showSnackBar(SnackBar(content: Text(hasil)));
                        }),
                    ],
                  ),
                ],
              ),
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
      warna: K.rose,
      judul: 'Privasi',
      keterangan: 'Pilih yang bisa dilihat orang di profilmu',
      isi: [
        if (publik != null)
          _Sakelar(
            'Aktivitas publik',
            publik
                ? 'Orang lain bisa melihat komentarmu & riwayat tontonan'
                : 'Hanya kamu yang bisa melihat komentarmu & riwayat tontonan',
            publik,
            _sibuk ? null : _ubah,
          )
        else if (_galat == null)
          Text('Memuat…', style: TextStyle(color: mutedFoto, fontSize: 13.5))
        else
          _Aksi('Coba lagi', _muat),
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
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                CircleAvatar(radius: 9, backgroundColor: warna),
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
                  Icon(Icons.check_rounded, size: 16, color: K.accent),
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
    this.warna,
  });

  final IconData icon;
  final Color? warna;
  final String judul, keterangan;
  final List<Widget> isi;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: _permukaan,
      borderRadius: BorderRadius.circular(radiusFoto),
      boxShadow: K.bayanganKartu,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: (warna ?? K.accent).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: warna ?? K.accent, size: 25),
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
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    keterangan,
                    style: TextStyle(color: mutedFoto, fontSize: 13.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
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
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: _isian,
      borderRadius: BorderRadius.circular(radiusFotoDalam),
      child: SwitchListTile.adaptive(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusFotoDalam),
        ),
        title: Text(
          judul,
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          keterangan,
          style: TextStyle(color: mutedFoto, fontSize: 13),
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
    borderRadius: BorderRadius.circular(radiusFotoDalam),
    child: ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusFotoDalam),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      title: Text(
        label,
        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
      trailing: Icon(KyoraIcons.chevronRight, color: mutedFoto, size: 22),
      onTap: onTap,
    ),
  );
}
